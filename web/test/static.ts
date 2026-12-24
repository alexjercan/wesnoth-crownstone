// Check the built website in web/dist/ without a browser.
//
// - Every required route exists, with one page for each hero and item.
// - Each page has one h1, unique ids and alt text on every image.
// - Every internal link, image, video, font, script and stylesheet resolves
//   to a file, and every in-page anchor (#id) exists on its target page.
// - Pages request nothing from other hosts.
// - Each hero page shows its 2 or 3 build guides, and the generated guide
//   files (lua/hero_guides.lua) match data/hero-guides.json.
//
// Run from web/ after `npm run build`: npm test
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import htmlParser from "node-html-parser";

const WEB = path.resolve(import.meta.dirname, "..");
const ROOT = path.resolve(WEB, "..");
const DIST = path.join(WEB, "dist");
const REQUIRED = [
    "/", "/heroes/", "/hero/duelist/", "/hero/pyromancer/", "/items/", "/item/bloodfang-blade/",
    "/mechanics/", "/mechanics/combat/", "/mechanics/economy/", "/mechanics/objectives/", "/credits/", "/404.html",
];

interface Page {
    ids: Set<string>;
    refs: { tag: string; name: string; value: string }[];
}

const errors: string[] = [];

function walk(dir: string): string[] {
    return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
        const file = path.join(dir, entry.name);
        if (entry.isSymbolicLink()) return [];
        return entry.isDirectory() ? walk(file) : [file];
    });
}

// Map a site path to a file, as a static server does.
function resolve(urlPath: string): string {
    const file = path.join(DIST, decodeURIComponent(urlPath));
    if (urlPath.endsWith("/") || (fs.existsSync(file) && fs.statSync(file).isDirectory())) return path.join(file, "index.html");
    return file;
}

function routeOf(file: string): string {
    return "/" + path.relative(DIST, file).replace(/index\.html$/, "");
}

function readPage(file: string, route: string): Page {
    const doc = htmlParser.parse(fs.readFileSync(file, "utf8"));
    const page: Page = { ids: new Set(), refs: [] };
    for (const node of doc.querySelectorAll("[id]")) {
        if (page.ids.has(node.id)) errors.push(`${route}: duplicate id ${node.id}`);
        page.ids.add(node.id);
    }
    const headings = doc.querySelectorAll("h1").length;
    if (headings !== 1) errors.push(`${route}: expected one h1, found ${headings}`);
    for (const image of doc.querySelectorAll("img")) {
        if (!image.hasAttribute("alt")) errors.push(`${route}: img without alt: ${image.getAttribute("src")}`);
    }
    for (const node of doc.querySelectorAll("[href], [src], [poster]")) {
        for (const name of ["href", "src", "poster"]) {
            const value = node.getAttribute(name);
            // SVG <use href="#part"> points inside the same figure.
            if (value && !(node.tagName === "USE" && value.startsWith("#"))) page.refs.push({ tag: node.tagName.toLowerCase(), name, value });
        }
    }
    return page;
}

if (!fs.existsSync(path.join(DIST, "index.html"))) {
    console.error("web/dist has no site. Run npm run build first.");
    process.exit(1);
}

const pages = new Map<string, Page>();
for (const file of walk(DIST).filter((name) => name.endsWith(".html")).sort()) {
    const route = routeOf(file);
    pages.set(route, readPage(file, route));
}

