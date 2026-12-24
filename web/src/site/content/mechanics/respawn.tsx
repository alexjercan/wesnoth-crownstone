import { Ref } from "../../components/ref.tsx";

export const title = "Death and respawn";

export function Respawn() {
    return (
        <>
            <p>A defeated hero returns at its fountain with full HP. It keeps its level, XP, skills, items and gold. The delay is <strong>1 round, plus 1 for every 4 levels</strong>. A gray statue with a number shows the rounds left.</p>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="respawn-caption">
                <table>
                    <caption id="respawn-caption">Respawn delay</caption>
                    <thead>
                        <tr>
                            <th scope="col">Level</th>
                            <th scope="col" class="number">Rounds</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">0-3</th>
                            <td class="number">1</td>
                        </tr>
                        <tr>
                            <th scope="row">4-7</th>
                            <td class="number">2</td>
                        </tr>
                        <tr>
                            <th scope="row">8-11</th>
                            <td class="number">3</td>
                        </tr>
                        <tr>
                            <th scope="row">12-15</th>
                            <td class="number">4</td>
                        </tr>
                        <tr>
                            <th scope="row">16-19</th>
                            <td class="number">5</td>
                        </tr>
                        <tr>
                            <th scope="row">20-21</th>
                            <td class="number">6</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>The scoreboard counts an assist for each other hero on the killer's team that damaged the victim, or supported a hero that did, in the last full round. An enemy hero killed by a tower or lane creep counts as a kill for the team, not for a hero. Both kinds of kill pay the <Ref to="bounties">assist pool</Ref>. A hero killed by a neutral creep is denied: no team gets a kill or an assist.</p>
        </>
    );
}
