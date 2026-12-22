# #2673 段階5d 報告：右パネルの残りの欄

- 仕様書：docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md（5d。9章の10点は作者の決定ですべて A）
- 変更：`cutscene_script_settings_rows.gd`
- 新規：試験 `tests/cutscene_script_s5_panel_more.gd`

## できたこと
- file・folder・旧 `--file:`・font・figure・text・string・value・colorlist・`--dialog:` の各種・group・separator・hide の欄と動き
- ファイルとフォルダーは作品のデータのフォルダー（`Assets.root`）からの相対の書き方だけを保存する（外・`..`・ドライブ名は保存せず、置き場所を案内する）。基準のフォルダー自身は "."
- 色の一覧は `fixed` なら最大数で固定、それ以外は 1〜最大数で足す・減らす。未指定の色は `col` の鍵を持たない
- 打ち替えていない欄は保存しない。読めない値は保存せず欄を戻す。書き込み上限・施錠・取り消しは 5c と同じ
- まとまりの開閉は作品に保存せず、編集画面を開いている間だけ覚える（同じ名前のまとまりが2つあっても別々に開閉する）

## 仕様に書かれていない所の決定
- ファイル選択で選べるのは画像・動画（json）・書体（スクリプトが読める種類に合わせた。音声は選べない）
- 文字・値の欄は欄を離れた時（1行の欄は Enter でも）に確定する。既存の右パネルの1行欄と同じ動き
- 書体の欄は OS の書体名の一覧。一覧に無い今の値も選択肢に足す

## 残した小さい点
- 作品のフォルダーの中の読めない種類（例：`.txt`）を選んだ時も「フォルダーの中に置いて」と案内する（文言が合わない）
- 打っている途中で Ctrl+S すると、その欄は入らない可能性がある（既存の文字欄も同じ。数値欄だけ保存前に確定する作り。必要なら別 Issue）

## 試験（Godot 4.7.2、Linux xvfb。leaked・SCRIPT ERROR なし）
- s5_panel_more（新規）162/0
- s5_panel 123/0、s5_header 83/0、s5_values 50/0、control_api 160/0、control_draw 30/0、object_motion_effects 237/0
- attached_effects 224/0、effect_alias 41/0、effect_bands 4223/0、filter_objects 2144/0、inspector_cache 28/0、window_roundtrip 876/0
- 既存の失敗（変更前と同数）：editor_issue_1645_effect_context 38/2、editor_issue_1650_preview_solid_contrast 427/32
- 独立レビュー：要修正1件（同じ名前のまとまりの開閉が混ざる）を直して試験を追加