const heroes = (JSON.parse(fs.readFileSync(path.join(ROOT, "data/hero-rework.json"), "utf8")) as { heroes: { id: string }[] }).heroes;
const items = JSON.parse(
    execFileSync("lua", [path.join(WEB, "scripts/catalog.lua"), path.join(ROOT, "lua/shop_catalog.lua")], { encoding: "utf8" }),
) as { id: string }[];
const required = [
    ...REQUIRED,
    ...heroes.map((hero) => `/hero/${hero.id.replace(/^CP_Hero_/, "").toLowerCase()}/`),
    ...items.map((item) => `/item/${item.id.replace(/^cp254-/, "")}/`),
];
for (const route of required) {
    if (!pages.has(route)) errors.push(`missing route ${route}`);
}
const heroPages = [...pages.keys()].filter((route) => route.startsWith("/hero/")).length;
const itemPages = [...pages.keys()].filter((route) => route.startsWith("/item/")).length;
if (heroPages !== heroes.length || itemPages !== items.length) {
    errors.push(`expected ${heroes.length} hero and ${items.length} item pages, found ${heroPages} and ${itemPages}`);
}
if (!fs.lstatSync(path.join(DIST, "media"), { throwIfNoEntry: false })?.isSymbolicLink()) {
    errors.push("dist/media is not a link to clanker/media");
}

let checked = 0;
for (const [route, page] of pages) {
    for (const { tag, name, value } of page.refs) {
        const url = new URL(value, "http://site" + route);
        if (url.protocol === "mailto:") continue;
        if (url.host !== "site") {
            if (tag !== "a") errors.push(`${route}: external ${tag} ${name}: ${value}`);
            continue;
        }
        checked += 1;
        const target = resolve(url.pathname);
        if (!fs.existsSync(target)) {
            errors.push(`${route}: broken ${tag} ${name}: ${value}`);
            continue;
        }
        if (url.hash && target.endsWith(".html")) {
            const targetPage = pages.get(routeOf(target));
            if (targetPage && !targetPage.ids.has(decodeURIComponent(url.hash.slice(1)))) errors.push(`${route}: missing anchor ${value}`);
        }
    }
}

// Terrain defense from the Wesnoth movetypes, with the Duelist's own
// [defense] override. A negative movetype value is a cap of the same size.
const terrainExpect: [string, string, string][] = [
    ["vanguard", "Flat", "40%"], ["vanguard", "Mountains", "60%"],
    ["duelist", "Flat", "40%"], ["duelist", "Forest", "30%"], ["duelist", "Castle", "30%"],
    ["rider", "Forest", "30%"], ["rider", "Mountains", "Impassable"],
];
for (const [hero, terrain, value] of terrainExpect) {
    const html = fs.readFileSync(path.join(DIST, "hero", hero, "index.html"), "utf8");
    const found = html.match(new RegExp(`resist-name">${terrain}</span>[\\s\\S]*?resist-value">([^<]*)<`))?.[1];
    if (found !== value) errors.push(`/hero/${hero}/: ${terrain} defense is ${found}, expected ${value}`);
}

// Every skill demo clip uses one frame size, so the skill panel never resizes.
function webpSize(file: string): [number, number] | undefined {
    const b = fs.readFileSync(file);
    const kind = b.toString("ascii", 12, 16);
    if (kind === "VP8X") return [1 + b.readUIntLE(24, 3), 1 + b.readUIntLE(27, 3)];
    if (kind === "VP8 ") return [b.readUInt16LE(26) & 0x3fff, b.readUInt16LE(28) & 0x3fff];
    if (kind === "VP8L") {
        const bits = b.readUInt32LE(21);
        return [1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff)];
    }
    return undefined;
}
let clips = 0;
for (const [route] of pages) {
    if (!route.startsWith("/hero/")) continue;
    const html = fs.readFileSync(path.join(DIST, route, "index.html"), "utf8");
    for (const [video] of html.matchAll(/<video\b[^>]*>/g)) {
        clips++;
        const size = `${video.match(/width="(\d+)"/)?.[1]}x${video.match(/height="(\d+)"/)?.[1]}`;
        if (size !== "1024x640") errors.push(`${route}: demo video is ${size}, expected 1024x640`);
        const poster = video.match(/poster="([^"]+)"/)?.[1];
        if (!poster) { errors.push(`${route}: demo video has no poster`); continue; }
        const real = webpSize(resolve(poster));
        if (real?.join("x") !== "1024x640") errors.push(`${route}: poster ${poster} is ${real?.join("x")}, expected 1024x640`);
    }
}
if (clips < 26) errors.push(`only ${clips} demo videos on hero pages, expected 26`);

