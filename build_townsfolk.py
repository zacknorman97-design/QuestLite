import runpy, io, contextlib
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    g = runpy.run_path("./run_extract.py")
L = g["L"]
L.execute(open("./townsfolk.lua").read())
out = L.globals().OUTPUT_TOWNSFOLK
open("../QuestLite_Townsfolk/Townsfolk.lua", "w", encoding="utf-8").write(out)
print(len(out.encode()), "bytes")
