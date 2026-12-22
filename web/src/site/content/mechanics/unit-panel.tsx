export const title = "Unit panel";

export function UnitPanel() {
    return (
        <>
            <p>Select or hover over a unit to see its panel on the right. Hover over an icon or a name to read its tooltip.</p>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="panel-caption">
                <table>
                    <caption id="panel-caption">What each part of the panel shows</caption>
                    <thead>
                        <tr>
                            <th scope="col">Part</th>
                            <th scope="col">Shows</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Top right, next to HP</th>
                            <td>Health effects. See the next table.</td>
                        </tr>
                        <tr>
                            <th scope="row">HP, XP, MP</th>
                            <td>Current and maximum HP. XP and the XP cost of the next level. Remaining and maximum movement points.</td>
                        </tr>
                        <tr>
                            <th scope="row">def</th>
                            <td>Chance to dodge on the current hex.</td>
                        </tr>
                        <tr>
                            <th scope="row">lvl</th>
                            <td>The hero level, from 0 to 21. All creeps are level 0. Structures are level 1 or 2.</td>
                        </tr>
                        <tr>
                            <th scope="row">Alignment</th>
                            <td>The day/night damage bonus.</td>
                        </tr>
                        <tr>
                            <th scope="row">Trait row</th>
                            <td>The skills you chose, with their skill ranks. For example: Shield Lock 1, Shock 2.</td>
                        </tr>
                        <tr>
                            <th scope="row">Under the health icons</th>
                            <td>One icon for each effect from heroes. See the list below.</td>
                        </tr>
                        <tr>
                            <th scope="row">Bottom icon row</th>
                            <td>One icon for each item. The tooltip shows its name and effects. Items do not appear on the map.</td>
                        </tr>
                        <tr>
                            <th scope="row">Attack</th>
                            <td>Damage per strike &times; strikes, damage type, range, and weapon effects. An effect from more than one source appears once, with its total. For example, two critical chance items show one <strong>Item critical hit</strong> line.</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>The icons next to HP show only effects that heal, hurt or protect the unit:</p>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="health-icons-caption">
                <table>
                    <caption id="health-icons-caption">Health icons at the top right</caption>
                    <thead>
                        <tr>
                            <th scope="col">Icon</th>
                            <th scope="col">Meaning</th>
                            <th scope="col">Tooltip</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Heart</th>
                            <td>This unit can recover HP. A hero always has this icon, also at +0 HP. A creep has it only when an ally heals it.</td>
                            <td>The total HP at the start of its turn, then each source and its amount: safe recovery, items, fountain, and allied healers. The number after <strong>Safe Recovery</strong> is its step, from 0 to 5. When damage stops safe recovery, the line shows +0 HP and step 0.</td>
                        </tr>
                        <tr>
                            <th scope="row">Fireball or flaming sword</th>
                            <td>Ember Brand.</td>
                            <td>Damage per turn and turns left.</td>
                        </tr>
                        <tr>
                            <th scope="row">Red bolt</th>
                            <td>A visible enemy tower will damage this unit if it stays in range. It shows this unit's share of the tower damage with the current positions and the units you can see. Hidden units can take a part of the damage, so the value is the most damage this unit can take.</td>
                            <td>Damage at the start of the enemy army's turn.</td>
                        </tr>
                        <tr>
                            <th scope="row">Helmet</th>
                            <td>Temporary HP.</td>
                            <td>The amount left.</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>The heart tooltip shows what the unit gets if it and its healers stay where they are and it takes no more damage. Recovery stops at maximum HP. For enemy units the heart is hidden, because it would show if the hero took damage out of your sight. Hidden enemy towers and healers do not appear.</p>
            <p>Under the health icons, each effect that a hero puts on the unit has one icon. A <strong>green frame</strong> helps the unit. A <strong>red frame</strong> harms it. Red frames come first. The tooltip shows the name and the effect. For an aura, it also shows the value and the hero that gives it.</p>
            <ul class="notes-list">
                <li><strong>Green:</strong> Leadership, Good Fortune, Formation, Guard Aura, Rime Armor, Beacon, Intercept.</li>
                <li><strong>Red:</strong> Pin, Daze, Slow, Frozen Crossing, Cold Snap, Guiding Light, Searing Heat, Winter Dread, Blinding Light.</li>
            </ul>
            <p>Six icons fit, or five if maximum HP is 100 or more. With more effects, the last icon shows three dots and its tooltip lists the rest. Healing from allies is in the heart tooltip. Auras from hidden heroes do not appear. Only the team that placed a Guiding Light mark sees its icon.</p>
            <p>On the map, a unit shows only its state, such as the flames of Ember Brand.</p>
            <p>Right-click a unit and choose <strong>Inspect Unit</strong> for all details: immunities, resistances, combat values, skills and items.</p>
        </>
    );
}
