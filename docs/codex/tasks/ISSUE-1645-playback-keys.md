# #1645 再生・停止と再生・一時停止の割り当て
第1段階 #1563 起点4bbe5491。[実機比較](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7676185520) と [Dotの報告](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7678745292)。Spaceは再生開始位置に戻る停止、Ctrl+Spaceは現在位置の一時停止。それぞれに主キー・予備キーを用意し、変更後の停止位置と解除、表示を確認。独立レビュー、関連試験、範囲とCI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_shortcuts.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_shortcut_settings.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-playback-keys.md
allow: docs/codex/reports/images/issue-1645-playback-keys.png
```
