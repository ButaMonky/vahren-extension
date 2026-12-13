# #1645 再生中のクリック設定を解除
#1563 第1段階、起点 afe32412。AviUtl2 2.1.21a のメニューと入力処理に従い、3項目の再選択で親子のチェックを外し、停止処理を通さず通常入力へ渡す。他項目への切替と既定の停止は維持。2解像度・独立レビュー・範囲検査・CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_preview_click.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-preview-release.md
allow: docs/codex/reports/images/issue-1645-preview-release.png
```
