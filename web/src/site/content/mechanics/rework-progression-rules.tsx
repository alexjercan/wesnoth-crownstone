import { Ref } from "../../components/ref.tsx";

export const title = "Levels and skill ranks";

export function ReworkProgressionRules() {
    return (
        <>
            <ul>
                <li>Draft a level-0 hero with its base weapon, zone of control and no perk. Earn one skill point at each level from 1 through 21. A level gives nothing else. See <Ref to="experience">Levels and XP</Ref>.</li>
                <li>Each hero has four branches with 4 ranks and one signature branch with 5 ranks. Regular ranks 3 and 4 need level 3 and 5 before the pick. Regular ranks unlock on the picks that take the hero to levels 1, 3, 5 and 7. Signature ranks unlock on the picks that take the hero to levels 5, 7, 9, 11 and 13. Each rank replaces the value of the previous rank. A level-21 hero has all 21 ranks.</li>
                <li>Every strike uses the full attack profile: item damage, skills, accuracy, critical hit chance and vampirism, also on extra strikes. Weapon bonuses apply on offense and retaliation. Splash skills, offensive accuracy bonuses and item control apply only when you initiate combat.</li>
                <li>Flat damage applies before percentage bonuses. A positive percentage bonus always adds at least 1. Splash starts from the non-critical strike damage before the primary target's resistance, then applies its percentage and each victim's resistance. Splash hits only heroes and creeps, never rolls a critical hit and never heals by vampirism.</li>
                <li>Critical chance from heroes and items adds, up to 100%. Each landed strike rolls once and a critical hit doubles the damage to the primary target.</li>
                <li>Statuses refresh on each landed hit. The strongest same-name status applies. Cleanse removes negative statuses, also at full HP. Temporary HP is lost first. Shield Lock and Reserve Orders add up and keep their own pools.</li>
                <li>Saved matches migrate on load. A removed skill keeps its rank in the skill that replaced it. A hero with skills that do not map gets its XP back and chooses again.</li>
            </ul>
        </>
    );
}
