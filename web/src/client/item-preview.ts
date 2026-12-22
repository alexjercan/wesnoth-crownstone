// The item catalog preview panel: shows the hovered or focused item.
import { effectLines, type ItemPreview } from "../shared/text.ts";
import { all, element, one } from "./dom.ts";

export function setupItemPreview(): void {
    const preview = one("[data-item-preview]");
    const source = document.getElementById("item-data");
    if (!preview || !source) return;
    const items = new Map((JSON.parse(source.textContent ?? "[]") as ItemPreview[]).map((item) => [item.slug, item]));
    let current: HTMLElement | null = null;

    function show(tile: HTMLElement): void {
        const item = items.get(tile.dataset.item ?? "");
        if (!item || tile === current) return;
        if (current) one("a", current)!.classList.remove("is-previewed");
        current = tile;
        one("a", tile)!.classList.add("is-previewed");

        const icon = one<HTMLImageElement>("img", tile)!.cloneNode() as HTMLImageElement;
        icon.className = "item-icon";
        icon.removeAttribute("loading");
        const titles = element("div");
        titles.append(
            element("p", "eyebrow", `${item.tier} / ${item.category}`),
            element("h3", undefined, item.name),
            element("span", "gold", `${item.price} gold`),
        );
        const head = element("div", "item-preview-head");
        head.append(icon, titles);
        const lines = element("ul");
        for (const line of effectLines(item.text)) lines.append(element("li", undefined, line));
        const parts: HTMLElement[] = [head, lines];
        if (item.duplicate) parts.push(element("p", "note", item.duplicate));
        parts.push(element("p", "meta", `${item.family}. Select the item for its recipe.`));
        preview!.replaceChildren(...parts);
    }

    for (const tile of all("[data-item]")) {
        tile.addEventListener("mouseenter", () => show(tile));
        tile.addEventListener("focusin", () => show(tile));
    }
    preview.hidden = false;
    const first = one("[data-item]");
    if (first) show(first);
}
