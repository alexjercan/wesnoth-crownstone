// Browser acceptance checks for the built website in web/dist/.
//
// Serves dist/ with a small static server and drives headless Chromium over
// the DevTools Protocol. Checks every page on desktop and phone sizes
// (console errors, failed requests, sideways overflow, fonts and images),
// then keyboard use, filters and search, history, direct links, demos, the
// Crownstone Pass map views and the pages without JavaScript. Uses only Node
// built-ins.
//
// Run from web/ after `npm run build`: npm run test:browser
// Set ONLY to a comma-separated list of step names to run only those steps.
// Set CHROMIUM to the browser binary if `chromium` is not on PATH.
import { spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import type { AddressInfo } from "node:net";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";

const DIST = path.resolve(import.meta.dirname, "../dist");
const failures: string[] = [];
let passed = 0;

function check(condition: boolean, message: string): void {
    if (condition) passed += 1;
    else failures.push(message);
}

const TYPES: Record<string, string> = {
    ".html": "text/html; charset=utf-8",
    ".css": "text/css",
    ".js": "text/javascript",
    ".json": "application/json",
    ".png": "image/png",
    ".webp": "image/webp",
    ".webm": "video/webm",
    ".mp4": "video/mp4",
    ".woff2": "font/woff2",
    ".txt": "text/plain; charset=utf-8",
};

// A static server like a typical host: directories redirect to the slash
// URL and serve index.html; unknown paths get 404.html.
function serve(): Promise<http.Server> {
    const server = http.createServer((request, response) => {
        const url = new URL(request.url ?? "/", "http://site");
        let file = path.join(DIST, decodeURIComponent(url.pathname));
        if (!file.startsWith(DIST)) file = DIST;
        if (fs.existsSync(file) && fs.statSync(file).isDirectory()) {
            if (!url.pathname.endsWith("/")) {
                response.writeHead(301, { Location: url.pathname + "/" + url.search });
                response.end();
                return;
            }
            file = path.join(file, "index.html");
        }
        if (!fs.existsSync(file)) {
            response.writeHead(404, { "Content-Type": TYPES[".html"] });
            response.end(fs.readFileSync(path.join(DIST, "404.html")));
            return;
        }
        response.writeHead(200, { "Content-Type": TYPES[path.extname(file)] ?? "application/octet-stream" });
        if (request.method === "HEAD") response.end();
        else fs.createReadStream(file).pipe(response);
    });
    return new Promise((resolve) => server.listen(0, "127.0.0.1", () => resolve(server)));
}

function freePort(): Promise<number> {
    return new Promise((resolve) => {
        const server = net.createServer();
        server.listen(0, "127.0.0.1", () => {
            const { port } = server.address() as AddressInfo;
            server.close(() => resolve(port));
        });
    });
}

async function waitFor(url: string): Promise<void> {
    for (let i = 0; i < 100; i += 1) {
        try {
            const response = await fetch(url);
            if (response.status < 500) return;
        } catch {
            // Not ready yet.
        }
        await sleep(100);
    }
    throw new Error("Timed out waiting for " + url);
}

type Params = Record<string, any>;
type Listener = (params: Params) => void;

// One browser tab, driven over the DevTools Protocol.
class Tab {
    socket: WebSocket;
    id = 0;
    pending = new Map<number, { resolve: (value: Params) => void; reject: (error: Error) => void }>();
    listeners = new Map<string, Listener[]>();
    problems: string[] = [];
    urls = new Map<string, string>();

    constructor(socket: WebSocket) {
        this.socket = socket;
        socket.addEventListener("message", (event) => {
            const message = JSON.parse(String(event.data));
            const waiting = message.id && this.pending.get(message.id);
            if (waiting) {
                this.pending.delete(message.id);
                if (message.error) waiting.reject(new Error(message.error.message));
                else waiting.resolve(message.result);
            } else if (message.method) {
                for (const listener of this.listeners.get(message.method) ?? []) listener(message.params);
            }
        });
        this.on("Runtime.exceptionThrown", (p) =>
            this.problems.push(`exception: ${p.exceptionDetails.text} ${p.exceptionDetails.exception?.description ?? ""}`));
        this.on("Runtime.consoleAPICalled", (p) => {
            if (p.type === "error") this.problems.push("console error: " + p.args.map((arg: Params) => arg.value).join(" "));
        });
        this.on("Network.requestWillBeSent", (p) => this.urls.set(p.requestId, p.request.url));
        this.on("Network.loadingFailed", (p) => {
            if (!p.canceled) this.problems.push(`request failed: ${p.errorText} ${this.urls.get(p.requestId) ?? ""}`);
        });
        this.on("Network.responseReceived", (p) => {
            if (p.response.status >= 400) this.problems.push(`HTTP ${p.response.status}: ${p.response.url}`);
        });
    }

    static async open(port: number): Promise<Tab> {
        const response = await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: "PUT" });
        const target = (await response.json()) as { webSocketDebuggerUrl: string };
        const socket = new WebSocket(target.webSocketDebuggerUrl);
        await new Promise((resolve, reject) => {
            socket.addEventListener("open", resolve, { once: true });
            socket.addEventListener("error", reject, { once: true });
        });
        const tab = new Tab(socket);
        await Promise.all(["Page.enable", "Runtime.enable", "Network.enable"].map((method) => tab.send(method)));
        return tab;
    }

    on(method: string, listener: Listener): void {
        this.listeners.set(method, [...(this.listeners.get(method) ?? []), listener]);
    }

    once(method: string): Promise<Params> {
        return new Promise((resolve) => {
            const listener: Listener = (params) => {
                this.listeners.set(method, (this.listeners.get(method) ?? []).filter((other) => other !== listener));
                resolve(params);
            };
            this.on(method, listener);
        });
    }

    send(method: string, params: Params = {}): Promise<Params> {
        this.id += 1;
        const id = this.id;
        this.socket.send(JSON.stringify({ id, method, params }));
        return new Promise((resolve, reject) => this.pending.set(id, { resolve, reject }));
    }

    async goto(url: string): Promise<void> {
        const loaded = this.once("Page.loadEventFired");
        await this.send("Page.navigate", { url });
        await loaded;
        await sleep(150);
    }

    async reload(): Promise<void> {
        const loaded = this.once("Page.loadEventFired");
        await this.send("Page.reload", { ignoreCache: true });
        await loaded;
        await sleep(150);
    }

    async eval<T = any>(expression: string): Promise<T> {
        const result = await this.send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true });
        if (result.exceptionDetails) throw new Error(result.exceptionDetails.exception?.description ?? expression);
        return result.result.value as T;
    }

    async key(key: string, code = key, text?: string): Promise<void> {
        const keyCodes: Record<string, number> = {
            Tab: 9, Enter: 13, Escape: 27, End: 35, Home: 36, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, "/": 191,
        };
        const base = { key, code, windowsVirtualKeyCode: keyCodes[key] ?? 0 };
        await this.send("Input.dispatchKeyEvent", { type: text ? "keyDown" : "rawKeyDown", ...base, text });
        await this.send("Input.dispatchKeyEvent", { type: "keyUp", ...base });
        await sleep(60);
    }

    async type(text: string): Promise<void> {
        await this.send("Input.insertText", { text });
        await sleep(100);
    }

    async click(selector: string): Promise<void> {
        const box = await this.eval<{ x: number; y: number }>(`(() => {
            const el = document.querySelector(${JSON.stringify(selector)});
            el.scrollIntoView({ block: "center" });
            const r = el.getBoundingClientRect();
            return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
        })()`);
        await sleep(100);
        for (const type of ["mousePressed", "mouseReleased"]) {
            await this.send("Input.dispatchMouseEvent", { type, x: box.x, y: box.y, button: "left", clickCount: 1 });
        }
        await sleep(150);
    }

    async tap(selector: string): Promise<void> {
        const box = await this.eval<{ x: number; y: number }>(`(() => {
            const el = document.querySelector(${JSON.stringify(selector)});
            el.scrollIntoView({ block: "center" });
            const r = el.getBoundingClientRect();
            return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
        })()`);
        await sleep(100);
        // A tap must not stall the run when the browser drops the gesture.
        let timer: ReturnType<typeof setTimeout> | undefined;
        const late = new Promise<never>((_, reject) => {
            timer = setTimeout(() => reject(new Error(`tap on ${selector} timed out`)), 5000);
        });
        try {
            const point = { x: box.x, y: box.y };
            await Promise.race([this.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [point] }), late]);
            await Promise.race([this.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] }), late]);
        } finally {
            clearTimeout(timer);
        }
        await sleep(200);
    }

    async screenshot(file: string): Promise<void> {
        const shot = await this.send("Page.captureScreenshot", { format: "png" });
        fs.writeFileSync(file, Buffer.from(shot.data as string, "base64"));
        console.log("Saved " + file);
    }

    takeProblems(): string[] {
        const problems = this.problems;
        this.problems = [];
        return problems;
    }
}

