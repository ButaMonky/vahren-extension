# #656 区域名を変更しても明示ギミック開始条件を保つ

通常区域名変更で、同じ地図の編集済みギミック開始条件を新しい区域名へ追従させる。完全一致の明示 trigger.area だけ。同じ通常メタ履歴で既存の区域と一緒に編集する。重複名での拒否、既存台本・別区域・同名を含むLua・別地図、通常戦闘を対照とする。ID方式、Lua本文、別種類トラック、削除、保存/現用は対象外。
#656 comment-7882253662 / comment-7882259494、#228 comment-7882259162。

```scope
allow: prototypes/09_strategy/scripts/editor/tool_area.gd
allow: prototypes/09_strategy/tests/editor_region_workflow.gd
allow: docs/codex/reports/2026-12-20_ISSUE-656-area-rename-trigger.md
```
