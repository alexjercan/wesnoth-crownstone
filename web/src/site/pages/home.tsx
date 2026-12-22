// "/": the game overview and how to start a match.
import type { ComponentChildren } from "preact";
import { ART, LANDSCAPES } from "../config.ts";
import { useBuild } from "../context.ts";
import { ItemIcon, Portrait, StockImage } from "../components/common.tsx";
import { Layout } from "../components/layout.tsx";

export function HomePage() {
    const { site, images } = useBuild();
    const url = site.url.bind(site);
    const meta = {
        title: "Crownstone",
        description: "A MOBA add-on for Battle for Wesnoth 1.18.",
        bodyClass: "page-home",
        active: "home" as const,
    };
    return (
        <Layout meta={meta}>
            <section class="home-hero" style={`--landscape: url('${images.stock(LANDSCAPES.home)}')`}>
                <div class="home-hero-inner">
                    <p class="eyebrow">A Battle for Wesnoth add-on</p>
                    <h1 class="title-gold">Crownstone</h1>
                    <p class="lede">A Wesnoth MOBA (multiplayer online battle arena) scenario for 1v1 to 3v3 matches.</p>
                    <p class="cta-row">
                        <a class="button button-gold" href={url("heroes/")}>Choose your hero</a>
                        <a class="button" href="#play">How to play</a>
                    </p>
                </div>
                <a class="home-scroll" href="#start" aria-label="Scroll to the heroes">
                    <span>Scroll</span>
                    <span class="home-scroll-chevron" aria-hidden="true"></span>
                </a>
            </section>

            <section class="home-roster" id="start" aria-labelledby="roster-title">
                <div class="section-head">
                    <h2 id="roster-title" class="title-engraved">Who will you choose?</h2>
                    <p>Every hero has its own skills. Combine skills and items to carry your team to victory.</p>
                </div>
                <ul class="hero-strip" role="list">
                    {site.heroes.map((hero) => (
                        <li>
                            <a class={`hero-chip role-${hero.role}`} href={site.heroUrl(hero)}>
                                <Portrait hero={hero} />
                                <span>{hero.name}</span>
                            </a>
                        </li>
                    ))}
                </ul>
                <p class="center">
                    <a class="button" href={url("heroes/")}>See all heroes</a>
                </p>
            </section>

            <section class="home-features" aria-labelledby="features-title">
                <h2 id="features-title" class="visually-hidden">The game</h2>
                <ul class="feature-grid" role="list">
                    <Feature art={<StockImage path={ART.spearman} size={72} />} title="Lanes and waves" href={url("mechanics/objectives/#crownstone-pass")} link="Map">
                        Each army sends creep waves down two lanes. Defeat enemy creeps to earn gold and XP, and push your own
                        waves toward the enemy towers.
                    </Feature>
                    <Feature art={<StockImage path={ART.tower} size={72} />} title="Towers and barracks" href={url("mechanics/objectives/#auras")} link="Towers">
                        Towers deal damage to nearby enemies. Break a lane tower to advance to the next objective.
                    </Feature>
                    <Feature
                        art={<ItemIcon item={site.itemBySlug.get("bloodfang-blade")!} size={60} class="feature-art" />}
                        title="Fountain Shop"
                        href={url("items/")}
                        link="Items"
                    >
                        Choose from a large collection of items. Combine components into stronger upgrades that fit your
                        hero.
                    </Feature>
                    <Feature art={<StockImage path={ART.crownstone} size={72} />} title="The Crownstone" href={url("mechanics/")} link="Mechanics">
                        The Crownstone is the heart of each base and the final objective. Destroy the enemy Crownstone to win
                        the match.
                    </Feature>
                </ul>
            </section>

            <section class="home-play parchment" id="play" aria-labelledby="play-title">
                <h2 id="play-title" class="title-engraved">How to play</h2>
                <ol class="steps">
                    <li>
                        <strong>Install.</strong> Open Battle for Wesnoth 1.18, select <em>Add-ons</em> and install{" "}
                        <em>Crownstone</em>. Every player needs the same version.
                    </li>
                    <li>
                        <strong>Host.</strong> Open <em>Multiplayer</em> and select <em>Crownstone Pass (up to 3v3)</em> or{" "}
                        <em>Crownstone Lake (up to 3v3)</em> with the <em>Crownstone Pass</em> era.
                    </li>
                    <li>
                        <strong>Seat the players.</strong> Keep the <em>Crownstone Heroes</em> faction. Southwest uses slots 1, 3
                        and 5, northeast uses 2, 4 and 6. Set unused hero slots to <em>Nobody</em>.
                    </li>
                    <li>
                        <strong>Draft.</strong> On turn 1, pick a hero in <em>Hero Selection</em> and right-click your spawn hex
                        to open the <em>Fountain Shop</em>.
                    </li>
                    <li>
                        <strong>Fight.</strong> Movement and combat start on turn 2. Earn a skill point at each level, push the
                        lanes and break the enemy Crownstone.
                    </li>
                </ol>
            </section>
        </Layout>
    );
}

function Feature({ art, title, href, link, children }: { art: ComponentChildren; title: string; href: string; link: string; children: ComponentChildren }) {
    return (
        <li class="feature">
            <div class="feature-art">{art}</div>
            <h3>{title}</h3>
            <p>{children}</p>
            <a href={href}>{link}</a>
        </li>
    );
}
