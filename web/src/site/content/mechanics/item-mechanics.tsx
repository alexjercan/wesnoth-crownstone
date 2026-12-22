import { Ref } from "../../components/ref.tsx";

export const title = "Item effects and combat forecast";

export function ItemMechanics() {
    return (
        <>
            <div class="cards" style="margin-top: .9rem;">
                <article class="card attack">
                    <h4>Flat damage and percentage bonuses</h4>
                    <p>Item damage adds to the weapon before percentage bonuses such as Leadership, Charge or Shock. A 10 &times; 2 physical weapon becomes 12 &times; 2 with <Ref to="blade">Blade</Ref> or 11 &times; 3 with <Ref to="twinfang-blade">Twinfang Blade</Ref>, before resistance. A positive percentage bonus always adds at least 1.</p>
                </article>
                <article class="card attack">
                    <h4>Farm bows</h4>
                    <p>With 10 weapon damage, <Ref to="slayer-bow">Slayer Bow</Ref> gives 15 against creeps and 10 against heroes and structures. <Ref to="harvest-bow">Harvest Cleave</Ref> hits up to two creeps next to both you and the target for 50% of the creep damage, only when you attack a creep. <Ref to="bounty-bow">Bounty Bow</Ref> pays 6/4/2 gold for tier 0/1/2 creep kills instead of 5/3/1.</p>
                </article>
                <article class="card support">
                    <h4>Control effects</h4>
                    <p><Ref to="breaker-blade">Daze</Ref> stops the target from initiating combat on its next turn. <Ref to="frostbite-staff">Slow</Ref> halves movement and weapon damage. <Ref to="snare-staff">Pin</Ref> limits the target to 1 movement point, including refunds. Different control effects can be active at the same time.</p>
                </article>
                <article class="card tank">
                    <h4>Forecast</h4>
                    <p>The combat forecast includes flat damage, extra strikes, resistance, HP, creep damage and vampirism. Critical hits are random per strike and do not show in the forecast. Daze, Slow and Pin change the next turn, not the current combat.</p>
                </article>
            </div>
        </>
    );
}
