# Hero AI

A Computer Player can control any hero slot. It plays a lane game. It picks a build guide for the matchup, buys items, takes upgrades, last-hits creeps, pushes towers, defends lanes and the base, and goes home to heal or shop.

## Files

- [`lua/hero_ai.lua`](../lua/hero_ai.lua): the candidate action that moves and attacks. `CP_PLAYER` in `scenarios/Crownstone_Pass.cfg` loads it.
- [`data/hero-guides.json`](../data/hero-guides.json): the build guides, conditions and decision trees. The website and the AI both read it.
- [`scripts/generate_hero_guides.py`](../scripts/generate_hero_guides.py): checks the guides and writes [`lua/hero_guides.lua`](../lua/hero_guides.lua). The website reads the guides from `data/hero-guides.json`. Run it after each change to the JSON file. `npm --prefix web test` fails when the outputs are stale.
- [`lua/hero_ai_state.lua`](../lua/hero_ai_state.lua): reads the game-state features. It only reads state.
- [`lua/hero_ai_plan.lua`](../lua/hero_ai_plan.lua): draft, lanes, guide pick, lane decisions, shopping and the synced parts.
- [`scripts/collect_ai_matches.py`](../scripts/collect_ai_matches.py) and [`scripts/train_ai_trees.py`](../scripts/train_ai_trees.py): match logs and the decision-tree trainer.
- [`tests/hero_ai_match.lua`](../tests/hero_ai_match.lua): the 3v3 AI-vs-AI check.
- [`tests/hero_ai_rules.lua`](../tests/hero_ai_rules.lua): fixed situations with one right decision. The smoke test runs them.
- [`scripts/compare_hero_ai.py`](../scripts/compare_hero_ai.py) and [`tests/hero_ai_compare.lua`](../tests/hero_ai_compare.lua): matches between the working tree and an older commit.

## Draft and lanes

Each hero has a role: Vanguard and Shieldbearer are tanks. Archer, Pyromancer, Duelist, Rider, and Javelineer are carries. General, Frostcaller, and Lightkeeper are supports.

The first AI pick of a team chooses a team composition by weight. Later AI picks on that team fill the roles it still needs. If a human teammate's pick does not fit, the AI chooses a new composition that fits. If no hero of a needed role is left, it takes another missing role, then any hero.

| Team size | Compositions (weight) |
|---|---|
| 1 | carry (8), tank (1), support (1) |
| 2 | carry + carry (5), carry + support (3), tank + carry (2) |
| 3 | tank + carry + support (14), tank + carry + carry (3), carry + carry + support (3) |

With three heroes, the tank takes the south lane alone and the other two share the north lane. Without a tank, the last carry goes south alone. Smaller teams put one hero in each lane.

## Guides

Each hero has two or three guides in `data/hero-guides.json`. A guide has a skill order of 21 picks, an item path, and tips. The website shows the same guides on each hero page.

### Features

The AI reads these features (`lua/hero_ai_state.lua`). They use only public information: drafted heroes, held items, the scoreboard, structures, and units that the side can see.

| Feature | Meaning |
|---|---|
| `enemy_magic`, `enemy_pierce`, `enemy_ranged` | Share of enemy heroes with a magical, pierce or ranged weapon. |
| `enemy_divers` | Enemy Duelists and Riders. |
| `enemy_control` | Enemy Pyromancers, plus enemy items with Daze, Slow or Pin. |
| `gold_lead` | Gold that the team earned minus gold that the enemy team earned, per hero. |
| `death_lead` | The hero's deaths minus its kills. |
| `lane_allies` | Other allied heroes in the hero's lane. |
| `lane_pressure`, `other_pressure` | Threat at the front tower of the home lane and the other lane: 3 per visible enemy hero and 1 per visible enemy creep within 4 hexes. |
| `other_allies` | Allied heroes that play the other lane now. |
| `other_need` | `other_pressure` minus 3 per allied hero in the other lane. |
| `base_pressure` | The same threat within 4 hexes of the base towers or the Crownstone. |
| `enemy_barracks_lost` | Enemy barracks that the team destroyed. |
| `turn` | The current turn. |

Named conditions compare one feature with a value, for example `magic_heavy` is `enemy_magic >= 0.5`. Each condition has player text for the website.

### Decision trees

All trees use one format: an `if` node names a condition and has `then` and `else` branches. A leaf lists choices with integer weights. The AI walks the tree and picks one choice of the leaf at random by weight, with the synced random generator. So the choice is always one of the good options for the situation, but it is not always the same one.

- **Guide pick:** each hero has a `pick` tree. The AI picks the guide when every hero is drafted. The first purchase waits for the pick, so the last side to draft buys on turn 1 and the others on turn 2. Their heroes cannot move on turn 1, so they lose nothing.
- **Item steps:** an item path is a list of items and `if` steps. The AI decides an `if` step when it becomes the next step, from the features at that time, and stores the decision in `cp_ai_choices`. For example, Vanguard's last item is Fleetstep Boots if most enemies are ranged, else Ironclad Greaves. A carry that dies often buys Bulwark Shield instead of its last damage item.
- **Lanes:** the `lanes` tree runs at the start of each AI turn, in `cp_refresh`. Its actions are `defend_base` (go to the most threatened base structure), `defend_other` (play the other lane while it is under hard push, the allies there are outnumbered, and the home lane is calm), `group_push` (join the lane with an open enemy base when the team is ahead), and `stay`. The result is stored in `cp_ai_lane` and `cp_ai_defend`. The next turn checks again. A hero that defends the other lane stays while its threat is 2 or more and the home lane is calm, then goes home.

