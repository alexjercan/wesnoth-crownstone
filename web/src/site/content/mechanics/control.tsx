export const title = "Temporary HP, Ember Brand and control";

export function Control() {
    return (
        <>
            <div class="scroll" tabIndex={0} role="region" aria-labelledby="control-caption">
                <table>
                    <caption id="control-caption">Effects on heroes and creeps</caption>
                    <thead>
                        <tr>
                            <th scope="col">Effect</th>
                            <th scope="col">What it does</th>
                            <th scope="col">End</th>
                        </tr>
                    </thead>
                    <tbody>
                        <tr>
                            <th scope="row">Temporary HP</th>
                            <td>Damage uses these HP first. Shield Lock and Reserve Orders add up. Damage uses Reserve Orders first, then Shield Lock.</td>
                            <td>At the next turn of the side that gave it. The end never leaves a living hero below 1 HP.</td>
                        </tr>
                        <tr>
                            <th scope="row">Ember Brand</th>
                            <td>Deals fire damage at the start of the target's turn. Fire resistance at the time of the tick reduces it. It stops safe recovery and can kill. A new hit restarts the duration.</td>
                            <td>After its last tick, or a cleanse.</td>
                        </tr>
                        <tr>
                            <th scope="row">Slow</th>
                            <td>Halves damage and movement.</td>
                            <td>After the next turn of the target.</td>
                        </tr>
                        <tr>
                            <th scope="row">Pin</th>
                            <td>Limits the next turn of the target to 1 MP.</td>
                            <td>After that turn.</td>
                        </tr>
                        <tr>
                            <th scope="row">Daze</th>
                            <td>The target cannot initiate combat on its next turn. It can still move and retaliate. Does not stack.</td>
                            <td>After that turn.</td>
                        </tr>
                        <tr>
                            <th scope="row">Searing Heat</th>
                            <td>The target loses magical resistance after the combat. Does not stack: the strongest mark applies.</td>
                            <td>After the next turn of the target.</td>
                        </tr>
                        <tr>
                            <th scope="row">Cleanse</th>
                            <td>Mend rank 4 and Mender's Staff remove Ember Brand, poison, Slow, Pin, Daze, Frozen Crossing, Searing Heat, Cold Snap and Guiding Light marks from adjacent allied heroes and creeps at the start of the healer's turn, even at full HP.</td>
                            <td>-</td>
                        </tr>
                    </tbody>
                </table>
            </div>
            <p>Different control effects can apply together.</p>
        </>
    );
}
