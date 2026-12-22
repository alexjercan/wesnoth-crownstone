// Previous / all / next links at the end of a hero or item page.
import type { ComponentChildren } from "preact";
import { GridIcon } from "./common.tsx";

interface Neighbor {
    href: string;
    name: string;
    art: ComponentChildren;
    detail?: string;
}

interface FooterNavProps {
    kind: "hero" | "item";
    label: string;
    allHref: string;
    allLabel: string;
    previous: Neighbor;
    next: Neighbor;
}

export function FooterNav({ kind, label, allHref, allLabel, previous, next }: FooterNavProps) {
    const linkClass = kind === "hero" ? "footer-hero" : "footer-item";
    const copyClass = kind === "hero" ? "footer-copy" : undefined;
    const noun = kind === "hero" ? "hero" : "item";
    return (
        <nav class={`${kind}-footer`} aria-label={label}>
            <a class={`${linkClass} prev`} href={previous.href} rel="prev">
                {previous.art}
                <span class={copyClass}>
                    <span class="eyebrow">Previous {noun}</span>
                    <strong>{previous.name}</strong>
                    {previous.detail && <span>{previous.detail}</span>}
                </span>
            </a>
            <a class="footer-all" href={allHref}>
                <GridIcon />
                <span>{allLabel}</span>
            </a>
            <a class={`${linkClass} next`} href={next.href} rel="next">
                <span class={copyClass}>
                    <span class="eyebrow">Next {noun}</span>
                    <strong>{next.name}</strong>
                    {next.detail && <span>{next.detail}</span>}
                </span>
                {next.art}
            </a>
        </nav>
    );
}
