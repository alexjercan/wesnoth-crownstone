// Crownstone Pass map views. Without JavaScript all five views show in a
// column. With it, the tabs show one view at a time.
import { all, one } from "./dom.ts";

export function setupPassMap(): void {
    const tablist = one(".atlas-tabs");
    if (!tablist) return;
    const tabs = all<HTMLButtonElement>("[role=tab]", tablist);
    const panelOf = (tab: HTMLElement) => document.getElementById(tab.getAttribute("aria-controls")!)!;
    for (const tab of tabs) {
        const panel = panelOf(tab);
        panel.setAttribute("role", "tabpanel");
        panel.setAttribute("aria-labelledby", tab.id);
        panel.tabIndex = 0;
    }
    tablist.hidden = false;
    tablist.parentElement!.classList.add("is-tabbed");

    function select(tab: HTMLButtonElement, focus = false): void {
        for (const other of tabs) {
            const active = other === tab;
            other.setAttribute("aria-selected", String(active));
            other.tabIndex = active ? 0 : -1;
            panelOf(other).hidden = !active;
        }
        if (focus) tab.focus();
    }

    tabs.forEach((tab, index) => {
        tab.addEventListener("click", () => select(tab));
        tab.addEventListener("keydown", (event) => {
            const moves: Record<string, number> = { ArrowRight: index + 1, ArrowLeft: index - 1, Home: 0, End: tabs.length - 1 };
            if (!(event.key in moves)) return;
            event.preventDefault();
            select(tabs[(moves[event.key] + tabs.length) % tabs.length], true);
        });
    });
    select(tabs[0]);
}
