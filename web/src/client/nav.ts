// The phone menu button.
import { one } from "./dom.ts";

export function setupNav(): void {
    const nav = one(".site-nav");
    const toggle = one<HTMLButtonElement>(".nav-toggle");
    if (!nav || !toggle) return;
    toggle.hidden = false;
    toggle.addEventListener("click", () => {
        const open = nav.classList.toggle("is-open");
        toggle.setAttribute("aria-expanded", String(open));
    });
}