for (const css of walk(path.join(DIST, "assets")).filter((name) => name.endsWith(".css"))) {
    for (const [, ref] of fs.readFileSync(css, "utf8").matchAll(/url\("?([^")]+)"?\)/g)) {
        if (ref.startsWith("data:")) continue;
        const target = ref.startsWith("/") ? path.join(DIST, ref) : path.join(path.dirname(css), ref);
        if (!fs.existsSync(target)) errors.push(`${path.basename(css)}: broken url ${ref}`);
    }
}

// Build guides: one card per guide in data/hero-guides.json.
const guideData = JSON.parse(fs.readFileSync(path.join(ROOT, "data/hero-guides.json"), "utf8")) as {
    heroes: Record<string, { guides: { id: string }[] }>;
};
for (const [heroId, entry] of Object.entries(guideData.heroes)) {
    const route = `/hero/${heroId.replace(/^CP_Hero_/, "").toLowerCase()}/`;
    const file = path.join(DIST, route, "index.html");
    if (!fs.existsSync(file)) continue;
    const doc = htmlParser.parse(fs.readFileSync(file, "utf8"));
    const guideCards = doc.querySelectorAll(".guide-card");
    const cards = guideCards.map((card) => card.id);
    const expected = entry.guides.map((guide) => `guide-${guide.id}`);
    if (cards.join(",") !== expected.join(",")) errors.push(`${route}: guide cards ${cards.join(",")}, expected ${expected.join(",")}`);
    for (const card of guideCards) {
        const builds = card.querySelectorAll(".guide-final .guide-loadout");
        const itemNames = builds.map((build) => build.querySelectorAll("a span").map((name) => name.text.trim()));
        if (!itemNames.length || itemNames.some((names) => names.length !== 3 || names.some((name) => !name))) {
            errors.push(`${route}#${card.id}: each final build must name three items`);
        }
        if (heroId === "CP_Hero_Archer" && card.id === "guide-hunter") {
            const hunterBuilds = [
                ["Stormfang Blade", "Bulwark Shield", "Breaker Blade"],
                ["Stormfang Blade", "Crimson Reaver", "Breaker Blade"],
                ["Stormfang Blade", "Breaker Blade", "Crimson Blade"],
            ];
            if (JSON.stringify(itemNames) !== JSON.stringify(hunterBuilds)) {
                errors.push(`${route}#${card.id}: missing or incorrect conditional final build`);
            }
        }
    }
}
// Item pages list each hero once under In build guides.
for (const file of walk(path.join(DIST, "item"))) {
    if (!file.endsWith("index.html")) continue;
    const doc = htmlParser.parse(fs.readFileSync(file, "utf8"));
    const heroes = doc.querySelectorAll(".guide-use .guide-hero").map((link) => link.getAttribute("href"));
    if (new Set(heroes).size !== heroes.length) errors.push(`${routeOf(file)}: a hero appears twice in the build guides`);
    for (const card of doc.querySelectorAll(".guide-use")) {
        if (card.querySelectorAll(".guide-name").length === 0) errors.push(`${routeOf(file)}: a hero card has no guide link`);
    }
}
try {
    execFileSync("python3", [path.join(ROOT, "scripts/generate_hero_guides.py"), "--check"], { encoding: "utf8", stdio: "pipe" });
} catch (error) {
    errors.push(`generated guide files are stale: ${(error as { stderr?: string }).stderr?.trim()}`);
}

if (errors.length) {
    console.error(errors.join("\n"));
    process.exit(1);
}
console.log(`Web check passed: ${pages.size} pages, ${checked} internal references.`);
