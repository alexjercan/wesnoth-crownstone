#!/usr/bin/env python3
"""Play the hero AI in the source tree against the hero AI of an older commit.

Each match is a normal 3v3 on Crownstone Pass or Lake. The new AI plays
Southwest in one half of the matches and Northeast in the other half. The rules,
items and guides are the same for both teams.

    nix develop --command python3 scripts/compare_hero_ai.py --baseline HEAD --matches 20
"""

import argparse
import re
import shutil
import statistics
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options
from engine_log import has_engine_error

MODULES = ("hero_ai", "hero_ai_plan", "hero_ai_state")
TEAM_SIDES = {"sw": (1, 3, 5), "ne": (2, 4, 6)}
EVENTS = """
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/hero_ai_compare.lua")>>
    [/lua]
"""
# Every plan function takes a side or a hero first. Send it to that side's AI.
DISPATCH = """
local new = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan_new.lua")
local old = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan_old.lua")
local OLD = {{ {old} }}
return setmetatable({{}}, {{ __index = function(_, name)
    if type(new[name]) ~= "function" then return new[name] end
    return function(first, ...)
        local side = type(first) == "number" and first or first.side
        return (OLD[side] and old or new)[name](first, ...)
    end
end }})
"""


def rename(text, tag):
    for module in MODULES:
        text = text.replace(f"lua/{module}.lua", f"lua/{module}_{tag}.lua")
    return text.replace("cp_hero_ai_", f"cp_hero_ai_{tag}_").replace(f"cp_hero_ai_{tag}_off", "cp_hero_ai_off")


def stage(profile, candidate, baseline, new_team, scenario_id):
    addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
    (addon / "scenarios").mkdir(parents=True)
    for name in ("_main.cfg", "eras", "gui", "images", "maps", "units", "tests"):
        (addon / name).symlink_to(ROOT / name)
    shutil.copytree(ROOT / "lua", addon / "lua")
    for module in MODULES:
        (addon / f"lua/{module}_new.lua").write_text(rename(candidate[module], "new"))
        (addon / f"lua/{module}_old.lua").write_text(rename(baseline[module], "old"))
    old_team = "ne" if new_team == "sw" else "sw"
    old = ", ".join(f"[{side}] = true" for side in TEAM_SIDES[old_team])
    (addon / "lua/hero_ai_plan.lua").write_text(DISPATCH.format(old=old))
    # Both scenarios use the CP_PLAYER macro of the Pass file.
    source = (ROOT / "scenarios/Crownstone_Pass.cfg").read_text().replace("    theme=CP_Equipment\n", "")
    source = source.replace("#define CP_PLAYER SIDE TEAM TEAM_NAME COLOR", "#define CP_PLAYER SIDE TEAM TEAM_NAME COLOR AI")
    source = source.replace('lua/hero_ai.lua"', 'lua/hero_ai_{AI}.lua"')
    lake = (ROOT / "scenarios/Crownstone_Pass_Lake.cfg").read_text().replace("    theme=CP_Equipment\n", "")
    for name, text in (("Crownstone_Pass", source), ("Crownstone_Pass_Lake", lake)):
        text = re.sub(r"\{CP_PLAYER (\d) (\w+) (.*)\}",
                      lambda m: f"{{CP_PLAYER {m[1]} {m[2]} {m[3]} {'new' if m[2] == new_team else 'old'}}}", text)
        if name == scenario_id:
            text = text.replace("[/multiplayer]", EVENTS + "[/multiplayer]")
        (addon / f"scenarios/{name}.cfg").write_text(text)


