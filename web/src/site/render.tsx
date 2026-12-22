// Build-time entry: load the game data and render every page to HTML.
// webpack.config.ts runs render() after the client bundle is ready.
import type { VNode } from "preact";
import { renderToString } from "preact-render-to-string";
import fs from "node:fs";
import path from "node:path";
import { MECHANICS_PAGES, mechanicsPath } from "./config.ts";
import { BuildContext, type Assets, type Build } from "./context.ts";
import { CREDITS_PATH, loadCredits, refreshCredits } from "./data/credits.ts";
import { ImageRegistry, wesnothDataPath } from "./data/images.ts";
import { Site } from "./data/site.ts";
import { CreditsPage } from "./pages/credits.tsx";
import { HeroPage } from "./pages/hero.tsx";
import { HeroesPage } from "./pages/heroes.tsx";
import { HomePage } from "./pages/home.tsx";
import { ItemPage } from "./pages/item.tsx";
import { ItemsPage } from "./pages/items.tsx";
import { MechanicsPageView } from "./pages/mechanics.tsx";
import { NotFoundPage } from "./pages/not-found.tsx";

export interface RenderOptions {
    root: string;
    base: string;
    assets: Assets;
    wesnothData?: string;
    refreshCredits?: string;
}

export interface RenderResult {
    // Output path -> HTML.
    pages: Map<string, string>;
    // Output path -> source file to copy.
    files: Map<string, string>;
    // Source files the pages depend on.
    inputs: string[];
}

const FONT_LICENSES = ["Montaga-OFL.txt", "OpenSans-OFL.txt"];

export function render(options: RenderOptions): RenderResult {
    const dataDir = wesnothDataPath(options.wesnothData);
    const site = new Site(options.root, options.base, dataDir);
    const images = new ImageRegistry(options.root, dataDir, options.base);
    const build: Build = { site, images, assets: options.assets };
    const pages = new Map<string, string>();
    const page = (target: string, view: VNode) => {
        pages.set(target, "<!doctype html>\n" + renderToString(<BuildContext.Provider value={build}>{view}</BuildContext.Provider>) + "\n");
    };

    page("index.html", <HomePage />);
    page("heroes/index.html", <HeroesPage />);
    site.heroes.forEach((hero, index) => page(`hero/${hero.slug}/index.html`, <HeroPage index={index} />));
    page("items/index.html", <ItemsPage />);
    site.items.forEach((item, index) => page(`item/${item.slug}/index.html`, <ItemPage index={index} />));
    for (const mechanics of MECHANICS_PAGES) page(`${mechanicsPath(mechanics)}index.html`, <MechanicsPageView page={mechanics} />);
    page("404.html", <NotFoundPage />);

    // The credits page lists the stock images of all other pages, so it renders last.
    const stock = [...images.copies].filter(([, image]) => image.stock).map(([target]) => target.replace(/^assets\/img\//, ""));
    if (options.refreshCredits) refreshCredits(options.root, options.refreshCredits, stock);
    const known = loadCredits(options.root);
    const missing = stock.filter((file) => !known.has(file));
    if (missing.length) {
        throw new Error(`${CREDITS_PATH} has no row for: ${missing.join(", ")}. Build with --env refreshCredits=COPYRIGHTS_CSV.`);
    }
    page("credits/index.html", <CreditsPage credits={stock.sort().map((file) => known.get(file)!)} />);

    const files = new Map([...images.copies].map(([target, image]) => [target, image.source]));
    const fonts = path.join(options.root, "web/src/fonts");
    for (const name of FONT_LICENSES) files.set(`assets/fonts/${name}`, path.join(fonts, name));
    for (const source of files.values()) {
        if (!fs.existsSync(source)) throw new Error(`Missing file: ${source}`);
    }
    return { pages, files, inputs: [...site.inputs, path.join(options.root, CREDITS_PATH)] };
}