function routes(): string[] {
    const found: string[] = [];
    const walk = (dir: string) => {
        for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
            if (entry.name === "media" || entry.name === "assets") continue;
            if (entry.isDirectory()) walk(path.join(dir, entry.name));
            else if (entry.name === "index.html") found.push("/" + path.relative(DIST, dir) + (dir === DIST ? "" : "/"));
        }
    };
    walk(DIST);
    return found.sort();
}

const desktop = { width: 1440, height: 900, deviceScaleFactor: 1, mobile: false };
const phone = { width: 390, height: 844, deviceScaleFactor: 2, mobile: true };

async function viewport(tab: Tab, size: typeof desktop): Promise<void> {
    await tab.send("Emulation.setDeviceMetricsOverride", size);
    await tab.send("Emulation.setTouchEmulationEnabled", { enabled: size.mobile });
}

async function everyPage(tab: Tab, base: string): Promise<void> {
    const list = routes();
    // Overview, roster, 10 heroes, catalog, 41 items, 4 mechanics pages and credits.
    check(list.length === 59, `expected 59 routes, found ${list.length}`);
    list.push("/404.html");
    for (const size of [desktop, phone]) {
        await viewport(tab, size);
        for (const route of list) {
            await tab.goto(base + route);
            const problems = tab.takeProblems();
            check(problems.length === 0, `${route} (${size.width}px): ${problems.join("; ")}`);
            const overflow = await tab.eval<number>("document.documentElement.scrollWidth - document.documentElement.clientWidth");
            check(overflow <= 0, `${route} (${size.width}px): page scrolls sideways by ${overflow}px`);
            const fonts = await tab.eval<number>("document.fonts.ready.then(() => [...document.fonts].filter(f => f.status === 'error').length)");
            check(fonts === 0, `${route}: ${fonts} fonts failed to load`);
            const images = await tab.eval<string[]>(`Promise.all([...document.images].map(img => { img.loading = "eager";
                return img.decode().then(() => null, () => img.currentSrc); })).then(list => list.filter(Boolean))`);
            check(images.length === 0, `${route}: images failed: ${images.join(", ")}`);
        }
    }
}

