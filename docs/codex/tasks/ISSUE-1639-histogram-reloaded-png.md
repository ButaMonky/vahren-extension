# #1639 Stop a visible histogram from showing an old reloaded PNG

Management approval: #1639 comment-7882220759; #228 comment-7882220916. Base: c6cb0f0d77acfc63c51ce0f17a37308b5486df7e.

## Allowed paths
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_monitor_panel.gd
allow: prototypes/09_strategy/tests/acceptance/author_1639_histogram_reloaded_png.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1639-histogram-reloaded-png.md
```

## Acceptance
- Only a successful, existing manual external-PNG preview reload sends the already accepted texture of the selected portrait to the open monitor. The monitor's pixels and RGB bins reflect the actual new preview, including same/different size; never re-read the PNG to synchronize.
- Other images/audio, invalid file handling, playback, edit/Undo/Redo state and existing closed/reopen semantics are retained. Do not rebuild the sampling canvas just to replace a texture. No save or deployment behavior changes.
