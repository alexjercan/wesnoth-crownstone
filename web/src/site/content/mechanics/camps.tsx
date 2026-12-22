import { Ref } from "../../components/ref.tsx";

export const title = "Neutral camps";

export function Camps() {
    return (
        <>
            <p>Crownstone Pass has 8 neutral camps in the forest, 4 on each side of the river. Each team has the same camps at the same places. Crownstone Lake has no camps.</p>
            <ul class="notes-list">
                <li>All camps are on the map from match start. Camp creeps do not move and have no zone of control.</li>
                <li>On their turn, camp creeps attack an enemy next to them, a hero first. They also retaliate.</li>
                <li>Camp creeps deal full damage to heroes. Their damage stops <Ref to="health">safe recovery</Ref>.</li>
                <li>Lane creeps do not fight camp creeps. No tower reaches a camp.</li>
                <li>At the start of their turn, camp creeps recover to full HP if no enemy is within 2 hexes of the camp.</li>
                <li>Empty camps return on turns 10, 20, 30, and so on. A camp with a unit on one of its hexes waits for the next of these turns. A camp with creeps does not get more.</li>
                <li>The hero that lands the killing blow gets the <Ref to="bounties">gold and XP</Ref>. There is no assist pool. A camp kill counts as a creep last hit. Bow damage against creeps, critical hits and creep gold from items work on camp creeps.</li>
            </ul>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="camp-caption">
                <table>
                    <caption id="camp-caption">Camp creeps (0 MP)</caption>
                    <thead>
                        <tr>
                            <th scope="col">Camp</th>
                            <th scope="col" class="number">Creeps</th>
                            <th scope="col" class="number">HP</th>
                            <th scope="col" class="number">Attack</th>
                            <th scope="col" class="number">Defense</th>
                            <th scope="col" class="number">Gold</th>
                            <th scope="col" class="number">XP</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Goblins</th>
                            <td class="number">3</td>
                            <td class="number">10</td>
                            <td class="number">4 &times; 2 pierce, ranged</td>
                            <td class="number">40%</td>
                            <td class="number">2</td>
                            <td class="number">4</td>
                        </tr>
                        <tr>
                            <th scope="row">Bats</th>
                            <td class="number">3</td>
                            <td class="number">10</td>
                            <td class="number">4 &times; 2 blade, melee</td>
                            <td class="number">40%</td>
                            <td class="number">2</td>
                            <td class="number">4</td>
                        </tr>
                        <tr>
                            <th scope="row">Wolves</th>
                            <td class="number">3</td>
                            <td class="number">20</td>
                            <td class="number">6 &times; 2 blade, melee</td>
                            <td class="number">50%</td>
                            <td class="number">3</td>
                            <td class="number">4</td>
                        </tr>
                        <tr>
                            <th scope="row">Gryphons</th>
                            <td class="number">2</td>
                            <td class="number">30</td>
                            <td class="number">6 &times; 3 blade, melee; 6 &times; 3 impact, ranged</td>
                            <td class="number">60%</td>
                            <td class="number">8</td>
                            <td class="number">8</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </>
    );
}