async function phoneMenu(tab: Tab, base: string): Promise<void> {
    await viewport(tab, phone);
    await tab.goto(base + "/");
    const display = "getComputedStyle(document.querySelector('.nav-links')).display";
    check((await tab.eval(display)) === "none", "phone menu starts closed");
    await tab.click(".nav-toggle");
    check((await tab.eval(display)) !== "none", "phone menu opens");
    check((await tab.eval("document.querySelector('.nav-toggle').getAttribute('aria-expanded')")) === "true", "menu toggle reports open");
    await viewport(tab, desktop);
}

async function directLinks(tab: Tab, base: string): Promise<void> {
    await tab.goto(base + "/hero/pyromancer");
    check((await tab.eval("location.pathname")) === "/hero/pyromancer/", "/hero/pyromancer redirects to the slash URL");
    check((await tab.eval("document.querySelector('h1').textContent")) === "Pyromancer", "Pyromancer page loads");
    await tab.reload();
    check((await tab.eval("document.querySelector('h1').textContent")) === "Pyromancer", "Pyromancer page survives a refresh");
    tab.takeProblems();
}

async function heroFilters(tab: Tab, base: string): Promise<void> {
    await tab.goto(base + "/heroes/");
    const matches = "document.querySelectorAll('.hero-card[data-match=true]').length";
    const clearHidden = "document.querySelector('[data-filter-clear]').hidden";
    check((await tab.eval(matches)) === 10, "all heroes match without filters");
    check((await tab.eval(clearHidden)) === true, "the clear button hides without filters");
    await tab.click("[data-filter=role][data-value=tank]");
    check((await tab.eval(matches)) === 2, "Tank filter leaves Vanguard and Shieldbearer");
    check((await tab.eval("location.search")) === "?role=tank", "Tank filter is in the URL");
    check((await tab.eval(clearHidden)) === false, "the clear button shows with a filter");
    await tab.click("[data-filter=role][data-value=support]");
    check((await tab.eval(matches)) === 5, "Tank or Support leaves five heroes");
    await tab.click("[data-filter=range][data-value=ranged]");
    check((await tab.eval(matches)) === 2, "Tank or Support, ranged, leaves Frostcaller and Lightkeeper");
    await tab.eval("document.activeElement.blur()");
    await tab.key("/", "Slash", "/");
    check((await tab.eval("document.activeElement.type")) === "search", "the / key focuses the search");
    await tab.type("frost");
    check((await tab.eval(matches)) === 1, "search for frost leaves one hero");
    check((await tab.eval("document.querySelector('.hero-card[data-match=true] .hero-card-name').textContent")) === "Frostcaller",
        "search finds Frostcaller");
    check((await tab.eval<string>("location.search")).includes("q=frost"), "search is in the URL");
    check((await tab.eval("document.querySelector('.hero-card[data-match=false] a').tabIndex")) === -1, "faded heroes leave the tab order");
    check((await tab.eval<string>("document.querySelector('[data-filter-status]').textContent")).includes("1 of 10"), "status counts matches");
    await tab.reload();
    check((await tab.eval(matches)) === 1, "filters survive a refresh");
    check((await tab.eval("document.querySelector('input[type=search]').value")) === "frost", "search survives a refresh");
    await tab.click(".hero-card[data-match=true] a");
    check((await tab.eval("location.pathname")) === "/hero/frostcaller/", "a hero card opens the hero page");
    const back = tab.once("Page.frameNavigated");
    await tab.eval("history.back()");
    await back;
    await sleep(400);
    check((await tab.eval<string>("location.search")).includes("q=frost"), "Back restores the filtered URL");
    check((await tab.eval(matches)) === 1, "Back restores the filtered grid");
    await tab.eval("document.querySelector('input[type=search]').focus()");
    await tab.key("Escape");
    check((await tab.eval("document.querySelector('input[type=search]').value")) === "", "Escape clears the search");
    await tab.type("zzz");
    check((await tab.eval<string>("document.querySelector('[data-filter-status]').textContent")).startsWith("No hero matches"),
        "the status reports an empty result");
    await tab.click("[data-filter-clear]");
    check((await tab.eval(matches)) === 10, "the clear button resets every filter");
    check((await tab.eval("location.search")) === "", "the clear button resets the URL");
    check((await tab.eval(clearHidden)) === true, "the clear button hides after a reset");
    check((await tab.eval("document.activeElement.type")) === "search", "the clear button moves focus to the search");
    tab.takeProblems();
}

