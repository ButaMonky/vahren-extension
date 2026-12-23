# #2673 段階7d-1 報告：台本でキー・コントローラーを読む

- 仕様書：docs/codex/tasks/ISSUE-2673-stage7d-key-input.md（決めごと6点とも A に作者決定 2026-12-23。独立点検の指摘10点を反映）
- 変更：`cutscene_script_input.gd`（キーの名前の対応 `key_change`、集める係にキー・スティックを追加）、`cutscene_script_control.gd`（Lua に `input.key`・`input.presses`・`input.stick`）、`scenario_event_view.gd`（`_input` の中身を `_handle_input` に分け、ゲームの操作の後に台本へ届ける）
- 新規：試験 `tests/cutscene_script_s7_key_values.gd`・`tests/cutscene_script_s7_key_game.gd`

## できたこと
- 台本から、役割の名前（ok・cancel・up など）とキーの名前（z・space など）の両方で、押している・押した・離したを読める（`input.key`）。場面で押した回数（`input.presses`）、左スティックの傾き（`input.stick`、遊び 0.2）
- キーボードとコントローラーは、役割の名前なら同じ台本で動く。決定は Enter・Space・下のボタン、取消は Esc・右のボタン（固定）
- 台本は見るだけで、今のキー操作（話送り・選択画面・窓を隠す・履歴など）は変わらない。選択画面などが使ったキー、窓を隠している間のキーは台本に届けない
- 押した決定で場面や台詞が変わった時は数えない（次の場面の回数は 0、マウスと同じ）
- 押し続けの繰り返し（echo）は数えない。左右の Shift・Ctrl は別に数える。窓が後ろに回った・隠した・履歴を開いた時は全部離した扱い
- 書き出し・戦闘の演出では「何も押していない」。保存形式は変わらない

## 制限
- コントローラーで話を進める（十字・下のボタン）は 7d-3。7d-1 では十字は今までどおり会話ボタンの枠を動かす
- 演出エディターの下見で試す切替は 7d-2
- 文字入力（日本語入力）は扱わない
- コントローラーを抜いた時の後始末は無い（7d-3 で `joy_connection_changed` を見る予定）

## 試験（Godot 4.7.2、Linux xvfb、opengl3。leaked・SCRIPT ERROR なし）
- s7_key_values（新規）63/0、s7_key_game（新規）67/0（値と画素）
- 回帰：s7 の5本、s6 の8本、s5 の6本、control_api 160、window_roundtrip 876、選択画面・クリック待ち・再開・会話操作の試験：失敗 0
- 関係しそうな 88 本中 13 本（editor_* の一部）は変更前でも同じ失敗
- 独立レビュー：承認（小さい指摘2点は任意）
