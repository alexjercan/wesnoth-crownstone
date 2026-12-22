// Dota-style skill values: one line per stat with the value of each rank,
// "Bonus physical resistance: +5/10/15/20%". A signature rank and a special
// rank-4 effect get their own line. The values are written here for clarity,
// and checkStats() fails the build when one no longer matches the rank text
// in data/hero-rework.json.

export interface Stat {
    label: string;
    // One value per normal rank, with its sign. "0" means no effect at that rank.
    values: string[];
    unit: string;
}

export interface Extra {
    rank: number;
    name: string;
    text: string;
}

export interface SkillStats {
    stats: Stat[];
    // Applies at every rank.
    note?: string;
    // A named effect that a normal rank adds.
    extra?: Extra;
    // The fifth rank of a signature skill.
    signature?: { name: string; text: string };
}

function stat(label: string, unit: string, values: string): Stat {
    return { label, unit, values: values.split(" ") };
}

const PHYSICAL = stat("Bonus physical resistance", "%", "+5 +10 +15 +20");
const MAGICAL = stat("Bonus magical resistance", "%", "+5 +10 +15 +20");
const PER_STRIKE = stat("Bonus damage per strike", "", "+1 +2 +3 +4");
const WEAPON = stat("Bonus weapon damage", "%", "+5 +10 +15 +20");
const HIT = stat("Bonus hit chance", "%", "+5 +10 +15 +20");
const MEND: SkillStats = {
    stats: [stat("Healing per turn", " HP", "2 4 6 8")],
    extra: { rank: 4, name: "Cleanse", text: "Also removes all negative effects." },
};

export const SKILL_STATS: Record<string, SkillStats> = {
    // Vanguard
    sweeping_spear: {
        stats: [stat("Front cleave", "%", "25 50 75 100")],
        signature: { name: "Whirlwind", text: "Also deals 50% damage to the other three adjacent hexes." },
    },
    iron_constitution: { stats: [stat("Bonus maximum HP", "%", "+10 +20 +30 +40")] },
    anchor_stance: { stats: [PHYSICAL] },
    intercept: { stats: [stat("Damage you take for the ally", "%", "10 20 30 40")] },
    hold_ground: { stats: [stat("Missing HP recovered", "%", "10 20 30 40")] },
    // Archer
    chain_arrow: {
        stats: [stat("Bounces", "", "1 2 3 4")],
        signature: { name: "Tenfold Volley", text: "10 bounces." },
    },
    aimed_shot: { stats: [stat("Bonus hit chance", "%", "+10 +20 +30 +40")] },
    woodcraft: {
        stats: [stat("Minimum forest defense", "%", "50 60 70 80"), stat("Bonus vision", "", "+1 +2 +3 +3")],
        extra: { rank: 4, name: "Ambush", text: "Hidden in forest unless an enemy is adjacent." },
    },
    steady_aim: { stats: [stat("Bonus damage per consecutive hit", "", "+1 +2 +3 +4")] },
    woodland_marksman: { stats: [WEAPON] },
    // Pyromancer
    fireburst: {
        stats: [stat("Splash damage", "%", "30 45 60 80")],
        signature: { name: "Inferno", text: "100% splash damage." },
    },
    ember_brand: { stats: [stat("Tick damage", "%", "25 35 45 60"), stat("Tick duration", " turns", "1 2 2 2")] },
    flame_mastery: { stats: [PER_STRIKE] },
    searing_heat: { stats: [stat("Target magical resistance", "%", "-5 -10 -15 -20")] },
    spellshield: { stats: [MAGICAL] },
    // Shieldbearer
    aftershock: {
        stats: [
            stat("Ring 1 damage", "%", "25 50 50 50"),
            stat("Ring 2 damage", "%", "0 0 25 25"),
            stat("Ring 3 damage", "%", "0 0 0 12.5"),
        ],
        signature: { name: "Earthshatter", text: "100%, 50% and 25% damage across the three rings." },
    },
    guard_aura: { stats: [PHYSICAL] },
    shock: { stats: [stat("Bonus mace damage", "%", "+5 +10 +15 +20")] },
    shield_lock: { stats: [stat("Temporary HP per attack", "% of maximum HP", "2 4 6 8")] },
    fortitude: { stats: [stat("Bonus maximum HP", "%", "+8 +16 +24 +32")] },
    // Duelist
    critical_strike: {
        stats: [stat("Critical hit chance", "%", "10 20 30 40")],
        signature: { name: "Killing Frenzy", text: "50% critical hit chance." },
    },
    blade_mastery: { stats: [PER_STRIKE] },
    ghost_step: {
        stats: [stat("Bonus movement and vision", "", "+1 +2 +3 +3")],
        extra: { rank: 4, name: "Skirmisher", text: "Ignore enemy zones of control." },
    },
    evasion: { stats: [stat("Minimum defense", "%", "40 50 60 70")] },
    parry: { stats: [stat("Extra strike chance", "%", "15 30 45 60")] },
    // Rider
    momentum: {
        stats: [stat("Follow-ups per turn", "", "1 2 3 4")],
        signature: { name: "Unbroken Charge", text: "5 follow-ups per turn." },
    },
    recon: {
        stats: [stat("Bonus movement and vision", "", "0 +1 +2 +3")],
        note: "Ignore the night vision penalty.",
    },
    lance_charge: { stats: [stat("Damage for both sides", "x", "1.25 1.5 1.75 2")] },
    trailblazer: {
        stats: [
            stat("Move cost on sand, hills and frozen", "", "1 1 1 1"),
            stat("Move cost in forest and reef", "", "2 1 1 1"),
            stat("Move cost in shallows, swamp, cave and fungus", "", "4 3 2 1"),
        ],
    },
    second_wind: { stats: [stat("Missing HP recovered", "%", "5 10 15 20")] },
    // Javelineer
    javelin_fan: {
        stats: [stat("Damage to both front flanks", "%", "25 50 75 100")],
        signature: { name: "Javelin Barrage", text: "Also deals 50% damage to the five hexes behind the flanks." },
    },
    kite: { stats: [stat("Movement regained", "", "+1 +2 +3 +4")] },
    javelin_mastery: { stats: [PER_STRIKE] },
    field_armor: { stats: [PHYSICAL] },
    pinpoint_throw: { stats: [HIT] },
    // General
    leadership: { stats: [WEAPON] },
    formation: { stats: [stat("Bonus resistance", "%", "+5 +10 +15 +20")] },
    good_fortune: { stats: [HIT] },
    grand_rally: {
        stats: [stat("Aura radius", "", "2 3 4 5")],
        signature: { name: "Field Command", text: "Radius 5. Leadership, Formation and Good Fortune are 25% stronger." },
    },
    reserve_orders: { stats: [stat("Temporary HP", "% of your maximum HP", "3 6 9 12")] },
    // Frostcaller
    winter_dread: {
        stats: [stat("Enemy weapon damage", "%", "-5 -10 -15 -20")],
        signature: { name: "Whiteout", text: "-30% enemy weapon damage." },
    },
    frost_mend: MEND,
    rime_armor: { stats: [PHYSICAL] },
    frozen_crossing: { stats: [stat("Target movement", "", "-1 -2 -3 -4")] },
    cold_snap: { stats: [stat("Extra cold damage", "%", "10 20 30 40")] },
    // Lightkeeper
    blinding_light: {
        stats: [stat("Enemy hit chance", "%", "-5 -10 -15 -20")],
        signature: { name: "Daybreak", text: "-30% enemy hit chance." },
    },
    radiant_mend: MEND,
    guiding_light: { stats: [stat("Bonus hit chance against the target", "%", "+5 +10 +15 +20")] },
    beacon: { stats: [MAGICAL] },
    blessed_march: { stats: [stat("Bonus movement", "", "+1 +2 +3 +4")] },
};