async function heroSkills(tab: Tab, base: string): Promise<void> {
    await tab.goto(base + "/hero/duelist/");
    const selected = "document.querySelector('[role=tab][aria-selected=true]').id";
    const visible = "[...document.querySelectorAll('.ability-panel')].filter(p => !p.hidden).map(p => p.id).join()";
    check((await tab.eval(selected)) === "tab-critical-strike", "the first skill starts selected");
    check((await tab.eval(visible)) === "skill-critical-strike", "only the selected skill panel shows");
    await tab.eval("document.querySelector('[role=tab][aria-selected=true]').focus()");
    await tab.key("ArrowRight");
    check((await tab.eval(selected)) === "tab-blade-mastery", "ArrowRight selects the next skill");
    check((await tab.eval("document.activeElement.id")) === "tab-blade-mastery", "ArrowRight moves focus");
    check((await tab.eval("location.hash")) === "#skill-blade-mastery", "the skill is in the URL");
    await tab.key("End");
    check((await tab.eval(selected)) === "tab-parry", "End selects the last skill");
    await tab.key("Home");
    check((await tab.eval(selected)) === "tab-critical-strike", "Home selects the first skill");
    await tab.key("ArrowLeft");
    check((await tab.eval(selected)) === "tab-parry", "ArrowLeft wraps to the last skill");
    await tab.reload();
    check((await tab.eval(selected)) === "tab-parry", "the selected skill survives a refresh");
    await tab.click(".ability-link[data-skill=ghost-step]");
    check((await tab.eval(selected)) === "tab-ghost-step", "a banner skill icon selects the skill");
    check((await tab.eval(visible)) === "skill-ghost-step", "a banner skill icon shows its panel");
    await tab.eval("history.back()");
    await sleep(300);
    check((await tab.eval(selected)) === "tab-parry", "Back returns to the previous skill");
    await tab.eval("document.activeElement.blur()");
    const next = tab.once("Page.loadEventFired");
    await tab.key("ArrowRight");
    await next;
    await sleep(150);
    check((await tab.eval("location.pathname")) === "/hero/rider/", "ArrowRight on the page opens the next hero");
    tab.takeProblems();
}

async function demos(tab: Tab, base: string): Promise<void> {
    await tab.goto(base + "/hero/archer/");
    const buttons = await tab.eval<string[]>("[...document.querySelectorAll('.demo-button')].map(b => b.dataset.demo)");
    check(buttons.length >= 2, "Archer has demo buttons");
    check(buttons.includes("diagram-chain-arrow"), "Chain Arrow has its hex pattern");
    const panel = await tab.eval<string>(`document.getElementById(${JSON.stringify(buttons[0])}).closest('.ability-panel').id`);
    await tab.click(`[aria-controls=${panel}]`);
    const panelDemos = await tab.eval<string[]>(`[...document.querySelectorAll('#${panel} .demo-button')].map(b => b.dataset.demo)`);
    const last = panelDemos[panelDemos.length - 1];
    await tab.click(`#${panel} [data-demo="${last}"]`);
    check((await tab.eval(`[...document.querySelectorAll('#${panel} .ability-media > figure')].filter(f => !f.hidden).map(f => f.id).join()`)) === last,
        "a demo button shows its demo only");
    check((await tab.eval(`document.querySelector('#${panel} [data-demo="${last}"]').getAttribute('aria-pressed')`)) === "true",
        "the pressed demo button reports it");
    const sources = await tab.eval<string[]>("[...document.querySelectorAll('video source')].map(s => s.src)");
    for (const source of sources) {
        const response = await fetch(source, { method: "HEAD" });
        check(response.ok, `demo video loads: ${source}`);
    }
    await sleep(500);
    tab.takeProblems();

    // Rider: rank demos match their rank, and the control clip has its own button.
    await tab.goto(base + "/hero/rider/");
    const rider = await tab.eval<string[]>("[...document.querySelectorAll('#skill-trailblazer .demo-button')].map(b => b.dataset.demo + ':' + b.textContent.trim())");
    check(rider.some((entry) => entry.startsWith("demo-trailblazer-4:") && entry.endsWith("Rank 4")), "Trailblazer rank 4 demo is on rank 4");
    check(rider.some((entry) => entry.startsWith("demo-trailblazer-control:") && entry.endsWith("Without the skill")), "Trailblazer control clip has its own button");

    // Every skill panel keeps one height, and the media frame holds only media.
    await tab.goto(base + "/hero/vanguard/");
    const heights = new Set<number>();
    for (const id of await tab.eval<string[]>("[...document.querySelectorAll('.ability-panel')].map(p => p.id)")) {
        await tab.click(`[aria-controls=${id}]`);
        heights.add(await tab.eval<number>(`Math.round(document.getElementById('${id}').getBoundingClientRect().height)`));
        for (const demo of await tab.eval<string[]>(`[...document.querySelectorAll('#${id} .demo-button')].map(b => b.dataset.demo)`)) {
            await tab.click(`#${id} [data-demo="${demo}"]`);
            heights.add(await tab.eval<number>(`Math.round(document.getElementById('${id}').getBoundingClientRect().height)`));
        }
    }
    check(heights.size === 1, `skill panels keep one height (${[...heights].join(", ")})`);
    check((await tab.eval<number>("document.querySelectorAll('.ability-media figcaption, .ability-media button').length")) === 0,
        "the media frame holds only media");
    check((await tab.eval<string>("document.querySelector('#skill-anchor-stance .skill-stats').textContent")).includes("Bonus physical resistance: +5/10/15/20%"),
        "a skill shows one stat line with the value of each rank");
    check((await tab.eval<string>("document.querySelector('#skill-sweeping-spear .rank-bonus.is-signature').textContent")).includes("Whirlwind:"),
        "the signature rank has its own block");
    check(!rider.some((entry) => entry.startsWith("demo-trailblazer-1:")), "Trailblazer rank 1 has no demo");
    tab.takeProblems();
}

