// The level-0 hero table. Its values come from units/heroes.cfg, the values the engine loads.
import { DAMAGE_TYPES } from "../config.ts";
import { useBuild } from "../context.ts";

function capitalize(text: string): string {
    return text.charAt(0).toUpperCase() + text.slice(1);
}

export function BaseStatsTable() {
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
