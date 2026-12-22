// Content taken from the offline handbook, clanker/game-design.html:
// skill roles, diagrams, rank demos, build guides, item families and the
// mechanics sections.
import fs from "node:fs";
import path from "node:path";
import { parse, type HTMLElement } from "node-html-parser";
import { FAMILIES, ROLES, type Role } from "../config.ts";

export const HANDBOOK_PATH = "clanker/game-design.html";

export interface Demo {
    poster: string;
    sources: { src: string; type: string }[];
    width: number;
    height: number;
    title: string;
    summary: string;
}

export interface HandbookSkill {
    role: Role;
    diagram: string | null;
    // Rank number -> demo. Rank 0 is a control clip without the skill.
    demos: Map<number, Demo>;
}

export interface Section {
    title: string;
    html: string;
}

function required(element: HTMLElement | null, what: string): HTMLElement {
    if (!element) throw new Error(`${HANDBOOK_PATH}: missing ${what}`);
    return element;
}

// Media paths in the handbook are relative to clanker/: "media/x.webm".
function mediaName(value: string | undefined, what: string): string {
    if (!value?.startsWith("media/")) throw new Error(`${HANDBOOK_PATH}: unexpected media path for ${what}: ${value}`);
    return value.slice("media/".length);
}

export class Handbook {
    readonly path: string;
    readonly doc: HTMLElement;

    constructor(root: string) {
        this.path = path.join(root, HANDBOOK_PATH);
        this.doc = parse(fs.readFileSync(this.path, "utf8"));
    }

    // Skills of one hero, by branch id with dashes ("sweeping-spear").
    skills(heroSlug: string): Map<string, HandbookSkill> {
        const section = required(this.doc.querySelector(`section.handbook-hero#rework-${heroSlug}`), `hero section ${heroSlug}`);
        const skills = new Map<string, HandbookSkill>();
        for (const article of section.querySelectorAll("article.skill-row")) {
            const role = ROLES.find((candidate) => article.classList.contains(candidate));
            if (!role) throw new Error(`${HANDBOOK_PATH}: ${article.id} has no role class`);
            const diagram = article.querySelector("figure.skill-diagram");
            const demos = new Map<number, Demo>();
            for (const card of article.querySelectorAll("li.rank-card")) {
                const rank = card.id.match(/-rank-(\d+)-card$/);
                if (!rank) throw new Error(`${HANDBOOK_PATH}: rank card ${card.id} has no rank number`);
                const demo = this.demo(card);
                if (demo) demos.set(Number(rank[1]), demo);
            }
            skills.set(article.id.slice(heroSlug.length + 1), { role, diagram: diagram ? diagram.innerHTML : null, demos });
        }
        return skills;
    }

    private demo(card: HTMLElement): Demo | null {
        const video = card.querySelector("video");
        if (!video) return null;
        const id = card.id.replace(/-card$/, "");
        return {
            poster: mediaName(video.getAttribute("poster"), id),
            sources: video.querySelectorAll("source").map((source) => ({
                src: mediaName(source.getAttribute("src"), id),
                type: source.getAttribute("type") ?? "",
            })),
            width: Number(video.getAttribute("width")),
            height: Number(video.getAttribute("height")),
            // The video names its caption parts.
            title: required(card.querySelector(`#${video.getAttribute("aria-labelledby")}`), `${id} title`).text.trim(),
            summary: required(card.querySelector(`#${video.getAttribute("aria-describedby")}`), `${id} summary`).text.trim(),
        };
    }

    // Build guide body of one hero, without its heading and back link.
    guide(heroSlug: string): string {
        const article = required(this.doc.querySelector(`article.hero-builds#${heroSlug}-build-guides`), `${heroSlug} build guide`);
        const copy = parse(article.innerHTML);
        for (const heading of copy.querySelectorAll("h3")) heading.remove();
        for (const link of copy.querySelectorAll('a[href^="#rework-"]')) {
            if (link.text.startsWith("Back to")) link.parentNode?.remove();
        }
        return copy.toString().trim();
    }

    // Item slug -> family key, from the cards in each family section.
    families(): Map<string, string> {
        const families = new Map<string, string>();
        for (const family of FAMILIES) {
            const section = required(this.doc.querySelector(`section#${family.key}`), `item family ${family.key}`);
            for (const card of section.querySelectorAll("article.card")) families.set(card.id, family.key);
        }
        return families;
    }

    // One handbook section without its heading. "rework-progression-rules"
    // is the rules part of the progression section.
    section(id: string): Section {
        if (id === "rework-progression-rules") {
            const section = required(this.doc.querySelector("section#rework-progression"), "section rework-progression");
            const copy = parse(section.innerHTML);
            copy.querySelector("h3")?.remove();
            return { title: "Levels and skill ranks", html: copy.toString() };
        }
        const section = required(this.doc.querySelector(`section#${id}`), `section ${id}`);
        const copy = parse(section.innerHTML);
        const heading = copy.querySelector("h3");
        const title = heading ? heading.text.trim() : id;
        heading?.remove();
        return { title, html: copy.toString() };
    }
}
