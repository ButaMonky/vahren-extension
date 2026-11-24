# TASK-012：エディターに「効果」パネル（毒・足止めなどの数値を画面で決める）

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-01 の 4 番目（最後）**（`docs/codex/tasks/BATCH-01.md` の決まりに従う）
- 元のブランチ：**TASK-008 の作業ブランチ `codex/TASK-008-terrain-types-panel`**（008 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-012-effects-panel`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-012.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_effects_panel.gd`
- C++ は変えません。
- 設計の元：Claude Docs「D-01 地形と効果のデータの形（案）」の 2 章（効果の項目）

---

## 0. 何のための作業か
`data/effects.json`（毒・火傷・足止め・聖域など）の数値を、エディターの「データ」の窓の **「効果」タブ**で決められるようにします。

- 項目：名前・色・重なり方（`add` 足す／`max` 強い方／`refresh` 時間を戻す）・重ねる上限・続く秒数・間隔・1回の体力の増減・各倍率・耐性の名前・飛行は受けないか。
- 数の範囲を外れた値、知らない項目は受け付けない（理由の文字列を返し、何も変えない）。
- 効果を足せる。**地形・効果範囲・兵種のどこかで使われている効果は消せない**（`used_by` が使っている所を返す）。
- どれも「元に戻す」で戻せる。保存は v2 の形で、名前の文字の順に並べる。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/panel_effects.gd
allow: prototypes/09_strategy/scripts/editor/panel_effects.gd.uid
deny: prototypes/09_strategy/tests/editor_effects_panel.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

## 2. 変えること
同じフォルダの **`TASK-012.diff`** を `git apply docs/codex/tasks/TASK-012.diff` で当ててください（TASK-008 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/editor/panel_effects.gd`（新規） | 「効果」パネル。`select`・`current`・`set_field(key, value)`（`NUMBERS` の範囲で確かめる）・`add_effect`・`remove_effect`・`used_by`・`to_file_dict`・`save_to` |
| `scripts/editor/editor_main.gd` | `PANELS` に新しいパネルを足す（「地形の種類」の次） |

**追加の差分 `TASK-012-fix.diff`**（2026-11-24。Codex の停止報告 PR #15 を受けて Claude が作った）：
`used_by()` が兵種の `on_tags` を調べていなかった（仕様の「兵種が使う効果は消せない」と合っていなかった）。
`TASK-012.diff` を当てた後に、続けて `git apply docs/codex/tasks/TASK-012-fix.diff` を当てる。合格の試験にもこの場合を 3 件足した（35 → 38 件）。

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_effects_panel.gd` → `効果パネルの試験：成功 38、失敗 0`
2. `editor_terrain_panel.gd`（成功 42）・`editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. データの窓の「効果」タブの画面写真を1枚（無理なら「撮れなかった」と書く）。

画面なし：
4. `check_effect_data`（成功 31）・`check_effects`（`82ce807572a4cf71`）・`check_determinism`（`cb28a9fe94cc8b20`）が変わらない。

最後に：
5. `python tools/check_scope.py --spec docs/codex/tasks/TASK-012_effects-panel.md --base origin/codex/TASK-008-terrain-types-panel` → NG 0 件（008 を取り込んだ後なら `--base origin/prototypes-02-09`）。
6. `git status` がきれい。

## 4. やってはいけないこと
- `editor_effects_panel.gd` を変える。差分に入っていない変更をする。
- `data/effects.json` を試験のついでに書き換えて入れる。
