# Play Crownstone Pass

## Set up a game

Each player must install the same checkout as `wesnoth_moba` in their Wesnoth 1.18 add-ons directory. See the [quick start](../README.md).

1. Open Multiplayer and create **Crownstone Pass (up to 3v3)** with the **Crownstone Pass** era.
2. Leave the fixed **Crownstone Heroes** faction and its placeholder leader selected in the lobby.
3. Play 1v1, 2v2, or 3v3. Leave at least one player on each team and set unused hero slots to **Nobody**. Southwest uses slots 1, 3, and 5; northeast uses 2, 4, and 6. The scenario runs the army sides.

## Hero pool

Choose a hero in **Hero Selection** on turn 1. Use **Unit Description** to see a hero's portrait, profile, and resistances before you pick. A pick removes that hero from the pool for both teams. End your turn after picking. Movement, combat, and the shop open on turn 2. Each hero starts without traits and has one weapon.

| Hero | Weapon | Watch out for |
| --- | --- | --- |
| Vanguard | Spear | Impact |
| Archer | Bow | Blade |
| Pyromancer | Fireball | Cold |
| Shieldbearer | Mace | Fire |
| Duelist | Saber | Pierce |
| Rider | Mounted saber | Pierce |
| Javelineer | Javelin | Impact |
| General | Sword | Impact |
| Frostcaller | Frost | Fire |
| Lightkeeper | Light beam | Pierce |

## Match rules

To win, destroy the enemy **Crownstone**:

1. Destroy the outer tower, then the inner tower, on either lane. This exposes both Crownstone guard towers and that lane's barracks.
2. Destroy both Crownstone guard towers. The barracks and the other lane are optional.
3. Destroy the unarmed Crownstone.

Fog of war is on, and teammates share sight. You can always see your own base. Your towers reveal most of the lanes, including the fords. Scout the forest, its crossing, and the enemy base to see them.

- Both armies spawn a wave per lane starting on turn 5, then every five turns. Use turns 2 through 4 to position your hero. Creeps pursue visible enemy heroes and creeps within six hexes if they can approach within their lane corridor. They resume their march when the target is out of reach. A wave has three melee creeps and two archers. Northeast archers progress from zombie to skeleton to bone shooter; Southwest archers start as Woodsmen, the level-0 archers from Northern Rebirth.
- Destroying an enemy barracks upgrades your waves on that lane to level 1. Destroying both enemy barracks upgrades both lanes to level 2.
- Every fifth wave adds one melee creep of the next level. At level 2, the bonus creep is also level 2.
- A hero earns 5, 4, or 3 gold for an enemy creep kill at level 0, 1, or 2. A hero kill pays 20 gold, a tower pays 25, and a barracks pays 35. Kills by your army do not pay you.
- A fallen hero leaves a gray statue at their fountain spawn. The number shows how many turns remain. The hero returns with full health and keeps their experience. The delay grows with hero level and is capped at 10 turns.

## Recovery and tower auras

At the start of your turn, your hero recovers 1, 2, 3, 5, then at most 8 HP for consecutive turns without taking damage. Taking damage resets the streak. Within two hexes of your fountain, recover 10 HP instead, even after taking damage. This replaces normal hero rest healing; healing from unit abilities still applies.

| Tower | Aura | Damage |
| --- | --- | ---: |
| Outer | Tower Aura 1 | 12 HP |
| Inner lane | Tower Aura 2 | 24 HP |
| Crownstone guard | Tower Aura 3 | 36 HP |

At the start of the tower army's turn, towers damage enemy heroes and creeps within three hexes. Only the strongest applicable aura counts. A tower restores 2 of its own HP if it took no damage since its army's previous turn began. It does not heal other units. Healing plays the standard Wesnoth animation and shows a green `+HP` number. Southwest damage flashes orange with flames; Northeast damage flashes green like poison. The number shows HP lost. Neither effect applies a lingering status. Protected towers still use their auras, but no tower attacks or retaliates in combat.

Select a tower or barracks and hover over its ability in the unit panel for the rules. Select a hero or creep to see status icons for nearby visible tower effects. A red bolt warns of incoming tower damage, and a blue drop shows fountain healing.

The invulnerable fountain and its two spires mark the plaza. Inspect the fountain and hover over **Fountain Aura** in the unit panel for its healing and shop rules. The mint outline marks the two-hex fountain area. Inside it, your hero recovers 10 HP per turn and can right-click any hex in the area to select **Fountain Shop**. The shop shows a placeholder message. Items are not implemented yet.
