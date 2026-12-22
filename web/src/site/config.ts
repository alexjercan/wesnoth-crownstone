// Fixed site settings: expected counts, icons, landscapes and page groups.

export const HERO_COUNT = 10;
export const ITEM_COUNT = 41;

export const DAMAGE_TYPES = ["blade", "pierce", "impact", "fire", "cold", "arcane"] as const;
export type DamageType = (typeof DAMAGE_TYPES)[number];

export const ROLES = ["tank", "attack", "support"] as const;
export type Role = (typeof ROLES)[number];

export const ROLE_LABELS: Record<Role, string> = { tank: "Tank", attack: "Attack", support: "Support" };
export const ROLE_ICONS: Record<Role, string> = {
    tank: "icons/shield_tower.png",
    attack: "attacks/sword-human.png",
    support: "icons/potion_red_small.png",
};

export const RANGES = [
    { key: "melee", label: "Melee", icon: "attacks/sword-human.png" },
    { key: "ranged", label: "Ranged", icon: "attacks/bow.png" },
] as const;

export type Alignment = "lawful" | "neutral" | "chaotic";
export const ALIGNMENT_ICONS: Record<Alignment, string> = {
    lawful: "misc/time-schedules/default/schedule-afternoon.png",
    neutral: "misc/time-schedules/default/schedule-dusk.png",
    chaotic: "misc/time-schedules/default/schedule-secondwatch.png",
};

export const LANDSCAPES = {
    home: "story/landscape-castle.webp",
    heroes: "story/landscape-battlefield.webp",
    items: "story/landscape-bridge.webp",
    mechanics: "story/landscape-mountains-01.webp",
};

export const ART = {
    gold: "themes/gold.png",
    favicon: "scenery/monolith1.png",
    tower: "scenery/lighthouse.png",
    crownstone: "scenery/monolith1.png",
    spearman: "units/human-loyalists/spearman.png",
    lost: "units/undead-skeletal/banebow.png",
};

// Item families as grouped in the handbook item catalog.
export interface Family {
    key: string;
    title: string;
    summary: string;
}

export const FAMILIES: Family[] = [
    { key: "components", title: "Components", summary: "Base items. Buy them directly or combine them into upgrades." },
    { key: "support-upgrades", title: "Support upgrades", summary: "Armor, boots, charms and orbs for every hero." },
    { key: "swords", title: "Swords", summary: "Physical weapon upgrades: damage, strikes, critical hits and vampirism." },
    { key: "bows", title: "Bows", summary: "Farm bows that add damage against creeps." },
    { key: "staves", title: "Staves", summary: "Magical weapon upgrades with control effects." },
];

export interface MechanicsPage {
    slug: string;
    title: string;
    navTitle: string;
    eyebrow: string;
    summary: string;
    // Handbook section ids, in page order.
    sections: string[];
}

export const MECHANICS_PAGES: MechanicsPage[] = [
    {
        slug: "",
        title: "Mechanics",
        navTitle: "Overview",
        eyebrow: "How a match works",
        summary: "The match flow, the unit panel, movement and sight, turn order and respawn.",
        sections: ["match-flow", "turn-order", "unit-panel", "movement", "respawn"],
    },
    {
        slug: "combat",
        title: "Combat",
        navTitle: "Combat",
        eyebrow: "Mechanics",
        summary: "Damage, accuracy, resistances, critical hits, control effects and health.",
        sections: ["damage", "resistances", "strikes", "control", "health", "item-mechanics"],
    },
    {
        slug: "economy",
        title: "Economy",
        navTitle: "Economy",
        eyebrow: "Mechanics",
        summary: "Gold, XP, kill rewards, shopping and hero progression.",
        sections: ["opening-gold", "experience", "bounties", "rules", "rework-progression-rules"],
    },
    {
        slug: "objectives",
        title: "Objectives",
        navTitle: "Objectives",
        eyebrow: "Mechanics",
        summary: "Towers, barracks, the Crownstone, the creep waves and the neutral camps.",
        sections: ["auras", "waves", "camps"],
    },
];

export function mechanicsPath(page: MechanicsPage): string {
    return "mechanics/" + (page.slug ? page.slug + "/" : "");
}
