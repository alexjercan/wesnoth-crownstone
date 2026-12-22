// Mechanics sections by id. Each section is a title and a body component.
import type { FunctionComponent } from "preact";
import { title as matchFlowTitle, MatchFlow } from "./match-flow.tsx";
import { title as turnOrderTitle, TurnOrder } from "./turn-order.tsx";
import { title as unitPanelTitle, UnitPanel } from "./unit-panel.tsx";
import { title as movementTitle, Movement } from "./movement.tsx";
import { title as respawnTitle, Respawn } from "./respawn.tsx";
import { title as damageTitle, Damage } from "./damage.tsx";
import { title as resistancesTitle, Resistances } from "./resistances.tsx";
import { title as strikesTitle, Strikes } from "./strikes.tsx";
import { title as controlTitle, Control } from "./control.tsx";
import { title as healthTitle, Health } from "./health.tsx";
import { title as itemMechanicsTitle, ItemMechanics } from "./item-mechanics.tsx";
import { title as openingGoldTitle, OpeningGold } from "./opening-gold.tsx";
import { title as experienceTitle, Experience } from "./experience.tsx";
import { title as bountiesTitle, Bounties } from "./bounties.tsx";
import { title as rulesTitle, Rules } from "./rules.tsx";
import { title as reworkProgressionRulesTitle, ReworkProgressionRules } from "./rework-progression-rules.tsx";
import { title as aurasTitle, Auras } from "./auras.tsx";
import { title as wavesTitle, Waves } from "./waves.tsx";
import { title as campsTitle, Camps } from "./camps.tsx";
import { title as crownstonePassTitle, CrownstonePass } from "./crownstone-pass.tsx";

export interface MechanicsSection {
    title: string;
    Body: FunctionComponent;
}

export const MECHANICS_SECTIONS: Record<string, MechanicsSection> = {
    "match-flow": { title: matchFlowTitle, Body: MatchFlow },
    "turn-order": { title: turnOrderTitle, Body: TurnOrder },
    "unit-panel": { title: unitPanelTitle, Body: UnitPanel },
    "movement": { title: movementTitle, Body: Movement },
    "respawn": { title: respawnTitle, Body: Respawn },
    "damage": { title: damageTitle, Body: Damage },
    "resistances": { title: resistancesTitle, Body: Resistances },
    "strikes": { title: strikesTitle, Body: Strikes },
    "control": { title: controlTitle, Body: Control },
    "health": { title: healthTitle, Body: Health },
    "item-mechanics": { title: itemMechanicsTitle, Body: ItemMechanics },
    "opening-gold": { title: openingGoldTitle, Body: OpeningGold },
    "experience": { title: experienceTitle, Body: Experience },
    "bounties": { title: bountiesTitle, Body: Bounties },
    "rules": { title: rulesTitle, Body: Rules },
    "rework-progression-rules": { title: reworkProgressionRulesTitle, Body: ReworkProgressionRules },
    "auras": { title: aurasTitle, Body: Auras },
    "waves": { title: wavesTitle, Body: Waves },
    "camps": { title: campsTitle, Body: Camps },
    "crownstone-pass": { title: crownstonePassTitle, Body: CrownstonePass },
};
