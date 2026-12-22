export const title = "Movement, sight and day/night";

export function Movement() {
    return (
        <>
            <ul class="notes-list">
                <li><strong>Zone of control:</strong> heroes stop enemy movement in adjacent hexes at every level, also at level 0. A hero with Skirmisher ignores this.</li>
                <li><strong>Fog:</strong> teammates share sight. You always see your own base. Your towers see 4 hexes around them. On your team's turn, standing enemy towers, barracks and the Crownstone are visible through fog, without revealing the hexes around them. Effects do not show hidden enemies.</li>
                <li><strong>Day and night:</strong> a cycle has six turns: dawn, morning, afternoon, dusk, first watch, second watch. Lightkeeper deals 25% more damage in the morning and afternoon and 25% less in both watches. Frostcaller has the opposite. Other heroes do not change.</li>
                <li><strong>Night sight:</strong> heroes, creeps and towers lose 2 vision in both watches, to a minimum of 1.</li>
            </ul>
        </>
    );
}
