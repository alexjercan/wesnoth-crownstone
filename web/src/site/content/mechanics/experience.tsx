import { Ref } from "../../components/ref.tsx";

export const title = "Levels and XP";

export function Experience() {
    return (
        <>
            <p>Heroes start at level 0. Going from level N to level N + 1 costs <strong>10 + 2 &times; N XP</strong>. Leftover XP stays. When you have enough XP, a window opens and you choose one skill upgrade. Level 21 is the cap.</p>
            <p><strong>A level gives one skill upgrade and nothing else.</strong> It gives no HP, no healing, no damage and no resistance. A higher level also makes your hero worth more <Ref to="bounties">XP and gold</Ref> and makes your <Ref to="respawn">respawn</Ref> longer. Your level before the pick decides which skill ranks are open:</p>
            <ul class="notes-list">
                <li><strong>Regular branches (ranks 1 to 4):</strong> unlock on the picks that take the hero to levels 1, 3, 5 and 7 (levels 0, 2, 4 and 6 before the pick).</li>
                <li><strong>Signature branch (ranks 1 to 5):</strong> unlocks on the picks that take the hero to levels 5, 7, 9, 11 and 13 (levels 4, 6, 8, 10 and 12 before the pick).</li>
            </ul>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="xp-caption">
                <table>
                    <caption id="xp-caption">XP cost of each level</caption>
                    <thead>
                        <tr>
                            <th scope="col">Level reached</th>
                            <th scope="col" class="number">XP for this level</th>
                            <th scope="col" class="number">Total XP spent</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">0 (start)</th>
                            <td class="number">0</td>
                            <td class="number">0</td>
                        </tr>
                        <tr>
                            <th scope="row">1</th>
                            <td class="number">10</td>
                            <td class="number">10</td>
                        </tr>
                        <tr>
                            <th scope="row">2</th>
                            <td class="number">12</td>
                            <td class="number">22</td>
                        </tr>
                        <tr>
                            <th scope="row">3</th>
                            <td class="number">14</td>
                            <td class="number">36</td>
                        </tr>
                        <tr>
                            <th scope="row">4</th>
                            <td class="number">16</td>
                            <td class="number">52</td>
                        </tr>
                        <tr>
                            <th scope="row">5</th>
                            <td class="number">18</td>
                            <td class="number">70</td>
                        </tr>
                        <tr>
                            <th scope="row">6</th>
                            <td class="number">20</td>
                            <td class="number">90</td>
                        </tr>
                        <tr>
                            <th scope="row">7</th>
                            <td class="number">22</td>
                            <td class="number">112</td>
                        </tr>
                        <tr>
                            <th scope="row">8</th>
                            <td class="number">24</td>
                            <td class="number">136</td>
                        </tr>
                        <tr>
                            <th scope="row">9</th>
                            <td class="number">26</td>
                            <td class="number">162</td>
                        </tr>
                        <tr>
                            <th scope="row">10</th>
                            <td class="number">28</td>
                            <td class="number">190</td>
                        </tr>
                        <tr>
                            <th scope="row">11</th>
                            <td class="number">30</td>
                            <td class="number">220</td>
                        </tr>
                        <tr>
                            <th scope="row">12</th>
                            <td class="number">32</td>
                            <td class="number">252</td>
                        </tr>
                        <tr>
                            <th scope="row">13</th>
                            <td class="number">34</td>
                            <td class="number">286</td>
                        </tr>
                        <tr>
                            <th scope="row">14</th>
                            <td class="number">36</td>
                            <td class="number">322</td>
                        </tr>
                        <tr>
                            <th scope="row">15</th>
                            <td class="number">38</td>
                            <td class="number">360</td>
                        </tr>
                        <tr>
                            <th scope="row">16</th>
                            <td class="number">40</td>
                            <td class="number">400</td>
                        </tr>
                        <tr>
                            <th scope="row">17</th>
                            <td class="number">42</td>
                            <td class="number">442</td>
                        </tr>
                        <tr>
                            <th scope="row">18</th>
                            <td class="number">44</td>
                            <td class="number">486</td>
                        </tr>
                        <tr>
                            <th scope="row">19</th>
                            <td class="number">46</td>
                            <td class="number">532</td>
                        </tr>
                        <tr>
                            <th scope="row">20</th>
                            <td class="number">48</td>
                            <td class="number">580</td>
                        </tr>
                        <tr>
                            <th scope="row">21</th>
                            <td class="number">50</td>
                            <td class="number">630</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>There are two ways to earn XP:</p>
            <ul class="notes-list">
                <li><strong>Kill:</strong> the hero that lands the killing blow gets the <Ref to="bounties">kill XP</Ref>. It replaces the fight XP. For a hero kill it is <code>(LVL / 10 + 1) &times; 8</code>, with LVL / 10 rounded down.</li>
                <li><strong>Fight without a kill:</strong> both heroes get <code>LVL / 10 + 1</code> XP, from the level of the opponent. That is 1 XP at levels 0-9, 2 XP at levels 10-19 and 3 XP at levels 20-21. Hits, misses and damage do not matter. An outer tower or barracks gives 1 XP. An inner tower, guard tower or Crownstone gives 2 XP. A creep gives 0 XP, and a <Ref to="camps">camp Gryphon</Ref> gives 1 XP.</li>
            </ul>
            <p>Kills by splash, chain hits and Ember Brand pay the same XP to the hero that caused them. Ember Brand pays only while that hero is on the map. A Cold Snap kill pays the allied hero that struck, not the Frostcaller. Healing, waiting and creep and structure kills by your army give no XP. Assists pay XP only from the <Ref to="bounties">assist pool</Ref>.</p>
        </>
    );
}
