import { BaseStatsTable } from "../../components/base-stats.tsx";

export const title = "Resistances";

export function Resistances() {
    return (
        <>
            <p><strong>Physical</strong> damage is blade, pierce and impact. <strong>Magical</strong> damage is fire, cold and arcane.</p>
            <ul class="notes-list">
                <li>A positive resistance reduces damage. A negative resistance increases it. +20% means 20% less damage. -20% means 20% more damage.</li>
                <li>Resistance bonuses from skills, items and auras add together as percentage points. A hero with -15% impact and an item with +8% physical has -7% impact. Hero auras cannot raise resistance above 100%.</li>
                <li>Resistance reduces strikes, splash, Cold Snap (cold) and Ember Brand (fire).</li>
                <li>Resistance does not reduce tower auras.</li>
            </ul>
            <BaseStatsTable />
            <p>Terrain defense: the Duelist has 40% defense on flat and 30% on all other terrain. The Rider uses the mounted movement type. The other heroes use smallfoot. Forest costs the Archer 1 move per hex.</p>
        </>
    );
}
