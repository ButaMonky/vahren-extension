# #2673 段階6g 報告：カメラ制御のスクリプト制御

- 仕様書：docs/codex/tasks/ISSUE-2673-stage6-shader-audio.md（6g・3.8。決定9 A：カメラ制御の帯に「スクリプト制御」を付ける）
- 変更：`cutscene_camera_control.gd`（`state` に場面の情報 `scene` を追加、付けた効果を上から順に掛け、スクリプト制御を呼ぶ）、`cutscene_script_control.gd`（`apply_camera`）、`cutscene_sample.gd`（`_active_cameras` が場面の情報を渡すだけ）、`cutscene_effect_menu.gd`（帯の「カメラ効果」に「スクリプト制御」を追加）
- 新規：試験 `tests/cutscene_script_s6_camera.gd`
- 既存の試験の期待の変更：`editor_issue_1645_camera_panel.gd`（下に理由）

## できたこと
- カメラ制御の帯に「スクリプト制御」を付けると、文で `obj.getoption("camera_param")` を読み、値を変えて `obj.setoption("camera_param", 表)` で書き戻すとカメラが動く（位置 x/y/z、目標 tx/ty/tz、上向き ux/uy/uz、回転 rz、焦点距離 d）
- 手ぶれなど他のカメラ効果と一緒に使え、上から順に掛かる（文は前の効果の後の値を読む）。スクリプト制御が無い作品の見た目は変わらない
- 文では描く・読み込む・効果・画素・shader は何もしない。`getaudio` は使える
- 保存形式は付けた効果の一覧に項目が増えるだけ

## 制限・仕様に無い決め
- `obj.ox`・`rz`・`zoom` はカメラに効かない（仕様 3.8 のとおり camera_param だけ）。`obj.x/y/z` は 0
- 数は ±1000万に収める。数でない値・無限大・0 以下の `d`・長さ 0 の上向きは無視。焦点距離は 1 以上（ほぼ 0 だと後ろの効果で無限大になるため。独立レビューの指摘）
- 文の誤り・終わらない文はカメラを変えず、知らせは1回

## 既存の試験の期待を変えた理由
- `editor_issue_1645_camera_panel` は帯のメニューを実機の一覧と完全一致で照合していて、決定 A で項目を足すと必ず落ちる（6f と同じ）。完全一致のまま、自前の「スクリプト制御」を実機の3項目の後ろに足す期待に直した（照合を弱めてはいない）。このファイルは仕様 6g の触るファイルの外

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s6_camera（新規）94/0（再生と下見の実際の画素、rz 正で反時計回り、効果の順、誤りの文、極端な値、追加の一覧、保存と読込）
- editor_issue_1645_camera_panel 51/0
- s6 の全部（scene 133、compute 167、shader_render 182、shader_guard 132、shader_check 272、audio 94、require 88）、control_api 160、control_draw 30、object_motion_effects 237、s5 の6本、camera_effects 24、camera_lights 91、mmd_object 87、1563_camera_control 66、check_cutscene_camera_path 16、同 shake 18、window_roundtrip 876、filter_objects 2173、object_catalog 37、attached_effects 224、effect_selection 91、blank_menu 89：失敗 0
- editor_cutscene_camera_path・editor_cutscene_camera_shake の失敗 2 件ずつは変更前でも同じ
- 独立レビュー：要修正（焦点距離の下限）を直し、試験を1件足した。PR #2751 とは cutscene_effect_menu.gd・cutscene_sample.gd の別の行で、自動で取り込める見込み

## 気づいたこと（今回は触っていない）
- カメラの文の `obj.layer` は仕様どおり `camera.layer`、物の文は `track.layer + 1` で、1 ずれて見える
