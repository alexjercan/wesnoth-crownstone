// Mechanics pages: mark the section in view in the table of contents.
import { all } from "./dom.ts";

export function setupToc(): void {
    const links = all<HTMLAnchorElement>(".toc a");
    if (!links.length || !("IntersectionObserver" in window)) return;
    const byId = new Map(links.map((link) => [link.getAttribute("href")!.slice(1), link]));
    const observer = new IntersectionObserver(
        (records) => {
            for (const record of records) {
                if (!record.isIntersecting) continue;
                for (const link of links) link.removeAttribute("aria-current");
                byId.get(record.target.id)?.setAttribute("aria-current", "true");
            }
        },
        { rootMargin: "-20% 0px -70% 0px" },
    );
    for (const id of byId.keys()) {
        const section = document.getElementById(id);
        if (section) observer.observe(section);
    }
}