async function items(tab: Tab, base: string): Promise<void> {
    const itemMatches = "[...document.querySelectorAll('.item-tile[data-match=true]')].map(t => t.dataset.item)";
    await tab.goto(base + "/items/?q=vampirism");
    const vampire = await tab.eval<string[]>(itemMatches);
    check(vampire.length >= 3 && vampire.includes("bloodfang-blade"), "search finds vampirism items, with Bloodfang Blade");
    await tab.click("[data-filter=tier][data-value=component]");
    check((await tab.eval<string[]>(itemMatches)).join() === "siphon-vial", "vampirism components: Siphon Vial");
    await tab.eval("document.querySelector('.item-tile[data-match=true] a').focus()");
    check((await tab.eval("document.querySelector('[data-item-preview] h3').textContent")) === "Siphon Vial", "focus updates the item preview");
    await tab.eval("document.querySelector('[data-item=\"marching-boots\"]').dispatchEvent(new MouseEvent('mouseenter'))");
    check((await tab.eval<string>("document.querySelector('[data-item-preview] .note')?.textContent ?? ''")).includes("do not stack"),
        "the preview shows the duplicate rule");
    check((await tab.eval<string>("location.search")).includes("tier=component"), "item filters are in the URL");
    for (const query of ["duelists edge", "Duelist's", "DUELIST'S EDGE"]) {
        await tab.goto(base + "/items/?q=" + encodeURIComponent(query));
        check((await tab.eval<string[]>(itemMatches)).includes("duelists-edge"), `search "${query}" finds Duelist's Edge`);
    }
    await tab.goto(base + "/item/bloodfang-blade/");
    check((await tab.eval("document.querySelectorAll('.recipe-part').length")) === 2, "Bloodfang Blade has two ingredients");
    check((await tab.eval("document.querySelector('.recipe-fee .gold').textContent.trim()")) === "16", "Bloodfang Blade fee is 16 gold");
    const boxes = "[...document.querySelectorAll('.item-body > section h2')].map((h) => h.textContent).join(',')";
    check((await tab.eval<string>(boxes)).startsWith("Effects,Recipe"), "item boxes keep the order effects, recipe, builds into, guides");
    await tab.goto(base + "/item/marching-boots/");
    check((await tab.eval<string>(boxes)) === "Effects,Builds into,In build guides", "a component has no recipe box");
    check((await tab.eval<number>("new Set([...document.querySelectorAll('.item-body > section')].map((b) => b.offsetLeft)).size")) === 1,
        "item boxes stack in one column");
    tab.takeProblems();
}

async function keyboard(tab: Tab, base: string): Promise<void> {
    await tab.goto(base + "/items/");
    await tab.key("Tab");
    check((await tab.eval("document.activeElement.className")) === "skip-link", "Tab reaches the skip link first");
    check((await tab.eval("getComputedStyle(document.activeElement).outlineStyle")) !== "none", "focus is visible");
    await tab.key("Tab");
    await tab.key("Tab");
    check((await tab.eval("document.activeElement.textContent")) === "Heroes", "Tab reaches the main navigation");
}

// Home page: a full-height splash, and one wheel step to the content and back.
async function landing(tab: Tab, base: string): Promise<void> {
    await viewport(tab, desktop);
    await tab.goto(base + "/");
    const header = await tab.eval("document.querySelector('.site-header').offsetHeight");
    const splash = await tab.eval("document.querySelector('.home-hero').offsetHeight");
    check(Math.abs(splash + header - desktop.height) <= 1, `splash fills the screen below the header (${splash} + ${header})`);
    const contentY = splash;
    const wheel = async (deltaY: number) => {
        await tab.send("Input.dispatchMouseEvent", { type: "mouseWheel", x: 700, y: 450, deltaX: 0, deltaY });
        await sleep(1500);
        return tab.eval("Math.round(scrollY)");
    };
    const down = await wheel(100);
    check(Math.abs(down - contentY) <= 1, `wheel down on the splash snaps to the heroes (${down}, expected ${contentY})`);
    check((await wheel(-100)) === 0, "wheel up below the splash snaps back to the top");
    await tab.eval(`scrollTo(0, ${contentY + 300})`);
    check((await wheel(100)) > contentY + 300, "wheel down inside the content scrolls normally");
    check((await wheel(-100)) > contentY, "a small wheel up inside the content scrolls normally");
    await tab.goto(base + "/hero/vanguard/");
    const top = await tab.eval("document.querySelector('.hero-top').offsetHeight");
    // At least one screen: a short screen may need more room for the banner.
    check(top + header >= desktop.height - 1, `hero banner and stats fill the first screen (${top} + ${header})`);
    check((await tab.eval("Math.round(document.querySelector('.ability-details').getBoundingClientRect().top)")) >= desktop.height - 1,
        "skill details start below the first screen");
    await viewport(tab, phone);
    await tab.goto(base + "/");
    check((await wheel(100)) < 400, "phones keep normal scrolling");
    await viewport(tab, desktop);
}

