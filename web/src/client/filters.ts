// Hero and item filters. Toggles in one group match any of their values.
// Groups and the search words must all match. The state lives in the query
// string, so a filtered view survives a reload and the back button.
import { searchText } from "../shared/text.ts";
import { all, isTyping, one } from "./dom.ts";

export function setupFilters(): void {
    const form = one<HTMLFormElement>("[data-filter-form]");
    const list = one("[data-filter-list]");
    const input = form && one<HTMLInputElement>("input[type=search]", form);
    const status = one("[data-filter-status]");
    const clear = form && one<HTMLButtonElement>("[data-filter-clear]", form);
    if (!form || !list || !input || !status || !clear) return;

    const [singular, plural] = form.dataset.filterForm === "heroes" ? ["hero", "heroes"] : ["item", "items"];
    const entries = all("[data-search]", list);
    const toggles = all<HTMLButtonElement>(".filter-toggle", form);
    const groups = [...new Set(toggles.map((button) => button.dataset.filter!))];

    const pressed = (button: HTMLButtonElement) => button.getAttribute("aria-pressed") === "true";
    const selected = (group: string) =>
        toggles.filter((button) => button.dataset.filter === group && pressed(button)).map((button) => button.dataset.value!);

    function readUrl(): void {
        const params = new URLSearchParams(window.location.search);
        for (const button of toggles) {
            const values = (params.get(button.dataset.filter!) ?? "").split(",");
            button.setAttribute("aria-pressed", String(values.includes(button.dataset.value!)));
        }
        input!.value = params.get("q") ?? "";
    }

    function writeUrl(): void {
        const params = new URLSearchParams();
        for (const group of groups) {
            const values = selected(group);
            if (values.length) params.set(group, values.join(","));
        }
        const query = input!.value.trim();
        if (query) params.set("q", query);
        const search = params.toString();
        const url = window.location.pathname + (search ? "?" + search : "") + window.location.hash;
        if (url !== window.location.pathname + window.location.search + window.location.hash) {
            window.history.replaceState(null, "", url);
        }
    }

    function apply(): void {
        const words = searchText(input!.value).split(" ").filter(Boolean);
        const active = new Map(groups.map((group) => [group, selected(group)]));
        let shown = 0;
        for (const entry of entries) {
            const match =
                [...active].every(([group, values]) => !values.length || values.includes(entry.dataset[group] ?? "")) &&
                words.every((word) => entry.dataset.search!.includes(word));
            entry.dataset.match = String(match);
            const link = one("a", entry)!;
            if (match) {
                shown += 1;
                link.removeAttribute("tabindex");
                link.removeAttribute("aria-hidden");
            } else {
                // Faded entries stay visible but leave the tab order.
                link.tabIndex = -1;
                link.setAttribute("aria-hidden", "true");
            }
        }
        const filtered = words.length > 0 || [...active.values()].some((values) => values.length > 0);
        clear!.hidden = !filtered;
        if (!filtered) status!.textContent = "";
        else if (shown === 0) status!.textContent = `No ${singular} matches. Clear a filter or the search.`;
        else status!.textContent = `Showing ${shown} of ${entries.length} ${plural}.`;
    }

    function update(): void {
        apply();
        writeUrl();
    }

    for (const button of toggles) {
        button.addEventListener("click", () => {
            button.setAttribute("aria-pressed", String(!pressed(button)));
            update();
        });
    }
    input.addEventListener("input", update);
    input.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && input.value) {
            input.value = "";
            update();
        }
    });
    // The reset button clears the search field itself; clear the toggles too.
    form.addEventListener("reset", (event) => {
        event.preventDefault();
        input.value = "";
        for (const button of toggles) button.setAttribute("aria-pressed", "false");
        update();
        input.focus();
    });
    form.addEventListener("submit", (event) => {
        event.preventDefault();
        const first = entries.find((entry) => entry.dataset.match !== "false");
        if (first) one("a", first)!.focus();
    });
    document.addEventListener("keydown", (event) => {
        if (event.key === "/" && !isTyping(event.target) && !event.ctrlKey && !event.metaKey && !event.altKey) {
            event.preventDefault();
            input.focus();
        }
    });
    window.addEventListener("pageshow", () => {
        readUrl();
        apply();
    });
    form.hidden = false;
    readUrl();
    apply();
}
