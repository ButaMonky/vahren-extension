# #658 Align default feet for newly imported square animation sheets

Approved scope: #658 comment-7882547545 and #228 comment-7882547902. Base: 45f24fe2e276744c734461d6521af9410bdc969a.

## Allowed paths
```scope
allow: prototypes/09_strategy/scripts/editor/tool_assets.gd
allow: prototypes/09_strategy/tests/editor_issue_658_import_foot.gd
allow: docs/codex/reports/2026-12-20_ISSUE-658-square-sheet-import-foot.md
```

Only newly imported sheets with two or more square frames (an exact width/height multiple, height at least two pixels) receive the same height-minus-one foot as numbered PNGs. Preserve existing assets and explicit foot values; a repeated basename must retain the old entry and produce a new ID as before. Single and non-exact width/height assets retain prior defaults and inferred counts. Retain pixel data, alpha, numeric order and timing. Compare actual Godot GPU bottom pixels at an identical foot position; no change to the game renderer, battle, save, or deployment.
