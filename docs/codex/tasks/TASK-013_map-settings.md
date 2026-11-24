# TASK-013：地図の設定（名前・世界・既定の天気・曲）と、地図の検査

- 依頼した人：Claude
- 作業する人：Codex
- まとめ：**BATCH-02 の 4 番目（最後）**（`docs/codex/tasks/BATCH-02.md` の決まりに従う）
- 元のブランチ：**TASK-011 の作業ブランチ `codex/TASK-011-height-tools`**（011 を取り込んだ後なら `prototypes-02-09`）
- 作業ブランチ：`codex/TASK-013-map-settings`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-013.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/editor_map_settings.gd`
- C++ は変えません。

---

## 0. 何のための作業か
エディターの「データ」の窓のいちばん左に **「この地図」タブ**を作ります。

- **設定**：名前・世界（どの素材ライブラリの世界を使うか）・既定の天気・戦闘の曲の合図。地図ファイルの `"world"`・`"weather"`・`"bgm"` に入る（空なら書かないので、今の地図ファイルは変わらない）。元に戻せる。大きさを変えるボタンもここに置く。
- **天気**：地図の既定の天気があれば、戦闘の開始時にその天気のマップギミック（`data/strategy/rules.json` の weathers）を足す。戦略画面の戦闘は戦略画面の天気を使う（戦闘の設定に `"weather"` を入れて渡す）。
- **曲**：地図で曲の合図を決めていて、その曲が設定にあれば、それを流す。無ければ今まで通り自動で選ぶ。
- **検査**（`scripts/map_check.gd`）：歩きのユニットで調べる。
  - 配置区域に歩けるマスが無い（エラー）
  - 攻め側・守り側の配置区域が無い（注意）
  - 攻め側から守り側へ歩いて行けない（注意）
  - どの配置区域からも歩いて行けない場所（4 マス以上）がある（注意。例：城の地図では、角の塔が高くて北の城壁の上に行けない）
  - 結果を押すと、その場所へ画面が動く。保存したときにも検査し、注意があれば知らせる（保存は止めない）。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/scripts/map_check.gd
allow: prototypes/09_strategy/scripts/map_check.gd.uid
allow: prototypes/09_strategy/scripts/editor/panel_map.gd
allow: prototypes/09_strategy/scripts/editor/panel_map.gd.uid
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/battle_map.gd
allow: prototypes/09_strategy/scripts/data_loader.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_battle.gd
deny: prototypes/09_strategy/tests/editor_map_settings.gd
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```

（試験は `data/maps/_test_weather_….json` を作って最後に消します。残っていたら消してください。）

## 2. 変えること
同じフォルダの **`TASK-013.diff`** を `git apply docs/codex/tasks/TASK-013.diff` で当ててください（TASK-011 を当てた後の状態に当たる差分です）。当てたら下の一覧と見比べて、報告書に「確かめた」と書いてください。

| ファイル | 変えること |
|---|---|
| `scripts/map_check.gd`（新規） | `regions(map)`（歩いてつながっている所の番号）・`run(map)`（検査の結果の配列）・`MIN_ISLAND` = 4 |
| `scripts/editor/panel_map.gd`（新規） | 「この地図」パネル。`weathers`・`get_setting`・`set_setting(key, value)`・`run_check`・`focus` |
| `scripts/editor/editor_main.gd` | `PANELS` のいちばん前に新しいパネル。保存したときに検査して、注意の数を知らせる |
| `scripts/battle_map.gd` | `world`・`weather`・`bgm` を読んで書く（空なら書かない）。書く順は名前の次 |
| `scripts/data_loader.gd` | 地図の天気の台本を足す（戦闘の設定に `"weather"` があれば足さない）。`weather_gimmicks(id)` |
| `scripts/main.gd` | 地図の曲の合図があり、その曲が設定にあれば使う |
| `scripts/strategy/strategy_battle.gd` | 戦闘の設定に `"weather"` を入れる |

## 3. 確認の手順（全部やって、出力をそのまま報告書に貼る）
画面あり：
1. `res://tests/editor_map_settings.gd` → `地図の設定と検査の試験：成功 39、失敗 0`
2. `editor_tile_import.gd`（成功 56）・`editor_tile_make.gd`（成功 43）・`editor_height_tools.gd`（成功 29）・`editor_terrain_panel.gd`（成功 42）・`editor_effects_panel.gd`（成功 38）・`editor_history.gd`（成功 34）・`editor_authoring.gd`（成功 34）・`editor_check.gd`・`editor_marks.gd`・`editor_objects.gd`・`editor_gimmick.gd`・`editor_fort.gd`・`editor_codex_01.gd`（OK 40）を1回ずつ動かし、最後の行を貼る。
3. 城の地図（`data/maps/castle.json`）を開いて「この地図」→「地図を検査する」を押した画面写真を1枚（注意が 3 件出るはず。無理なら「撮れなかった」と書く）。

画面なし（戦闘の読み込みを変えるので、全部の照合値を確かめる）：
4. `check_determinism`（`cb28a9fe94cc8b20`）・`check_switch`（`cff916ab0a8e1e91`）・`check_strategy`（`dcedb91280542acf`）・`check_climb`（`13ab8986ad71cb77`）・`check_effects`（`82ce807572a4cf71`）・`check_terrain_effects`（`e98d8714e5bed192`）・`check_move_types`（`e451754a4e21329a`）・`check_effect_data`（成功 31）・`check_structures`

最後に：
5. `data/maps/` に `_test_weather_` で始まるファイルが残っていない。
6. `python tools/check_scope.py --spec docs/codex/tasks/TASK-013_map-settings.md --base origin/codex/TASK-011-height-tools` → NG 0 件（011 を取り込んだ後なら `--base origin/prototypes-02-09`）。
7. `git status` がきれい。

## 4. やってはいけないこと
- `editor_map_settings.gd` を変える。差分に入っていない変更をする。
- 今の地図ファイル（`data/maps/`）に設定を書き足して入れる。
