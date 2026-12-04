# QuestLite data tools

Rebuilds QuestLite's bundled data from QuestieDB's Forever data and Questie's quest blacklist:

| File | What it holds |
|---|---|
| `QuestLite/QuestStarts.lua` | quest givers, turn-in spots, which NPC gives which quest |
| `QuestLite_Text/QuestText.lua` | objective text (Shift-hover), quest chains, dungeon quests, item and reputation rewards, quest giver names, group (+) quests |
| `QuestLite_Townsfolk/Townsfolk.lua` | trainers, bankers, mailboxes and more for OpenMap |

## Run it yourself

```
pip install lupa
git clone --depth 1 https://github.com/Questie/QuestieDB.git vendor/qdb
git clone --depth 1 https://github.com/Questie/Questie.git vendor/questie
python3 QuestLite-datatools/build_all.py vendor
```

Run from the repo root (the folder that holds `QuestLite`, `QuestLite_Text` and `QuestLite_Townsfolk`).

## Automatic weekly refresh

`.github/workflows/refresh-data.yml` does the same every Monday on GitHub and opens a pull request when the data changed. Merge it, then build a release as usual.

The source files are evaluated as data in a sandboxed Lua runtime (no file, OS or network access); QuestieDB's own binaries are never run. Output is GPL-3.0, like its sources.
