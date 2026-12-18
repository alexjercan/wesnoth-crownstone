# Play Crownstone Pass

## Set up a game

Each player must install the same checkout as `wesnoth_moba` in their Wesnoth 1.18 add-ons directory. See the [quick start](../README.md).

1. Open Multiplayer and create **Crownstone Pass (up to 3v3)** with the **Crownstone Pass** era.
2. Open each player's faction and leader picker. The **Crownstone Heroes** faction is fixed. Choose a hero in the **Leader** field.
3. Play 1v1, 2v2, or 3v3. Leave at least one player on each team and set unused hero slots to **Empty**. Southwest uses slots 1, 3, and 5; northeast uses 2, 4, and 6. The scenario runs the army sides.

## Hero pool

| Hero | Role |
| --- | --- |
| Vanguard | Melee spear fighter |
| Archer | Bow and sword hybrid |
| Pyromancer | Ranged fire with a backup staff |
| Shieldbearer | Slow melee fighter with high HP |
| Duelist | Fast melee fighter who ignores zones of control |
| Rider | Mounted melee scout |
| Javelineer | Spear and javelin hybrid |
| Arbalist | Heavy ranged strikes with a backup sword |
| Frostcaller | Ranged-only cold damage |
| Mender | Healing support with arcane ranged damage |

## Match rules

To win, destroy the enemy **Crownstone**:

1. Destroy the outer tower, then the inner tower, on either lane. This exposes both Crownstone guard towers and that lane's barracks.
2. Destroy both Crownstone guard towers. The barracks and the other lane are optional.
3. Destroy the Crownstone. It retaliates in both melee and ranged combat.

Fog of war is on, and teammates share sight. You can always see your own base. Your towers reveal most of the lanes, including the fords. Scout the forest, its crossing, and the enemy base to see them.

- Both armies spawn a wave per lane on turns 1, 6, 11, and every five turns after that. A wave has three melee creeps and two archers. Northeast archers progress from zombie to skeleton to bone shooter; southwest archers start as poachers.
- Destroying an enemy barracks upgrades your waves on that lane to level 1. Destroying both enemy barracks upgrades both lanes to level 2.
- Every fifth wave adds one melee creep of the next level. At level 2, the bonus creep is also level 2.
- A hero earns 5, 4, or 3 gold for an enemy creep kill at level 0, 1, or 2. A hero kill pays 20 gold, a tower pays 25, and a barracks pays 35. Kills by your army do not pay you.
- A fallen hero leaves a gray statue at their fountain spawn. The number shows how many turns remain. The hero returns with full health and keeps their experience. The delay grows with hero level and is capped at 10 turns.

## Recovery and tower auras

At the start of your turn, your hero recovers 2 HP on open ground, 4 HP within three hexes of an allied tower, or 8 HP within two hexes of your fountain. Use the highest amount, not the sum. Normal Wesnoth rest and unit healing still apply.

Towers also heal allied creeps for 4 HP and deal 8 damage to each enemy hero or creep within three hexes at the start of that unit's turn. A unit takes at most one tower pulse per turn, even in an overlap. All towers use this aura, even while protected. They do not attack or retaliate in combat.

With your hero in your fountain area, right-click there and select **Fountain Shop**. The shop shows a placeholder message. Items are not implemented yet.