The AI logs each guide pick, item decision and lane change with its features, as `Hero AI side ...` warnings.

## Upgrades and items

`choose_upgrade` takes the earliest unbought pick of the guide's skill order. At turn start, in `cp_refresh`, the hero buys the next items on its path that it can afford while it stands at its fountain. A recipe uses held ingredients. When no slot is free, it sells the cheapest held item that the path no longer uses. It never sells a finished item of the path or a component of a recipe still to come. It skips an item that still has no slot, and later buys the recipe directly with credit for the parts it holds. The price that sends a hero home to shop follows the same rules.

A saved game can hold a step number from an older item path. Each hero stores a signature of its path in `cp_ai_guide_path`. When the path changes, `plan.resync` finds the hero's place on the new path from the items it holds. So you can reorder or extend a path freely. Keep the guide ids.

## Training the trees

The hand-written trees come from the item, hero and skill analysis in the guides. The trainer can learn the guide-pick trees from AI-vs-AI matches:

```fish
nix develop --command python3 scripts/collect_ai_matches.py --matches 20 --out /tmp/claude-1000/ai-matches
python3 scripts/train_ai_trees.py /tmp/claude-1000/ai-matches
```

Each match logs the guide picks with their features and a score per team at turn 45 (`Hero AI result team sw score ...`). The trainer keeps the picks of the team with the higher score and fits a CART classification tree per hero (Gini impurity, depth 2, at least 3 examples per leaf). The output, `data/trained-guide-picks.json`, uses the same tree format with new `learned_...` conditions. Every leaf keeps each guide with weight 1 or more, so later matches still try all guides.

The hand-written trees stay in use. To use the trained trees, review the output, run the trainer again with `--apply`, then run `scripts/generate_hero_guides.py`. Many matches are needed: AI-vs-AI results vary a lot, and a hero shows up in about 6 of 10 matches.

## Turn decisions

The hero decides again before each action, so new information always counts. Each decision has two steps. All values are in gold.

**1. Pick an objective.** Each objective has a rate: its value divided by the turns to walk there and do the work. The hero takes the best rate.

| Objective | Value and work |
|---|---|
| `farm` | The gold and XP of a visible enemy wave. Less when an allied hero is nearer. The hero's own lane counts 25% more. |
| `lane` | Go with the front allied creep, or wait at the front tower for the next wave. |
| `camp` | A neutral camp, also on the enemy side, minus the HP that it costs. A team remembers a camp that it saw empty until the next refill. Lake has no camps. |
| `push` | A structure that can take damage. Allied heroes and creeps make the work shorter, so allies choose the same target. Defenders make it longer. A push without any allies counts half. |
| `hunt` | A visible enemy hero that this hero and its near allies can kill in about two turns. |
| `defend` | Enemies within 4 hexes of an own structure. More when the structure is damaged or the lane tree sends the hero there. |
| `home` | Buy the next item if there is gold for it, and heal. |

A hurt hero values everything except `home` less.

**2. Score each hex in reach**, with and without an attack from it:

`attack value + progress to the objective - risk on that hex`

- **Attack value:** the engine forecast from that hex, with critical hits added. A hero kill is worth its gold, its XP and the time that the enemy loses. Damage to a structure counts in full, because it stays.
- **Risk:** the chance to die before the next turn, times the cost of a death, plus the value of the lost HP. The last HP are worth much more than the first.
- **Threats:** the hero's exact share of the tower pulse with the allies in range, enemy heroes that can reach the hex, the nearest lane creeps, and adjacent camp creeps. Heroes that went into the fog count from the hex where the team last saw them, and less each turn.

So a strong chance interrupts a shop trip or a retreat, and a weak one does not. The log line `Hero AI act` shows each decision with its score, risk and objective. Start Wesnoth with `--log-info=wml` to see it.

## Compare two versions

`compare_hero_ai.py` plays the working tree against the hero AI of an older commit. The teams swap corners each match. The rules, items and guides are the same for both teams.

```fish
nix develop --command python3 scripts/compare_hero_ai.py --baseline 6a647fe --matches 16 --jobs 16 --turns 100
```

Results vary a lot between matches. Use at least 16 matches before you trust a difference.

## Limits

- It uses only what the team saw, plus the positions of structures. The sightings of heroes and empty camps are not in the save file, so a loaded game starts without them.
- It does not plan around day and night or ability timing.
- Allied heroes do not talk to each other. They meet because they see the same objectives.
- Lane pressure counts only units that the side can see.
- The trainer learns only the guide picks. Item steps and the lane tree stay hand-written.
- When a Computer Player takes a slot, Wesnoth adds the stock RCA stage. `cp_refresh` removes it so that only the hero action moves the hero.
- Tests that script the economy or the heroes set `cp_hero_ai_off=yes` in a prestart event. Then AI slots draft the first free hero, and the stock RCA AI plays them as before.
