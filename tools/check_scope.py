# 仕様書の scope 欄と Git の変更一覧を照合し、範囲外の変更を見つける。
# リポジトリの一番上で python tools/check_scope.py --spec 仕様書.md --base 元ブランチ
# を実行する。終了コードは、範囲内なら 0、違反なら 1、検査できないときは 2。
import argparse
from functools import lru_cache
from pathlib import Path
import re
import subprocess
import sys


GLOBAL_DENY = ["CLAUDE.md", "AGENTS.md", ".gitignore", "prototypes/0[1-8]_*/**",
               "prototypes/*/data/audio/local/**", "prototypes/*/native/SConstruct",
               "docs/codex/tasks/**", "tools/test_check_scope.py"]
ALWAYS_ALLOW = ["docs/codex/reports/**"]


@lru_cache(maxsize=512)
def _compile_glob(pattern: str) -> re.Pattern:
    """道筋の型を正規表現に変換し、同じ型を複数のファイルに再利用する。"""
    parts = []
    for token in re.findall(r"\*\*/|\*\*|\*|\?|\[[^\]]+\]|.", pattern, re.DOTALL):
        if token == "**/":
            parts.append("(?:[^/]+/)*")
        elif token == "**":
            parts.append(".*")
        elif token == "*":
            parts.append("[^/]*")
        elif token == "?":
            parts.append("[^/]")
        elif token.startswith("[") and token.endswith("]"):
            chars = token[1:-1]
            parts.append("[" + re.escape(chars).replace(r"\-", "-") + "]")
        else:
            parts.append(re.escape(token))
    try:
        return re.compile("".join(parts), re.DOTALL)
    except re.error as error:
        raise ValueError(f"型が正しくありません：{pattern}") from error


def glob_match(pattern: str, path: str) -> bool:
    """区切り文字を統一し、道筋全体が型に合うかを調べる。"""
    return _compile_glob(pattern).fullmatch(path.replace("\\", "/")) is not None


def parse_scope(spec_text: str) -> dict:
    """行頭から始まる唯一の scope 欄を読み、許可と禁止の型を順番に返す。"""
    lines = spec_text.splitlines()
    starts = [i for i, line in enumerate(lines) if line.rstrip() == "```scope"]
    if len(starts) != 1:
        raise ValueError("scope 欄を行頭からちょうど1つ書いてください")
    scope = {"allow": [], "deny": []}
    for line in lines[starts[0] + 1:]:
        if line.rstrip() == "```":
            break
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        key, colon, value = line.partition(":")
        pattern = value.strip()
        if not colon or key not in scope or not pattern:
            raise ValueError(f"scope 欄の行が正しくありません：{line}")
        _compile_glob(pattern)
        scope[key].append(pattern)
    else:
        raise ValueError("scope 欄の終わりがありません")
    if not scope["allow"]:
        raise ValueError("scope 欄に allow がありません")
    return scope


def judge(path: str, scope: dict) -> tuple[bool, str]:
    """優先順位に従って最初に合った型と判定を返す。"""
    for patterns, allowed, reason in (
        (GLOBAL_DENY, False, "全体で禁止"),
        (scope["deny"], False, "仕様書で禁止"),
        (ALWAYS_ALLOW, True, "いつでも可"),
        (scope["allow"], True, "許可"),
    ):
        for pattern in patterns:
            if glob_match(pattern, path):
                return allowed, f"{reason}：{pattern}"
    return False, "許可の一覧に無い"


def changed_paths(base: str, repo: str | None = None) -> list[str]:
    """コミット済み・作業中・未追跡の道筋を、移動の両端も含めて集める。"""
    paths = set()
    for args in (
        ["diff", "--name-only", "--no-renames", "-z", "--end-of-options", f"{base}...HEAD", "--"],
        ["diff", "--name-only", "--no-renames", "-z", "HEAD", "--"],
        ["ls-files", "--others", "--exclude-standard", "--full-name", "-z"],
    ):
        try:
            result = subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=repo,
                                    capture_output=True, check=True)
        except subprocess.CalledProcessError as error:
            raise RuntimeError(error.stderr.decode("utf-8", errors="replace").strip()) from error
        except OSError as error:
            raise RuntimeError(f"Git を実行できません：{error}") from error
        paths.update(result.stdout.decode("utf-8").split("\0"))
    paths.discard("")
    return sorted(paths)


def main(argv: list[str]) -> int:
    """指定した仕様書で変更を検査し、各結果と合計を表示する。"""
    parser = argparse.ArgumentParser(description="仕様書で許された変更か検査します")
    parser.add_argument("--spec", required=True)
    parser.add_argument("--base", required=True)
    parser.add_argument("--repo")
    args = parser.parse_args(argv)
    try:
        scope = parse_scope(Path(args.spec).read_text(encoding="utf-8-sig"))
        paths = changed_paths(args.base, args.repo)
    except (OSError, ValueError, RuntimeError) as error:
        print(f"エラー：{error}")
        return 2
    violations = 0
    for path in paths:
        allowed, reason = judge(path, scope)
        print(f"{'OK' if allowed else 'NG'}  {path}（{reason}）")
        if not allowed:
            violations += 1
    print(f"結果：OK {len(paths) - violations} 件、NG {violations} 件")
    return int(violations > 0)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
