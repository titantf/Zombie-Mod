#!/usr/bin/env python3
"""Checks that the config parses and that every text the plugin shows is translated."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOKEN = re.compile(r'"((?:[^"\\]|\\.)*)"|([{}])|//[^\n]*')


def parse(path):
    """KeyValues as nested lists of (key, value)."""
    root, stack, key = [], [], None
    current = root
    for match in TOKEN.finditer(path.read_text(encoding="utf-8")):
        text, brace = match.group(1), match.group(2)
        if brace == "{":
            assert key is not None, f"{path}: a block without a name"
            block = []
            current.append((key, block))
            stack.append(current)
            current, key = block, None
        elif brace == "}":
            assert key is None and stack, f"{path}: a stray }} or a key without a value"
            current = stack.pop()
        elif text is not None:
            if key is None:
                key = text
            else:
                current.append((key, text))
                key = None
    assert not stack and key is None, f"{path}: a block is not closed"
    return root


def main():
    phrases = dict(dict(parse(ROOT / "translations/zombiemod.phrases.txt"))["Phrases"])
    source = "\n".join(p.read_text(encoding="utf-8") for p in sorted((ROOT / "scripting").glob("**/*.sp")))
    problems = []

    block = re.search(r"g_sSpecialNames\[\]\[\] =\s*\{(.*?)\}", source, re.S).group(1)
    specials = re.findall(r'"(\w+)"', block)[1:]
    used = set(re.findall(r'"%[tT]", (?:[^;]*? \? )?"([A-Z][^"]*)"', source))
    used |= set(re.findall(r'\? "([A-Z][a-z]+ Win)" : "([A-Z][a-z]+ Win)"', source)[0])
    used |= set(re.findall(r'"(Hud [^"]+)"', source))
    tips = int(re.search(r"#define TIP_COUNT (\d+)", source).group(1))
    used |= {f"Tip {i + 1}" for i in range(tips)}
    used |= {"Admin Infected", "Admin Special", "Admin Time", "none offer"}
    used |= {name + part for name in specials for part in ("", " offer", " help", " warning")}
    problems += [f"no translation for {name!r}" for name in sorted(used - phrases.keys())]
    problems += [f"translation {name!r} is never used" for name in sorted(phrases.keys() - used)]
    for name, block in phrases.items():
        texts = dict(block)
        count = len(re.findall(r"\{\d+:", texts.get("#format", "")))
        found = {int(i) for i in re.findall(r"\{(\d+)\}", texts["en"])}
        if found != set(range(1, count + 1)):
            problems.append(f"translation {name!r} does not use its values")

    config = dict(dict(parse(ROOT / "configs/zombiemod.cfg"))["ZombieMod"])
    names = re.search(r"g_sClassNames\[\]\[\] =\s*\{(.*?)\}", source, re.S).group(1)
    classes = re.findall(r'"(\w+)"', names)[1:]
    if sorted(dict(config["classes"])) != sorted(classes):
        problems.append("the config does not list the nine classes")
    groups = {"human", "last human", "zombie", "alpha"}
    allowed = groups | set(specials) | {f"{group} {name}" for group in groups for name in classes}
    problems += [f"stat group {name!r} does nothing" for name, _ in config["stats"] if name not in allowed]
    kinds = {name: dict(value) for name, value in config["specials"] if isinstance(value, list)}
    if sorted(kinds) != sorted(specials):
        problems.append("the config does not list the special zombies")
    problems += [f"special zombie {name!r} has no such class" for name, kind in kinds.items() if kind["class"] not in classes]
    for side in ("human", "zombie"):
        for index, item in dict(config["weapons"])[side]:
            if not index.isdigit() or (item and not re.fullmatch(r"tf_weapon_\w+ \d+", item)):
                problems.append(f"weapon line {index!r} {item!r} is wrong")
    moments = set(re.findall(r'Sound_(?:All|One|At|Place)\((?:\w+, )?(?:\w+ \? )?"(\w+)"(?: : "(\w+)")?', source))
    known = {name for pair in moments for name in pair if name}
    for name, _ in config["sounds"]:
        if name not in known and not re.fullmatch(r"(setup|round) \d+", name):
            problems.append(f"sound moment {name!r} never happens")
    parse(ROOT / "gamedata/zombiemod.txt")

    for problem in problems:
        print(f"::error::{problem}")
    print(f"{len(phrases)} texts, {len(classes)} classes, {len(problems)} problems")
    return bool(problems)


if __name__ == "__main__":
    sys.exit(main())
