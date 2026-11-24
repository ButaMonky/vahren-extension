# TASK-003：範囲の検査の道具（check_scope.py）を作る

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（**PR #5 を取り込んだ後**のもの。`git log --oneline -5` に `828b1e9` が含まれていることを確かめる。含まれていなければ作業を始めずにユーザーに伝える）
- 作業ブランチ：`codex/TASK-003-check-scope`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-003.md`
- 合格の試験：`tools/test_check_scope.py`（**Claude が書いた。変えてはいけない**）

最初に `AGENTS.md` と `CLAUDE.md` を読み、`AGENTS.md` 3 章の「始め方」どおりに始めてください。

---

## 0. 何のための道具か
仕様書には「さわってよいファイル」が書いてあります。TASK-001 では、その外のファイルが変わっていました。
この道具は、**作業ブランチで変わったファイルが、仕様書で許したファイルだけか**を機械で調べます。
今後は、Codex が報告する前にこの道具を回し、Claude も確認のときに回します。

## 1. さわってよいファイル

```scope
allow: tools/check_scope.py
```

- 上の `scope` の欄（この形の書き方は 3 章）が、このタスクの「さわってよいファイル」です。報告書（`docs/codex/reports/`）はいつでも書いてよい。
- `tools/test_check_scope.py` は Claude が書いた合格の試験です。**1文字も変えない**（全体で禁止になっている。4 章）。
- ほかのファイルは変えない。特に `AGENTS.md`・`docs/codex/README.md` に使い方を書き足すのは Claude がやるので、書かない。

## 2. 作るもの
`tools/check_scope.py` を1つだけ作る。

- Python 3.10 以上の標準ライブラリだけで書く（`pip install` が要るものは使わない）。
- ファイルの頭に、日本語で「何の道具か・使い方」を数行のコメントで書く。
- 関数ごとに、何をするかを日本語のコメント（または docstring）で書く。
- 文字コードは UTF-8。日本語のファイル名を正しく扱う。

## 3. 仕様書の `scope` の欄の書き方（読み取る形）

（下の例は、この仕様書自身の欄と区別するため、行頭に空白を4つ入れて書いています。本物の欄は行頭から書きます）

    ```scope
    # コメント
    allow: prototypes/09_strategy/scripts/editor/**
    allow: prototypes/09_strategy/tests/editor_*.gd
    deny: prototypes/09_strategy/scripts/editor/editor_main.gd
    ```

- 仕様書の中に、**行頭（空白なし）**が ```` ```scope ```` の行で始まり、行頭が ```` ``` ```` の行で終わる欄が**ちょうど1つ**ある。行頭に空白がある ```` ```scope ```` は欄として数えない。
- 中の各行は、前後の空白を取ったうえで次のどれか：
  - 空行 → 無視
  - `#` で始まる → 無視
  - `allow: <型>` → 許すファイルの型を足す
  - `deny: <型>` → 禁止するファイルの型を足す
  - それ以外 → 誤り
- `allow:` が1つも無いのは誤り。
- 改行が `\r\n`（Windows）でも `\n` でも同じように読む。

## 4. 関数（この名前・引数・戻り値で作る。試験がこれを呼ぶ）

| 関数 | 何をするか |
|---|---|
| `glob_match(pattern: str, path: str) -> bool` | ファイルの道筋 `path` が型 `pattern` に**全体で**合うか |
| `parse_scope(spec_text: str) -> dict` | 仕様書の文字から `{"allow": [型...], "deny": [型...]}` を作る。書いた順に並べる。誤りなら `ValueError` を出す |
| `judge(path: str, scope: dict) -> tuple[bool, str]` | そのファイルを変えてよいか（真偽）と、理由の日本語（どの型に当たったか）を返す |
| `changed_paths(base: str, repo: str \| None = None) -> list[str]` | 作業ブランチで変わったファイルの一覧（重複なし・並べ替え済み・区切りは `/`） |
| `main(argv: list[str]) -> int` | コマンドとして動かす。戻り値が終了コード |

モジュールの中に、次の2つの定数を**この中身で**置く（試験が使う）：

```python
GLOBAL_DENY = ["CLAUDE.md", "AGENTS.md", ".gitignore", "prototypes/0[1-8]_*/**",
               "prototypes/*/data/audio/local/**", "prototypes/*/native/SConstruct",
               "docs/codex/tasks/**", "tools/test_check_scope.py"]