// "+5", "+10" -> "+5/10". Equal values show once.
export function joinValues(values: string[]): string {
    if (values.every((value) => value === values[0])) return values[0];
    const sign = values[0][0] === "+" || values[0][0] === "-" ? values[0][0] : "";
    const sameSign = sign !== "" && values.every((value) => value[0] === sign);
    return values.map((value, index) => (sameSign && index > 0 ? value.slice(1) : value)).join("/");
}

const NUMBER = /\d+(?:\.\d+)?/g;
const numbers = (text: string): string[] => text.match(NUMBER) ?? [];

interface CheckedBranch {
    id: string;
    signature: boolean;
    ranks: { description: string }[];
}

// Fail the build when the written values drift from the rank text.
export function checkStats(branch: CheckedBranch): SkillStats {
    const spec = SKILL_STATS[branch.id.replaceAll("-", "_")];
    const where = `skill-stats.ts ${branch.id}`;
    if (!spec) throw new Error(`${where}: no stat lines for this skill`);
    const normal = branch.ranks.slice(0, branch.signature ? branch.ranks.length - 1 : branch.ranks.length);
    for (const line of spec.stats) {
        if (line.values.length !== normal.length) throw new Error(`${where}: ${line.label} needs ${normal.length} values`);
        line.values.forEach((value, index) => {
            const plain = value.replace(/^[+-]/, "");
            if (plain !== "0" && !numbers(normal[index].description).includes(plain)) {
                throw new Error(`${where}: ${line.label} rank ${index + 1} is ${value}, rank text "${normal[index].description}"`);
            }
        });
    }
    const named = (rank: number, name: string, text: string) => {
        const description = branch.ranks[rank - 1]?.description ?? "";
        if (!description.toLowerCase().includes(name.toLowerCase())) throw new Error(`${where}: rank ${rank} has no ${name}`);
        for (const number of numbers(text)) {
            if (!numbers(description).includes(number)) throw new Error(`${where}: ${name} ${number} is not in "${description}"`);
        }
    };
    if (spec.extra) named(spec.extra.rank, spec.extra.name, spec.extra.text);
    if (branch.signature !== Boolean(spec.signature)) throw new Error(`${where}: signature line does not match the ranks`);
    if (spec.signature) named(branch.ranks.length, spec.signature.name, spec.signature.text);
    return spec;
}
