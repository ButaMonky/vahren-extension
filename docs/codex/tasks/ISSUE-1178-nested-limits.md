# #1178 子シーンの編集で上限を超える親を特定する
起点ae98e2b4、親 #1563。Claude #1567 の3f345956を引き継ぐ。参照の追加・差し替え・分割で親に及ぶ影響を調べ、深さと本数を区別し既存欄で知らせる。上限は維持。通常の共有・循環検査・再選択を確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_composition.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1178_nested_limits.gd
allow: prototypes/09_strategy/tests/editor_issue_1178_child_limit_notice.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1178-nested-limits.md
```
