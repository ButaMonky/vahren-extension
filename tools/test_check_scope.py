# check_scope.py の合格の試験（Claude が書いたもの。Codex は変えないこと）
# 実行：python tools/test_check_scope.py   （リポジトリの一番上で）
# すべて通れば最後に「OK」と出て、終了コード 0 になる。
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import check_scope as cs  # noqa: E402

SPEC_OK = """# TASK-999：試験用

本文。

```scope
# コメント行と空行は無視する
allow: prototypes/09_strategy/scripts/editor/**
allow: prototypes/09_strategy/tests/editor_*.gd

deny: prototypes/09_strategy/scripts/editor/editor_main.gd
```

後ろの本文。
"""


class GlobTest(unittest.TestCase):
    def test_star_does_not_cross_slash(self):
        self.assertTrue(cs.glob_match("tools/*.py", "tools/a.py"))
        self.assertFalse(cs.glob_match("tools/*.py", "tools/sub/a.py"))

    def test_double_star_crosses_slash(self):
        self.assertTrue(cs.glob_match("a/**", "a/b"))
        self.assertTrue(cs.glob_match("a/**", "a/b/c/d.txt"))
        self.assertFalse(cs.glob_match("a/**", "ab/c"))
        self.assertTrue(cs.glob_match("**/x.md", "x.md"))
        self.assertTrue(cs.glob_match("**/x.md", "p/q/x.md"))

    def test_question_and_brackets(self):
        self.assertTrue(cs.glob_match("t?.gd", "t1.gd"))
        self.assertFalse(cs.glob_match("t?.gd", "t/.gd"))
        self.assertTrue(cs.glob_match("prototypes/0[1-8]_*/**", "prototypes/05_army/x.gd"))
        self.assertFalse(cs.glob_match("prototypes/0[1-8]_*/**", "prototypes/09_strategy/x.gd"))

    def test_whole_path_only(self):
        self.assertFalse(cs.glob_match("a.md", "docs/a.md"))
        self.assertFalse(cs.glob_match("docs", "docs/a.md"))

    def test_backslash_paths(self):
        self.assertTrue(cs.glob_match("docs/**", "docs\\codex\\a.md"))

    def test_japanese_names(self):
        self.assertTrue(cs.glob_match("prototypes/09_strategy/*.bat", "prototypes/09_strategy/遊ぶ.bat"))


class ParseTest(unittest.TestCase):
    def test_parse(self):
        s = cs.parse_scope(SPEC_OK)
        self.assertEqual(s["allow"], ["prototypes/09_strategy/scripts/editor/**",
                                      "prototypes/09_strategy/tests/editor_*.gd"])
        self.assertEqual(s["deny"], ["prototypes/09_strategy/scripts/editor/editor_main.gd"])

    def test_no_block(self):
        with self.assertRaises(ValueError):
            cs.parse_scope("# 仕様書\n範囲が無い\n")

    def test_two_blocks(self):
        with self.assertRaises(ValueError):
            cs.parse_scope(SPEC_OK + "\n```scope\nallow: a\n```\n")

    def test_bad_line(self):
        with self.assertRaises(ValueError):
            cs.parse_scope("```scope\nallow: a\nどこでも\n```\n")

    def test_empty_allow(self):
        with self.assertRaises(ValueError):
            cs.parse_scope("```scope\ndeny: a\n```\n")

    def test_crlf(self):
        s = cs.parse_scope(SPEC_OK.replace("\n", "\r\n"))
        self.assertEqual(len(s["allow"]), 2)


class JudgeTest(unittest.TestCase):
    def setUp(self):
        self.scope = cs.parse_scope(SPEC_OK)

    def test_allowed(self):
        ok, why = cs.judge("prototypes/09_strategy/scripts/editor/tool_x.gd", self.scope)
        self.assertTrue(ok)
        self.assertIn("prototypes/09_strategy/scripts/editor/**", why)

    def test_task_deny_beats_allow(self):
        ok, _ = cs.judge("prototypes/09_strategy/scripts/editor/editor_main.gd", self.scope)
        self.assertFalse(ok)

    def test_not_listed(self):
        ok, _ = cs.judge("prototypes/09_strategy/scripts/battle_sim.gd", self.scope)
        self.assertFalse(ok)

    def test_reports_always_allowed(self):
        ok, _ = cs.judge("docs/codex/reports/2026-11-24_TASK-999.md", self.scope)
        self.assertTrue(ok)
        ok, _ = cs.judge("docs/codex/reports/images/a.png", self.scope)
        self.assertTrue(ok)

    def test_global_deny(self):
        wide = cs.parse_scope("```scope\nallow: **\n```\n")
        for p in ["CLAUDE.md", "AGENTS.md", ".gitignore",
                  "prototypes/05_army/scripts/a.gd",
                  "prototypes/09_strategy/data/audio/local/hoshin.json",
                  "prototypes/09_strategy/native/SConstruct",
                  "docs/codex/tasks/TASK-003_check-scope.md",
                  "tools/test_check_scope.py"]:
            ok, _ = cs.judge(p, wide)
            self.assertFalse(ok, p)
        ok, _ = cs.judge("prototypes/09_strategy/README.md", wide)
        self.assertTrue(ok)

    def test_global_deny_beats_reports(self):
        s = cs.parse_scope("```scope\nallow: a\n```\n")
        ok, _ = cs.judge("CLAUDE.md", s)
        self.assertFalse(ok)


