# #2673 段階5c 報告：右パネルの数値・チェック・選択・色の欄

- 仕様書：docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md（5c。9章の10点は作者の決定ですべて A）
- 新規：`cutscene_script_settings_rows.gd`（設定の欄）、試験 `tests/cutscene_script_s5_panel.gd`
- 変更：`cutscene_filter_options.gd`（文の欄と設定の欄を `StoryScriptBlock_<group>` の VBox にまとめる）
- 範囲外の変更（理由つき）：`cutscene_script_header.gd` の `stored_of` に読む側の上限を追加、`tests/cutscene_script_s5_header.gd` に1件追加。5b のレビューの申し送り（手で作った巨大な `script_values` で毎コマの写しが重くなる）を、書き込み上限と同時に閉じるため

## できたこと
- つまみ・チェック・選択・色（旧 `--track0:`／`--check0:`／`--color:`、`--dialog:` の `/chk`・`/col` を含む）、information、区切りの選択、全部を既定に戻すボタン
- 欄は頭書きの読み結果が変わった時だけ作り直し、文の入力欄は作り直さない。取り消しは既存の欄と同じ（つまみのドラッグは履歴1件）
- 書き込み上限（合計 64 KiB・256 鍵）を超えて増える書き込みは断り、欄を戻して理由を出す。すでに超えた手書きの作品でも増えない変更は通す
- 読む側の上限：鍵 256 個まで、配列・表は 256 個まで、入れ子を合わせて要素 4096 個まで、文字は 64 KiB（UTF-8）まで。越えた値は既定値になる

## 仕様との違い
- 区切りの選択欄の部品名は `StoryScriptBlockPicker_<group>`（部品名に "@" が使えないため）
- alpha 付きの色は、色の欄の下に「不透明度」のつまみ（0〜255）を足した（色の欄が RGB だけのため）
- 未指定の色の見本は透明な白にした（白を選んだ時に「同じ色」と扱われて入らないのを防ぐ。レビュー指摘）

## 注意（この段階だけの状態）
- group・separator・hide・colorlist・file などの欄は 5d。hide の条件がある項目も今は表示される

## 試験（Godot 4.7.2、Linux xvfb。leaked・SCRIPT ERROR なし）
- s5_panel（新規）123/0、s5_header 83/0、s5_values 50/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0、段階2〜4 の試験：失敗 0
- attached_effects 224/0、effect_alias 41/0、effect_bands 4223/0、filter_objects 2144/0、inspector_cache 28/0、window_roundtrip 876/0、image_lock_display 52/0
- 既存の失敗（変更前の版でも同数）：editor_issue_1645_effect_context 38/2、editor_issue_1650_preview_solid_contrast 427/32
- 独立レビュー：承認。指摘（読む側の上限の抜け道・文字数とバイト数・試験の甘さ・未指定の色に白が入らない）は直した
