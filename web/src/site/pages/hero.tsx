// "/hero/<slug>/": one hero with stats, skills, rank demos and the build guide.
import { ALIGNMENT_ICONS, DAMAGE_TYPES, LANDSCAPES } from "../config.ts";
import { useBuild } from "../context.ts";
import type { Branch, Hero } from "../data/site.ts";
import { TERRAINS } from "../data/units.ts";
import { checkStats, joinValues } from "../skill-stats.ts";
import { GridIcon, Portrait, Raw, RoleBadge, Sprite, StockImage } from "../components/common.tsx";
import { FooterNav } from "../components/footer-nav.tsx";
import { Layout } from "../components/layout.tsx";

function capitalize(text: string): string {
    return text.charAt(0).toUpperCase() + text.slice(1);
}

function signed(value: number): string {
    return `${value > 0 ? "+" : ""}${value}%`;
}

export function HeroPage({ index }: { index: number }) {
    const { site, images } = useBuild();
    const hero = site.heroes[index];
    const previous = site.heroes.at(index - 1)!;
    const next = site.heroes[(index + 1) % site.heroes.length];
    const { stats } = hero;
    const weapon = stats.weapon;
    const weaponIcon = `attacks/${weapon.icon}.png`;
    const meta = {
        title: `${hero.name} - Crownstone`,
        description: `${hero.name}: ${hero.tagline}. ${hero.description}`,
        bodyClass: `page-hero role-${hero.role}`,
        active: "heroes" as const,
    };
    return (
        <Layout meta={meta}>
            <article class="hero-page" data-hero={hero.slug} aria-labelledby="hero-name">
                {/* The banner and the stats fill the first screen. */}
                <div class="hero-top">
                    <section class="hero-banner" style={`--landscape: url('${images.stock(LANDSCAPES.heroes)}')`}>
                        <p class="hero-rail" aria-hidden="true">
                            <span>{hero.name}</span>
                            <span class="rail-number">{String(index + 1).padStart(2, "0")}</span>
                        </p>
                        <div class="hero-intro">
                            <RoleBadge role={hero.role} />
                            <h1 id="hero-name" class="title-gold hero-name">{hero.name}</h1>
                            <p class="hero-tagline">{hero.tagline}</p>
                            <p class="hero-description">{hero.description}</p>
                            <dl class="hero-facts">
                                <div>
                                    <dt>Attack</dt>
                                    <dd>
                                        {images.has(weaponIcon) && <StockImage path={weaponIcon} size={32} />}
                                        <span>{capitalize(weapon.range)} {"·"} {capitalize(weapon.type)}</span>
                                    </dd>
                                </div>
                                <div>
                                    <dt>Alignment</dt>
                                    <dd>
                                        <StockImage path={ALIGNMENT_ICONS[stats.alignment]} size={32} />
                                        <span>{capitalize(stats.alignment)}</span>
                                    </dd>
                                </div>
                            </dl>
                        </div>
                        <div class="hero-art">
                            <Portrait hero={hero} class="hero-portrait" eager />
                        </div>
                        <nav class="hero-switch" aria-label="Hero navigation">
                            <a href={site.heroUrl(previous)} rel="prev" title={`Previous hero: ${previous.name}`}>
                                <span aria-hidden="true">{"‹"}</span>
                                <span class="visually-hidden">Previous hero: {previous.name}</span>
                            </a>
                            <a href={site.url("heroes/")} class="grid-link" title="All heroes">
                                <GridIcon />
                                <span class="visually-hidden">All heroes</span>
                            </a>
                            <a href={site.heroUrl(next)} rel="next" title={`Next hero: ${next.name}`}>
                                <span aria-hidden="true">{"›"}</span>
                                <span class="visually-hidden">Next hero: {next.name}</span>
                            </a>
                        </nav>
                        <div class="hero-abilities">
                            <h2 class="eyebrow">Skills</h2>
                            <ul role="list">
                                {hero.branches.map((branch) => (
                                    <li>
                                        <a class="ability-link" href={`#skill-${branch.id}`} data-skill={branch.id} title={branch.title}>
                                            <StockImage path={branch.icon} alt={branch.title} size={60} />
                                        </a>
                                    </li>
                                ))}
                            </ul>
                        </div>
                    </section>

                    <StatBar hero={hero} />
                </div>

                <section class="ability-details" aria-labelledby="ability-title">
                    <h2 id="ability-title" class="section-title">Skill details</h2>
                    <div class="ability-tabs" role="tablist" aria-label={`${hero.name} skills`} hidden>
                        {hero.branches.map((branch, number) => (
                            <button
                                type="button"
                                role="tab"
                                id={`tab-${branch.id}`}
                                aria-controls={`skill-${branch.id}`}
                                aria-selected={number === 0 ? "true" : "false"}
                                tabIndex={number === 0 ? 0 : -1}
                                data-skill={branch.id}
                            >
                                <StockImage path={branch.icon} size={48} />
                                <span class="tab-label">{branch.title}</span>
                            </button>
                        ))}
                    </div>
                    {hero.branches.map((branch) => (
                        <SkillPanel hero={hero} branch={branch} />
                    ))}
                </section>

                <section class="build-guide parchment" id="build" aria-labelledby="build-title">
                    <h2 id="build-title" class="title-engraved">Build guide</h2>
                    <p class="meta">The Computer Player uses this skill order and item path.</p>
                    <Raw class="guide-body" html={site.relink(hero.guide)} />
                </section>

                <FooterNav
                    kind="hero"
                    label="More heroes"
                    allHref={site.url("heroes/")}
                    allLabel="All heroes"
                    previous={{ href: site.heroUrl(previous), name: previous.name, detail: capitalize(previous.stats.weapon.range), art: <Portrait hero={previous} class="footer-portrait" /> }}
                    next={{ href: site.heroUrl(next), name: next.name, detail: capitalize(next.stats.weapon.range), art: <Portrait hero={next} class="footer-portrait" /> }}
                />
            </article>
        </Layout>
    );
}