ALWAYS_ALLOW = ["docs/codex/reports/**"]
```

### 4-1. `glob_match` の型の決まり
- `path` の中の `\` は `/` に直してから比べる。
- `*`：`/` 以外の文字が0個以上
- `?`：`/` 以外の文字1個
- `[...]`：中の文字のどれか1個（`[1-8]` のような範囲も）
- `**`：`/` も含めて文字が0個以上
- `**/`：「0個以上のフォルダ」。`**/x.md` は `x.md` にも `p/q/x.md` にも合う
- それ以外の文字は、そのまま同じ文字に合う（`.` や `(` も文字として扱う）
- **全体で**合うときだけ真（`a.md` は `docs/a.md` に合わない。`docs` は `docs/a.md` に合わない）
- 作り方の例：型を正規表現に直して `re.fullmatch` を使う。`fnmatch` は `*` が `/` もまたぐので、そのままでは使えない。

### 4-2. `judge` の順番（上から順に調べ、最初に当たったもので決める）
1. `GLOBAL_DENY` のどれかに合う → 禁止（理由：「全体で禁止：<型>」）
2. 仕様書の `deny` のどれかに合う → 禁止（「仕様書で禁止：<型>」）
3. `ALWAYS_ALLOW` のどれかに合う → 可（「いつでも可：<型>」）
4. 仕様書の `allow` のどれかに合う → 可（「許可：<型>」）
5. どれにも合わない → 禁止（「許可の一覧に無い」）

理由の文字には、当たった型をそのまま含める（試験が確かめる）。

### 4-3. `changed_paths` が集めるもの
次の3つを合わせる（`repo` は git を動かすフォルダ。`None` なら今のフォルダ）：
1. `git diff --name-only --no-renames <base>...HEAD`（元のブランチから分かれた後のコミット。点は3つ）
2. `git diff --name-only --no-renames HEAD`（まだコミットしていない変更）
3. `git ls-files --others --exclude-standard`（まだ git に足していない新しいファイル）

- `--no-renames` を付けるのは、移動したファイルの「元の場所」も一覧に出すため（禁止されたファイルを動かすのも変更）。
- 日本語のファイル名が `"\346\227..."` のように化けないよう、git に `-c core.quotepath=false` を付ける。出力は UTF-8 として読む。
- git が失敗したとき（`base` が無いなど）は `RuntimeError` を出す。

### 4-4. `main` の動き
- 引数：`--spec <仕様書のファイル>`（必須）、`--base <元のブランチ>`（必須）、`--repo <フォルダ>`（省略可）。`argparse` を使う。
- 変わったファイルを1行ずつ表示する：`OK  <道筋>（<理由>）` または `NG  <道筋>（<理由>）`
- 最後に `結果：OK n 件、NG m 件` と表示する。
- 終了コード：NG が0件なら `0`、1件以上なら `1`。仕様書が読めない・`scope` の欄が誤り・git が失敗したときは、`エラー：<内容>` と表示して `2`。
- 変わったファイルが0件なら `結果：OK 0 件、NG 0 件` で `0`。
- ファイルの最後に `if __name__ == "__main__": sys.exit(main(sys.argv[1:]))` を置く。
- Windows の PowerShell で日本語が化けないよう、表示の前に `sys.stdout.reconfigure(encoding="utf-8")` を呼んでよい（呼ぶ場合は `main` の中で、失敗しても止まらないように）。

## 5. 確認の手順（全部やって、結果を報告書にそのまま貼る）
リポジトリの一番上で：

1. `python tools/test_check_scope.py` → 最後に `OK`、終了コード 0。
2. 自分の作業ブランチを検査する：
   `python tools/check_scope.py --spec docs/codex/tasks/TASK-003_check-scope.md --base origin/prototypes-02-09`
   → `tools/check_scope.py` と報告書だけが OK で並び、NG 0 件、終了コード 0。
3. わざと違反を作って NG になるか確かめ、**元に戻す**：
   - `prototypes/09_strategy/README.md` の末尾に1行足す → 2 と同じコマンドで NG 1 件・終了コード 1
   - `git checkout -- prototypes/09_strategy/README.md` で戻す → もう一度 2 を回して NG 0 件
4. `git status` がきれい。

## 6. やってはいけないこと
- `tools/test_check_scope.py` を変える・消す・名前を変える（試験を通すために試験を変えるのは、一番やってはいけないこと）。
- 試験に合わせるためだけの特別な処理（試験のファイル名を見て動きを変える、など）。
- `tools/check_scope.py` 以外のファイルを作る・変える（報告書は除く）。
- `pip install` が要るライブラリを使う。

## 7. 終わったときの状態（チェックリスト）
- [ ] `tools/check_scope.py` だけが増えている（`git diff --stat origin/prototypes-02-09...HEAD` で確かめる）
- [ ] 5 章の 1〜4 が全部できた
- [ ] 報告書：5 章のコマンドと出力をそのまま、迷った所と判断
- [ ] `AGENTS.md` 3 章の「終わり方」どおりに push して、プルリクエストを出した（取り込みはしない）
