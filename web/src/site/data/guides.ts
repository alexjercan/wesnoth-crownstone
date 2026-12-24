// Build guides from data/hero-guides.json: when to pick each guide, its
// skill order, and its item path with "if" steps. The game AI reads the same
// file through lua/hero_guides.lua, and scripts/generate_hero_guides.py checks it.
import fs from "node:fs";
import path from "node:path";

export const GUIDES_PATH = "data/hero-guides.json";
const SLOTS = 3;

interface Condition {
    feature: string;
    op: string;
    value: number;
    text: string;
}

type RawStep = string | { if: string; then: RawStep[]; else: RawStep[] };
type RawTree = { if: string; then: RawTree; else: RawTree } | Record<string, number>;

interface RawGuide {
    id: string;
    name: string;
    when: string;
    skills: string[];
    items: RawStep[];
    tips: string[];
}

interface RawData {
    conditions: Record<string, Condition>;
    heroes: Record<string, { pick: RawTree; guides: RawGuide[] }>;
}

// The parts of an item that a guide needs. T is the site's item type.
export interface GuideItem {
    slug: string;
    price: number;
    ingredients: { item: GuideItem; count: number }[];
}

export type GuideStep<T> =
    | { kind: "item"; item: T; price: number; credit: T[] }
    | { kind: "if"; condition: string; yes: GuideStep<T>[]; no: GuideStep<T>[] };

export type GuideFinish<T> =
    | { kind: "loadout"; items: T[] }
    | { kind: "if"; condition: string; yes: GuideFinish<T>; no: GuideFinish<T> };

export interface SkillPick {
    branch: string; // Branch id with hyphens.
    rank: number;
}

export interface Guide<T> {
    id: string;
    name: string;
    when: string;
    skills: SkillPick[];
    steps: GuideStep<T>[];
    finish: GuideFinish<T>;
    tips: string[];
    // Items that any branch of the path buys.
    items: Set<T>;
}

export interface PickRule {
    // "If ...", "Else if ..." or "Otherwise".
    lead: string;
    odds: { guide: string; percent: number }[];
}

export interface HeroGuides<T> {
    guides: Guide<T>[];
    pick: PickRule[];
}

function conditionText(name: string, conditions: Record<string, Condition>): string {
    const negated = name.startsWith("!");
    const condition = conditions[negated ? name.slice(1) : name];
    if (!condition) throw new Error(`${GUIDES_PATH}: unknown condition ${name}`);
    return negated ? `not (${condition.text})` : condition.text;
}

// Net prices follow lua/shop.lua: a recipe takes credit for held direct
// ingredients. Each branch carries its own inventory through the remaining purchases.
function buildSteps<T extends GuideItem>(
    raw: RawStep[], items: Map<string, T>, conditions: Record<string, Condition>, slots: (T | null)[], used: Set<T>,
): { steps: GuideStep<T>[]; finish: GuideFinish<T> } {
    const steps: GuideStep<T>[] = [];
    for (const [index, step] of raw.entries()) {
        if (typeof step === "string") {
            const item = items.get(step);
            if (!item) throw new Error(`${GUIDES_PATH}: unknown item ${step}`);
            const needed = new Map(item.ingredients.map((part) => [part.item.slug, part.count]));
            const after = [...slots];
            const credit: T[] = [];
            let destination = -1;
            after.forEach((held, index) => {
                if (held && (needed.get(held.slug) ?? 0) > 0) {
                    needed.set(held.slug, needed.get(held.slug)! - 1);
                    credit.push(held);
                    after[index] = null;
                    if (destination < 0) destination = index;
                }
            });
            if (destination < 0) destination = after.indexOf(null);
            if (destination < 0) throw new Error(`${GUIDES_PATH}: no free slot for ${step}`);
            after[destination] = item;
            slots = after;
            used.add(item);
            steps.push({ kind: "item", item, price: item.price - credit.reduce((sum, part) => sum + part.price, 0), credit });
        } else {
            const condition = conditionText(step.if, conditions);
            const rest = raw.slice(index + 1);
            const yes = buildSteps([...step.then, ...rest], items, conditions, slots, used);
            const no = buildSteps([...step.else, ...rest], items, conditions, slots, used);
            steps.push({ kind: "if", condition, yes: yes.steps, no: no.steps });
            return { steps, finish: { kind: "if", condition, yes: yes.finish, no: no.finish } };
        }
    }
    return { steps, finish: { kind: "loadout", items: slots.filter((slot): slot is T => slot !== null) } };
}

function pickRules(tree: RawTree, conditions: Record<string, Condition>, names: Map<string, string>): PickRule[] {
    const rules: PickRule[] = [];
    const walk = (node: RawTree, prefix: string, parts: string[]): void => {
        if (typeof node.if === "string") {
            const branch = node as { if: string; then: RawTree; else: RawTree };
            walk(branch.then, prefix, [...parts, conditionText(branch.if, conditions)]);
            walk(branch.else, "Else if", []);
            return;
        }
        const weights = node as Record<string, number>;
        const total = Object.values(weights).reduce((sum, weight) => sum + weight, 0);
        rules.push({
            lead: parts.length ? `${prefix} ${parts.join(" and ")}` : "Otherwise",
            odds: Object.entries(weights).map(([guide, weight]) => ({
                guide: names.get(guide) ?? guide,
                percent: Math.round((100 * weight) / total),
            })),
        });
    };
    walk(tree, "If", []);
    return rules;
}

// Hero unit id -> guides. items maps item slugs to the site's items.
export function loadGuides<T extends GuideItem>(root: string, items: Map<string, T>): Map<string, HeroGuides<T>> {
    const data = JSON.parse(fs.readFileSync(path.join(root, GUIDES_PATH), "utf8")) as RawData;
    const result = new Map<string, HeroGuides<T>>();
    for (const [heroId, hero] of Object.entries(data.heroes)) {
        const guides = hero.guides.map((raw): Guide<T> => {
            const counts = new Map<string, number>();
            const skills = raw.skills.map((branch) => {
                const rank = (counts.get(branch) ?? 0) + 1;
                counts.set(branch, rank);
                return { branch: branch.replaceAll("_", "-"), rank };
            });
            const used = new Set<T>();
            const { steps, finish } = buildSteps(raw.items, items, data.conditions, Array<T | null>(SLOTS).fill(null), used);
            return {
                id: raw.id,
                name: raw.name,
                when: raw.when,
                skills,
                steps,
                finish,
                tips: raw.tips,
                items: used,
            };
        });
        const names = new Map(hero.guides.map((guide) => [guide.id, guide.name]));
        result.set(heroId, { guides, pick: pickRules(hero.pick, data.conditions, names) });
    }
    return result;
}
