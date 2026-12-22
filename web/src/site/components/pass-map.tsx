// The Crownstone Pass map: five views over Wesnoth terrain renders, with
// markers from the map file. Without JavaScript all views show in a column.
// With it, tabs show one view at a time.
import type { ComponentChildren } from "preact";
import { useBuild } from "../context.ts";
import type { Hex, PassView, Team, ViewId } from "../data/pass-map.ts";
import { Ref } from "./ref.tsx";

type Kind = "home" | "home east" | "ford" | "forest" | "tower" | "tower east" | "wave" | "wave east"
    | "camp" | "gate" | "barracks" | "guard" | "spring";

interface Marker {
    // The map marker name, or the camp id from lua/camps.lua.
    name: string;
    // One hex, or the hexes of a camp. The marker sits at their middle.
    hexes: Hex[];
    kind: Kind;
    text?: string;
    label?: string;
    // Small markers on the full map.
    small?: boolean;
}

const TABS: { id: ViewId; label: string }[] = [
    { id: "battlefield", label: "Battlefield" },
    { id: "southwest-forest", label: "Southwest forest" },
    { id: "northeast-forest", label: "Northeast forest" },
    { id: "southwest", label: "Southwest base" },
    { id: "northeast", label: "Northeast base" },
];

const LANES = ["north", "south"] as const;

function viewDomId(id: ViewId): string {
    return `pass-view-${id}`;
}

function MapPlate({ view, alt, markers }: { view: PassView; alt: string; markers: Marker[] }) {
    const { site, images } = useBuild();
    const src = images.local(view.file, `assets/pass-map/${view.id}.webp`);
    return (
        <figure class={`map-plate map-${view.id}`}>
            <div class="map-image" style={`--aspect:${(view.width / view.height).toFixed(4)}`}>
                <img src={src} width={view.width} height={view.height} alt={alt} loading={view.id === "battlefield" ? undefined : "lazy"} decoding="async" />
                {markers.map((marker) => {
                    const points = marker.hexes.map((hex) => site.passMap.place(view, hex));
                    const left = points.reduce((sum, point) => sum + point.left, 0) / points.length;
                    const top = points.reduce((sum, point) => sum + point.top, 0) / points.length;
                    if (left < 0 || left > 100 || top < 0 || top > 100) throw new Error(`Pass map marker outside the ${view.id} view: ${marker.name}`);
                    const side = left > 62 ? "left" : "right";
                    return (
                        <span class={`map-marker ${marker.kind} ${side}${marker.small ? " small" : ""}`} style={`--x:${left.toFixed(3)}%;--y:${top.toFixed(3)}%`} data-marker={marker.name} aria-hidden="true">
                            <b>{marker.text ?? ""}</b>
                            {marker.label && <span>{marker.label}</span>}
                        </span>
                    );
                })}
            </div>
        </figure>
    );
}

function Key({ kind, text, title, children }: { kind: Kind; text?: string; title: string; children: ComponentChildren }) {
    return (
        <li>
            <span class={`map-key ${kind}`} aria-hidden="true">{text ?? ""}</span>
            <div>
                <strong>{title}</strong>
                <p>{children}</p>
            </div>
        </li>
    );
}

function Panel({ id, title, plate, children }: { id: ViewId; title: string; plate: ComponentChildren; children: ComponentChildren }) {
    return (
        <div class="atlas-view" id={viewDomId(id)} data-view={id}>
            {plate}
            <div class="atlas-notes">
                <h3 id={`${viewDomId(id)}-title`}>{title}</h3>
                {children}
            </div>
        </div>
    );
}

function marker(name: string, fields: Omit<Marker, "hexes" | "name">): Marker {
    const { site } = useBuild();
    const hex = site.passMap.markers.get(name);
    if (!hex) throw new Error(`maps/Crownstone_Pass.map has no marker ${name}`);
    return { name, hexes: [hex], ...fields };
}

function Battlefield() {
    const { site, images } = useBuild();
    const view = site.passMap.views.get("battlefield")!;
    const markers: Marker[] = [
        marker("sw_crownstone", { kind: "home", label: "Southwest", small: true }),
        marker("ne_crownstone", { kind: "home east", label: "Northeast", small: true }),
        marker("north_bend", { kind: "ford", label: "North ford", small: true }),
        marker("south_bend", { kind: "ford", label: "South ford", small: true }),
        marker("forest_ford", { kind: "forest", label: "Forest ford", small: true }),
    ];
    for (const team of ["sw", "ne"] as Team[]) {
        const east = team === "ne" ? " east" : "";
        for (const lane of LANES) {
            markers.push(marker(`${team}_${lane}_outer_tower`, { kind: `tower${east}` as Kind, text: "I", small: true }));
            markers.push(marker(`${team}_${lane}_inner_tower`, { kind: `tower${east}` as Kind, text: "II", small: true }));
            markers.push(marker(`${team}_${lane}_wave`, { kind: `wave${east}` as Kind, small: true }));
        }
    }
    return (
        <Panel
            id="battlefield"
            title="Two lanes across the river"
            plate={<MapPlate view={view} markers={markers} alt="Overhead map of Crownstone Pass. The bases are in the southwest and northeast corners, and a river runs diagonally between them." />}
        >
            <ul class="map-legend" role="list">
                <Key kind="tower" text="I" title="North and south lanes">
                    Creep waves take the roads through the outer (I) and inner (II) towers. See <Ref to="auras">towers</Ref>.
                </Key>
                <Key kind="wave" title="Wave spawns">
                    Each army's <Ref to="waves">creep waves</Ref> start next to their barracks and walk down the ramp to their lane. Lane creeps stay on their lane.
                </Key>
                <Key kind="ford" title="Lane fords">Each lane crosses the river at its own ford.</Key>
                <Key kind="forest" title="Forest ford">Heroes can cross between the lanes. The forest camps are on both banks.</Key>
                <Key kind="home" title="Southwest and northeast">Each army starts in the raised court in its corner.</Key>
            </ul>
            <a class="atlas-large" href={images.local(view.file, "assets/pass-map/battlefield.webp")}>Open the full map</a>
        </Panel>
    );
}

