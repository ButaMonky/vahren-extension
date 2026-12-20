# ISSUE-1182 幅に収まらない同名の参照先を見分ける

通常の参照先選択で、同じイベント名・場面名を持ち、既存の表示幅に入らない候補だけ、イベントID／場面IDを先頭に出し、残りの名前を既存フォントの幅で収める。完全名と尺は既存ツールチップで読める。短い候補・一意名・既存の選択参照ID・下見結果・画面サイズやDPI設定・保存形式・現用は変更しない。

管理記録: #1182 comment-7881473719 / #228 comment-7881473902。起点 60605a9eb911cef9f9644be9a82b785f3296ce89。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_composition.gd
allow: prototypes/09_strategy/tests/acceptance/author_1182_long_reference_names.gd
allow: docs/codex/tasks/ISSUE-1182-long-reference-names.md
allow: docs/codex/reports/2026-12-20_ISSUE-1182-long-reference-names.md
```
