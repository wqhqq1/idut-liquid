"""darkest.py 结果.png 候选.png...：灵动岛弹开时顶上黑的最多，留下那一张，其余删掉。"""
import os
import subprocess
import sys

best, most = None, -1
for path in sys.argv[2:]:
    top = path + ".bmp"
    subprocess.run(["sips", "-s", "format", "bmp", "-c", "700", "1206", "--cropOffset", "1", "1", path, "--out", top], capture_output=True)
    try:
        dark = open(top, "rb").read().count(b"\0\0\0")
        os.remove(top)
    except OSError:
        continue
    if dark > most:
        best, most = path, dark
if best:
    os.replace(best, sys.argv[1])
for path in sys.argv[2:]:
    if os.path.exists(path):
        os.remove(path)