function Forest({ team }: { team: Team }) {
    const { site } = useBuild();
    const { campKinds } = site.passMap;
    const camps = site.passMap.camps.filter((camp) => camp.team === team);
    const id: ViewId = team === "sw" ? "southwest-forest" : "northeast-forest";
    const name = team === "sw" ? "Southwest" : "Northeast";
    const view = site.passMap.views.get(id)!;
    const kindNumber = (key: string) => String(campKinds.findIndex((kind) => kind.key === key) + 1);
    const markers: Marker[] = [
        marker("forest_ford", { kind: "forest", label: "Forest ford" }),
        ...camps.map((camp): Marker => ({ name: camp.id, hexes: camp.hexes, kind: "camp", text: kindNumber(camp.kind) })),
    ];
    return (
        <Panel
            id={id}
            title={`${name} forest camps`}
            plate={<MapPlate view={view} markers={markers} alt={`The ${name.toLowerCase()} bank of the forest between the lanes, with its neutral camps and the forest ford.`} />}
        >
            <p class="atlas-intro">Each number marks one camp. Camp creeps do not move. Lane creeps do not fight them.</p>
            <ol class="map-legend" role="list">
                {campKinds.map((kind) => {
                    const list = camps.filter((camp) => camp.kind === kind.key);
                    if (list.length !== 1) throw new Error(`The ${name.toLowerCase()} forest must have one ${kind.key} camp`);
                    return (
                        <Key kind="camp" text={kindNumber(kind.key)} title={kind.name}>
                            {list[0].hexes.length} creeps.
                        </Key>
                    );
                })}
                <Key kind="forest" title="Forest ford">Heroes cross the river here to the other bank.</Key>
            </ol>
            <p class="atlas-more">See the <Ref to="camps">neutral camp rules</Ref> for respawn, rewards and stats.</p>
        </Panel>
    );
}

function Base({ team }: { team: Team }) {
    const { site } = useBuild();
    const id: ViewId = team === "sw" ? "southwest" : "northeast";
    const name = team === "sw" ? "Southwest" : "Northeast";
    const view = site.passMap.views.get(id)!;
    const markers: Marker[] = [];
    for (const lane of LANES) {
        markers.push(marker(`${team}_${lane}_gate`, { kind: "gate", text: "1" }));
        markers.push(marker(`${team}_${lane}_barracks`, { kind: "barracks", text: "2" }));
        markers.push(marker(`${team}_${lane}_base_tower`, { kind: "guard", text: "3" }));
    }
    markers.push(marker(`${team}_crownstone`, { kind: "home", text: "4" }));
    markers.push(marker(`${team}_fountain`, { kind: "spring", text: "5" }));
    return (
        <Panel
            id={id}
            title={`${name} base`}
            plate={<MapPlate view={view} markers={markers} alt={`Close view of the ${name.toLowerCase()} raised court. Roads climb to two gates with barracks behind them. The guard towers, Crownstone and fountain are deeper in the corner.`} />}
        >
            <ol class="map-legend" role="list">
                <Key kind="gate" text="1" title="Barracks gates">Each lane climbs a paved ramp to its gate. The gate protects the barracks.</Key>
                <Key kind="barracks" text="2" title="Barracks">The first barracks to fall exposes both guard towers.</Key>
                <Key kind="guard" text="3" title="Crownstone guards">Both must fall before the Crownstone opens.</Key>
                <Key kind="home" text="4" title="Crownstone">Destroy it to win.</Key>
                <Key kind="spring" text="5" title="Fountain">Heroes start, respawn, heal and shop here.</Key>
            </ol>
            <p class="atlas-more">See the <Ref to="match-flow">order of objectives</Ref> and the <Ref to="auras">structure stats</Ref>.</p>
        </Panel>
    );
}

export function PassAtlas() {
    return (
        <div class="pass-atlas">
            <div class="atlas-tabs" role="tablist" aria-label="Map view" hidden>
                {TABS.map((tab, index) => (
                    <button type="button" role="tab" id={`${viewDomId(tab.id)}-tab`} aria-controls={viewDomId(tab.id)} aria-selected={index === 0 ? "true" : "false"} tabIndex={index === 0 ? 0 : -1}>
                        {tab.label}
                    </button>
                ))}
            </div>
            <Battlefield />
            <Forest team="sw" />
            <Forest team="ne" />
            <Base team="sw" />
            <Base team="ne" />
        </div>
    );
}