function StatBar({ hero }: { hero: Hero }) {
    const { stats } = hero;
    const weapon = stats.weapon;
    return (
        <section class="stat-bar" aria-label="Stats">
            <div class="stat-block stat-unit">
                <div class="stat-card">
                    <span class="stat-frame">
                        <Sprite hero={hero} class="stat-sprite" />
                    </span>
                    <dl class="stat-pair">
                        <div class="stat-hp"><dt title="Hitpoints">HP</dt><dd>{stats.hp}</dd></div>
                        <div class="stat-moves"><dt title="Movement points">MP</dt><dd>{stats.moves}</dd></div>
                    </dl>
                </div>
                <p class="stat-label">Unit</p>
            </div>
            <div class="stat-block stat-resists">
                <ul class="resist-list" role="list">
                    {DAMAGE_TYPES.map((kind) => {
                        const value = stats.resistances[kind];
                        const tone = value > 0 ? "good" : value < 0 ? "bad" : "even";
                        return (
                            <li class={`resist ${tone}`}>
                                <span class="resist-name">{capitalize(kind)}</span>
                                <span class="resist-bar" aria-hidden="true">
                                    <span style={`width:${Math.min(100, 50 + value * 2)}%`}></span>
                                </span>
                                <span class="resist-value">{signed(value)}</span>
                            </li>
                        );
                    })}
                </ul>
                <p class="stat-label">Resistances</p>
            </div>
            <div class="stat-block">
                <dl class="stat-list">
                    <div><dt>Weapon</dt><dd>{capitalize(weapon.name)}</dd></div>
                    <div><dt>Damage</dt><dd>{weapon.damage} {"×"} {weapon.strikes}</dd></div>
                    <div><dt>Damage type</dt><dd>{capitalize(weapon.type)}</dd></div>
                    <div><dt>Max damage</dt><dd>{weapon.damage * weapon.strikes} per attack</dd></div>
                    <div><dt>Range</dt><dd>{capitalize(weapon.range)}</dd></div>
                    <div><dt>Movement</dt><dd>{stats.movetype === "mounted" ? "Mounted" : "Foot"}</dd></div>
                    <div><dt>Weak to</dt><dd>{capitalize(hero.weakness)}</dd></div>
                </dl>
                <p class="stat-label">Profile</p>
            </div>
            <div class="stat-block">
                <ul class="resist-list terrain-list" role="list">
                    {TERRAINS.map((terrain) => {
                        const value = stats.defense[terrain];
                        const tone = value === null || value <= 30 ? "bad" : value >= 50 ? "good" : "even";
                        return (
                            <li class={`resist ${tone}`}>
                                <span class="resist-name">{capitalize(terrain.replace("_", " "))}</span>
                                <span class="resist-bar" aria-hidden="true">
                                    <span style={`width:${value ?? 0}%`}></span>
                                </span>
                                <span class="resist-value">{value === null ? "Impassable" : `${value}%`}</span>
                            </li>
                        );
                    })}
                </ul>
                <p class="stat-label">Terrain defense</p>
            </div>
        </section>
    );
}

