# #2673 段階7a 報告：台本でマウスの位置・クリックを読む

- 仕様書：docs/codex/tasks/ISSUE-2673-stage7-mouse-input.md（段階7。rikky_module を参考にした機能。決めごと10点とも A に作者決定 2026-12-23）
- 変更：`cutscene_script_control.gd`（Lua に `input` を追加。1回ごとの環境だけに置く）、`cutscene_canvas.gd`（`input_snapshot`、`stage_point`、`stage_inside`）、`scenario_event_view.gd`（ゲームの演出画面でマウスを集めて渡す）
- 新規：`cutscene_script_input.gd`（写しと集める係）、試験 `tests/cutscene_script_s7_input_values.gd`・`tests/cutscene_script_s7_input_game.gd`
- 仕様書は独立点検の指摘10点を反映した

## できたこと
- 台本（スクリプト制御・テキストの `<?…?>`・カメラ・シーンチェンジの文、require した部品）から `input.mouse()` でマウスの位置（画面の中心が (0,0)、`obj.x` と同じ数え方）、画面の中か、左・右・中のボタンの押している・押した・離した・回数を読める
- 台本は見るだけで、クリック待ち・選択画面・▼・窓を隠す・履歴などの操作は今までどおり
- クリック待ちで止まっている間もマウスの値は動く。窓の外・後ろ・非表示ではボタンを離した扱い
- 場面が変わった最初のコマは回数 0。押していないボタンの「離した」は無視
- 書き出し・シーン再生の窓・戦闘の演出では決まった値（中央・押していない）
- 保存形式は変わらない

## 制限・補足
- 値は小数なので、本文に出すと `200.0` のように表示される
- 大きさの違うシーンへ切り替わった直後は、マウスを動かすまで位置が前のシーンの数え方のまま（仕様の「位置は残る」の範囲）
- 作者の下見（イベント編集の下見）でも同じ画面なので値が届く。演出エディターの下見（7b「マウスを試す」）はまだ

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s7_input_values（新規）39/0、s7_input_game（新規）55/0（値と画素）
- 回帰69本：s2〜s6 の全部、control_api、control_draw、object_motion_effects、選択画面・クリック待ち・再開の試験、window_roundtrip 876 など、失敗 0
- `check_issue_1606_story_choice` は普段の保存先だと前提の確認で1件落ち、空の保存先では 28/0。`editor_cutscene_choice_play` の終了時の leaked 16行は変更前から同じ
- 独立レビュー：承認（小さい指摘3点は任意）