def play(index, args, candidate, baseline):
    new_team = "sw" if index % 2 == 0 else "ne"
    with TemporaryDirectory(prefix="crownstone-ai-") as temp:
        profile = Path(temp)
        stage(profile, candidate, baseline, new_team, args.scenario)
        command = ["wesnoth", "--nogui", *profile_options(profile), "--multiplayer", "--scenario", args.scenario,
                   "--era", "Crownstone_Pass_Era", "--turns", str(args.turns), "--log-info=wml",
                   *(f"--controller={side}:ai" for side in range(1, 7))]
        lines = []
        with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) as game:
            timer = threading.Timer(args.timeout, game.kill)
            timer.start()
            for line in game.stdout:
                if "error halo:" not in line:
                    lines.append(line)
                # After a win, the engine waits on the result screen and does not exit.
                if "AI compare winner" in line:
                    game.kill()
                    break
            won = bool(lines) and "AI compare winner" in lines[-1]
            timer.cancel()
        text = "".join(lines)
        code = 0 if won else game.returncode
    if args.out:
        (args.out / f"match-{index:03d}-{new_team}.log").write_text(text)
    if code or has_engine_error(text):
        errors = [line for line in lines if " error " in line]
        raise SystemExit(f"match {index} failed ({code}):\n" + "".join(errors[:10] + lines[-3:]))
    return new_team, text


def fields(line):
    return dict(part.split("=", 1) for part in line.split() if "=" in part)


def summarize(new_team, output):
    lines = [line.split("AI compare ", 1)[1] for line in output.splitlines() if "AI compare " in line]
    last = {}
    stats = {"new": dict.fromkeys(("rank", "gold", "hits", "kills", "deaths"), 0),
             "old": dict.fromkeys(("rank", "gold", "hits", "kills", "deaths"), 0)}
    winner, turn = "draw", None
    for line in lines:
        values = fields(line)
        if line.startswith("row"):
            last[values["side"]] = values
        elif line.startswith("structures"):
            last[values["team"]] = values
        elif line.startswith("winner"):
            winner, turn = "new" if values["team"] == new_team else "old", int(values["turn"])
    for side in range(1, 7):
        row = last[str(side)]
        team = stats["new" if row["team"] == new_team else "old"]
        for key in team:
            team[key] += int(row[key])
    for team in ("sw", "ne"):
        stats["new" if team == new_team else "old"]["standing"] = int(last[team]["standing"])
    return winner, turn, stats


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--baseline", default="HEAD", help="commit with the older hero AI")
    parser.add_argument("--new", type=Path, default=ROOT / "lua", help="directory with the newer hero AI modules")
    parser.add_argument("--matches", type=int, default=10)
    parser.add_argument("--jobs", type=int, default=8)
    parser.add_argument("--turns", type=int, default=90)
    parser.add_argument("--scenario", default="Crownstone_Pass", choices=("Crownstone_Pass", "Crownstone_Pass_Lake"))
    parser.add_argument("--timeout", type=int, default=600, help="seconds for each match")
    parser.add_argument("--out", type=Path, help="directory for the match logs")
    args = parser.parse_args()
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
    baseline = {module: subprocess.run(["git", "show", f"{args.baseline}:lua/{module}.lua"], cwd=ROOT, check=True,
                                       capture_output=True, text=True).stdout for module in MODULES}
    candidate = {module: (path if (path := args.new / f"{module}.lua").exists() else ROOT / f"lua/{module}.lua").read_text()
                 for module in MODULES}
    results = []
    with ThreadPoolExecutor(args.jobs) as pool:
        for index, (new_team, output) in enumerate(pool.map(lambda i: play(i, args, candidate, baseline), range(args.matches))):
            winner, turn, stats = summarize(new_team, output)
            results.append((winner, turn, stats))
            text = "  ".join(f"{name}: " + " ".join(f"{key}={value}" for key, value in stats[name].items())
                             for name in ("new", "old"))
            print(f"{index:3d} new={new_team} winner={winner} turn={turn}  {text}", flush=True)
    wins = [result[0] for result in results]
    print(f"new {wins.count('new')} wins, old {wins.count('old')} wins, {wins.count('draw')} draws")
    for key in results[0][2]["new"]:
        new, old = (statistics.mean(result[2][name][key] for result in results) for name in ("new", "old"))
        print(f"  mean {key}: new {new:.1f}, old {old:.1f}")


if __name__ == "__main__":
    sys.exit(main())
