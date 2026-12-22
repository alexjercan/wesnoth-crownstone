// Crownstone Pass map views: marker positions from maps/Crownstone_Pass.map,
// camp kinds from lua/camps.lua, and the terrain renders that
// scripts/render_pass_map.py writes to content/pass-map/.
import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";

export const PASS_MAP_PATH = "maps/Crownstone_Pass.map";
export const CAMPS_PATH = "lua/camps.lua";
export const CAMP_UNITS_PATH = "units/camps.cfg";
export const PASS_VIEWS_DIR = "web/src/site/content/pass-map";

export type Team = "sw" | "ne";
export type ViewId = "battlefield" | "southwest-forest" | "northeast-forest" | "southwest" | "northeast";
export const VIEW_IDS: ViewId[] = ["battlefield", "southwest-forest", "northeast-forest", "southwest", "northeast"];

export interface Hex {
    x: number;
    y: number;
}

export interface Camp {
    // "camp_sw_wolves", as lua/camps.lua names it.
    id: string;
    team: Team;
    kind: string;
    hexes: Hex[];
}

export interface CampKind {
    key: string;
    // Plural name for the legend: "Wolves".
    name: string;
    unitType: string;
}

export interface PassView {
    id: ViewId;
    // Source image, relative to the project root.
    file: string;
    width: number;
    height: number;
    // Crop of the full render, in render pixels.
    box: [number, number, number, number];
}

export interface PassMap {
    markers: Map<string, Hex>;
    camps: Camp[];
    campKinds: CampKind[];
    views: Map<ViewId, PassView>;
    // Percent position of a hex center in a view.
    place(view: PassView, hex: Hex): { left: number; top: number };
    inputs: string[];
}

interface ViewsFile {
    terrain: string;
    render: [number, number];
    hex: { stepX: number; height: number; originX: number };
    views: Record<ViewId, { file: string; box: [number, number, number, number]; width: number; height: number }>;
}

// The terrain hash scripts/render_pass_map.py writes. Marker names do not count.
function terrainHash(rows: string[][]): string {
    return createHash("sha256").update(rows.map((row) => row.join(",")).join("\n") + "\n").digest("hex");
}

function capitalize(text: string): string {
    return text.charAt(0).toUpperCase() + text.slice(1);
}

export function loadPassMap(root: string): PassMap {
    const rows: string[][] = [];
    const markers = new Map<string, Hex>();
    fs.readFileSync(path.join(root, PASS_MAP_PATH), "utf8").split("\n").filter((line) => line.trim()).forEach((line, y) => {
        rows.push(line.split(",").map((cell, x) => {
            const parts = cell.trim().split(/\s+/);
            if (parts.length === 2) markers.set(parts[0], { x, y });
            return parts.at(-1)!;
        }));
    });

    // Camp kinds and their unit types, from the KINDS table in lua/camps.lua.
    const campsLua = fs.readFileSync(path.join(root, CAMPS_PATH), "utf8");
    const campUnits = fs.readFileSync(path.join(root, CAMP_UNITS_PATH), "utf8");
    const campKinds = [...campsLua.matchAll(/^\s*(\w+) = \{ type = "(CP_Camp_\w+)"/gm)].map(([, key, unitType]): CampKind => {
        if (!campUnits.includes(`{CP_CAMP ${unitType} `)) throw new Error(`${CAMP_UNITS_PATH} has no unit type ${unitType}`);
        return { key, name: capitalize(key), unitType };
    });
    if (!campKinds.length) throw new Error(`${CAMPS_PATH}: no camp kinds found`);

    // Group camp_<team>_<kind>_<n> markers by camp, as lua/camps.lua does.
    const groups = new Map<string, Camp & { order: number[] }>();
    for (const [name, hex] of markers) {
        const match = name.match(/^(camp_(sw|ne)_([a-z]+))_(\d+)$/);
        if (!match) continue;
        const [, id, team, kind, index] = match;
        if (!campKinds.some((entry) => entry.key === kind)) throw new Error(`${PASS_MAP_PATH}: unknown camp kind in ${name}`);
        const camp = groups.get(id) ?? { id, team: team as Team, kind, hexes: [], order: [] };
        camp.hexes.push(hex);
        camp.order.push(Number(index));
        groups.set(id, camp);
    }
    const camps = [...groups.values()]
        .map(({ order, ...camp }) => ({ ...camp, hexes: camp.hexes.map((hex, i) => [order[i], hex] as const).sort((a, b) => a[0] - b[0]).map(([, hex]) => hex) }))
        .sort((a, b) => (a.id < b.id ? -1 : 1));

    const viewsPath = path.join(root, PASS_VIEWS_DIR, "views.json");
    const data = JSON.parse(fs.readFileSync(viewsPath, "utf8")) as ViewsFile;
    if (data.terrain !== terrainHash(rows)) {
        throw new Error(`The Pass map images in ${PASS_VIEWS_DIR} are stale. Run scripts/render_pass_map.py inside nix develop.`);
    }
    const views = new Map<ViewId, PassView>(VIEW_IDS.map((id) => {
        const view = data.views[id];
        if (!view) throw new Error(`${viewsPath} has no view ${id}`);
        return [id, { id, file: path.join(PASS_VIEWS_DIR, view.file), width: view.width, height: view.height, box: view.box }];
    }));
    const { stepX, height, originX } = data.hex;
    const place = (view: PassView, hex: Hex) => {
        const [left, top, width, boxHeight] = view.box;
        const x = hex.x * stepX + originX;
        const y = hex.y * height + (hex.x % 2 === 0 ? height / 2 : 0);
        return { left: ((x - left) / width) * 100, top: ((y - top) / boxHeight) * 100 };
    };
    return {
        markers, camps, campKinds, views, place,
        inputs: [PASS_MAP_PATH, CAMPS_PATH, CAMP_UNITS_PATH, path.join(PASS_VIEWS_DIR, "views.json")].map((file) => path.join(root, file)),
    };
}
