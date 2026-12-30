import json, os, sys, time
from template import build
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "src", "")
def wrap(c):
    """Two lines when it is long: break at the space that leaves the most even halves."""
    if len(c) <= 13: return c
    if ", " in c: return c.replace(", ", ",\n", 1)   # a comma is where you would breathe
    i = min((i for i, ch in enumerate(c) if ch == " "), key=lambda i: abs(i - len(c) / 2), default=None)
    return c if i is None else c[:i] + "\n" + c[i+1:]
spec = json.load(open(sys.argv[1])); t = time.time()
for n, s in enumerate(spec["shots"], 1):
    assert os.path.basename(s["file"]) == s["file"] and os.path.isfile(SRC + s["file"].replace(".jpg", ".png")), s
    print(n, s["caption"], build(SRC + s["file"].replace(".jpg", ".png"), wrap(s["caption"]), spec["background"], f"{sys.argv[2]}/{n}").split("\n")[1:-1])
print("seconds", round(time.time() - t, 1))
