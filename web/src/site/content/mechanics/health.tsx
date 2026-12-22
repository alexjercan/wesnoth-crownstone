import { Ref } from "../../components/ref.tsx";

export const title = "HP and regen";

export function Health() {
    return (
        <>
            <p>A unit gets its own regen at the start of its own turn, in one heal. HP cannot go above the maximum. Standing still gives no HP. All sources add together. For example, 8 HP from safe recovery and 2 HP from Radiant Mend give 10 HP in one round.</p>
            <p><strong>Allied healers</strong> heal and cleanse the heroes and creeps that are next to them at the start of the healer's turn, as in Wesnoth. All adjacent healers count, on any allied side. Each healer heals on its own turn. A unit that moves away before then gets nothing.</p>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="regen-caption">
                <table>
                    <caption id="regen-caption">Sources of HP</caption>
                    <thead>
                        <tr>
                            <th scope="col">Source</th>
                            <th scope="col" class="number">HP</th>
                            <th scope="col">Rule</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Safe recovery</th>
                            <td class="number">1, 2, 3, 5, 8</td>
                            <td>Heroes only, from turn 2, at the start of your turn. Each turn without hero, tower or camp creep damage moves one step up. The last step repeats. Damage from a hero, a tower or a <Ref to="camps">camp creep</Ref> gives 0 on your next turn and restarts at 1. This includes Ember Brand and splash. Lane creep damage and misses do not stop it.</td>
                        </tr>
                        <tr>
                            <th scope="row">Recovery items</th>
                            <td class="number">see item</td>
                            <td>Every turn, also after damage. Field Dressing copies stack.</td>
                        </tr>
                        <tr>
                            <th scope="row">Ally heal items</th>
                            <td class="number">see item</td>
                            <td>Healing Charm, Banner Buckler and Mender's Staff heal adjacent allied heroes and creeps at the start of the carrier's turn. Mender's Staff also cleanses.</td>
                        </tr>
                        <tr>
                            <th scope="row">Fountain</th>
                            <td class="number">10</td>
                            <td>Recover 10 HP within 2 hexes of your own fountain, even after taking damage. Removes Slow, Pin and Daze from items.</td>
                        </tr>
                        <tr>
                            <th scope="row">Radiant Mend, Frost Mend</th>
                            <td class="number">2 per rank</td>
                            <td>Each Lightkeeper and Frostcaller heals adjacent allied heroes and creeps at the start of its own turn. Rank 4 also cleanses. Heals from different sources add. Example: an ally next to a rank 1 Lightkeeper and a rank 2 Frostcaller gets 2 + 4 = 6 HP in one round.</td>
                        </tr>
                        <tr>
                            <th scope="row">Banner Buckler</th>
                            <td class="number">2</td>
                            <td>Heals adjacent allied heroes and creeps at the start of the carrier's turn.</td>
                        </tr>
                        <tr>
                            <th scope="row">Mender's Staff</th>
                            <td class="number">4</td>
                            <td>Heals adjacent allied heroes and creeps at the start of the carrier's turn. Also cleanses them.</td>
                        </tr>
                        <tr>
                            <th scope="row">Vampirism</th>
                            <td class="number">% of damage</td>
                            <td>Heals from the damage each strike deals, only against heroes and creeps. Only the strongest item counts.</td>
                        </tr>
                        <tr>
                            <th scope="row">Second Wind and other skills</th>
                            <td class="number">see skill</td>
                            <td>Use the rule on the skill card.</td>
                        </tr>
                        <tr>
                            <th scope="row">Towers, barracks, Crownstone</th>
                            <td class="number">2</td>
                            <td>At the start of the army's turn, if the structure took no damage since the start of its last turn.</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>Example: a hero with Field Dressing takes no hero damage for three turns. The hero recovers 1, 2, then 3 HP, plus 1 HP from Field Dressing each time. An enemy hero then hits it. The next turn gives 0 + 1 HP, and the turn after that gives 1 + 1 HP.</p>
        </>
    );
}
