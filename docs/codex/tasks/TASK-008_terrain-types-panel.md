# TASK-008：エディターに「地形の種類」パネル（重さ・印・効果を画面で決める）

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-01 の 3 番目**（`docs/codex/tasks/BATCH-01.md` の決まりに従う）
- 元のブランチ：**TASK-005b の作業ブランチ `codex/TASK-005b-move-types`**（005b を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-008-terrain-types-panel`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-008.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_terrain_panel.gd`
- C++ は変えません。
- 設計の元：Claude Docs「D-01 地形と効果のデータの形（案）」・ロードマップの段階 1

---

## 0. 何のための作業か
TASK-005c で地形のデータに「重さ（`cost`。null なら通れない）・印（`tags`）・効果（`effects`）」が入りました。
今はこれを JSON を手で書いて変えるしかありません。この作業で、エディターの「データ」の窓に **「地形の種類」タブ**を作り、画面で決められるようにします。

- **全体**（`data/terrains.json` を変える）と、**この地図だけ**（地図の `terrain_overrides` に書く）を切り替えられる。
- 名前・色・入れるか・重さ（1〜99）・印・効果（効果の名前と重ねる数）を変えられる。どれも「元に戻す」で戻せる。
- 地形を足せる（名前は英小文字で始まり、英小文字・数字・`_` だけ）。
- 前の TASK-007 で作った「地形の一覧（見るだけ）」パネル（`panel_terrain_list.gd`）は、このパネルに置き換えて消す。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/panel_terrain_types.gd
allow: prototypes/09_strategy/scripts/editor/panel_terrain_types.gd.uid
allow: prototypes/09_strategy/scripts/editor/panel_terrain_list.gd
allow: prototypes/09_strategy/scripts/editor/panel_terrain_list.gd.uid
allow: prototypes/09_strategy/tests/editor_history.gd
deny: prototypes/09_strategy/tests/editor_terrain_panel.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

（`panel_terrain_list.gd` は「消す」ために許可しています。`.uid` は Godot が自動で作るので、できていたら一緒に入れてください。`editor_history.gd` は、Claude が書き直した 1 行の差分を当てるために許可しています。）

## 2. 変えること
同じフォルダの **`TASK-008.diff`** を `git apply docs/codex/tasks/TASK-008.diff` で当ててください（TASK-005b を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/panel_terrain_types.gd`（新規） | 「地形の種類」パネル。`select`・`set_mode`（`MODE_ALL`=0 全体／`MODE_MAP`=1 この地図だけ）・`current`・`set_name`・`set_color`・`set_cost(enter, cost)`・`set_tags`・`set_effects`・`clear_override`・`add_terrain`・`to_file_dict`・`save_to`。変更は `editor.push_custom` で記録（元に戻せる）。だめな値のときは理由の文字列を返し、何も変えない |
| `scripts/editor/editor_main.gd` | `PANELS` を新しいパネルに差し替える |
| `scripts/editor/panel_terrain_list.gd` | 消す（`git rm`） |
| `tests/editor_history.gd` | タブの名前の確認を「地形の種類」に変える（Claude が書いた） |

決まり（差分の中身の説明。Codex が自分で変えないこと）：保存する形は v2（`passable`・`move_cost` は書かない。読むときに `EffectData.terrains_v2` が足す）。「この地図だけ」の変更は地図の保存に入る（`data/terrains.json` は変えない）。

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり（`--rendering-driver opengl3` を付けた console.exe）：
1. `res://tests/editor_terrain_panel.gd` → `地形の種類パネルの試験：成功 42、失敗 0`
2. `editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）・`editor_objects.gd`・`editor_gimmick.gd`・`editor_marks.gd`・`editor_fort.gd` を1回ずつ動かし、最後の行を貼る。
3. エディターを開き、データの窓の「地形の種類」タブの画面写真を1枚、報告書に付ける（`docs/codex/reports/` に png。無理なら「撮れなかった」と書く）。

画面なし：
4. `check_terrain_effects`（`e98d8714e5bed192`）・`check_move_types`（`e451754a4e21329a`）・`check_determinism`（`cb28a9fe94cc8b20`）が変わらない。

最後に：
5. `python tools/check_scope.py --spec docs/codex/tasks/TASK-008_terrain-types-panel.md --base origin/codex/TASK-005b-move-types` → NG 0 件（005b を取り込んだ後なら `--base origin/prototypes-02-09`）。
6. `git status` がきれい。

## 4. やってはいけないこと
- `editor_terrain_panel.gd` を変える。差分に入っていない変更をする。
- `data/terrains.json` を試験のついでに書き換えて入れる（試験は `user://` に保存します）。
