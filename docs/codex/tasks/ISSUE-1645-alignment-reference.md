# #1645 整列で基準となる段を選択順・右クリックに合わせる
#1563 第1段階。起点0e716225。AviUtl2 2.1.21a 実機と同梱説明に従い、編集メニューは最後に選んだ帯の段、帯メニューは右クリック位置の選択帯の段を使う。段内の複数選択・詰める操作も実測比較。設定対象と選択を区別し、取り消し、再実行、2解像度描画を確認。独立レビュー・範囲検査・GitHub検査。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_alignment.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_align_bands.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_alignment_reference.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-alignment-reference.md
allow: docs/codex/reports/images/issue-1645-alignment-reference.png
```
