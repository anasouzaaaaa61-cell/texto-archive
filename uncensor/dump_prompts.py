#!/usr/bin/env python3
"""Dump readable prompt blobs around the known prompt region of opencode-cli.exe."""
import re
import sys

exe = r"C:\projetos\OpenCode-Extraido\Aplicativo\resources\opencode-cli.exe"
out = r"C:\Users\range\AppData\Local\Temp\opencode\prompt_blobs.txt"

with open(exe, "rb") as f:
    f.seek(0xF4F0000)
    data = f.read(0x400000)  # 4 MB window starting near the prompt region

lines = []
base = 0xF4F0000

# ASCII runs
for m in re.finditer(rb"[\x09\x0a\x0d\x20-\x7e]{48,}", data):
    off = base + m.start()
    txt = m.group().decode("ascii", "replace")
    lines.append((off, "ascii", txt))

# UTF-16LE runs: printable ascii char followed by zero
for m in re.finditer(rb"(?:[\x09\x0a\x0d\x20-\x7e]\x00){48,}", data):
    off = base + m.start()
    txt = m.group().decode("utf-16-le", "replace")
    lines.append((off, "utf16", txt))

lines.sort(key=lambda x: x[0])
with open(out, "w", encoding="utf-8") as f:
    for off, enc, txt in lines:
        f.write("\n===== 0x%X %s len=%d =====\n" % (off, enc, len(txt)))
        f.write(txt + "\n")

print("wrote", out, "blocks:", len(lines))
