// Hero skill tabs and rank demos. Without JavaScript every skill and demo
// shows in a column. With it, the tabs show one skill and each panel shows
// one demo at a time.
import { all, one } from "./dom.ts";

function pauseAll(scope: ParentNode): void {
    for (const video of all<HTMLVideoElement>("video", scope)) video.pause();
}

export function setupSkills(): void {
    const tablist = one(".ability-tabs");
    if (!tablist) return;
    const tabs = all<HTMLButtonElement>("[role=tab]", tablist);
    const panelOf = (tab: HTMLElement) => document.getElementById(tab.getAttribute("aria-controls")!)!;
    const tabFor = (id: string) => tabs.find((tab) => tab.getAttribute("aria-controls") === id);

    tablist.hidden = false;
    // Fixed panel sizes apply only when one skill and one demo show at a time.
    one(".ability-details")?.classList.add("is-tabbed");
    const demoButtons = all<HTMLButtonElement>(".demo-button");
    for (const button of demoButtons) button.hidden = false;

    // Show one media item and its caption. Mark the matching button.
    function showDemo(panel: Element, id: string | undefined): void {
        for (const figure of all(".ability-media > figure", panel)) figure.hidden = figure.id !== id;
        for (const caption of all<HTMLElement>(".demo-caption", panel)) caption.hidden = caption.dataset.demo !== id;
        for (const button of all(".demo-button", panel)) button.setAttribute("aria-pressed", String(button.dataset.demo === id));
    }
    for (const panel of all(".ability-panel")) showDemo(panel, one(".ability-media > figure", panel)?.id);

    function select(tab: HTMLButtonElement, options: { focus?: boolean; updateUrl?: boolean } = {}): void {
        for (const other of tabs) {
            const active = other === tab;
            other.setAttribute("aria-selected", String(active));
            other.tabIndex = active ? 0 : -1;
            const panel = panelOf(other);
            if (!active) pauseAll(panel);
            panel.hidden = !active;
        }
        if (options.focus) tab.focus();
        if (options.updateUrl) window.history.replaceState(null, "", "#" + tab.getAttribute("aria-controls"));
    }

    tabs.forEach((tab, index) => {
        tab.addEventListener("click", () => select(tab, { updateUrl: true }));
        tab.addEventListener("keydown", (event) => {
            const moves: Record<string, number> = {
                ArrowRight: index + 1, ArrowDown: index + 1, ArrowLeft: index - 1, ArrowUp: index - 1, Home: 0, End: tabs.length - 1,
            };
            if (!(event.key in moves)) return;
            event.preventDefault();
            select(tabs[(moves[event.key] + tabs.length) % tabs.length], { focus: true, updateUrl: true });
        });
    });

    function fromHash(): HTMLButtonElement | undefined {
        const tab = tabFor(window.location.hash.slice(1));
        if (tab) select(tab);
        return tab;
    }

    // The skill icons in the banner select a skill and scroll to it.
    for (const link of all<HTMLAnchorElement>(".ability-link")) {
        link.addEventListener("click", (event) => {
            const id = link.getAttribute("href")!.slice(1);
            const tab = tabFor(id);
            if (!tab) return;
            event.preventDefault();
            select(tab);
            window.history.pushState(null, "", "#" + id);
            tablist.scrollIntoView({ behavior: "smooth", block: "start" });
            tab.focus({ preventScroll: true });
        });
    }
    window.addEventListener("hashchange", fromHash);
    window.addEventListener("popstate", fromHash);
    if (fromHash()) tablist.scrollIntoView({ block: "start" });
    else select(tabs[0]);

    // Rank demos: one media item shows at a time in each panel.
    for (const button of demoButtons) {
        button.addEventListener("click", () => {
            const panel = button.closest(".ability-panel")!;
            const target = document.getElementById(button.dataset.demo!)!;
            pauseAll(panel);
            showDemo(panel, target.id);
            one<HTMLVideoElement>("video", target)?.play().catch(() => undefined);
        });
    }
}
