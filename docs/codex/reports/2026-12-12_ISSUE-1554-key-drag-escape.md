# 作業報告　#1554 展開したキーのドラッグをEscで取り消す

- Codex、2026-12-12。起点 `7c4e5b84`、枝 `codex/1554-key-drag-escape`、仕様 `docs/codex/tasks/ISSUE-1554-key-drag-escape.md`。
- 作業場所 `C:/Users/Saito/.codex/worktrees/audio-fx-package/vahren-extension`。関連 #1160・#669・#1158・#1222・#1244。

展開した帯のキーを横に動かしてEscを押しても、その後マウスを離すと移動が確定していた。Escでキー移動の確定待ちを解除する。押した時点のキー選択・再生位置、台本、履歴を維持する。通常のマウス解放ではキーを移動し、一回のUndo/Redoが使える。

- 変更は `cutscene_editor.gd` のタイムライン入力と専用試験 `editor_issue_1554_key_drag_escape.gd`。
- 修正前の専用試験は6件成功、取消・解放後の台本と履歴・選択保持の3件が不合格。修正後は9件合格。最終試験はビューポートへマウスとEscの入力を送り、タイムラインへのフォーカスも確認した。Windows Godot 4.7.2、Dummy音声、隔離OpenGLの画面ありでも合格。物理操作は未確認。
- 既存の帯と目印の取消9件、複数キー編集26件、別の場面への貼り付け9件に合格。構文検査・範囲検査NG 0。独立レビューで取り込みを止める所見なし。
