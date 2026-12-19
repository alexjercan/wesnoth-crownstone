# Private Developer Setup

Start the compact 1v1 in a temporary local profile:

```fish
nix develop --command python3 scripts/dev_1v1.py
```

Draft both heroes. From turn 2, right-click your live hero during your turn and
select **Developer Setup**. This menu is for the private hotseat match only.
**Grant XP for Next Rank** remains a separate shortcut.

| Action | Result |
| --- | --- |
| Set Gold | Set your side's gold to a whole number from 0 to 99999. |
| Equip Catalog Item | Put an item from the current catalog in slot 1, 2, or 3. This replaces any item in the slot. |
| Clear Equipment Slot | Empty one slot. |
| Grant XP | Add 1 to 1000 XP and choose upgrades through the normal rank-up dialogs. |
| Stage Duel | Put side 1 at (12,7) and side 2 at (12,8), with the HP you specify for each. |

Equipment changes refresh the hero's effects. They do not charge gold, refund
items, or use recipes. The duel uses two adjacent neutral road hexes. Each HP
value must be a whole number from 1 to that hero's current maximum. Staging
requires two live local heroes and neither destination can contain another
unit. It gives the active hero at least one attack. It does not refill moves,
clear status effects, or start combat. Attack the other hero normally.

The launcher deletes its temporary profile when Wesnoth exits. To check a save,
save and load it from inside the same Wesnoth session.

## Verification

```fish
nix develop --command python3 scripts/test_developer_setup.py
nix develop --command python3 scripts/smoke_test.py --compact-rework
```

The dedicated test exercises setup from both sides, rejects invalid choices and
contexts, resolves a real duel strike, compares engine replay results, and
checks that the ordinary scenario does not load either private action. It
supplies the dialog choices in Lua, so it does not test the rendered dialogs.
