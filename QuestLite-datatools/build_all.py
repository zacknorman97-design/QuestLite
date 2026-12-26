"""Rebuild QuestLite's bundled data from QuestieDB (Forever) and Questie.

Usage:  python3 build_all.py [path/to/vendor]
The vendor folder must contain clones of QuestieDB (as vendor/qdb) and
Questie (as vendor/questie). It defaults to ../vendor next to this folder,
or the QL_VENDOR environment variable.

Writes:
  ../QuestLite/QuestStarts.lua             quest givers, turn-ins, NPC givers
  ../QuestLite_Text/QuestText.lua          objective text, quest chains, dungeon quests
  ../QuestLite_Townsfolk/Townsfolk.lua     OpenMap townsfolk

All source files are read as data inside a sandboxed Lua runtime (no file,
OS or network access). Output is GPL-3.0, like its sources.
"""
import os, pathlib, sys
import lupa

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent
VENDOR = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("QL_VENDOR", REPO / "vendor")).resolve()

def lua_file(name):
    return (HERE / name).read_text(encoding="utf-8")

L = lupa.LuaRuntime(unpack_returned_tuples=True)
files = L.table()
for base in ["qdb", "questie"]:
    root = VENDOR / base
    if not root.exists():
        sys.exit(f"missing {root}: clone QuestieDB into vendor/qdb and Questie into vendor/questie")
    for p in root.rglob("*.lua"):
        rel = f"{base}/{p.relative_to(root).as_posix()}"
        if base == "qdb" and not (rel.startswith("qdb/src/corrections/") or rel.startswith("qdb/data/Forever/") or rel.startswith("qdb/support/Forever/")):
            continue
        if base == "questie" and "QuestieQuestBlacklist" not in rel:
            continue
        files[rel] = p.read_text(encoding="utf-8", errors="replace")
L.globals().FILES = files
L.execute(lua_file("sandbox.lua"))
L.execute(lua_file("extract.lua"))

L.execute(lua_file("corrections.lua"))  # QuestLite's own fixes (starts QuestieDB lacks)
L.execute(lua_file("generate.lua"))
L.execute(lua_file("chains.lua"))
L.execute(lua_file("dungeons.lua"))
L.execute(lua_file("reps.lua"))
L.execute(lua_file("objpos.lua"))
L.execute(lua_file("townsfolk.lua"))

outputs = {
    REPO / "QuestLite" / "QuestStarts.lua": L.globals().OUTPUT,
    REPO / "QuestLite_Text" / "QuestText.lua": L.globals().OUTPUT_TEXT,
    REPO / "QuestLite_Townsfolk" / "Townsfolk.lua": L.globals().OUTPUT_TOWNSFOLK,
}
for path, text in outputs.items():
    path.write_text(text, encoding="utf-8")
    print(f"{path.relative_to(REPO)}: {len(text.encode()):,} bytes")
