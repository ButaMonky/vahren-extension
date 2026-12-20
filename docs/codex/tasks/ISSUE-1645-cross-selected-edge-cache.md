# ISSUE-1645 Warm plain text right-edge inspector

Scope: #1645 comment-7883806055 and #228 comment-7883806347. Only a different ordinary single unlinked plain text band with prepared clean fields can restore its inspector before applying a validated right-edge trim. Preserve cold and stale behavior, selection, exact bounds, text, click-only, linked and multiple selections, preview and Undo/Redo. Verify ordinary author interactions and draw timings. No deployment.

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_1645_cross_selected_edge_cache.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1645-cross-selected-edge-cache.md
```
