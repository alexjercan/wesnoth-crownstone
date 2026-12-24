# Play Crownstone Pass

## Set up a game

Each player must install the same checkout as `wesnoth-crownstone` in their Wesnoth 1.18 add-ons directory. See the [quick start](../README.md).

1. Open Multiplayer and select **Crownstone Pass (up to 3v3)** or **Crownstone Lake (up to 3v3)** with the **Crownstone Pass** era.
2. Leave the fixed **Crownstone Heroes** faction and its placeholder leader selected in the lobby.
3. Play 1v1, 2v2, or 3v3. Leave at least one player on each team and set unused hero slots to **Nobody**. Southwest uses slots 1, 3, and 5; northeast uses 2, 4, and 6. The scenario runs the army sides.

Standard matches use the hero catalog and the 41-item shop on the [player website](website.md). Older saves and replays have no guarantees.

## Crownstone Lake

Crownstone Lake is a 40 x 16 multiplayer map. The living west and dark east meet at the center. Two roads run around the lake. A wooden bridge on each bank connects the lanes across a marshy inlet. Woods and rocky outcrops flank the roads. Impassable cliffs shield the raised bases from the lake. Each C-shaped cliff opens toward its own fountain. The Crownstone sits in the pocket behind the cliff, with both guards close together on the base side. Enter the base by going around either end of the cliff.

Each team has one exposed tier-2 tower and one protected barracks per lane on the low ground. The two protected base guards, fountain, and Crownstone sit behind the cliffs. Destroy either lane tower to expose both guards and that lane's barracks. Destroy both guards to expose the Crownstone. Barracks are optional.

## Run a private 1v1 test

The 25 x 15 test map places bases at the west and east ends. Two creep lanes flank the central dueling area. New compact matches use the same hero catalog and upgrade branches as standard matches.

From the repository root, run:

```fish
nix develop --command python3 scripts/dev_1v1.py
```

This opens the test match directly, with both sides controlled on the same computer. It uses a temporary Wesnoth profile and removes that profile when Wesnoth exits, including any saves made there. The private test scenario does not appear in Create Game and does not load in the normal add-on.

After you pick a hero, right-click your live hero during your turn and select **Grant XP for Next Level**. Select an upgrade and click **Choose Upgrade**. Repeat to test more levels.

Each use adds only the XP needed for one level and keeps any excess XP. The standard upgrade dialog requires a choice once it opens. The shortcut is not available on either public map.

## Hero pool

Choose a hero in **Hero Selection** on turn 1. The preview shows the hero's role. Open **Unit Description** for the hero's profile, resistances, and upgrade ranks. A pick removes that hero from the pool for both teams. After picking, you can shop before ending your turn. Movement and combat start on turn 2. Each hero starts at level 0 with one weapon, zone of control, and no perk. Each hero has four branches with 4 ranks and one signature branch with 5 ranks. That is 21 ranks for 21 levels, so a level-21 hero has every rank. Regular ranks unlock on picks 1, 3, 5 and 7. Signature ranks unlock on picks 5, 7, 9, 11 and 13.

| Hero | Weapon | Watch out for |
| --- | --- | --- |
| Vanguard | Spear | Impact |
| Archer | Bow | Blade |
| Pyromancer | Fireball | Cold |
| Shieldbearer | Mace | Fire |
| Duelist | Saber | Pierce |
| Rider | Lance | Pierce |
| Javelineer | Javelin | Impact |
| General | Sword | Impact |
| Frostcaller | Frost | Fire |
| Lightkeeper | Light beam | Pierce |

## Hero upgrades

All creeps are level 0. Killing one gives your hero 4 XP. A Gryphon from a neutral camp gives 8 XP. Combat against a creep gives 0 XP if it survives.

A blue `+XP` appears over your hero when they earn experience. When you have enough XP, **Choose a Level Upgrade** opens automatically. Choose an upgrade to continue. The right-hand unit panel shows your level and XP.

The first upgrade costs 10 XP, the second 12, and each later upgrade costs 2 XP more. You keep leftover XP. Each choice adds one level, from 0 up to 21. A level gives one upgrade and nothing else. A hero kill pays 8 XP at levels 0-9, 16 XP at levels 10-19, and 24 XP at levels 20-21. Each rank replaces the value of the previous rank. Upgrades appear as ranked traits and stay with the hero after respawn. A rank unlocks on the pick that takes you to its level: regular ranks at levels 1, 3, 5 and 7, signature ranks at levels 5, 7, 9, 11 and 13.

