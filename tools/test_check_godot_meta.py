#!/usr/bin/env python3
"""tools/check_godot_meta.py の判定を、作り物のファイル一覧で確かめる（#487）。"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_godot_meta as meta  # noqa: E402

failures = 0


def expect(name: str, got: list[str], want: list[str]) -> None:
    global failures
    if sorted(got) != sorted(want):
        failures += 1
        print(f"NG {name}\n  期待: {want}\n  実際: {got}")
    else:
        print(f"OK {name}")


files = {
    "p/project.godot",
    "p/a.gd", "p/a.gd.uid",
    "p/b.gd",
    "p/s.gdshader",
    "p/i.png", "p/i.png.import",
    "p/j.png",
    "p/old.gd.uid",
    "p/raw/.gdignore", "p/raw/k.png", "p/raw/l.gd",
    "outside/x.gd",
}
expect("全部", meta.check(files, files, []), [
    ".uid が入っていない: p/b.gd",
    ".uid が入っていない: p/s.gdshader",
    ".import が入っていない: p/j.png",
    "元のファイルが無い.uid（消し忘れ）: p/old.gd.uid",
])
expect("対象だけ", meta.check(files, {"p/a.gd", "p/b.gd"}, []), [".uid が入っていない: p/b.gd"])
expect("入れ忘れ", meta.check(files, set(), ["p/b.gd.uid", "p/raw/l.gd.uid", "outside/x.gd.uid", "p/notes.txt"]),
       ["git に入っていない（入れ忘れ）: p/b.gd.uid"])
legacy = {"prototypes/02_tiles/project.godot", "prototypes/02_tiles/t.png"}
expect("古い試作の絵は見ない", meta.check(legacy, legacy, []), [])
print("失敗", failures)
sys.exit(1 if failures else 0)
