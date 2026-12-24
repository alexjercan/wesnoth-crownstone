# Combat aura UI audit (#337-340)

> Historical record. This audit compares both aura catalogs before the hero and item rework.

Inspect Unit reports combat auras from sources visible to the viewing side at the inspected hex. It does not show source IDs, ranks, locations, hidden-source counts, or a full matchup total. Attack means initiating combat; retaliation means striking back; defense means being attacked. Values are modifiers before matchup-dependent caps and rounding.

| Effect | Effective value and scope |
| --- | --- |
| Leadership | Revised: +5% weapon damage per rank on attack and retaliation. Legacy: +5% plus +5% per rank, only on attack. Allied heroes and creeps, not the General. |
| Good Fortune | +5 percentage points (pp) hit chance per rank. Revised: attack and retaliation. Legacy: attack only. Same recipients as Leadership. Its bonus group caps at 90% without lowering an already higher chance. |
| Formation | +5 pp resistance per rank, all six types. Revised: defense only. Legacy: both roles, use the larger of Formation and Guard. Same recipients as Leadership. |
| Guard Aura, Rime Armor | Revised: each adds +5 pp per rank to blade, pierce, and impact resistance in both roles for adjacent allied heroes and creeps. They add together. |
| Beacon | Revised: +5 pp per rank to fire, cold, and arcane resistance on defense for adjacent allied heroes, not creeps. |
| Intercept | Revised: -5% incoming initiating weapon damage per rank for adjacent allied heroes and creeps; separate multiplier from Winter Dread or Frost Ward. |
| Winter Dread, Blinding Light | Enemy heroes and creeps. -5% weapon damage or -5 pp hit chance per rank; rank 5 gives -30% or -30 pp. Revised: attack and retaliation, radius 1 or 3 at rank 5. Legacy: attack only, radius 1 at ranks 1-2, 2 at ranks 3-4, 3 at rank 5. |
| Frost Ward | Legacy: -5% incoming initiating weapon damage per Sanctuary rank for adjacent allied heroes and creeps. On attack, the engine uses the larger of the attacker's Winter Dread and the defender's Frost Ward. |
| Sanctuary | Legacy: -5 pp opponent hit chance per rank for adjacent allied heroes and creeps, on attack and defense. Use the larger of Blinding Light and Sanctuary. Their hit chance floor is 20%. |

- Use the strongest source per field and combat role, not the sum of duplicate sources. Revised General aura radius is `max(1, Grand Rally rank)`; legacy radius is 1, or 3 with Grand Rally.
- Resistance adds from different ability IDs sum before the native cap. The Crownstone aura object's cap is 100%, or 80% for a legacy Shieldbearer. The engine can use a higher cap from another applicable resistance ability. The Inspect Unit resistance table evaluates native composition on a detached copy with visible-only aura adds. This also covers a visible enemy with a fogged allied source.
- Good Fortune shares its clamp with applicable Pinpoint Throw and Guiding Light bonuses on attack, and Guiding Light on retaliation. The 20% floor applies only when a Sanctuary or Blinding Light penalty is present. Woodcraft and shop specials can affect the final hit chance. Damage multipliers combine before native precision, rounding, time of day, and resistance. Inspect does not replace the matchup forecast.
- Frost Mend, Radiant Mend, legacy Restoration, Grand Rally and Reserve Orders temporary HP, Rescue Beacon, the Guiding Light mark, tower pulses, and fountain recovery are not persistent positional combat aura fields. Keep their turn, mark, or structure previews separate. Personal effects such as Heavy Footing, Aimed Shot, and Woodcraft are also out of scope.

## Selected source coverage

Select a visible allied aura source to see its coverage on visible terrain. Gold marks allied effects, purple marks hostile effects, and blue marks both. The tint shows range, not which occupants qualify or which source wins. It omits the source hex. Select another unit or clear selection to remove it. Only sustained combat auras are included. Grand Rally alone does not produce coverage in hero rework.

## Status and privacy

`lua/effect_status.lua` shows one framed icon per visible modifier below the health icons. Each tooltip uses the same line as Inspect Unit. No icon appears if only hidden sources apply. The HP tooltip for heroes and creeps directs players to the filtered resistance table.

The theme refreshes the aura overlays and the hero effect icons from the actual board in `report_clock`. A second, sorted layout pass can run against planned moves; `cp_aura_layout_guard` makes that pass reuse the icons from the actual board. Overlays are display entries, not WML items or replay actions. Fog and shroud clip each hex; the renderer disables coverage in full-map view.

The existing native weapon report, combat forecast, and real combat still use engine combat values. They can reflect hidden modifiers and are not visibility projections. Combat stores all-source values at `pre attack` and clears them at `attack end`; the new aura UI does not write or read that snapshot.

See the [GUI fixture](capture/aura-340.md) for coverage, movement, planning, and the live sidebar.

The smoke fixture checks a stronger Winter Dread source in fog and then under native concealment on an unfogged hex. The weaker visible source remains in the tooltip in both cases. It checks hidden Guard Aura in Inspect's resistance calculation and native resistance parity after revealing it. It then checks attack and retaliation damage against the real synced strikes while the stronger aura stays concealed. The existing suite also checks WFL field parity, snapshot behavior, and hit chance limits.

A Wesnoth 1.18.8 network smoke test used two clients and a local `wesnothd`. Both clients drafted and handed off their first turns. A fresh client played all 13 actions in the server replay without an out-of-sync error. This did not test networked aura combat, observer view changes, or resuming a saved match.