An orange glow and an **Ember Brand** icon mark units that will take Ember Brand damage. Hover over the icon to see the remaining ticks. A critical hit shows **Critical!** and the extra damage, and leaves a temporary stain on human targets. Sweeping Spear, Chain Arrow, and Javelin Fan show where their extra hits land.

The [player website](website.md) has the heroes with rank demos, the items, and the mechanics.

## Match rules

To win, destroy the enemy **Crownstone**:

1. On either lane, destroy the outer tower, then the inner tower, then the barracks gate. This exposes that lane's barracks.
2. Destroy that barracks. The first barracks to fall exposes both Crownstone guard towers.
3. Destroy both Crownstone guard towers. The other lane is optional.
4. Destroy the unarmed Crownstone.

The barracks and guards stand in the base, on a raised court above a cliff. A ramp climbs from each lane road to a gate on the court edge, and the barracks stands just behind the gate. A dirt track enters the court from the jungle. The two guards stand next to the Crownstone, deep in the corner. The fountain stands behind them in the corner. On Crownstone Lake, the rules are different. See [Crownstone Lake](#crownstone-lake).

Fog of war is on, and teammates share sight. You always see your own base. On your team's turn, standing enemy towers, barracks, and the Crownstone are visible through fog, without revealing the hexes around them; during enemy turns they stay hidden unless scouted. A tower sees 4 hexes around it, one hex past its aura. Scout the lanes between your towers, the fords, the forest, and the enemy base to see them.

The six-turn day/night cycle starts at dawn. Lightkeeper deals 25% more damage in the morning and afternoon and 25% less at night. Frostcaller has the opposite bonuses. Dawn and dusk give neither hero a bonus. Other heroes are neutral. During First and Second Watch, heroes, creeps, and towers lose 2 vision, to a minimum of 1. Allied base sight stays active. Dawn restores full vision, including upgrade bonuses. The different map tints do not change these rules.

- Both armies spawn a wave per lane starting on turn 5, then every five turns. Use turns 2 through 4 to position your hero. Creeps pursue visible enemy heroes and creeps within six hexes if they can approach within their lane corridor. They resume their march when the target is out of reach. A wave has three melee creeps and two archers. Northeast archers progress from zombie to skeleton to bone shooter; Southwest archers start as Woodsmen, the level-0 archers from Northern Rebirth.
- Destroying an enemy barracks upgrades your waves on that lane to tier 1. Destroying both enemy barracks upgrades both lanes to tier 2.
- Every fifth wave adds one melee creep of the next tier, up to tier 2.
- Creep weapons deal 25% of normal damage per strike against heroes. The attack forecast includes this modifier.
- Each player starts with 30 gold and gets 1 gold at the start of their turn from turn 2.
- A hero earns 5, 3, or 1 gold for an enemy creep kill at tier 0, 1, or 2. An enemy hero kill pays 4 gold x (level of the defeated hero + 1): 4 gold at level 0 and 88 at level 21. Any tower pays 25 gold, and a barracks pays 35. The Crownstone ends the match without paying gold. Creep and structure kills by your army do not pay you.
- A hero kill of an enemy hero also pays an assist pool to the allied heroes that helped: 40% of the kill gold and 50% of the kill XP, shared evenly. The killer keeps the full reward. If a tower or lane creep of your team kills the enemy hero, the heroes that helped share the same pool. Creep and structure kills pay only the killer.
- Crownstone Pass has 8 neutral camps in the forest, 4 on each side of the river. Goblins, bats, and wolves are easy camps. Gryphons are the hard camp. All camps are on the map from match start. Camp creeps do not move. They attack the enemies next to them on their turn. They deal full damage to heroes. Lane creeps and towers ignore them.
- A hero kill of a camp creep pays 2 gold for a Goblin or Bat, 3 for a Wolf, and 8 for a Gryphon. It counts as a creep last hit. The killer gets all the gold and XP.
- At the start of their turn, camp creeps recover to full HP if no enemy is within 2 hexes of the camp. Empty camps return on turns 10, 20, 30, and so on. A camp with a unit on one of its hexes waits for the next of these turns. Crownstone Lake has no camps.
- A fallen hero leaves a gray statue at their fountain spawn. The number shows how many turns remain. The hero returns with full health and keeps their experience. The delay grows with hero level, from 1 to 6 rounds.

## Team scoreboard

After you pick a hero, right-click a map hex and select **Team Scoreboard**. The table shows your team's hero levels, kills, deaths, assists, creep last hits, gold earned, hero damage, damage taken, and healing done. It includes a team total. If your towers or lane creeps killed enemy heroes, a **Towers and creeps** row shows those kills, and the team total includes them. It does not show enemy rows and is not available to observers. Reopen it for the latest totals. You can also assign **Team Scoreboard** a key in Wesnoth's hotkey settings.

After a Crownstone falls, **Match Result** shows the winner, final turn, hero kill score with team kills, and the final rows and totals for both teams. Highlights show the leaders for kills, assists, and creep last hits. Ties go to the lowest side number. A stat with no positive score has no highlight.

A hero earns a kill or creep last hit only for dealing the lethal damage. An enemy hero killed by a tower or lane creep counts as one kill for the team, and no hero gets a personal kill. Other heroes on the killer's team earn an assist if they damaged that enemy hero, or supported a hero that did, in the last full round. A hero killed by a neutral creep or without a source counts as a death only. Totals stay with the side through respawn. See [match statistics](match-stats.md) for cumulative gold, damage, and healing rules.

## Kill announcements

Each hero death and each destroyed tower or barracks adds one short chat line with the turn, the hero names, the gold paid to the killer, and any titles. For example: `T13 Duelist killed General +36 gold · Double Kill`. A tower or lane creep kill names the team: `T13 Northeast tower killed General`. It has no titles and no banner. A hero that dies to a neutral creep gets a `Denied` line. A hero that dies without a source gets a line such as `General died`. A structure that creeps destroy says `destroyed by creeps`.

A banner in the middle of the map shows the big moments. It does not stop play:

- **First Blood:** the first hero kill of the match.
- **Double Kill** and **Triple Kill:** one hero kills enemy heroes in the same turn or in consecutive turns. A turn without a kill or the hero's death ends the chain.
- **Streaks:** 3 is on a Killing Spree, 4 is Dominating, 5 is on a Mega Kill, 6 is Unstoppable, 7 is Wicked Sick, 8 is on a Monster Kill, 9 is Godlike, and 10 is Beyond Godlike. Every later kill repeats Beyond Godlike. Every death resets the streak.

The banner names the player and the hero, for example `alex's Duelist is Dominating`. AI sides show only the hero.

One kill can earn more than one title. Each title gets its own banner, one after the other, in this order: First Blood, then the streak, then the multi kill. For example: `Duelist is Unstoppable`, then `Duelist got a Double Kill`. A banner stays for about 2 seconds, or 3.5 seconds when its voice clip plays. Titles from kills that come close together wait in the same queue.

The banner can also play a voice clip. The add-on does not include any clips. To add your own, put them in `sounds/announcer/` inside the add-on directory. Use these names, as `.ogg` or `.wav`: `first_blood`, `double_kill`, `triple_kill`, `killing_spree`, `dominating`, `mega_kill`, `unstoppable`, `wicked_sick`, `monster_kill`, `godlike`, `beyond_godlike`. Each banner plays its own clip when it appears, so clips do not overlap if they are shorter than 3.5 seconds. If a clip is missing, that banner is silent, and the other banners still play theirs. Git ignores the folder, and releases do not include it.

Right-click the map and choose **Match Log** to see every event of the match, newest first, with the turn and the gold.

## Respawn, recovery, and tower auras

Your hero respawns at your base after 1 round plus 1 more for every 4 levels. At levels 0, 4, 8, 12, 16, and 20, the delay is 1, 2, 3, 4, 5, and 6 rounds, respectively.

From turn 2, at the start of your turn, your hero recovers 1, 2, 3, 5, then 8 HP per turn. Damage from a hero, including Ember Brand and splash, from a tower, or from a neutral camp creep skips one recovery and restarts the sequence at 1 HP. Lane creep damage and misses neither skip recovery nor reset it. Poison suspends passive recovery without resetting the sequence. Within two hexes of your fountain, recover 10 more HP, even after taking damage. Item recovery also applies after damage. Your own HP regeneration adds together in one heal, capped at maximum HP. Allied healers heal and cleanse the heroes and creeps next to them at the start of the healer's turn. Standing still restores no HP.

| Tower | Aura | Damage |
| --- | --- | ---: |
| Outer | Tower Aura 1 | 8 HP |
| Inner lane | Tower Aura 2 | 16 HP |
| Barracks gate (Crownstone Pass) | Tower Aura 2 | 16 HP |
| Crownstone guard | Tower Aura 3 | 24 HP |

At the start of the tower army's turn, each tower splits its damage evenly among the enemy heroes and creeps within three hexes. The closest targets take any remainder. A target in range of several towers takes only its largest share. A tower is guarded while a hero or lane creep of its team is on the map within three hexes of it. Heroes deal 25% damage against a guarded tower, rounded down per strike, and full damage against an exposed tower. Through turn 7, the first tower of each lane (the Outer Tower on Crownstone Pass, the Inner Tower on Crownstone Lake) takes 25% hero damage even with no defender nearby. The two reductions do not stack. From turn 8, the usual rule applies. Creeps always deal 25% damage against towers. The unit panel lists these rules as **Siege Guard** on towers, **Opening Guard** on the first towers through turn 7, and **Glancing Blows** on lane creeps. Siege Guard does not show whether the tower is guarded now. Barracks and the Crownstone take full damage. Critical hits and vampirism do not work against towers, barracks, or the Crownstone. At the start of its army's turn, a tower, barracks, or Crownstone recovers 2 HP if it took no damage since its army's previous turn began. Healing plays the standard Wesnoth animation and shows a green `+HP` number. Southwest damage flashes orange with flames; Northeast damage flashes green like poison. The number shows HP lost. Neither effect applies a lingering status. Protected towers still use their auras, but no tower attacks or retaliates in combat.

Select a tower or barracks and hover over its ability in the unit panel for the rules. Select a hero or creep to see its health icons at the top right of the unit panel. Hover over the heart to see the HP it recovers at the start of its turn and each source. Other icons show Ember Brand, a visible enemy tower in range (red bolt, with the most damage the unit can take from it), and temporary HP. Below them, one icon shows each effect from heroes, such as Leadership, Slow, or Pin. A green frame helps the unit and a red frame harms it. Hover over an icon to see its value and source. Use **Inspect Unit** for all details.

## Fountain Shop

The invulnerable fountain and its two spires mark the plaza. The mint outline marks the two-hex fountain area. After drafting on turn 1, right-click your spawn hex to open **Fountain Shop**. On later turns, keep your hero inside the outline and right-click a hex in the area. The shop shows your gold, three inventory slots, and 41 items.

Select an item to see its price and the ingredients it will consume. The shop subtracts the full price of each matching direct ingredient you own. Select **Buy** to pay the difference and consume those ingredients. The item uses the first consumed slot, or the first empty slot if it consumes nothing. A full inventory allows a purchase only if it consumes an ingredient. Purchases and sales update your gold and inventory immediately. Select **Close** when you finish shopping. Items stay with you after respawn.

For example, start with Wooden Shield (20 gold), Iron Rivet (10 gold), and Iron Orb (10 gold). Their full prices count toward Bulwark Shield (52 gold), so you pay the 12 gold fee and free two slots. Crownbreaker credits Breaker Blade and Duelist's Edge, not the Blade used to make them.

Sell items only at your own Fountain Shop, under the same conditions as buying. Each occupied slot shows a **Sell** button with its payout. Select the button for the slot you want to empty. The sale is immediate, with no confirmation. You get half the full catalog price, rounded down, even if you used ingredient credit when buying the item. Other slots stay in place. To sell a duplicate, select the slot for that copy.

Each copy takes one slot. Each copy adds its bonuses, such as damage, strikes, critical chance, HP, resistance, vision, recovery, healing and creep gold. Only the highest movement bonus from boots and the highest vampirism apply. Daze, Slow, Pin and Harvest Cleave do not stack. Physical sword bonuses apply only to blade, pierce, and impact weapons. Staff bonuses apply only to fire, cold, and arcane weapons. Bow damage applies only against creeps. Item resistance does not reduce tower aura damage.

The attack forecast includes item changes to damage, strikes, resistances, creep damage, Vampirism, and native Slow. It does not roll critical hits or show next-turn control effects. Daze stops the target from initiating combat on its next turn. Pin limits its next turn to 1 movement point, including refunds. Daze, Slow, and Pin apply only when you initiate combat.

Equipped items appear in the bottom icon row of the unit panel, not on the map. Hover over an icon to read its name and effects.

Right-click a visible unit, including an opponent, and select **Inspect Unit**. The top row shows its current stats and its terrain defense on its hex. Below it are three columns:

- Attacks, recovery and active effects. The attack lines show damage and strikes before target effects; use the attack forecast for a specific target. Recovery on its hex shows only for your heroes and allied heroes.
- Terrain defense: its current defense on each common terrain, with skills such as Evasion included. `--` means that it cannot enter the terrain.
- Combat resistances when attacking and defending.

For a hero, the bottom rows show its learned skills and its three equipment slots. Hover over a card for the full text. This does not change the match.
