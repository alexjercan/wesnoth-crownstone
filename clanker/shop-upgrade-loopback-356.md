# #356: Shop, rank-up, and stats loopback

> Historical record from the verification run at `63cc268`.

**Pass for the tested path.** Two human Wesnoth 1.18.8 clients and playback of the host save matched at all 29 checkpoints through turn 4. No Lua runtime error or out-of-sync report occurred in the successful run. This did not verify the scoreboard UI.

## Revision and display

The isolated branch started at `63cc268fad610409e44e77f10998102776718708` (`master` at worktree creation). The three requested patches were already in that base. `git patch-id --stable` matched each pair:

| Requested | Present in test base |
| --- | --- |
| Shop `8454d38` | `38d0110` |
| Upgrade Selection `08333ba` | `479338d` |
| Stats backend `e9773cc` | `63cc268` |

No duplicate cherry-picks, master changes, or scoreboard visual worker changes were needed. Both live clients used separate profiles and independent Xvfb displays, each 1280x900 with a 1152x864 Wesnoth window. The Wesnothd server was bound by a private loopback-only network namespace at `127.0.0.1:15356`. The server recorded 1.18.8 for `CP356A` and `CP356B`, human sides 1 and 2, the Crownstone Pass era, fog on, and shuffling off.

## Checkpoints

| Checkpoint | Result on both peers and in replay |
| --- | --- |
| T1 draft | Side 1 Javelineer at `(3,9)` and side 2 Pyromancer at `(23,7)`. Each had 30 gold, rank 0, and 0/10 XP. |
| T2 S1 Shop: buy and sell Iron Rivet | Gold 30 to 20 to 25; slot 1 empty to Iron Rivet to empty; max HP 39 to 42 to 39. The 5-gold resale did not increase backend `gold_earned`. |
| T2 Shop: buy Blade and Wooden Shield | S1 Blade in slot 1, gold 25 to 1, raw javelin 10x2 to 12x2. S2 Wooden Shield in slot 1, gold 30 to 10, HP 33/33 to 33/36. |
| T3 S1 staging, then native javelin attack | Fixture placed heroes at adjacent `(13,9)` and `(14,9)` at 9/10 XP. In the native attack, two javelin hits dealt 11 each through the shield; two fireball retaliations dealt 8 each. Combat ended at 23/39 and 11/36 HP. Backend damage dealt/taken was 22/16 for S1 and 16/22 for S2. |
| T3 S1 mandatory rank up | Native combat gave both heroes the final XP. Each owner's picker showed 10/10 XP and stayed open after Escape. A chose Javelin Quiver 1; B chose Ember Brand 1 while defending on A's turn. Both ended at rank 1 and 0/12 XP. S1 raw javelin became 13x2. |
| T3 S2 native fireball attack | Fixture restored HP to 39/39 and 36/36 before the fight. One fireball hit dealt 8 and applied one Ember Brand tick. One javelin retaliation dealt 12. Both ended at 1/12 XP. Post-combat HP was 31/39 and 24/36. |
| T4 S1 refresh | Burn cleared and S1 HP fell from 31 to 28. Backend damage dealt/taken ended at 34/27 for S1 and 27/34 for S2, including the 3 delayed damage attributed to S2. Equipment, gold, ranks, and XP remained unchanged. |
| Host-save replay | Played `CP356-live-T4.gz` with `--with-replay` through T4. No draft, Shop, or rank choices had to be entered again. All 29 normalized state lines matched both peers byte for byte. |

## Reproduce

Export the tested add-on revision and the original fixture from Git. The original fixture records the `rework` field shown in the historical trace. Use Fish.

