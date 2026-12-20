# Hero AI

A Computer Player can control any hero slot. It plays a simple lane game. It buys items, takes upgrades, last-hits creeps, pushes towers, and goes home to heal or shop.

## Files

- [`lua/hero_ai.lua`](../lua/hero_ai.lua): the candidate action that moves and attacks. `CP_PLAYER` in `scenarios/Crownstone_Pass.cfg` loads it.
- [`lua/hero_ai_plan.lua`](../lua/hero_ai_plan.lua): build orders, item lists, and the synced parts.
- [`tests/hero_ai_match.lua`](../tests/hero_ai_match.lua): the 3v3 AI-vs-AI check.

## Draft and lanes

Each hero has a role: Vanguard and Shieldbearer are tanks. Archer, Pyromancer, Duelist, Rider, and Javelineer are carries. General, Frostcaller, and Lightkeeper are supports.

The first AI pick of a team chooses a team composition by weight. Later AI picks on that team fill the roles it still needs. If a human teammate's pick does not fit, the AI chooses a new composition that fits. If no hero of a needed role is left, it takes another missing role, then any hero.

| Team size | Compositions (weight) |
|---|---|
| 1 | carry (8), tank (1), support (1) |
| 2 | carry + carry (5), carry + support (3), tank + carry (2) |
| 3 | tank + carry + support (14), tank + carry + carry (3), carry + carry + support (3) |

With three heroes, the tank takes the south lane alone and the other two share the north lane. Without a tank, the last carry goes south alone. Smaller teams put one hero in each lane.

## Upgrades and items

Each hero has a fixed order of 20 upgrade picks and a fixed item list. Both follow the Guides in [Game Design](game-design.html). `choose_upgrade` takes the earliest unbought pick. At turn start, in `cp_refresh`, the hero buys the next list items it can afford while it stands at its fountain. It skips an item when no slot is free.

## Turn decisions

Each action, the hero takes the first rule that applies:

1. Stay at the fountain until HP is 90%, if it came to heal or shop.
2. Retreat when HP is below 40%. Above 25% HP, it rests near its outermost tower until HP is 80%. Below 25% HP, it walks to the fountain.
3. Step off a hex where the visible enemies could kill it this turn.
4. Attack. The order is last hits (kill chance at least 50%), kills on enemy heroes, structures, enemy heroes, then other creeps. It rejects attacks that leave it below 30% HP or with more than a 10% death chance.
5. Chase an enemy hero at 40% HP or less.
6. When idle, go to the fountain. It goes to shop if it can afford the next item, or to heal if HP is below 60%. With 30 spare gold it goes shopping before rules 4 and 5, except for last hits and hero kills.
7. Follow the front allied creep in its lane. With no allied creeps, walk to the nearest enemy creep in its lane outside tower range. Otherwise wait at its outermost tower.

Creep weapons deal a quarter of their damage to heroes, and the AI counts creep danger the same way. Plain moves never end inside an enemy tower aura. An attack can end inside one only if the expected HP after the pulse and the visible enemy heroes stays at 30% or more.

## Limits

- It sees only units outside fog. Hidden heroes can still deal large hits.
- It does not plan around day and night, ganks, or ability timing.
- The retreat or shop trip is stored in the hero variable `cp_ai_return` through the synced command `cp_hero_ai_return`, because AI evaluation must not change game state.
- When a Computer Player takes a slot, Wesnoth adds the stock RCA stage. `cp_refresh` removes it so that only the hero action moves the hero.
- Tests that script the economy or the heroes set `cp_hero_ai_off=yes` in a prestart event. Then AI slots draft the first free hero, and the stock RCA AI plays them as before.
