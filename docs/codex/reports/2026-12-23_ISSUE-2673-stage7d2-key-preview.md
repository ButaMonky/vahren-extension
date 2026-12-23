# #2673 段階7d-2 報告：下見の「マウスとキーを試す」

- 仕様書：docs/codex/tasks/ISSUE-2673-stage7d-key-input.md（7d-2・5.5。決めごと6 A）
- 変更：`cutscene_preview_mouse.gd`
- 新規：試験 `tests/cutscene_script_s7_key_preview.gd`

## できたこと
- 下見の切替を「マウスとキーを試す」にし、入の間だけキーボードとコントローラーも台本の `input.key` などに届く
- 入の間は、表にあるキーを下見が受け取り、押し続けの繰り返しも編集側（Space の再生・矢印の物の移動）へ抜けない
- Ctrl・Meta・Alt を押しながらの操作（Ctrl+Z など）と、入力欄にいる時の文字は今までどおり編集側へ通す
- 入にした時と下見を押した時は、欄に残った選択の枠を外す（キーが欄の文字や台本を書き換えないように。独立レビューの指摘から追加）
- 窓が後ろに回ると全部離した扱い。切の時はキーを一切取らない。切替は保存しない

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s7_key_preview（新規）34/0（画素と値。切の時は矢印で物が動く対照つき）
- 回帰：s7 の全部（39・55・30・99・15・63・67）、s6 の全部、control_api 160、object_guide 31、preview_lens 476、playback_menu 11、preview_row 40、preview_click 100、shortcut_settings 71：失敗 0
- editor_cutscene_toolbar 42/1 は変更前と同じ
- 独立レビュー：承認。指摘1（欄の枠が残る）は直して試験を足した。指摘2・3（試験の確認の追加）は任意
- 実物のコントローラーと、下見を別の窓に分けた状態は未確認
