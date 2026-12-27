"""Run the menu in the official Luau CLI with the offline HUD adapter."""
from pathlib import Path
import os
import sys
import subprocess
from PIL import ImageFont

root = Path(__file__).resolve().parents[1]
build = root / "build"
build.mkdir(exist_ok=True)
lib = root / 'scripts/lib'
font = ImageFont.truetype(str(lib / 'leonida/fonts/Barlow-SemiBold.ttf'), 1000)
with (build / "offline.luau").open("w") as fp:
    fp.write("local capture = " + ("true" if "--video" in sys.argv else "false") + "\n")
    fp.write('local sources, advance = {}, {}\n')
    for i in range(32, 127):
        fp.write(f'advance[{i}] = {font.getlength(chr(i))/1000}\n')
    for file in sorted(lib.rglob('*.luau')) + [root / 'scripts/leonida_menu.luau']:
        name = file.relative_to(lib).with_suffix('').as_posix() if file.is_relative_to(lib) else 'entry'
        source = file.read_text(encoding='utf-8-sig')
        assert ']========]' not in source
        fp.write(f'sources["{name}"] = [========[\n{source}\n]========]\n')
    fp.write((root / "tools/offline.luau").read_text())
with (build / 'draw.txt').open('w') as output:
    subprocess.run([os.environ.get('LUAU', 'luau'), str(build / "offline.luau")], check=True, stdout=output)
data = (build / "draw.txt").read_text()
assert "CHECK\tPASS" in data
assert "error:" not in data and "init failed" not in data
assert data.split("FRAME\tpaused1\n")[1].split("FRAME\tpaused2\n")[0] == data.split("FRAME\tpaused2\n")[1].split("CHECK\t")[0]
print("Offline navigation, settings, viewport and motion tests passed.")
