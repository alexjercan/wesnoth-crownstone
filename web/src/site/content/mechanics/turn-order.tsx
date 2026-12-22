export const title = "Turn order";

export function TurnOrder() {
    return (
        <>
            <p>These steps run at the start of each side's turn, in this order:</p>
            <ol>
                <li>Temporary HP and control effects end or start. General skills give new temporary HP.</li>
                <li>This side's healers with Mender's Staff or Mend rank 4 cleanse the adjacent allied heroes and creeps of every side.</li>
                <li>Ember Brand deals damage to this side's heroes and creeps.</li>
                <li>This side's healers heal the adjacent allied heroes and creeps of every side. This side's heroes get their own regen and the fountain heal. On an army's turn, its structures recover, then its tower auras deal damage.</li>
                <li>On an army's turn, a new wave appears. On a player's turn, a fallen hero returns if its delay is over.</li>
                <li>Skill upgrades open if the hero has enough XP.</li>
                <li>Blessed March adds its moves. Then Pin, Frozen Crossing and similar effects set the movement points.</li>
            </ol>
            <p>Without a cleanse, Ember Brand ticks before regen. A branded hero can die before the heal, and its safe recovery restarts. A healer whose turn comes before the branded unit's turn removes Ember Brand before it ticks. Then Ember Brand deals no damage and does not reset safe recovery.</p>
        </>
    );
}
