// "/mechanics/" and its topic pages, built from handbook sections.
import { parse, type HTMLElement } from "node-html-parser";
import { DAMAGE_TYPES, LANDSCAPES, MECHANICS_PAGES, mechanicsPath, type MechanicsPage } from "../config.ts";
import { useBuild } from "../context.ts";
import type { Site } from "../data/site.ts";
import { Raw } from "../components/common.tsx";
import { Layout } from "../components/layout.tsx";

const BASE_STATS_MARK = "<!--cp-base-stats-->";

function capitalize(text: string): string {
    return text.charAt(0).toUpperCase() + text.slice(1);
}

// Prepare one handbook section: site links, scrollable tables, and a mark
// where the generated level-0 hero table goes.
function sectionBody(site: Site, id: string): { title: string; parts: string[] } {
    const section = site.handbook.section(id);
    const doc = parse(site.relink(section.html), { comment: true });
    const baseStats = doc.querySelector('div.scroll[aria-labelledby="base-stats-caption"]');
    if (id === "resistances" && !baseStats) throw new Error("The handbook resistances section has no level-0 hero table");
    // The table comes from units/heroes.cfg, the values the engine loads.
    baseStats?.replaceWith(BASE_STATS_MARK);
    for (const table of doc.querySelectorAll("table")) {
        if (table.parentNode?.classList.contains("scroll")) continue;
        const wrapper = parse('<div class="scroll" tabindex="0"></div>').firstChild as HTMLElement;
        table.replaceWith(wrapper);
        wrapper.appendChild(table);
    }
    return { title: section.title, parts: doc.toString().split(BASE_STATS_MARK) };
}

export function MechanicsPageView({ page }: { page: MechanicsPage }) {
    const { site, images } = useBuild();
    const sections = page.sections.map((id) => ({ id, ...sectionBody(site, id) }));
    const meta = {
        title: `${page.title} - Crownstone`,
        description: page.summary,
        bodyClass: "page-mechanics",
        active: "mechanics" as const,
    };
    return (
        <Layout meta={meta}>
            <article class="mechanics-page" aria-labelledby="page-title">
                <header class="page-banner" style={`--landscape: url('${images.stock(LANDSCAPES.mechanics)}')`}>
                    <p class="eyebrow">{page.eyebrow}</p>
                    <h1 id="page-title" class="title-gold title-huge">{page.title}</h1>
                    <p class="lede">{page.summary}</p>
                </header>
                <nav class="topic-nav" aria-label="Mechanics topics">
                    <ul role="list">
                        {MECHANICS_PAGES.map((other) => (
                            <li>
                                <a href={site.url(mechanicsPath(other))} aria-current={other === page ? "page" : undefined}>
                                    <strong>{other.navTitle}</strong>
                                    <span>{other.summary}</span>
                                </a>
                            </li>
                        ))}
                    </ul>
                </nav>
                <div class="topic-layout">
                    <nav class="toc" aria-label="On this page">
                        <p class="eyebrow">On this page</p>
                        <ol role="list">
                            {sections.map((section) => (
                                <li><a href={`#${section.id}`}>{section.title}</a></li>
                            ))}
                        </ol>
                    </nav>
                    <div class="topic-body parchment">
                        {sections.map((section) => (
                            <section class="topic-section" id={section.id} aria-labelledby={`${section.id}-title`}>
                                <h2 id={`${section.id}-title`}>{section.title}</h2>
                                {section.parts.map((part, index) => (
                                    <>
                                        {index > 0 && <BaseStatsTable />}
                                        <Raw class="topic-content" html={part} />
                                    </>
                                ))}
                            </section>
                        ))}
                    </div>
                </div>
            </article>
        </Layout>
    );
}

function BaseStatsTable() {
    const site = useBuild().site;
    return (
        <div class="scroll" tabIndex={0} role="region" aria-labelledby="base-stats-caption">
            <table>
                <caption id="base-stats-caption">Hero values at level 0</caption>
                <thead>
                    <tr>
                        <th scope="col">Hero</th>
                        <th scope="col" class="number">HP</th>
                        <th scope="col" class="number">MP</th>
                        <th scope="col">Weapon</th>
                        {DAMAGE_TYPES.map((kind) => <th scope="col" class="number">{capitalize(kind)}</th>)}
                    </tr>
                </thead>
                <tbody>
                    {site.heroes.map((hero) => {
                        const { stats } = hero;
                        const weapon = stats.weapon;
                        return (
                            <tr>
                                <th scope="row"><a href={site.heroUrl(hero)}>{hero.name}</a></th>
                                <td class="number">{stats.hp}</td>
                                <td class="number">{stats.moves}</td>
                                <td>{weapon.damage} {"×"} {weapon.strikes} {weapon.type}, {weapon.range}</td>
                                {DAMAGE_TYPES.map((kind) => {
                                    const value = stats.resistances[kind];
                                    return <td class="number">{value > 0 ? "+" : ""}{value}%</td>;
                                })}
                            </tr>
                        );
                    })}
                </tbody>
            </table>
        </div>
    );
}
