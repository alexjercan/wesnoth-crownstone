// "/heroes/": the hero roster with role and range filters.
import { LANDSCAPES, RANGES, ROLE_ICONS, ROLE_LABELS, ROLES } from "../config.ts";
import { useBuild } from "../context.ts";
import { Portrait, Sprite } from "../components/common.tsx";
import { FilterBar, searchText } from "../components/filters.tsx";
import { Layout } from "../components/layout.tsx";

export function HeroesPage() {
    const { site, images } = useBuild();
    const meta = {
        title: "Heroes - Crownstone",
        description: `Choose one of the ${site.heroes.length} Crownstone heroes.`,
        bodyClass: "page-heroes",
        active: "heroes" as const,
    };
    const groups = [
        { name: "role", legend: "Role", options: ROLES.map((role) => ({ value: role, label: ROLE_LABELS[role], icon: ROLE_ICONS[role] })) },
        { name: "range", legend: "Range", options: RANGES.map((range) => ({ value: range.key, label: range.label, icon: range.icon })) },
    ];
    return (
        <Layout meta={meta}>
            <section class="roster-page" style={`--landscape: url('${images.stock(LANDSCAPES.heroes)}')`}>
                <header class="page-head">
                    <h1 class="title-gold title-huge">Choose your hero</h1>
                    <p class="lede">
                        Hold the line, strike from the shadows or keep your army alive. Ten heroes wait at the Crownstone. Each
                        pick is unique in a match.
                    </p>
                </header>
                <FilterBar kind="heroes" groups={groups} placeholder="Search" />
                <ul class="hero-grid" role="list" data-filter-list>
                    {site.heroes.map((hero, index) => {
                        const weapon = hero.stats.weapon;
                        const search = searchText(
                            hero.name, hero.tagline, weapon.name, weapon.type, weapon.range, hero.role,
                            ...hero.branches.map((branch) => branch.title),
                        );
                        return (
                            <li class={`hero-card role-${hero.role}`} data-role={hero.role} data-range={weapon.range} data-damage={weapon.type} data-search={search}>
                                <a href={site.heroUrl(hero)}>
                                    <Portrait hero={hero} eager={index < 5} />
                                    <span class="hero-card-info">
                                        <Sprite hero={hero} />
                                        <span class="hero-card-name">{hero.name}</span>
                                        <span class="hero-card-tag">
                                            {ROLE_LABELS[hero.role]} {"·"} {hero.tagline}
                                        </span>
                                    </span>
                                </a>
                            </li>
                        );
                    })}
                </ul>
            </section>
        </Layout>
    );
}
