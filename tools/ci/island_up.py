"""island_up.py 截图.png [多少算撑开]：灵动岛两边撑开了就返回 0。没有实时活动时黑的只有中间一小段。"""
import os
import subprocess
import sys

top = sys.argv[1] + ".bmp"
subprocess.run(["sips", "-s", "format", "bmp", "-c", "160", "1206", "--cropOffset", "1", "1", sys.argv[1], "--out", top], capture_output=True)
try:
    dark = open(top, "rb").read().count(b"\0\0\0")
    os.remove(top)
except OSError:
    dark = 0
print("黑的有", dark)
sys.exit(0 if dark > int(sys.argv[2] if len(sys.argv) > 2 else 58000) else 1)
