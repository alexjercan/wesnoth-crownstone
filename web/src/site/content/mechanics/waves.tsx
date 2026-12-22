export const title = "Waves and barracks";

export function Waves() {
    return (
        <>
            <p>From turn 5, each army sends one wave down each lane every five turns. A wave has three melee creeps and two archers. Every fifth wave adds one melee creep of the next tier, up to tier 2.</p>
            <ul class="notes-list">
                <li>Destroy one enemy barracks: your waves in that lane become tier 1.</li>
                <li>Destroy both: your waves in both lanes become tier 2.</li>
                <li>Creeps follow their lane. They chase visible enemy heroes and creeps within 6 hexes if they can reach them near the lane.</li>
                <li>Creep weapons deal 25% damage per strike against heroes.</li>
            </ul>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="creep-caption">
                <table>
                    <caption id="creep-caption">Creep values (5 MP)</caption>
                    <thead>
                        <tr>
                            <th scope="col">Tier</th>
                            <th scope="col" class="number">Melee HP</th>
                            <th scope="col" class="number">Melee attack</th>
                            <th scope="col" class="number">Archer HP</th>
                            <th scope="col" class="number">Archer attack</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">0</th>
                            <td class="number">20</td>
                            <td class="number">8 &times; 2 impact</td>
                            <td class="number">16</td>
                            <td class="number">6 &times; 2 pierce</td>
                        </tr>
                        <tr>
                            <th scope="row">1</th>
                            <td class="number">28</td>
                            <td class="number">9 &times; 2 impact</td>
                            <td class="number">23</td>
                            <td class="number">7 &times; 2 pierce</td>
                        </tr>
                        <tr>
                            <th scope="row">2</th>
                            <td class="number">36</td>
                            <td class="number">10 &times; 2 impact</td>
                            <td class="number">30</td>
                            <td class="number">8 &times; 2 pierce</td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </>
    );
}
