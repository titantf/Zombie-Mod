#!/usr/bin/env python3
"""What a map brings along that can get in the way of a round.

mapinfo.py <map.bsp> <entities.txt>   writes all entities to the text file, prints a JSON summary
"""
import collections
import json
import lzma
import re
import struct
import sys

PAIR = re.compile(r'"([^"\n]*)"\s+"([^"\n]*)"')
COUNT = (
    "logic_timer", "team_round_timer", "game_round_win", "game_end", "point_servercommand", "point_clientcommand",
    "team_control_point_master", "team_control_point", "trigger_capture_area", "item_teamflag", "tf_logic_koth",
    "tf_logic_arena", "trigger_hurt", "trigger_teleport", "func_door", "func_door_rotating", "func_button",
    "func_respawnroom", "func_respawnroomvisualizer", "func_regenerate", "func_breakable", "func_nobuild",
    "player_weaponstrip", "game_player_equip", "trigger_stun", "trigger_push", "logic_auto", "game_ui",
)
END_INPUTS = {"roundwin", "setwinner", "setwinnerandforcecaps", "endgame", "command", "restartround"}


def entity_lump(path):
    with open(path, "rb") as f:
        head = f.read(8 + 16)
        assert head[:4] == b"VBSP", f"{path} is not a map"
        offset, length = struct.unpack_from("<ii", head, 8)
        f.seek(offset)
        data = f.read(length)
    if data[:4] == b"LZMA":
        size = struct.unpack_from("<I", data, 4)[0]
        data = lzma.decompress(data[12:17] + struct.pack("<Q", size) + data[17:], lzma.FORMAT_ALONE)
    return data.rstrip(b"\0").decode("latin-1")


def main():
    text = entity_lump(sys.argv[1])
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        f.write(text)
    entities = [PAIR.findall(block) for block in re.findall(r"\{(.*?)\}", text, re.S)]
    classes = collections.Counter(dict(e).get("classname", "?") for e in entities)
    spawns = collections.Counter(dict(e).get("TeamNum", "0") for e in entities if dict(e).get("classname") == "info_player_teamspawn")
    ends = []
    for entity in entities:
        values = dict(entity)
        for key, value in entity:
            parts = re.split(r"[,\x1b]", value)
            if len(parts) >= 4 and parts[1].lower() in END_INPUTS:
                ends.append(f"{values.get('classname')} {values.get('targetname', '')} {key}: {' '.join(parts[:4])}".strip())
    print(json.dumps({
        "entities": len(entities),
        "spawns_red": spawns["2"], "spawns_blue": spawns["3"], "spawns_any": spawns["0"],
        "has": {name: classes[name] for name in COUNT if classes[name]},
        "can_end_round": sorted(set(ends))[:20],
    }))


main()
