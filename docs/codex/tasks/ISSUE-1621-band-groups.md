# #1621 帯の編集グループ
Codex 8ec81983。#1563。AviUtl2 2.1.21a 40251/40252。Ctrl+Gで複数の帯をまとめ、Ctrl+Shift+Gで解除。帯本体や段名と矩形で選択し、複数帯の移動、複写・複製の独立、履歴と作品再読込を確認。band_groupは場面内の編集用で再生に影響させない。鍵があれば一部分だけ移動・削除しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_groups.gd
allow: prototypes/09_strategy/tests/editor_issue_1621_band_groups.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1621-band-groups.md
```
