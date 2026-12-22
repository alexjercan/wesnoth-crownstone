export const title = "Hit chance, criticals and splash";

export function Strikes() {
    return (
        <>
            <ul class="notes-list">
                <li><strong>Hit chance:</strong> 100% minus the defense of the target on its hex. Accuracy bonuses cannot raise it above 90%. Accuracy penalties cannot lower it below 20%.</li>
                <li><strong>Critical hit:</strong> each strike that hits can deal double damage, only against heroes and creeps. Skill and item chances add together, up to 100%. The forecast does not include the critical roll.</li>
                <li><strong>Splash and chain hits:</strong> Sweeping Spear, Chain Arrow, Fireburst, Aftershock and Javelin Fan hit other enemy heroes and creeps. They use the strike damage before the resistance of the first target, then the skill percentage, then the resistance of the new target. A positive result is at least 1. They never include critical damage. Creep-only item damage counts only for creep victims.</li>
                <li><strong>No chain reaction:</strong> splash does not trigger on-hit effects or Vampirism. Fireburst splash is the exception: it applies Ember Brand.</li>
            </ul>
        </>
    );
}
