#!/usr/bin/env python3
"""Godot の付属ファイル（.uid・.import）の入れ忘れと、改行の揺れを調べる（#487）。

使い方（リポジトリの直下で）:
  python tools/check_godot_meta.py                 # 全部を調べて一覧を出す（問題があっても終了コード 0）
  python tools/check_godot_meta.py --since origin/prototypes-02-09
                                                   # その時点より後に足したファイルだけ調べ、問題があれば終了コード 1
  python tools/check_godot_meta.py --strict        # 全部を調べ、問題があれば終了コード 1

調べること:
  1. 新しいスクリプト・シェーダー（.gd・.gdshader・.gdshaderinc）に、同じ名前の .uid がリポジトリに入っているか
  2. 絵・音（.png・.jpg・.svg・.wav・.ogg など）に、同じ名前の .import がリポジトリに入っているか
     （Godot のプロジェクトの中で、.gdignore の無いフォルダーだけ）
  3. 元のファイルが無いのに残っている .uid・.import（消し忘れ）
  4. 作業コピーにあるのに git に入っていない .uid・.import（入れ忘れ。--since のときは見ない）
  5. 文字のファイルなのに、リポジトリの中で CRLF になっているもの（.gitattributes の外れ）
"""
from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import PurePosixPath

UID_SOURCES = (".gd", ".gdshader", ".gdshaderinc")
IMPORT_SOURCES = (".png", ".jpg", ".jpeg", ".webp", ".svg", ".wav", ".ogg", ".mp3", ".ttf", ".otf")
CRLF_ALLOWED = (".bat", ".diff")
# 2 と 3 の試作は古い作り（.import を入れていない）なので、絵の .import は調べない。
LEGACY_IMPORT_FREE = ("prototypes/01_height_map/", "prototypes/02_tiles/", "prototypes/03_isometric/")


def git(*args: str) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True, encoding="utf-8").stdout


def lines(text: str) -> list[str]:
    return [line for line in text.splitlines() if line]


def project_roots(files: set[str]) -> list[str]:
    roots = [str(PurePosixPath(f).parent) + "/" for f in files if PurePosixPath(f).name == "project.godot"]
    return sorted(roots, key=len, reverse=True)


def owning_root(path: str, roots: list[str]) -> str | None:
    for root in roots:
        if path.startswith(root):
            return root
    return None


def ignored_by_gdignore(path: str, gdignore_dirs: list[str]) -> bool:
    return any(path.startswith(d) for d in gdignore_dirs)


def check(files: set[str], targets: set[str], untracked: list[str]) -> list[str]:
    roots = project_roots(files)
    gdignore_dirs = [str(PurePosixPath(f).parent) + "/" for f in files if PurePosixPath(f).name == ".gdignore"]
    problems: list[str] = []
    for path in sorted(targets):
        if owning_root(path, roots) is None or ignored_by_gdignore(path, gdignore_dirs):
            continue
        lower = path.lower()
        if lower.endswith(UID_SOURCES) and path + ".uid" not in files:
            problems.append(f".uid が入っていない: {path}")
        if lower.endswith(IMPORT_SOURCES) and not path.startswith(LEGACY_IMPORT_FREE) and path + ".import" not in files:
            problems.append(f".import が入っていない: {path}")
        for suffix in (".uid", ".import"):
            if path.endswith(suffix) and path[: -len(suffix)] not in files:
                problems.append(f"元のファイルが無い{suffix}（消し忘れ）: {path}")
    for path in untracked:
        if path.endswith((".uid", ".import")) and owning_root(path, roots) is not None \
                and not ignored_by_gdignore(path, gdignore_dirs):
            problems.append(f"git に入っていない（入れ忘れ）: {path}")
    return problems


def crlf_problems(targets: set[str]) -> list[str]:
    problems = []
    for line in lines(git("ls-files", "--eol")):
        info, _, path = line.partition("\t")
        if path.startswith('"'):
            path = path.strip('"')
        if path in targets and info.startswith("i/crlf") and not path.lower().endswith(CRLF_ALLOWED):
            problems.append(f"リポジトリの中で CRLF: {path}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--since", help="この時点（例 origin/prototypes-02-09）より後に足した・変えたファイルだけ調べる")
    parser.add_argument("--strict", action="store_true", help="問題があれば終了コード 1")
    options = parser.parse_args()

    files = set(lines(git("ls-files")))
    if options.since:
        changed = set(lines(git("diff", "--name-only", "--diff-filter=AMR", options.since, "HEAD")))
        targets = changed & files
        untracked: list[str] = []
    else:
        targets = files
        untracked = lines(git("ls-files", "--others", "--exclude-standard"))

    problems = check(files, targets, untracked) + crlf_problems(targets)
    for problem in problems:
        print(problem)
    print(f"調べたファイル {len(targets)} 件、問題 {len(problems)} 件")
    strict = options.strict or bool(options.since)
    return 1 if strict and problems else 0


if __name__ == "__main__":
    sys.exit(main())