// Touch screens and reduced motion.
async function mediaFeatures(tab: Tab, base: string): Promise<void> {
    await tab.goto(base + "/heroes/");
    // Chrome cannot emulate the hover feature, and headless Chrome reports
    // no hover. Check the card name rules in the style sheet instead.
    const nameRule = (media: string) => tab.eval(`[...document.styleSheets].flatMap((sheet) => [...sheet.cssRules])
        .filter((rule) => ${media ? `rule.conditionText === "${media}"` : "rule instanceof CSSStyleRule"})
        .flatMap((rule) => rule instanceof CSSStyleRule ? [rule] : [...rule.cssRules])
        .filter((rule) => rule.selectorText === ".hero-card-info")
        .map((rule) => rule.style.opacity).join(",")`);
    check((await nameRule("")) === "0", "desktop hides hero names until hover");
    check((await nameRule("(hover: none)")) === "1", "touch screens show hero names without hover");
    check((await tab.eval("matchMedia('(hover: none)').matches + ' ' + getComputedStyle(document.querySelector('.hero-card-info')).opacity"))
        === "true 1", "this headless browser has no hover and shows hero names");
    await tab.send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-reduced-motion", value: "reduce" }] });
    check((await tab.eval("getComputedStyle(document.querySelector('.hero-card .portrait')).transitionDuration")) === "0s",
        "reduced motion turns off transitions");
    await tab.goto(base + "/hero/lightkeeper/");
    check((await tab.eval("getComputedStyle(document.querySelector('.hero-portrait')).animationName")) === "none",
        "reduced motion turns off the hero entrance animation");
    await tab.send("Emulation.setEmulatedMedia", { features: [] });
    tab.takeProblems();
}

// Markers the Crownstone Pass views must show, from maps/Crownstone_Pass.map:
// named structures, fords and wave spawns, and one marker per camp.
function passMarkers(): { named: Set<string>; camps: Set<string> } {
    const text = fs.readFileSync(path.resolve(import.meta.dirname, "../../maps/Crownstone_Pass.map"), "utf8");
    const names = [...text.matchAll(/(?:^|,)\s*([a-z][a-z0-9_]*) [A-Za-z^]/gm)].map((match) => match[1]);
    const camps = new Set(names.filter((name) => name.startsWith("camp_")).map((name) => name.replace(/_\d+$/, "")));
    const named = new Set(names.filter((name) => /^(sw|ne)_(crownstone|fountain|(north|south)_(outer_tower|inner_tower|wave|gate|barracks|base_tower))$|^(north_bend|south_bend|forest_ford)$/.test(name)));
    return { named, camps };
}

// A review screenshot with the map tabs at the top of the window.
async function shotTabs(tab: Tab, file: string): Promise<void> {
    await tab.eval("window.scrollTo(0, document.querySelector('.atlas-tabs').getBoundingClientRect().top + scrollY - 70)");
    await sleep(300);
    await tab.screenshot(file);
}

