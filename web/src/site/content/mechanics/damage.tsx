export const title = "Damage";

export function Damage() {
    return (
        <>
            <p>The game calculates the damage of each strike in this order. The attack forecast uses the same values.</p>
            <ol>
                <li><strong>Base:</strong> take the weapon damage, with permanent skill and item bonuses.</li>
                <li><strong>Add:</strong> add flat bonuses for this fight, such as item damage against creeps, or the Steady Aim hit streak.</li>
                <li><strong>Multiply:</strong> apply Shock, Woodland Marksman and Leadership, then Lance Charge and Winter Dread. Drop the fraction after each step. Creep weapons deal 25% damage against heroes. Apply the tower damage rules below.</li>
                <li><strong>Day/night and resistance:</strong> multiply by both, then round once to the nearest whole number. A half rounds toward the value before this step.</li>
                <li><strong>Slow:</strong> a slowed attacker deals half damage.</li>
                <li><strong>Minimum:</strong> a strike that hits deals at least 1 damage.</li>
            </ol>
            <p>Through turn 7, hero strikes deal 25% damage to the first tower of each lane, even with no defenders nearby. This is the outer tower on Crownstone Pass and the inner tower on Crownstone Lake. From the start of turn 8, those towers follow the usual rule. A tower is guarded while a hero or lane creep of its team is within 3 hexes. Hero strikes deal 25% damage against a guarded tower and full damage against an exposed tower under this rule. Creep weapons always deal 25% damage against towers. Barracks and the Crownstone take full damage.</p>
            <p>Example: a Vanguard spear deals 8. Blade adds 2, for 10. A Duelist has -20% pierce resistance, so each hit deals 10 &times; 1.2 = 12 damage. Three hits deal 36. Against a guarded tower or a first tower through turn 7, the same spear deals 10 &times; 0.25 = 2.5, rounded down to 2 per hit. From turn 8, the spear deals 10 per hit to an exposed first tower.</p>
            <p>The attacker strikes first. Then both sides take turns until all strikes are used. A defender retaliates only with a weapon of the same range, melee or ranged. Towers, barracks and the Crownstone do not attack or retaliate.</p>
        </>
    );
}
