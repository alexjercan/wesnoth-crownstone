export const title = "Auras and towers";

export function Auras() {
    return (
        <>
            <p>Hero auras with the same name do not stack: the strongest source applies. Auras with different names stack. The game stores the aura values when a fight starts. A source that dies or moves during the fight does not change it.</p>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="tower-caption">
                <table>
                    <caption id="tower-caption">Structures</caption>
                    <thead>
                        <tr>
                            <th scope="col">Structure</th>
                            <th scope="col" class="number">HP</th>
                            <th scope="col" class="number">Aura damage</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Outer tower</th>
                            <td class="number">45</td>
                            <td class="number">8</td>
                        </tr>
                        <tr>
                            <th scope="row">Inner tower</th>
                            <td class="number">55</td>
                            <td class="number">16</td>
                        </tr>
                        <tr>
                            <th scope="row">Barracks gate</th>
                            <td class="number">55</td>
                            <td class="number">16</td>
                        </tr>
                        <tr>
                            <th scope="row">Crownstone Guard Tower</th>
                            <td class="number">65</td>
                            <td class="number">24</td>
                        </tr>
                        <tr>
                            <th scope="row">Barracks</th>
                            <td class="number">70</td>
                            <td class="number">-</td>
                        </tr>
                        <tr>
                            <th scope="row">Crownstone</th>
                            <td class="number">100</td>
                            <td class="number">-</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>At the start of its army's turn, a tower splits its aura damage evenly among the enemy heroes and creeps within 3 hexes. The closest targets take the remainder points, then the targets with the lowest x and y. Example: an Outer Tower with 4 targets deals 2 damage to each. With 3 targets, the two closest take 3 and the third takes 2. A target in range of several towers takes only its largest share. All shares use the positions before the damage. Protected towers do this too. Resistance does not reduce it. It stops safe recovery and it can kill. A tower or creep kill gives no reward to the enemy heroes.</p>
            <p>Select an allied or enemy tower that you can see to mark its attack area in purple. The marks include hexes under fog. They clear when you deselect the tower or select another unit.</p>
        </>
    );
}
