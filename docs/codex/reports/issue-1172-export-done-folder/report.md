# Issue #1172 書き出し成功後に今回のフォルダーを示す

## 変更
- `game_registration_editor.gd`：登録成功後、完了の窓を出す。窓には作品名、今回作った `game_<識別子>` フォルダー、［フォルダーを開く］、［場所をコピー］、「フォルダーを丸ごと渡し、受け取った人は中の game.json を選ぶ」の案内がある。登録画面が閉じても見えるよう、窓は親ノードの子にした。
- 開く・コピーは `open_folder`・`copy_text`（Callable）で差し替え可能。既定は `OS.shell_show_in_file_manager`・`DisplayServer.clipboard_set`。
- 成功後は書き出しの記憶を消し、同じ入力の2回目も新しいフォルダーを作る。失敗後の再試行で同じフォルダーを使う動きは維持。
- 書き出し方式・既存データ・登録の仕組み・`registered` 信号・#1170 の破棄確認・#1399 の誤り検査は変更なし。

## 試験
- 新規 `tests/editor_registration_export_done.gd`：15/0
- 既存の `editor_registration_discard_confirm` 28/0、`check_portable_game` 33/0、`check_export_blocks_inspector_errors` 59/0、`check_launcher_same_name_games` 12/0
- headless では実クリップボードを確かめられないため、コピー関数の呼び出しで確認。描画ありの実画面確認は未実施。
