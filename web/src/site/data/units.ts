// Hero unit stats from units/heroes.cfg, the values the engine loads, and
// terrain defense from the Wesnoth movement types.
import fs from "node:fs";
import path from "node:path";
import { DAMAGE_TYPES, type Alignment, type DamageType } from "../config.ts";

export interface Weapon {
    name: string;
    icon: string;
    type: string;
    range: "melee" | "ranged";
    damage: number;
    strikes: number;
}

export interface UnitStats {
    profile: string;
    hp: number;
    moves: number;
    movetype: string;
    // Move cost per terrain that the unit type sets over its movetype.
    moveCosts: Partial<Record<Terrain, number>>;
    alignment: Alignment;
    weapon: Weapon;
    // Percent: +15 means 15% less damage taken.
    resistances: Record<DamageType, number>;
    // Percent chance to avoid a hit on each terrain. Null: the unit cannot
    // enter that terrain.
    defense: Record<Terrain, number | null>;
}

// The terrains a hero meets on the Crownstone maps.
export const TERRAINS = ["flat", "forest", "hills", "mountains", "village", "castle", "shallow_water", "sand"] as const;
export type Terrain = (typeof TERRAINS)[number];

// The [defense] keys of a WML block, as chance to be hit.
function defenseKeys(block: string): Map<string, number> {
    const section = block.match(/\[defense\]([\s\S]*?)\[\/defense\]/)?.[1] ?? "";
    return new Map([...section.matchAll(/^\s*(\w+)=(-?\d+)/gm)].map(([, key, value]) => [key, Number(value)]));
}

// The [movement_costs] keys of a WML block.
function moveCostKeys(block: string): Map<string, number> {
    const section = block.match(/\[movement_costs\]([\s\S]*?)\[\/movement_costs\]/)?.[1] ?? "";
    return new Map([...section.matchAll(/^\s*(\w+)=(\d+)/gm)].map(([, key, value]) => [key, Number(value)]));
}

// Chance to be hit per terrain for each movement type in data/core/units.cfg.
function loadMovetypes(dataDir: string): Map<string, Map<string, number>> {
    const text = fs.readFileSync(path.join(dataDir, "data/core/units.cfg"), "utf8");
    const types = new Map<string, Map<string, number>>();
    for (const [, block] of text.matchAll(/\[movetype\]([\s\S]*?)\[\/movetype\]/g)) {
        const name = block.match(/^\s*name=(\S+)/m)?.[1];
        if (name) types.set(name, defenseKeys(block));
    }
    return types;
}

function field(block: string, pattern: RegExp, unitId: string, name: string): RegExpMatchArray {
    const match = block.match(pattern);
    if (!match) throw new Error(`units/heroes.cfg: ${unitId} has no ${name}`);
    return match;
}

export function loadUnitStats(root: string, dataDir: string): Map<string, UnitStats> {
    const text = fs.readFileSync(path.join(root, "units/heroes.cfg"), "utf8");
    const movetypes = loadMovetypes(dataDir);
    const stats = new Map<string, UnitStats>();
    for (const [, block] of text.matchAll(/\[unit_type\]([\s\S]*?)\[\/unit_type\]/g)) {
        const unitId = field(block, /^\s*id=(\S+)/m, "?", "id")[1];
        if (unitId === "CP_Hero_Placeholder") continue;
        const attack = field(block, /\{CP_HERO_ATTACK (\S+) \( _ "([^"]+)"\) (\S+) (\S+) (\S+) (\d+) (\d+)\}/, unitId, "attack");
        const resist = field(block, /\{CP_HERO_RESISTANCE ([\d ]+)\}/, unitId, "resistances")[1].trim().split(/\s+/);
        const resistances = Object.fromEntries(
            // Wesnoth stores damage taken in percent: 85 means +15% resistance.
            DAMAGE_TYPES.map((kind, index) => [kind, 100 - Number(resist[index])]),
        ) as Record<DamageType, number>;
        const movetype = field(block, /\{CP_HERO_STATS (\S+)\}/, unitId, "movetype")[1];
        const base = movetypes.get(movetype);
        if (!base) throw new Error(`units/heroes.cfg: ${unitId} uses unknown movetype ${movetype}`);
        // A [defense] block in the unit type replaces the movetype values.
        const own = defenseKeys(block);
        const defense = Object.fromEntries(TERRAINS.map((terrain) => {
            // A negative value is a cap for mixed terrain; the size is the
            // same. A movetype with no value cannot enter the terrain.
            const hit = own.get(terrain) ?? base.get(terrain);
            return [terrain, hit === undefined ? null : 100 - Math.abs(hit)];
        })) as Record<Terrain, number | null>;
        stats.set(unitId, {
            profile: field(block, /profile="([^"]+)"/, unitId, "profile")[1],
            hp: Number(field(block, /^\s*hitpoints=(\d+)/m, unitId, "hitpoints")[1]),
            moves: Number(field(block, /^\s*movement=(\d+)/m, unitId, "movement")[1]),
            movetype,
            moveCosts: Object.fromEntries([...moveCostKeys(block)].filter(([key]) => (TERRAINS as readonly string[]).includes(key))),
            alignment: (block.match(/^\s*alignment=(\S+)/m)?.[1] ?? "neutral") as Alignment,
            weapon: {
                name: attack[2],
                icon: attack[3],
                type: attack[4],
                range: attack[5] as Weapon["range"],
                damage: Number(attack[6]),
                strikes: Number(attack[7]),
            },
            resistances,
            defense,
        });
    }
    return stats;
}
