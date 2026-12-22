// The site model: heroes and items joined from all sources, plus the map
// from link ids to site routes.
import fs from "node:fs";
import path from "node:path";
import {
    DAMAGE_TYPES, FAMILIES, HERO_COUNT, ITEM_COUNT, MECHANICS_PAGES, mechanicsPath,
    type DamageType, type Family, type Role,
} from "../config.ts";
import { CATALOG_PATH, loadCatalog } from "./catalog.ts";
import { GUIDES_PATH, loadGuides, type Guide, type PickRule } from "./guides.ts";
import { HERO_CONTENT, type Demo } from "../content/skills.ts";
import { loadPassMap, type PassMap } from "./pass-map.ts";
import { loadUnitStats, type UnitStats } from "./units.ts";

export const REWORK_PATH = "data/hero-rework.json";
export const UNITS_PATH = "units/heroes.cfg";

interface ReworkRank {
    description: string;
}

interface ReworkBranch {
    id: string;
    title: string;
    description: string;
    icon: string;
    ranks: ReworkRank[];
}

interface ReworkHero {
    id: string;
    role: string;
    description: string;
    sprite: string;
    branches: ReworkBranch[];
}

export interface Rank {
    description: string;
    demo: Demo | null;
}

export interface Branch {
    id: string;
    title: string;
    description: string;
    icon: string;
    signature: boolean;
    ranks: Rank[];
    // A clip of the same scene without the skill, for comparison.
    control: Demo | null;
    diagram: string | null;
    // The diagram caption, shown in the skill card, not in the media frame.
    diagramCaption: string | null;
}

export interface Hero {
    slug: string;
    name: string;
    unitId: string;
    tagline: string;
    description: string;
    sprite: string;
    role: Role;
    stats: UnitStats;
    weakness: DamageType;
    branches: Branch[];
    // Build guides from data/hero-guides.json, and how the Computer Player picks one.
    guides: Guide<Item>[];
    guidePick: PickRule[];
}

// One hero and the guides of that hero that buy the item.
export interface GuideUse {
    hero: Hero;
    guides: Guide<Item>[];
}

export interface Ingredient {
    item: Item;
    count: number;
}

export interface Item {
    slug: string;
    id: string;
    name: string;
    category: string;
    tier: "Component" | "Upgrade";
    price: number;
    fee: number | null;
    text: string;
    duplicate: string | null;
    family: Family;
    ingredients: Ingredient[];
    buildsInto: Item[];
    guides: GuideUse[];
}

export function heroSlug(unitId: string): string {
    return unitId.replace(/^CP_Hero_/, "").toLowerCase();
}

export function itemSlug(itemId: string): string {
    return itemId.replace(/^cp254-/, "");
}

function capitalize(text: string): string {
    return text.charAt(0).toUpperCase() + text.slice(1);
}

export class Site {
    readonly root: string;
    readonly dataDir: string;
    readonly base: string;
    readonly heroes: Hero[];
    readonly items: Item[];
    readonly itemBySlug: Map<string, Item>;
    // Link id -> site path ("hero/duelist/#skill-parry").
    readonly passMap: PassMap;
    readonly links: Map<string, string>;

    constructor(root: string, base: string, dataDir: string) {
        this.root = root;
        this.dataDir = dataDir;
        this.base = base;
        this.passMap = loadPassMap(root);
        this.heroes = this.loadHeroes();
        this.items = this.loadItems();
        this.itemBySlug = new Map(this.items.map((item) => [item.slug, item]));
        this.attachGuides();
        this.links = this.linkTargets();
        if (this.heroes.length !== HERO_COUNT || this.items.length !== ITEM_COUNT) {
            throw new Error(`Expected ${HERO_COUNT} heroes and ${ITEM_COUNT} items, found ${this.heroes.length} and ${this.items.length}`);
        }
    }

    // Files the site reads, for rebuilds in watch mode.
    get inputs(): string[] {
        return [UNITS_PATH, REWORK_PATH, CATALOG_PATH, GUIDES_PATH].map((file) => path.join(this.root, file)).concat(this.passMap.inputs);
    }

    url(target = ""): string {
        return this.base + target;
    }

    heroUrl(hero: Hero, hash = ""): string {
        return this.url(`hero/${hero.slug}/${hash}`);
    }

    itemUrl(item: Item): string {
        return this.url(`item/${item.slug}/`);
    }

