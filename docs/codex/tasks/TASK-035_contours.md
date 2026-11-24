# TASK-035：等高線を表示する

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-03 の 4 番目（最後）**（`docs/codex/tasks/BATCH-03.md` の決まりに従う）
- 元のブランチ：**TASK-034 の作業ブランチ `codex/TASK-034-height-fix`**（034 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-035-contours`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-035.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_contours.gd`
- C++ は変えません。

---

## 0. 何のための作業か
同じ高さの所を結んだ線（等高線）を、エディターの「表示」から出せるようにします。坂の急さが色分けよりひと目で分かります。

- 高さを「間隔」（2・4・6・10・20。初期値 6）ごとの段に分け、となりのマスと段が違う所のマスの境目に白い線を引く。5 本に 1 本は太い線。
- 「表示」のメニューに「等高線」と、間隔の選択（ラジオボタン）を足す。
- 計算は `scripts/editor/contours.gd` に分ける（次の BATCH-04 の真上の画面でも使う）。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/contours.gd
allow: prototypes/09_strategy/scripts/editor/contours.gd.uid
allow: prototypes/09_strategy/scripts/editor/map_overlay.gd
deny: prototypes/09_strategy/tests/editor_contours.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-035.diff`** を `git apply docs/codex/tasks/TASK-035.diff` で当ててください（TASK-034 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/contours.gd`（新規） | `STEPS`・`MAJOR_EVERY`・`level_of(h, step)`・`edges(map, rect, step)` |
| `scripts/editor/map_overlay.gd` | `FLAG_CONTOUR` = 16・`contour_step`・`set_contour_step`・`clines`・`cmajor`。メニューに「等高線」と間隔。描画の置き場（cache）を `[面, 崖の線, 細い等高線, 太い等高線]` にする |

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_contours.gd` → `等高線の試験：成功 21、失敗 0`
2. `editor_mask.gd`（成功 24）・`editor_height_fix.gd`（成功 22）・`editor_height_brush.gd`（成功 29）・`editor_height_tools.gd`（成功 29）・`editor_map_settings.gd`（成功 39）・`editor_tile_import.gd`（成功 56）・`editor_tile_make.gd`（成功 43）・`editor_terrain_panel.gd`（成功 42）・`editor_effects_panel.gd`（成功 38）・`editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_marks.gd`・`editor_objects.gd`・`editor_gimmick.gd`・`editor_fort.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. 谷の地図（`data/maps/valley.json`）で等高線を出した画面写真を1枚（無理なら「撮れなかった」と書く）。

画面なし：
4. `check_determinism`（`cb28a9fe94cc8b20`）・`check_strategy`（`dcedb91280542acf`）・`check_terrain_effects`（`e98d8714e5bed192`）が変わらない。

最後に：
5. `python tools/check_scope.py --spec docs/codex/tasks/TASK-035_contours.md --base origin/codex/TASK-034-height-fix` → NG 0 件（034 を取り込んだ後なら `--base origin/prototypes-02-09`）。
6. `git status` がきれい。

## 4. やってはいけないこと
- `editor_contours.gd` を変える。差分に入っていない変更をする。
