# TASK-010：模様の画像と型紙から、地形タイル（16 枚形式）を自動で作る

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-02 の 2 番目**（`docs/codex/tasks/BATCH-02.md` の決まりに従う）
- 元のブランチ：**TASK-009 の作業ブランチ `codex/TASK-009-tile-import`**（009 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-010-tile-make`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-010.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_tile_make.gd`
- C++ は変えません。
- 決めたこと（ユーザーと相談済み）：境目の形は、Claude が作った**型紙から選ぶ**（なめらか・ギザギザ・まっすぐ・波の 4 種類）。縁の色と太さも選べる。

---

## 0. 何のための作業か
16 枚形式の絵を一から描くのは大変です。この作業で、**くり返せる模様の画像を 1 枚**選ぶだけで、16 枚形式を自動で作れるようにします（今まで Python の `tools/gen_placeholder_tiles.py` がやっていたことの代わり）。

- 型紙（境目の形）は画像ファイルではなく、`tile_sheet.gd` の計算で作る（乱数は使わず、同じ入力なら必ず同じ絵）。
- 作った絵は TASK-009 と同じく素材ライブラリに入り、すぐ地図に描ける。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/tile_sheet.gd
allow: prototypes/09_strategy/scripts/editor/tool_assets.gd
deny: prototypes/09_strategy/tests/editor_tile_make.gd
deny: prototypes/09_strategy/library/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-010.diff`** を `git apply docs/codex/tasks/TASK-010.diff` で当ててください（TASK-009 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/tile_sheet.gd` | `STENCILS`・`STENCIL_NAMES`（型紙 4 種類）・`hash01`（決まった値を返す小さなハッシュ）・`stencil_on` を 4 種類に・`make(pattern, stencil, rim, rim_w)` |
| `scripts/editor/tool_assets.gd` | 「地形タイル」タブに「模様の画像から作る」（型紙・縁の色・太さ）。`make_stencil`・`make_rim`・`make_rim_w`・`make_tile(path, id)` |

決まり（差分の中身の説明。Codex が自分で変えないこと）：模様は、タイルの中の点の位置でくり返して使う（`pattern.get_pixel(px % 幅, py % 高さ)`）。色は不透明にする。縁は「この地形でない点」から太さ以内の点。

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_tile_make.gd` → `タイル作成の試験：成功 43、失敗 0`
2. `editor_tile_import.gd`（成功 56）・`editor_history.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. 「模様の画像から作る」で 1 つ作った画面写真を1枚（無理なら「撮れなかった」と書く。作ったタイルは消しておく）。

最後に：
4. `prototypes/09_strategy/library/` の中に `試験_` で始まるフォルダが残っていない。
5. `python tools/check_scope.py --spec docs/codex/tasks/TASK-010_tile-make.md --base origin/codex/TASK-009-tile-import` → NG 0 件（009 を取り込んだ後なら `--base origin/prototypes-02-09`）。
6. `git status` がきれい。

## 4. やってはいけないこと
- `editor_tile_make.gd` を変える。差分に入っていない変更をする。型紙を自分で足す。
