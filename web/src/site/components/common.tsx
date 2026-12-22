// Small shared parts: images, gold amounts, role badges and raw handbook HTML.
import type { ComponentChildren } from "preact";
import { ART, ROLE_ICONS, ROLE_LABELS, type Role } from "../config.ts";
import { useBuild } from "../context.ts";
import type { Hero, Item } from "../data/site.ts";

interface StockImageProps {
    path: string;
    alt?: string;
    size?: number;
    class?: string;
}

// A Wesnoth image, copied into the site.
export function StockImage({ path, alt = "", size, class: className }: StockImageProps) {
    const { images } = useBuild();
    return <img src={images.stock(path)} alt={alt} width={size} height={size} class={className} loading="lazy" />;
}

export function ItemIcon({ item, size = 60, class: className = "item-icon" }: { item: Item; size?: number; class?: string }) {
    const { images } = useBuild();
    return <img class={className} src={images.item(item.id, item.slug)} alt="" width={size} height={size} loading="lazy" />;
}

export function Portrait({ hero, class: className = "portrait", eager = false }: { hero: Hero; class?: string; eager?: boolean }) {
    const { images } = useBuild();
    return (
        <img
            class={className}
            src={images.stock(hero.stats.profile)}
            alt={`${hero.name} portrait`}
            width={400}
            height={400}
            loading={eager ? "eager" : "lazy"}
        />
    );
}

export function Sprite({ hero, class: className = "sprite" }: { hero: Hero; class?: string }) {
    const { images } = useBuild();
    return <img class={className} src={images.stock(hero.sprite)} alt="" width={72} height={72} loading="lazy" />;
}

export function Gold({ amount }: { amount: number }) {
    return (
        <span class="gold">
            <StockImage path={ART.gold} alt="Gold" size={20} />
            <span>{amount}</span>
        </span>
    );
}

export function RoleBadge({ role }: { role: Role }) {
    return (
        <span class={`role-badge role-${role}`}>
            <StockImage path={ROLE_ICONS[role]} size={24} />
            <span>{ROLE_LABELS[role]}</span>
        </span>
    );
}

export function GridIcon() {
    return <span class="grid-icon" aria-hidden="true"></span>;
}

// Trusted HTML from the handbook, after relinking.
export function Raw({ html, class: className }: { html: string; class?: string }) {
    return <div class={className} dangerouslySetInnerHTML={{ __html: html }} />;
}

export function Section({ id, class: className, title, children }: { id: string; class: string; title: ComponentChildren; children: ComponentChildren }) {
    return (
        <section class={className} id={id} aria-labelledby={`${id}-title`}>
            <h2 id={`${id}-title`}>{title}</h2>
            {children}
        </section>
    );
}
