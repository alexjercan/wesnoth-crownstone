// "/items/": the Fountain Shop catalog with filters and a preview panel.
import { FAMILIES, LANDSCAPES } from "../config.ts";
import { useBuild } from "../context.ts";
import { ItemIcon } from "../components/common.tsx";
import { FilterBar, searchText } from "../components/filters.tsx";
import { Layout } from "../components/layout.tsx";
import type { ItemPreview } from "../../shared/text.ts";

export function ItemsPage() {
    const { site, images } = useBuild();
    const meta = {
        title: "Items - Crownstone",
        description: `Search all ${site.items.length} items of the Fountain Shop.`,
        bodyClass: "page-items",
        active: "items" as const,
    };
    const categories = [...new Set(site.items.map((item) => item.category))].sort();
    const groups = [
        { name: "category", legend: "Category", options: categories.map((category) => ({ value: category.toLowerCase(), label: category })) },
        { name: "tier", legend: "Tier", options: ["Component", "Upgrade"].map((tier) => ({ value: tier.toLowerCase(), label: tier + "s" })) },
    ];
    const preview: ItemPreview[] = FAMILIES.flatMap((family) =>
        site.items
            .filter((item) => item.family === family)
            .map((item) => ({ slug: item.slug, name: item.name, price: item.price, category: item.category, tier: item.tier, text: item.text, family: family.title, duplicate: item.duplicate })),
    );
    return (
        <Layout meta={meta}>
            <section class="items-page" style={`--landscape: url('${images.stock(LANDSCAPES.items)}')`}>
                <header class="page-head">
                    <h1 class="title-gold title-huge">Fountain Shop</h1>
                    <p class="lede">
                        {site.items.length} items for three slots. Buy components at the fountain and combine them into
                        upgrades. Any hero can carry any item.
                    </p>
                </header>
                <FilterBar kind="items" groups={groups} placeholder="Search name or effect" />
                <div class="item-layout" data-filter-list>
                    <div class="item-families">
                        {FAMILIES.map((family) => {
                            const items = site.items.filter((item) => item.family === family);
                            return (
                                <section class="item-family" id={family.key} aria-labelledby={`${family.key}-title`}>
                                    <h2 id={`${family.key}-title`}>
                                        {family.title} <span class="count">{items.length}</span>
                                    </h2>
                                    <p>{family.summary}</p>
                                    <ul class="item-grid" role="list">
                                        {items.map((item) => (
                                            <li
                                                class={`item-tile cat-${item.category.toLowerCase()}`}
                                                data-category={item.category.toLowerCase()}
                                                data-tier={item.tier.toLowerCase()}
                                                data-search={searchText(item.name, item.text, item.category)}
                                                data-item={item.slug}
                                            >
                                                <a href={site.itemUrl(item)}>
                                                    <ItemIcon item={item} />
                                                    <span class="item-name">{item.name}</span>
                                                    <span class="item-price">{item.price}</span>
                                                </a>
                                            </li>
                                        ))}
                                    </ul>
                                </section>
                            );
                        })}
                    </div>
                    <aside class="item-preview" aria-label="Item preview" data-item-preview hidden>
                        <p class="eyebrow">Hover or focus an item</p>
                    </aside>
                </div>
                <script
                    type="application/json"
                    id="item-data"
                    dangerouslySetInnerHTML={{ __html: JSON.stringify(preview).replaceAll("<", "\\u003c") }}
                />
            </section>
        </Layout>
    );
}
