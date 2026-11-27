# QuestLite data tools

Regenerates `QuestStarts.lua` (QuestLite's quest-giver table) from QuestieDB's Forever data.

1. `pip install lupa`
2. Clone the sources next to each other in a folder called `vendor`:
   - `git clone https://github.com/Questie/QuestieDB.git vendor/qdb`
   - `git clone https://github.com/Questie/Questie.git vendor/questie`
3. Edit the paths at the top of `run_extract.py` / `build_starts.py` if your folders differ.
4. Run `python3 build_starts.py` from the `vendor` folder.

The source files are evaluated as data inside a sandboxed Lua runtime (no file or OS access);
QuestieDB's own binaries are never run. Output is GPL-3.0, like its sources.
