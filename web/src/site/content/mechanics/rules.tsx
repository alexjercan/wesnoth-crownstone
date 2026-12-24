export const title = "Core rules and purchases";

export function Rules() {
    return (
        <>
            <span id="builds"></span><span id="crafting"></span><span id="bases"></span><span id="upgrades"></span>
            <ul class="notes-list">
                <li><strong>Inventory:</strong> Each hero has <strong>3 slots</strong>. No item is limited to a hero class or weapon range.</li>
                <li><strong>Recipes:</strong> An upgrade consumes the direct ingredients that you hold and credits their full catalog price. You pay for missing ingredients plus the fee. Earlier ingredients of an intermediate that you do not hold give no credit. The result goes to the first consumed slot, or to the first empty slot. If all slots are full and the recipe consumes nothing, sell an item first.</li>
                <li><strong>Resale:</strong> Selling refunds half the full catalog price, rounded down, also for crafted items.</li>
                <li><strong>Duplicates:</strong> You can buy the same item more than once. Each copy adds its bonuses. Movement from boots, vampirism, Daze, Slow, Pin and Harvest Cleave do not stack.</li>
                <li><strong>Boots:</strong> Only the highest boot movement bonus applies: Fleetstep Boots +2, other boots +1. Vision from each pair adds.</li>
                <li><strong>Vampirism:</strong> Only the highest vampirism applies. It works only against heroes and creeps.</li>
                <li><strong>Recovery:</strong> Item recovery happens at the start of the carrier's turn. Item ally heals happen at the start of the carrier's turn for each adjacent ally. Both work also after damage. HP cannot go above the maximum.</li>
                <li><strong>Control:</strong> Daze, Slow and Pin apply on each landed strike when you initiate combat with an eligible weapon. They work only against heroes and creeps, and never on retaliation or splash.</li>
            </ul>
        </>
    );
}