def git(cwd, *args):
    r = subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com",
                        "-c", "core.autocrlf=false", "-c", "core.quotepath=false", *args],
                       cwd=cwd, capture_output=True, text=True, encoding="utf-8")
    if r.returncode != 0:
        raise RuntimeError(r.stderr)
    return r.stdout


def write(root, rel, text="x\n"):
    p = os.path.join(root, *rel.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


class RepoTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        git(self.root, "init", "-q", "-b", "base")
        write(self.root, "prototypes/09_strategy/scripts/battle_sim.gd")
        write(self.root, "prototypes/09_strategy/scripts/editor/old.gd")
        write(self.root, "docs/codex/tasks/TASK-999.md", SPEC_OK)
        git(self.root, "add", "-A")
        git(self.root, "commit", "-q", "-m", "base")
        git(self.root, "switch", "-q", "-c", "codex/TASK-999")
        self.spec = os.path.join(self.root, "docs", "codex", "tasks", "TASK-999.md")

    def tearDown(self):
        self.tmp.cleanup()

    def run_main(self):
        return cs.main(["--spec", self.spec, "--base", "base", "--repo", self.root])

    def test_changed_paths_kinds(self):
        write(self.root, "prototypes/09_strategy/scripts/editor/new_committed.gd")
        git(self.root, "add", "-A")
        git(self.root, "commit", "-q", "-m", "c1")
        write(self.root, "prototypes/09_strategy/scripts/editor/old.gd", "changed\n")   # 未コミットの変更
        write(self.root, "prototypes/09_strategy/scripts/editor/日本語.gd")             # 追跡していない新規
        paths = cs.changed_paths("base", self.root)
        self.assertEqual(paths, sorted([
            "prototypes/09_strategy/scripts/editor/new_committed.gd",
            "prototypes/09_strategy/scripts/editor/old.gd",
            "prototypes/09_strategy/scripts/editor/日本語.gd",
        ]))

    def test_rename_shows_both_paths(self):
        git(self.root, "mv", "prototypes/09_strategy/scripts/battle_sim.gd",
            "prototypes/09_strategy/scripts/editor/battle_sim.gd")
        git(self.root, "commit", "-q", "-m", "mv")
        paths = cs.changed_paths("base", self.root)
        self.assertIn("prototypes/09_strategy/scripts/battle_sim.gd", paths)
        self.assertIn("prototypes/09_strategy/scripts/editor/battle_sim.gd", paths)

    def test_main_ok(self):
        write(self.root, "prototypes/09_strategy/scripts/editor/a.gd")
        write(self.root, "docs/codex/reports/2026-11-24_TASK-999.md")
        git(self.root, "add", "-A")
        git(self.root, "commit", "-q", "-m", "ok")
        self.assertEqual(self.run_main(), 0)

    def test_main_ng(self):
        write(self.root, "prototypes/09_strategy/scripts/battle_sim.gd", "changed\n")
        self.assertEqual(self.run_main(), 1)

    def test_main_no_changes(self):
        self.assertEqual(self.run_main(), 0)

    def test_main_bad_spec(self):
        write(self.root, "docs/codex/tasks/TASK-999.md", "範囲なし\n")
        git(self.root, "add", "-A")
        git(self.root, "commit", "-q", "-m", "bad")
        self.assertEqual(self.run_main(), 2)

    def test_main_bad_base(self):
        r = cs.main(["--spec", self.spec, "--base", "no-such-branch", "--repo", self.root])
        self.assertEqual(r, 2)


if __name__ == "__main__":
    result = unittest.main(exit=False, verbosity=1).result
    ok = result.wasSuccessful()
    print("OK" if ok else "NG")
    sys.exit(0 if ok else 1)
