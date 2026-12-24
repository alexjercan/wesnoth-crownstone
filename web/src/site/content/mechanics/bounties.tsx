export const title = "Kill rewards";

export function Bounties() {
    return (
        <>
            <p>The hero that lands the killing blow earns the full reward. Hero gold is <strong>4 &times; (level of the defeated hero + 1)</strong>.</p>
            <p><strong>Assist pool:</strong> when a hero, a tower or a lane creep kills an enemy hero, the allied heroes that helped share a separate pool: 40% of the kill gold and 50% of the kill XP, rounded down. The pool is divided evenly, and the remainder goes to the lowest side numbers. A hero helped if it damaged the victim, or supported a hero that did, in the last full round. If no hero helped, a tower or lane creep kill pays nothing. A helper that waits to respawn gets its XP on return. Creep and structure kills have no pool. Example: a level-0 hero kill pays the killer 4 gold and 8 XP. If at least one hero helped, the pool is 1 gold and 4 XP.</p>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="bounties-caption">
                <table>
                    <caption id="bounties-caption">XP and gold for the killing blow</caption>
                    <thead>
                        <tr>
                            <th scope="col">Target</th>
                            <th scope="col" class="number">Kill XP</th>
                            <th scope="col" class="number">Gold</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Tier 0 creep</th>
                            <td class="number">4</td>
                            <td class="number">5</td>
                        </tr>
                        <tr>
                            <th scope="row">Tier 1 creep</th>
                            <td class="number">4</td>
                            <td class="number">3</td>
                        </tr>
                        <tr>
                            <th scope="row">Tier 2 creep</th>
                            <td class="number">4</td>
                            <td class="number">1</td>
                        </tr>
                        <tr>
                            <th scope="row">Camp Goblin or Bat</th>
                            <td class="number">4</td>
                            <td class="number">2</td>
                        </tr>
                        <tr>
                            <th scope="row">Camp Wolf</th>
                            <td class="number">4</td>
                            <td class="number">3</td>
                        </tr>
                        <tr>
                            <th scope="row">Camp Gryphon</th>
                            <td class="number">8</td>
                            <td class="number">8</td>
                        </tr>
                        <tr>
                            <th scope="row">Outer tower</th>
                            <td class="number">8</td>
                            <td class="number">25</td>
                        </tr>
                        <tr>
                            <th scope="row">Inner tower, barracks gate or guard tower</th>
                            <td class="number">16</td>
                            <td class="number">25</td>
                        </tr>
                        <tr>
                            <th scope="row">Barracks</th>
                            <td class="number">8</td>
                            <td class="number">35</td>
                        </tr>
                        <tr>
                            <th scope="row">Crownstone (wins the match)</th>
                            <td class="number">16</td>
                            <td class="number">0</td>
                        </tr>
                        <tr>
                            <th scope="row">Hero, levels 0-9</th>
                            <td class="number">8</td>
                            <td class="number">4-40</td>
                        </tr>
                        <tr>
                            <th scope="row">Hero, levels 10-19</th>
                            <td class="number">16</td>
                            <td class="number">44-80</td>
                        </tr>
                        <tr>
                            <th scope="row">Hero, levels 20-21</th>
                            <td class="number">24</td>
                            <td class="number">84-88</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </>
    );
}
