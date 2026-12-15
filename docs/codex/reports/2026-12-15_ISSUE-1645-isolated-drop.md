# #1645 隔離窓の座標とレイヤーへの動画ドロップ

第1段階 #1563。#2218 の隔離窓で0本になった問題を再現。Windowsの非アクティブな隔離デスクトップで編集面は1920×1080、合成イベントは編集面の子を指したが取得Xは1734336896だった。排他窓なし、画面外のため変換開始なし。単純な座標差の補正も不安定。SubViewport内で入力を渡すと中央960,540を取得し、元試験の76件が成功した。製品側の判定は維持。

- layer1645order（C:/Users/Saito/.codex/worktrees/layer1645order/vahren-extension）、codex/1645-isolated-drop。起点34acec8a、仕様5a38d6e4、試験36ce1bb8。追加は tests/editor_issue_1645_isolated_drop.gd。公開関数、製品、原本の合否条件に変更なし。独立レビューで要修正なし。
- Godot 4.7.2、隔離デスクトップで VAHREN_REQUIRE_MEDIA_IMPORT=1、--audio-driver Dummy --rendering-method gl_compatibility --path prototypes/09_strategy --script res://tests/editor_issue_1645_isolated_drop.gd。check-only成功。継承した76件と追加18件の合計94成功0失敗。元試験単体でのOS座標依存は残る。
- 窓のfiles_dropped通知は中央で検証。位置指定は別に素材一覧の受け口 _drop_data へ動画を渡した。1920×1080と1366×768で、非同期処理中にマウスを動かしてもLayer2と3の2秒位置、映像選択、1回で取消を確認。現在の分離表示を記録したもので実機の分離オフ仕様は未確定。
- 実OSからのドラッグ、窓通知での段指定、作者手操作は未確認。手操作では音声付き動画を素材一覧からLayer2の2秒位置に落とし、ポインターを別の段へ移す。映像・音声の開始と選択を確認し、1回取り消す。
- 範囲検査は仕様確定後5a38d6e4から試験OK 1件、NG 0件。本線からは試験と報告OK 2件、新規仕様書のみ全体禁止NG 1件。3パスを個別照合。
