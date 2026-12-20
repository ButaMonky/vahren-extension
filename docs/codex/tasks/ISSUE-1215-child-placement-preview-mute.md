# ISSUE-1215 作者の下見で配置ごとに子の音を消す

作者下見で選んだ子の配置とその配下だけを消音する。同じ子を参照する別配置と親、映像を維持する。非表示、単独試聴、すべて解除、クリック待ちを保持。通常ゲームや作品、旧セーブ、配備の変更なし。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1215_preview_child_mute.gd
allow: docs/codex/tasks/ISSUE-1215-child-placement-preview-mute.md
allow: docs/codex/reports/2026-12-20_ISSUE-1215-child-placement-preview-mute.md
```
