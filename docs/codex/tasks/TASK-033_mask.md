# TASK-033：守りの道具（マスク）。塗った所を他の道具で変わらないようにする

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-03 の 2 番目**（`docs/codex/tasks/BATCH-03.md` の決まりに従う）
- 元のブランチ：**TASK-032 の作業ブランチ `codex/TASK-032-brush-falloff`**（032 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-033-mask`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-033.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_mask.gd`
- C++ は変えません。

---

## 0. 何のための作業か
城の土台や川を守ったまま、まわりだけを荒らしたり盛ったりしたいときのために、**守りの道具（V キー）**を作ります。

- 塗ったマスは、地形・高さ・岸の形が変わらない（`editor.set_cell` で止める）。物は守らない。
- 塗る形はほかの道具と同じ（ブラシ・四角・直線・塗りつぶし）。「守る」「外す」を選ぶ。
- 条件でまとめて守る：高さ □ 以上・高さ □ 以下・この地形。反転・全部外す。「守りを効かせる」を外すと一時的に無効。
- 守った所は青く表示する（表示 →「守った所」。守りの道具を選ぶと自動で表示）。
- 守りは**地図ファイルに保存しない**。元に戻すの記録にも入れない（選んだ範囲と同じ扱い）。別の地図を開くと消える。素材のタイルを読み直したときは残る。
- 道具の番号：「配置区域」の次（8 番）に入れる。今の 0〜7 番と、最後の「素材」は変わらない（今の試験が番号で道具を選んでいるため）。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/tool_mask.gd
allow: prototypes/09_strategy/scripts/editor/tool_mask.gd.uid
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/map_overlay.gd
deny: prototypes/09_strategy/tests/editor_mask.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-033.diff`** を `git apply docs/codex/tasks/TASK-033.diff` で当ててください（TASK-032 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/tool_mask.gd`（新規） | 守りの道具。`mode`（0 守る / 1 外す）・`protect_height`・`protect_terrain`・`invert`・`clear`・`pick`・`status_text` |
| `scripts/editor/editor_main.gd` | `TOOLS` の「配置区域」の次に守りの道具。`mask`・`mask_enabled`。`set_cell` で守ったマスを変えない。`mask_count`・`is_masked`・`mask_set`・`mask_where`。`_load_map(m, keep_mask)`（`reload_tileset` は守りを残す） |
| `scripts/editor/map_overlay.gd` | 表示の「守った所」（`FLAG_MASK` = 8）。表示のメニューを開くたびに印を今の状態に合わせる |

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_mask.gd` → `守りの試験：成功 24、失敗 0`
2. `editor_height_brush.gd`（成功 29）・`editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_marks.gd`・`editor_objects.gd`・`editor_gimmick.gd`・`editor_fort.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. 川を守って、まわりの高さを上げた画面写真を1枚（無理なら「撮れなかった」と書く）。

最後に：
4. `python tools/check_scope.py --spec docs/codex/tasks/TASK-033_mask.md --base origin/codex/TASK-032-brush-falloff` → NG 0 件（032 を取り込んだ後なら `--base origin/prototypes-02-09`）。
5. `git status` がきれい（`editor_objects.gd` が作る `library/テスト用` が残っていたら消す）。

## 4. やってはいけないこと
- `editor_mask.gd` を変える。差分に入っていない変更をする。道具の順番を変える。
