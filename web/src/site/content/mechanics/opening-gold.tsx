import { Ref } from "../../components/ref.tsx";

export const title = "Gold and shopping";

export function OpeningGold() {
    return (
        <>
            <span id="price-targets"></span>
            <p>Each player starts with <strong>30 gold</strong>. From turn 2, each player gets <strong>1 gold</strong> at the start of their turn, also while their hero waits to return. By turn 20 this gives 19 gold. All other income comes from <Ref to="bounties">killing blows</Ref> and the hero assist pool. Creep and structure kills by your army pay nothing. Death costs no gold.</p>
            <p>Shop at your own fountain, within 2 hexes, on your turn. You can also shop on turn 1 after the draft. A hero has 3 item slots. An upgrade credits the full price of the ingredients you own. A sale returns half the full price, rounded down. See the <Ref to="rules">purchase and resale rules</Ref> and the <Ref to="summary-table">item price table</Ref>.</p>
        </>
    );
}