// One skill. The left frame shows only media: a demo video, the hex diagram
// or a placeholder. The card on the right holds the text, the stat lines,
// the demo buttons and the caption of the shown demo. Every panel
// renders visible, so the page works without the client script.
function SkillPanel({ hero, branch }: { hero: Hero; branch: Branch }) {
    const site = useBuild().site;
    const stats = checkStats(branch);
    const demos = branch.ranks.flatMap((rank, index) =>
        rank.demo ? [{ id: `demo-${branch.id}-${index + 1}`, label: `Rank ${index + 1}`, demo: rank.demo }] : []);
    if (branch.control) demos.push({ id: `demo-${branch.id}-control`, label: "Without the skill", demo: branch.control });
    const media = (url: string) => site.url("media/" + url);
    const buttons = demos.map(({ id, label }) => ({ id, label }));
    if (branch.diagram && demos.length > 0) buttons.push({ id: `diagram-${branch.id}`, label: "Hex pattern" });
    return (
        <div class="ability-panel" role="tabpanel" id={`skill-${branch.id}`} aria-labelledby={`tab-${branch.id}`} tabIndex={0}>
            <div class="ability-media">
                {demos.map(({ id, demo }) => (
                    <figure class="demo" id={id} aria-describedby={`${id}-caption`}>
                        <video controls muted playsinline loop preload="none" poster={media(demo.poster)} width={demo.width} height={demo.height}>
                            {demo.sources.map((source) => (
                                <source src={media(source.src)} type={source.type} />
                            ))}
                        </video>
                    </figure>
                ))}
                {branch.diagram && (
                    <figure class="diagram" id={`diagram-${branch.id}`} aria-describedby={branch.diagramCaption ? `diagram-${branch.id}-caption` : undefined} dangerouslySetInnerHTML={{ __html: branch.diagram }} />
                )}
                {!demos.length && !branch.diagram && (
                    <div class="media-placeholder">
                        <StockImage path={branch.icon} size={60} />
                        <Sprite hero={hero} class="placeholder-sprite" />
                        <p>No demo for this skill yet.</p>
                    </div>
                )}
            </div>
            <div class="ability-card">
                <div class="ability-card-body">
                    <header class="ability-head">
                        <StockImage path={branch.icon} size={60} />
                        <div>
                            <h3>{branch.title}</h3>
                            {branch.signature && <span class="signature">Signature</span>}
                        </div>
                    </header>
                    <p class="ability-text">{branch.description}</p>
                    <ul class="skill-stats" role="list">
                        {stats.stats.map((line) => (
                            <li>
                                {line.label}: <strong>{joinValues(line.values)}{line.unit}</strong>
                            </li>
                        ))}
                        {stats.note && <li>{stats.note}</li>}
                    </ul>
                    {stats.extra && (
                        <div class="rank-bonus">
                            <span class="rank-tag">Rank {stats.extra.rank}</span>
                            <p><strong>{stats.extra.name}:</strong> {stats.extra.text}</p>
                        </div>
                    )}
                    {stats.signature && (
                        <div class="rank-bonus is-signature">
                            <span class="rank-tag">Rank {branch.ranks.length}</span>
                            <p><strong>{stats.signature.name}:</strong> {stats.signature.text}</p>
                        </div>
                    )}
                    {buttons.length > 0 && (
                        <div class="demo-bar">
                            <span class="eyebrow">Watch</span>
                            {buttons.map(({ id, label }) => (
                                <button type="button" class="demo-button" data-demo={id} aria-pressed="false" hidden>
                                    {id.startsWith("demo-") && <span aria-hidden="true">{"\u25B6"} </span>}
                                    {label}
                                </button>
                            ))}
                        </div>
                    )}
                    {demos.map(({ id, demo }) => (
                        <p class="demo-caption" id={`${id}-caption`} data-demo={id}>
                            <strong>{demo.title}</strong> {demo.summary}
                        </p>
                    ))}
                    {branch.diagramCaption && (
                        <p class="demo-caption" id={`diagram-${branch.id}-caption`} data-demo={`diagram-${branch.id}`}
                            dangerouslySetInnerHTML={{ __html: branch.diagramCaption }} />
                    )}
                </div>
            </div>
        </div>
    );
}
