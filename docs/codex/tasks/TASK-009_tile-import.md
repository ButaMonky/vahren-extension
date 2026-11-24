# TASK-009：地形タイルの画像を素材ライブラリに取り込み、間違いを調べて見本を出す

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-02 の 1 番目**（`docs/codex/tasks/BATCH-02.md` の決まりに従う）
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` に BATCH-02 を入れたコミットがあること）
- 作業ブランチ：`codex/TASK-009-tile-import`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-009.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_tile_import.gd`
- C++ は変えません。
- 決めたこと（ユーザーと相談済み）：地形タイルの絵は**素材ライブラリ**に、世界ごとに入れる（物の絵・音と同じ）。今の `assets/` と `data/tileset.json` のタイルはそのまま読める。

---

## 0. 何のための作業か
今は地形の絵（16 枚形式、128×64）を足すには、`assets/` に PNG を置いて `data/tileset.json` を手で書くしかありません。
この作業で、エディターの「素材」の道具に **「地形タイル」タブ**を作り、画面から取り込めるようにします。

- 取り込んだ絵は `library/<世界>/tiles/<名前>.png`、性質は `library/<世界>/library.json` の `"tiles"` に入る。
- 性質：名前・液体か（水面のように平らか）・段を落ちるときの色・重なり順（どの層のすぐ上か）・この絵で描く地形。
- 取り込む前に絵を調べる：大きさ（128×64）・ひし形の外の色・0 番に色・15 番の穴・空の番号。大きさが違うか、問題があれば取り込まない。
- 16 枚の並びと、「下の地形の上に丸く置いたとき」の境目の見本を出す。
- 戦闘とエディターは、`tileset.json` に素材ライブラリのタイルを足して読む（`Library.tileset_with_tiles`）。地形と同じ名前のタイルがあれば、その地形はその絵で描く。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/tile_sheet.gd
allow: prototypes/09_strategy/scripts/tile_sheet.gd.uid
allow: prototypes/09_strategy/scripts/library.gd
allow: prototypes/09_strategy/scripts/tileset.gd
allow: prototypes/09_strategy/scripts/data_loader.gd
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/tile_library.gd
allow: prototypes/09_strategy/scripts/editor/tile_library.gd.uid
allow: prototypes/09_strategy/scripts/editor/tool_assets.gd
deny: prototypes/09_strategy/tests/editor_tile_import.gd
deny: prototypes/09_strategy/library/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

（`.uid` は Godot が自動で作るので、できていたら一緒に入れてください。試験は `library/試験_…` という世界を作って最後に消します。**`library/` の中のファイルを入れてはいけません**。残っていたら消してください。）

## 2. 変えること
同じフォルダの **`TASK-009.diff`** を `git apply docs/codex/tasks/TASK-009.diff` で当ててください。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/tile_sheet.gd`（新規） | 16 枚形式の計算：`inside`（ひし形の中か）・`split`（16 枚に切る）・`check`（間違いの一覧）・`corner_bits`・`preview`（境目の見本）・`stencil_on`（まっすぐの境目。見本の地図の端に使う）・`fall_colors` |
| `scripts/library.gd` | `load_tiles()`（全部の世界の地形タイル）・`tileset_with_tiles(def)`（tileset に足した複製）。アトラスの画像が無い世界では読まない |
| `scripts/tileset.gd` | `layer_of`：`terrain_layer` に無い地形は、同じ名前の層があればそれで描く |
| `scripts/data_loader.gd`・`editor/editor_main.gd` | tileset を `Library.tileset_with_tiles` で読む。エディターに `reload_tileset()` |
| `scripts/editor/tile_library.gd`（新規） | 世界の地形タイルを足す（`add_image`・`import_png`）・変える（`set_field`）・消す（`remove`）。library.json の書き出し（`to_text`） |
| `scripts/editor/tool_assets.gd` | 「地形タイル」タブ（取り込み・一覧・性質・並び・境目の見本・消す）。`import_tile`・`set_tile`・`remove_tile`・`tile_id_from`・`preview_image` |

決まり（差分の中身の説明。Codex が自分で変えないこと）：
- 重なり順：tileset に同じ名前の層があれば、絵だけを置き換えて順はそのまま。無ければ `above` の層のすぐ上、`above` が無ければいちばん上。
- 地形タイルの性質の変更は、元に戻すの記録に入れない（物の絵・音と同じ。ファイルを直接変える）。

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり（`--rendering-driver opengl3` を付けた console.exe）：
1. `res://tests/editor_tile_import.gd` → `タイル取り込みの試験：成功 56、失敗 0`
2. `editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）・`editor_objects.gd`・`editor_terrain_panel.gd`（成功 42）・`editor_effects_panel.gd`（成功 38）・`check_terrain_library.gd` を1回ずつ動かし、最後の行を貼る。
3. エディターの「素材」→「地形タイル」タブの画面写真を1枚（無理なら「撮れなかった」と書く）。

画面なし：
4. `check_determinism`（`cb28a9fe94cc8b20`）・`check_switch`（`cff916ab0a8e1e91`）・`check_strategy`（`dcedb91280542acf`）・`check_terrain_effects`（`e98d8714e5bed192`）が変わらない。

最後に：
5. `prototypes/09_strategy/library/` の中に `試験_` で始まるフォルダが残っていない。
6. `python tools/check_scope.py --spec docs/codex/tasks/TASK-009_tile-import.md --base origin/prototypes-02-09` → NG 0 件。
7. `git status` がきれい。

## 4. やってはいけないこと
- `editor_tile_import.gd` を変える。差分に入っていない変更をする。
- `library/` や `data/` のファイルを入れる。
