import lupa, pathlib, sys
L = lupa.LuaRuntime(unpack_returned_tuples=True)
files = L.table()
root = pathlib.Path("/home/claude/vendor")
for base in ["qdb", "questie"]:
    for p in (root/base).rglob("*.lua"):
        rel = f"{base}/{p.relative_to(root/base).as_posix()}"
        if base == "qdb" and not (rel.startswith("qdb/src/corrections/") or rel.startswith("qdb/data/Forever/") or rel.startswith("qdb/support/Forever/")):
            continue
        if base == "questie" and "QuestieQuestBlacklist" not in rel:
            continue
        files[rel] = p.read_text(encoding="utf-8", errors="replace")
L.globals().FILES = files
L.execute(open("/home/claude/tools/sandbox.lua").read())
L.execute(open("/home/claude/tools/extract.lua").read())
R = L.globals().RESULT
nq = sum(1 for _ in R.quests.keys()); nn = sum(1 for _ in R.npcs.keys()); no = sum(1 for _ in R.objects.keys())
print("quests", nq, "npcs", nn, "objects", no)
for qid, q in R.quests.items():
    if q[1] in ("Might Makes Right", "The Princess Trapped", "Paletusk Harvesting"):
        sb = q[2]
        npcsStart = list(sb[1].values()) if sb and sb[1] else []
        locs = []
        for nid in npcsStart:
            n = R.npcs[nid]
            if n and n[7]:
                for area, coords in n[7].items():
                    locs.append((area, R.areaToMap[area], list(coords[1].values())))
        print(qid, q[1], "lvl", q[5], "req", q[4], "starters", npcsStart, "locs", locs[:2], "blacklisted", bool(R.blacklist[qid]))
