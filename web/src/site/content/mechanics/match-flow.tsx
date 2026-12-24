import { Ref } from "../../components/ref.tsx";

export const title = "Match flow";

export function MatchFlow() {
    return (
        <>
            <p>See the <Ref to="crownstone-pass">Crownstone Pass map</Ref> for the lanes, bases and camps. Draft a hero and shop on turn 1. Move and fight from turn 2. From turn 5, each army sends creeps down both lanes every five turns. Kill enemies for XP and gold. Each player also gets 1 gold per turn from turn 2. Use XP for skills and gold for items.</p>
            <p><strong>Destroy the enemy Crownstone to win.</strong> Structures are protected until the structure before them falls:</p>
            <ul class="notes-list">
                <li><strong>Outer tower:</strong> open to attack from the start. Its fall exposes the inner tower of that lane.</li>
                <li><strong>Inner tower:</strong> its fall exposes the barracks gate of that lane.</li>
                <li><strong>Barracks gate:</strong> its fall exposes the barracks of that lane.</li>
                <li><strong>Barracks:</strong> the first barracks to fall exposes both Crownstone Guard Towers. Each barracks that falls <Ref to="waves">upgrades your waves</Ref>.</li>
                <li><strong>Both guard towers:</strong> their fall exposes the Crownstone.</li>
            </ul>
            <p>Crownstone Lake has no outer towers or barracks gates. There, the inner tower is open to attack from the start. Its fall exposes the barracks of that lane and both guard towers. The barracks are optional.</p>
            <p>On both maps, the first tower of each lane takes <Ref to="damage">25% hero damage per strike through turn 7</Ref>. The usual guarded and exposed tower damage applies from turn 8.</p>
        </>
    );
}
