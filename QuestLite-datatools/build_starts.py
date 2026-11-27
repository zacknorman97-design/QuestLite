import runpy, sys, io, contextlib
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    g = runpy.run_path("./run_extract.py")
L = g["L"]
L.execute(open("./generate.lua").read())
out = L.globals().OUTPUT
open("../QuestLite/QuestStarts.lua", "w", encoding="utf-8").write(out)
print(len(out.encode()), "bytes")
open("../QuestLite_Text/QuestText.lua", "w", encoding="utf-8").write(L.globals().OUTPUT_TEXT)
print(len(L.globals().OUTPUT_TEXT.encode()), "bytes of text")
