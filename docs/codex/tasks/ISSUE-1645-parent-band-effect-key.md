# ISSUE-1645 Parent timeline body drag and the effect shortcut

Existing #2373 covers two routes; this independent parent-window subset addresses only horizontal/body dragging of the currently selected single band, after actual movement begins and while the integrated timeline has input focus. Consume the existing effect-menu shortcut only in that state, whether it uses the default E binding or a reassigned F8. Preserve the release, exact band movement and its single Undo. Outside the gesture the existing menu still opens and dismisses without editing the shot. Band edges, click without movement, other controls, preview guides and detached windows are out of scope. No focus, cancellation, shortcut mapping, popup-position or effect changes. The historical native-pointer hold remains open for the original Draft. Record of reproduction and the narrower case: #1645 comment-7884309358; original #228 comment-7796390871 and comment-7796782172.

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/tests/acceptance/author_1645_parent_band_effect_key.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1645-parent-band-effect-key.md
```
