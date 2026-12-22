// Left and right arrows move to the previous or next hero or item when
// nothing else has focus.
import { one } from "./dom.ts";

export function setupPageKeys(): void {
    const previous = one<HTMLAnchorElement>(".hero-footer a[rel=prev], .item-footer a[rel=prev]");
    const next = one<HTMLAnchorElement>(".hero-footer a[rel=next], .item-footer a[rel=next]");
    if (!previous || !next) return;
    document.addEventListener("keydown", (event) => {
        if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
        const target = document.activeElement;
        if (target && target !== document.body && target.id !== "main") return;
        if (event.key === "ArrowLeft") window.location.href = previous.href;
        if (event.key === "ArrowRight") window.location.href = next.href;
    });
}