async function passMap(tab: Tab, base: string): Promise<void> {
    const route = "/mechanics/objectives/#crownstone-pass";
    const selected = "document.querySelector('.atlas-tabs [aria-selected=true]').id";
    const visible = "[...document.querySelectorAll('.atlas-view')].filter(v => !v.hidden).map(v => v.dataset.view).join()";
    const shotDir = process.env.SHOT_DIR;
    await viewport(tab, desktop);
    await tab.goto(base + route);
    check((await tab.eval("document.querySelector('.atlas-tabs').hidden")) === false, "map tabs show with JavaScript");
    check((await tab.eval(visible)) === "battlefield", "the Battlefield view starts selected and alone");
    check((await tab.eval("document.querySelector('#crownstone-pass').getBoundingClientRect().top < innerHeight")) === true,
        "the map section is in the first view of its link");

    // Every map marker appears once, in its view, inside the map image.
    const expected = passMarkers();
    const shown = await tab.eval<{ view: string; name: string; inside: boolean; label: boolean }[]>(`[...document.querySelectorAll('.atlas-view')].flatMap(view => {
        view.hidden = false;
        const box = view.querySelector('.map-image').getBoundingClientRect();
        const list = [...view.querySelectorAll('.map-marker')].map(m => {
            const r = m.querySelector('b').getBoundingClientRect();
            const label = m.querySelector('span');
            const l = label ? label.getBoundingClientRect() : r;
            const inside = (a) => a.left >= box.left - 1 && a.right <= box.right + 1 && a.top >= box.top - 1 && a.bottom <= box.bottom + 1;
            return { view: view.dataset.view, name: m.dataset.marker, inside: inside(r), label: inside(l) };
        });
        view.hidden = view.dataset.view !== 'battlefield';
        return list;
    })`);
    for (const marker of shown) {
        check(marker.inside, `pass map ${marker.view}: marker ${marker.name} is outside the image`);
        check(marker.label, `pass map ${marker.view}: the label of ${marker.name} is cut off`);
    }
    const forests = ["southwest-forest", "northeast-forest"];
    const camps = shown.filter((m) => forests.includes(m.view) && m.name.startsWith("camp_")).map((m) => m.name);
    check(camps.length === expected.camps.size && camps.every((name) => expected.camps.has(name)),
        `forest views show one marker per map camp: ${camps.join()} vs ${[...expected.camps].join()}`);
    for (const [view, team] of [["southwest-forest", "sw"], ["northeast-forest", "ne"]]) {
        const names = shown.filter((m) => m.view === view).map((m) => m.name);
        check(names.includes("forest_ford") && names.filter((n) => n !== "forest_ford").every((n) => n.startsWith(`camp_${team}_`)),
            `${view} view shows only ${team} camps and the forest ford`);
    }
    // All views have the same aspect ratio, so the page does not jump when the tab changes.
    const sizes = await tab.eval<{ view: string; width: number; height: number }[]>(`[...document.querySelectorAll('.atlas-view')].map(view => {
        view.hidden = false;
        const r = view.querySelector('.map-image').getBoundingClientRect();
        view.hidden = view.dataset.view !== 'battlefield';
        return { view: view.dataset.view, width: r.width, height: r.height };
    })`);
    check(sizes.length === 5, `pass map has 5 views (${sizes.length})`);
    for (const size of sizes) {
        check(Math.abs(size.width - sizes[0].width) <= 2 && Math.abs(size.height - sizes[0].height) <= 2,
            `pass map ${size.view} shows at ${size.width}x${size.height}, like battlefield at ${sizes[0].width}x${sizes[0].height}`);
    }
    const named = new Set(shown.filter((m) => !m.name.startsWith("camp_")).map((m) => m.name));
    for (const name of expected.named) check(named.has(name), `pass map shows the map marker ${name}`);
    for (const team of ["sw", "ne"]) {
        const view = team === "sw" ? "southwest" : "northeast";
        const names = shown.filter((m) => m.view === view).map((m) => m.name);
        check(names.length === 8 && names.every((name) => name.startsWith(team + "_")), `${view} view shows the 8 ${team} base markers`);
    }
    check(shown.filter((m) => forests.includes(m.view) && m.name.includes("_wave")).length === 0
        && shown.filter((m) => m.view === "battlefield" && m.name.includes("_wave")).length === 4,
        "wave spawns show on the Battlefield view, apart from the camps");

    // Mouse, keyboard and touch.
    if (shotDir) await shotTabs(tab, path.join(shotDir, "pass-battlefield.png"));
    await tab.click("#pass-view-southwest-forest-tab");
    check((await tab.eval(visible)) === "southwest-forest", "a click shows the southwest forest view");
    check((await tab.eval("location.hash")) === "#crownstone-pass", "map tabs keep the section link");
    if (shotDir) await shotTabs(tab, path.join(shotDir, "pass-southwest-forest.png"));
    await tab.key("ArrowRight");
    check((await tab.eval(visible)) === "northeast-forest", "ArrowRight shows the northeast forest view");
    if (shotDir) await shotTabs(tab, path.join(shotDir, "pass-northeast-forest.png"));
    await tab.key("ArrowRight");
    check((await tab.eval(selected)) === "pass-view-southwest-tab", "ArrowRight selects the next map view");
    check((await tab.eval("document.activeElement.id")) === "pass-view-southwest-tab", "ArrowRight moves focus to the map tab");
    check((await tab.eval("getComputedStyle(document.activeElement).outlineStyle")) !== "none", "the focused map tab has an outline");
    if (shotDir) await shotTabs(tab, path.join(shotDir, "pass-southwest.png"));
    await tab.key("End");
    check((await tab.eval(visible)) === "northeast", "End shows the Northeast base view");
    if (shotDir) await shotTabs(tab, path.join(shotDir, "pass-northeast.png"));
    await tab.key("Home");
    check((await tab.eval(visible)) === "battlefield", "Home shows the Battlefield view");
    await tab.key("ArrowLeft");
    check((await tab.eval(visible)) === "northeast", "ArrowLeft wraps to the last map view");

    await viewport(tab, phone);
    // A new query loads a new document. The same URL would only scroll to the hash.
    await tab.goto(base + route.replace("#", "?phone#"));
    await tab.tap("#pass-view-southwest-tab");
    check((await tab.eval(visible)) === "southwest", "a tap shows the Southwest base view");
    check((await tab.eval(`(() => { const v = document.querySelector('#pass-view-southwest');
        return v.querySelector('.atlas-notes').getBoundingClientRect().top >= v.querySelector('.map-plate').getBoundingClientRect().bottom; })()`)) === true,
        "on a phone the legend stacks below the map");
    const small = await tab.eval<number>(`Math.min(...[...document.querySelectorAll('#pass-view-battlefield .map-marker > span')]
        .map(s => parseFloat(getComputedStyle(s).fontSize)))`);
    check(small >= 10, `map labels stay readable on a phone (${small}px)`);
    if (shotDir) {
        await tab.eval("document.querySelector('#pass-view-southwest').scrollIntoView({ block: 'start' })");
        await sleep(300);
        await tab.screenshot(path.join(shotDir, "pass-southwest-phone.png"));
        await tab.tap("#pass-view-battlefield-tab");
        await tab.eval("document.querySelector('.atlas-tabs').scrollIntoView({ block: 'start' })");
        await sleep(300);
        await tab.screenshot(path.join(shotDir, "pass-battlefield-phone.png"));
    }
    await viewport(tab, desktop);

    // The rule links from other pages.
    await tab.goto(base + "/");
    check((await tab.eval("[...document.querySelectorAll('a')].some(a => a.pathname === '/mechanics/objectives/' && a.hash === '#crownstone-pass')")) === true,
        "the home page links to the map");
    await tab.goto(base + "/mechanics/");
    check((await tab.eval("[...document.querySelectorAll('#match-flow a')].some(a => a.hash === '#crownstone-pass')")) === true,
        "Match flow links to the map");
    tab.takeProblems();
}

