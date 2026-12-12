# ISSUE-1554 演出のキー移動をEscで取り消す

- Codex、起点 `7c4e5b84`、枝 `codex/1554-key-drag-escape`。親 #1160、関連 #669・#1158・#1222・#1244。
- 展開した帯のキーをつかんで横に動かす途中にEscを押すと、次にマウスを離しても移動を確定しない。選んだキー・台本・履歴を維持する。
- Escを押さず確定するドラッグと、その一回分のUndo/Redoを既存どおり利用できる。既存の帯・目印のEsc取消、再生位置の操作、選択のルールは維持する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1554_key_drag_escape.gd
allow: prototypes/09_strategy/tests/editor_issue_1554_key_drag_escape.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1554-key-drag-escape.md
```
