#!/usr/bin/env python3
"""Reads the logs of one map into one JSON line, or those lines into a table. The table fails when a map did not pass.

result.py <map> <ok or what failed> <seconds for the mesh> <log dir> <nav file>
result.py --table <results.jsonl>
"""
import collections
import json
import pathlib
import re
import sys


def read(path):
    return path.read_text(encoding="utf-8", errors="replace").replace("\r", "") if path.exists() else ""


ROUNDS = 2


def one(name, state, took, folder, nav):
    folder, nav = pathlib.Path(folder), pathlib.Path(nav)
    log = read(folder / "play.log")
    plugin = re.findall(r"zombiemod\.smx\] (.*)", read(folder / "sourcemod.log"))
    ends = [p.removeprefix("Round over: ") for p in plugin if p.startswith("Round over:") and " won" in p]
    errors = read(folder / "errors.log").count("Exception reported")
    if state == "ok" and len(ends) < ROUNDS:
        state = f"only {len(ends)} of {ROUNDS} rounds"
    if state == "ok" and errors:
        state = f"{errors} errors in SourceMod"
    mesh = re.search(r"ZMT mesh areas=(\d+) red=(\S+) blue=(\S+) way=(\w+)", log)
    looks = [tuple(map(int, m)) for m in re.findall(r"ZMT players red=(\d+)/\d+ blue=(\d+)/\d+ moved=(\d+) off_mesh=(\d+)", log)]
    alive = sum(red + blue for red, blue, _, _ in looks)
    deaths = collections.Counter(re.findall(r'committed suicide with "(\w+)"', log))
    info = read(folder / "info.json")
    return {
        "map": name, "state": state, "mesh_seconds": int(took), "nav_bytes": nav.stat().st_size if nav.exists() else 0,
        "areas": int(mesh[1]) if mesh else 0, "red": mesh[2] if mesh else "", "blue": mesh[3] if mesh else "", "way": mesh[4] if mesh else "",
        "setups": sum(p.startswith("Setup:") for p in plugin),
        "rounds": sum(p.startswith("Round:") for p in plugin),
        "ends": ends,
        "infected": sum(p.startswith("Infected:") for p in plugin),
        "restarted": sum("did not start a new round" in p for p in plugin),
        "moving": round(100 * sum(m for _, _, m, _ in looks) / alive) if alive else 0,
        "off_mesh": round(100 * sum(o for *_, o in looks) / alive) if alive else 0,
        "world_deaths": dict(deaths), "errors": errors,
        "info": json.loads(info) if info.strip() else {},
    }


def table(path):
    print("| Map | Result | Mesh | Spawns on it (red, blue) | Way between | Rounds | How they ended | Infected | Bots moving | Off the mesh |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    results = [json.loads(line) for line in read(pathlib.Path(path)).splitlines()]
    for r in results:
        print(f"| `{r['map']}` | {r['state']} | {r['areas']} areas, {r['mesh_seconds']} s | {r['red']}, {r['blue']} | {r['way']} | {r['rounds']} "
              f"| {'; '.join(r['ends'])} | {r['infected']} | {r['moving']}% | {r['off_mesh']}% |")
    return any(r["state"] != "ok" for r in results) or not results


if sys.argv[1] == "--table":
    sys.exit(table(sys.argv[2]))
else:
    print(json.dumps(one(*sys.argv[1:])))
