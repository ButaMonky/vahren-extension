# #2673 段階6a 報告：require と作品のフォルダーの切り替え

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6a、3.1〜3.2。8章の10点は作者の決定ですべて A）
- 新規：`cutscene_script_require.gd`（部品の読み込み）、`cutscene_script_root.gd`（作品のフォルダーの切り替え）、試験 `tests/cutscene_script_s6_require.gd`
- 変更：`bridge.gd`（core の setter）、`cutscene_script_control.gd`、`cutscene_script_assets.gd`、`cutscene_script_settings_rows.gd`、`cutscene_object_motion_effects.gd`、`scenario_assets.gd`、`strategy_map_editor.gd`

## できたこと
- `require("名前")` で作品の `scripts/` の `.lua` を読み、文と同じ囲い（サンドボックス）で動かす。`a.b` は `scripts/a/b.lua`
- 守り：循環・深さ 8 段・32 個・1 個 64 KiB／合計 256 KiB・1 回の文で読みに行くのは 64 回まで・バイトコード（機械向けの形）は断る。命令数の上限は本体と合計
- `..`・絶対パス・ドライブ名・UNC は断る。作品に無ければ同梱（`res://data/strategy/scripts/`）を見る。絶対の書き方は `res://data/strategy` 以下だけ許す
- 遊ぶ時・制作時・持ち出し作品で、スクリプトが読む基準のフォルダーを切り替える（持ち出しでない作品は同梱のまま）
- 持ち出しで `scripts/` の `.lua` を深さ 8 まで写す（リンクはたどらない）。失敗したら写した物を消す
- `obj.module` は nil を返してログを出す（DLL 部品は作らない、決定10）

## 試験（Godot 4.7.2、Linux xvfb。leaked・SCRIPT ERROR なし）
- s6_require（新規）88/0
- control_api 160/0、control_draw 30/0、object_motion_effects 237/0、s5 の6本・s2〜s4 の20本：失敗 0
- 持ち出し・bridge：portable_scenario 27、portable_game 47、export_blocks 59、bridge_workshop_entry 13、campaign_endings 101 ほか：失敗 0
- 変更前の版でも同じ失敗（今回の原因ではない）：returning_tide_portable_f5、audit_gimmick_sprite_portability、editor_portable_play_save_assets・_paths、editor_harbor_portable_siege_resume、issue_1169 の2本、authored_scenario_roundtrip、game_save_profiles、editor_strategy_author_menus、ほか既知の 4 本
- 独立レビュー：承認。指摘（持ち出しでリンクをたどる）は直して試験を追加

## 残した小さい点
- 持ち出し作品の編集中、ファイル選択で同梱の素材を選ぶと断られる見込み（文に相対名を書けば読める）
- 同梱の `scripts/` がまだ無いので、同梱へのフォールバックの試験は「無い時」だけ