async function withoutScript(tab: Tab, base: string): Promise<void> {
    await tab.send("Emulation.setScriptExecutionDisabled", { value: true });
    await tab.goto(base + "/heroes/");
    check((await tab.eval("document.querySelectorAll('.hero-card').length")) === 10, "no-JS roster shows all heroes");
    check((await tab.eval("document.querySelector('.filter-bar').hidden")) === true, "no-JS hides the filter bar");
    await tab.goto(base + "/hero/duelist/");
    check((await tab.eval("[...document.querySelectorAll('.ability-panel')].filter(p => !p.hidden).length")) === 5,
        "no-JS hero page shows every skill");
    check((await tab.eval("document.querySelector('.ability-tabs').hidden")) === true, "no-JS hides the skill tabs");
    await tab.goto(base + "/mechanics/objectives/");
    check((await tab.eval("[...document.querySelectorAll('.atlas-view')].filter(v => !v.hidden).length")) === 5, "no-JS shows every map view");
    check((await tab.eval("document.querySelector('.atlas-tabs').hidden")) === true, "no-JS hides the map tabs");
    check((await tab.eval("document.querySelector('.atlas-view .map-image img').getBoundingClientRect().top < innerHeight")) === true,
        "no-JS shows the battlefield map in the first view");
    await tab.send("Emulation.setScriptExecutionDisabled", { value: false });
    tab.takeProblems();
}

// Optional review screenshots: SHOTS="/hero/vanguard/#skill-hold-ground,..." and
// SHOT_DIR. Each page scrolls to its hash target and saves one desktop PNG.
async function shots(tab: Tab, base: string): Promise<void> {
    const dir = process.env.SHOT_DIR ?? os.tmpdir();
    for (const [index, entry] of (process.env.SHOTS ?? "").split(",").filter(Boolean).entries()) {
        await viewport(tab, desktop);
        // A new query loads a new document, also when only the hash differs.
        const [page, hash = ""] = entry.split("#");
        await tab.goto(`${base}${page}?shot=${index}${hash ? "#" + hash : ""}`);
        await sleep(600);
        await tab.eval("document.querySelector(location.hash || 'body')?.closest('.ability-details, section, body')?.scrollIntoView({ block: 'start' })");
        await sleep(300);
        const shot = await tab.send("Page.captureScreenshot", { format: "png" });
        const file = path.join(dir, entry.replace(/[^\w-]+/g, "_").replace(/^_|_$/g, "") + ".png");
        fs.writeFileSync(file, Buffer.from(shot.data as string, "base64"));
        console.log("Saved " + file);
    }
}

async function main(): Promise<void> {
    if (!fs.existsSync(path.join(DIST, "index.html"))) throw new Error("web/dist has no site. Run npm run build first.");
    const server = await serve();
    const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
    const debugPort = await freePort();
    const profile = fs.mkdtempSync(path.join(os.tmpdir(), "crownstone-web-"));
    const browser = spawn(process.env.CHROMIUM ?? "chromium", [
        "--headless=new", "--disable-gpu", "--no-sandbox", "--no-first-run", "--mute-audio",
        `--remote-debugging-port=${debugPort}`, `--user-data-dir=${profile}`, "about:blank",
    ], { stdio: "ignore" });
    try {
        await waitFor(`http://127.0.0.1:${debugPort}/json/version`);
        const tab = await Tab.open(debugPort);
        if (process.env.SHOTS) {
            await shots(tab, base);
            tab.socket.close();
            return;
        }
        // ONLY="passMap,withoutScript" runs some steps, for quick checks.
        const only = process.env.ONLY?.split(",");
        for (const step of [everyPage, phoneMenu, directLinks, heroFilters, heroSkills, demos, items, keyboard, landing, mediaFeatures, passMap, withoutScript]) {
            if (only && !only.includes(step.name)) continue;
            await step(tab, base);
        }
        tab.socket.close();
    } finally {
        browser.kill();
        server.close();
        await sleep(300);
        fs.rmSync(profile, { recursive: true, force: true });
    }
    if (failures.length) {
        console.error(failures.map((failure) => "FAIL " + failure).join("\n"));
        console.error(`${failures.length} failed, ${passed} passed`);
        process.exit(1);
    }
    console.log(`Browser check passed: ${passed} checks.`);
}

main().catch((error) => {
    console.error(error);
    process.exit(1);
});
