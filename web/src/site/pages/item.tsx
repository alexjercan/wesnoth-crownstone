// "/item/<slug>/": one item with effects, recipe, upgrades and build guides.
import { ART, LANDSCAPES } from "../config.ts";
import { useBuild } from "../context.ts";
import type { Item } from "../data/site.ts";
import { Gold, ItemIcon, Sprite, StockImage } from "../components/common.tsx";
import { FooterNav } from "../components/footer-nav.tsx";
import { Layout } from "../components/layout.tsx";
import { effectLines } from "../../shared/text.ts";

export function ItemPage({ index }: { index: number }) {
    const { site, images } = useBuild();
    const item = site.items[index];
    const previous = site.items.at(index - 1)!;
    const next = site.items[(index + 1) % site.items.length];
    const meta = {
        title: `${item.name} - Crownstone`,
        description: `${item.name}: ${item.text}`,
        bodyClass: "page-item",
        active: "items" as const,
    };
    return (
        <Layout meta={meta}>
            <article class="item-page" style={`--landscape: url('${images.stock(LANDSCAPES.items)}')`} aria-labelledby="item-name">
                <nav class="breadcrumbs" aria-label="Breadcrumbs">
                    <ol role="list">
                        <li><a href={site.url("items/")}>Items</a></li>
                        <li><a href={site.url(`items/#${item.family.key}`)}>{item.family.title}</a></li>
                        <li aria-current="page">{item.name}</li>
                    </ol>
                </nav>
                <header class={`item-head cat-${item.category.toLowerCase()}`}>
                    <div class="item-frame">
                        <ItemIcon item={item} size={120} class="item-hero-icon" />
                    </div>
                    <div>
                        <p class="eyebrow">{item.tier} {"·"} {item.category}</p>
                        <h1 id="item-name" class="title-gold">{item.name}</h1>
                        <dl class="item-cost">
                            <div><dt>Cost</dt><dd><Gold amount={item.price} /></dd></div>
                            <div><dt>Sells for</dt><dd><Gold amount={Math.floor(item.price / 2)} /></dd></div>
                        </dl>
                    </div>
                </header>
                <div class="item-body">
                    <section class="item-preview item-effects" aria-labelledby="effects-title">
                        <h2 id="effects-title">Effects</h2>
                        <ul>
                            {effectLines(item.text).map((line) => <li>{line}</li>)}
                        </ul>
                        {item.duplicate && <p class="note">{item.duplicate}</p>}
                    </section>
                    {item.ingredients.length > 0 && <Recipe item={item} />}
                    {item.buildsInto.length > 0 && (
                        <section class="panel" aria-labelledby="builds-title">
                            <h2 id="builds-title">Builds into</h2>
                            <ul class="link-list" role="list">
                                {item.buildsInto.map((other) => (
                                    <li>
                                        <a class="item-link" href={site.itemUrl(other)}>
                                            <ItemIcon item={other} size={48} />
                                            <span>{other.name}</span>
                                            <Gold amount={other.price} />
                                        </a>
                                    </li>
                                ))}
                            </ul>
                        </section>
                    )}
                    {item.guides.length > 0 && (
                        <section class="panel" aria-labelledby="guides-title">
                            <h2 id="guides-title">In build guides</h2>
                            <ul class="link-list" role="list">
                                {item.guides.map(({ hero, guides }) => (
                                    <li class="item-link guide-use">
                                        <a class="guide-hero" href={site.heroUrl(hero, "#build")}>
                                            <Sprite hero={hero} />
                                            <span>{hero.name}</span>
                                        </a>
                                        {guides.map((guide) => (
                                            <a class="guide-name" href={site.heroUrl(hero, `#guide-${guide.id}`)}>
                                                {guide.name}
                                            </a>
                                        ))}
                                    </li>
                                ))}
                            </ul>
                        </section>
                    )}
                </div>
                <FooterNav
                    kind="item"
                    label="More items"
                    allHref={site.url("items/")}
                    allLabel="All items"
                    previous={{ href: site.itemUrl(previous), name: previous.name, art: <ItemIcon item={previous} size={48} /> }}
                    next={{ href: site.itemUrl(next), name: next.name, art: <ItemIcon item={next} size={48} /> }}
                />
            </article>
        </Layout>
    );
}

function Recipe({ item }: { item: Item }) {
    const site = useBuild().site;
    return (
        <section class="panel recipe" aria-labelledby="recipe-title">
            <h2 id="recipe-title">Recipe</h2>
            <ol class="recipe-parts" role="list">
                {item.ingredients.map(({ item: part, count }) => (
                    <li>
                        <a class="recipe-part" href={site.itemUrl(part)}>
                            <ItemIcon item={part} size={48} />
                            <span>{part.name}</span>
                            <Gold amount={part.price} />
                            {count > 1 && <span class="times">x{count}</span>}
                        </a>
                    </li>
                ))}
                <li>
                    <span class="recipe-fee">
                        <StockImage path={ART.gold} size={32} />
                        <span>Recipe fee</span>
                        <Gold amount={item.fee ?? 0} />
                    </span>
                </li>
            </ol>
            <p class="meta">Held ingredients count at their full price. You pay for the missing ones plus the fee.</p>
        </section>
    );
}