```fish
set run (mktemp -d /tmp/claude-1000/cp356.XXXXXX)
mkdir -p $run/export $run/A/data/add-ons $run/B/data/add-ons $run/R/data/add-ons $run/R/saves $run/evidence
git archive 63cc268 > $run/source.tar
tar -xf $run/source.tar -C $run/export
git show 1524bf2:tests/loopback_356/zz_Crownstone_356.cfg > $run/export/scenarios/zz_Crownstone_356.cfg
chmod -R a-w $run/export
for client in A B R
    ln -s $run/export $run/$client/data/add-ons/wesnoth_moba
end
```

Run `unshare -Urn fish`, then `ip link set lo up` in that shell. Set `run` to the same absolute path inside the shell. Start `wesnothd -p 15356` there. Start both clients there, with separate displays and profiles; use `--server 127.0.0.1:15356`, `--username CP356A` or `CP356B`, `--windowed --resolution 1152x864`, `--userdata-dir $run/A` or `B`, and `--nocache --no-log-to-file`. Redirect client output to `evidence/A.log` and `evidence/B.log`. Use separate Xvfb displays or visible GUI windows. Host **356 Crownstone Loopback** and let B join as side 2.

1. Draft Javelineer and Pyromancer on turn 1. End both turns.
2. On turn 2, open the real **Fountain Shop** by right-clicking each hero's starting hex. For S1, buy Iron Rivet, reopen the Shop and click the equipped slot to sell it, then reopen the Shop and buy Blade. For S2, buy Wooden Shield. After each of the four transactions, right-click the hero's hex and select **356: Record checkpoint**. End each side's turn after the purchases.
3. On turn 3, S1 initiates ranged combat without moving. When each owner's rank dialog opens, press Escape, confirm it stays open, then choose Javelin Quiver 1 on A and Ember Brand 1 on B. End S1's turn. On S2, initiate the return attack, then end the turn. The fixture does not set hit rolls. If all fireballs miss in the return attack, the burn and delayed-damage checks are not covered by that run.
4. Save on A after T4 S1 refresh. Copy the file to `$run/R/saves/`. Run `wesnoth --userdata-dir $run/R --nocache --no-log-to-file --with-replay --load CP356-live-T4.gz`, using the save's basename, and capture `evidence/replay.log`. Select Play in the replay controls.
5. Normalize and compare the logs:

```fish
cd $run
for client in A B replay
    grep -o 'CP356 turn=.*' evidence/$client.log > evidence/$client.checkpoints
end
test -s evidence/A.checkpoints; and cmp evidence/A.checkpoints evidence/B.checkpoints; and cmp evidence/A.checkpoints evidence/replay.checkpoints
```

The fixture enables the hero rework, stages the arena and one-XP shortfall, lifts fog there, and restores HP once before the second fight. Its checkpoint menu only reads state; it does not call Shop or progression functions. The `attack-end` event precedes the native XP award. Compare peers from the same run because hit results can vary between runs.

## Evidence and limits

The [historical trace](../tests/loopback_356/run.checkpoints) records all 29 lines from the successful run. Its SHA-256, also the hash of each peer and replay trace from that run, is `116ad45ad738d48d72d52d5d221edb26f77abe2de067dbf94c4a19849e575303`. Local evidence is under `/tmp/claude-1000/cp356.XNmPk3/`: `evidence/{A,B,replay,server}.log`, combat forecasts, both mandatory dialogs after Escape, and `A/saves/CP356-live-T4.gz`.

Two preflight setup errors were fixed before measuring: the old fixture map path needed `dev/maps/`, and CLI playback needed a save basename rather than an absolute path. Neither required a production change. `python3 scripts/smoke_test.py` and `python3 scripts/test_scoreboard.py` also passed on Wesnoth 1.18.8.

This covers one staged compact 1v1, two rank-1 branches, three purchases, one sale, and two nonlethal attacks. It does not cover recipe credit, other ranks or branches, kill/respawn, a full match, reconnection, or resuming a saved network game. Playback was from the host save, not the server replay. No positive gold-earn or healing event occurred in this loopback. The scoreboard visual worker was not included or waited on, and its UI was not verified.