    private loadHeroes(): Hero[] {
        const stats = loadUnitStats(this.root, this.dataDir);
        const data = JSON.parse(fs.readFileSync(path.join(this.root, REWORK_PATH), "utf8")) as { heroes: ReworkHero[] };
        return data.heroes.map((entry) => {
            const slug = heroSlug(entry.id);
            const unit = stats.get(entry.id);
            if (!unit) throw new Error(`${UNITS_PATH} has no unit type ${entry.id}`);
            const content = HERO_CONTENT[slug];
            if (!content) throw new Error(`content/skills.ts has no hero ${slug}`);
            const branches = entry.branches.map((branch): Branch => {
                const id = branch.id.replaceAll("_", "-");
                const skill = content.skills[id];
                if (!skill) throw new Error(`content/skills.ts has no skill ${slug}-${id}`);
                return {
                    id,
                    title: branch.title,
                    description: branch.description,
                    icon: branch.icon,
                    signature: branch.ranks.length === 5,
                    diagram: skill.diagram ?? null,
                    diagramCaption: skill.diagramCaption ?? null,
                    control: skill.demos?.[0] ?? null,
                    ranks: branch.ranks.map((rank, index) => ({
                        description: rank.description,
                        demo: skill.demos?.[index + 1] ?? null,
                    })),
                };
            });
            const extra = Object.keys(content.skills).filter((id) => !branches.some((branch) => branch.id === id));
            if (extra.length) throw new Error(`content/skills.ts has unknown skills for ${slug}: ${extra.join(", ")}`);
            const weakness = DAMAGE_TYPES.reduce((worst, kind) => (unit.resistances[kind] < unit.resistances[worst] ? kind : worst));
            return {
                slug,
                name: capitalize(slug),
                unitId: entry.id,
                tagline: entry.role,
                description: entry.description,
                sprite: entry.sprite,
                role: content.role,
                stats: unit,
                weakness,
                branches,
                guides: [],
                guidePick: [],
            };
        });
    }

    private loadItems(): Item[] {
        const entries = loadCatalog(this.root);
        const items: Item[] = entries.map((entry) => {
            const slug = itemSlug(entry.id);
            const family = FAMILIES.find((candidate) => candidate.items.includes(slug));
            if (!family) throw new Error(`config.ts FAMILIES has no family for ${slug}`);
            return {
                slug,
                id: entry.id,
                name: entry.name,
                category: entry.category,
                tier: entry.ingredients.length ? "Upgrade" : "Component",
                price: entry.price,
                fee: entry.fee,
                text: entry.text,
                duplicate: entry.duplicate,
                family,
                ingredients: [],
                buildsInto: [],
                guides: [],
            };
        });
        const byId = new Map(items.map((item) => [item.id, item]));
        entries.forEach((entry, index) => {
            const item = items[index];
            for (const [id, count] of entry.ingredients) {
                const part = byId.get(id);
                if (!part) throw new Error(`${item.id}: unknown ingredient ${id}`);
                item.ingredients.push({ item: part, count });
                part.buildsInto.push(item);
            }
        });
        return items;
    }

    // Guides need the items, and items list the guides that buy them.
    private attachGuides(): void {
        const guides = loadGuides(this.root, this.itemBySlug);
        for (const hero of this.heroes) {
            const entry = guides.get(hero.unitId);
            if (!entry) throw new Error(`${GUIDES_PATH} has no guides for ${hero.unitId}`);
            hero.guides = entry.guides;
            hero.guidePick = entry.pick;
            for (const guide of entry.guides) {
                for (const item of guide.items) {
                    const last = item.guides.at(-1);
                    if (last?.hero === hero) last.guides.push(guide);
                    else item.guides.push({ hero, guides: [guide] });
                }
            }
        }
    }

    private linkTargets(): Map<string, string> {
        const links = new Map<string, string>([
            ["hero-rework", "heroes/"],
            ["heroes", "heroes/"],
            ["guides", "heroes/"],
            ["items", "items/"],
            ["mechanics", "mechanics/"],
        ]);
        for (const hero of this.heroes) {
            links.set(`rework-${hero.slug}`, `hero/${hero.slug}/`);
            links.set(`${hero.slug}-build-guides`, `hero/${hero.slug}/#build`);
            for (const guide of hero.guides) links.set(`${hero.slug}-guide-${guide.id}`, `hero/${hero.slug}/#guide-${guide.id}`);
            for (const branch of hero.branches) links.set(`${hero.slug}-${branch.id}`, `hero/${hero.slug}/#skill-${branch.id}`);
        }
        for (const item of this.items) links.set(item.slug, `item/${item.slug}/`);
        for (const family of FAMILIES) links.set(family.key, `items/#${family.key}`);
        for (const page of MECHANICS_PAGES) {
            for (const section of page.sections) links.set(section, `${mechanicsPath(page)}#${section}`);
        }
        links.set("rework-progression", links.get("rework-progression-rules")!);
        return links;
    }
}
