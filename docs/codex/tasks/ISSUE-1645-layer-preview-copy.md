# #1645 非表示のレイヤーを複製

#1563 第1段階。0d67e7f9。AviUtl2 2.1.21aの保存結果で複製前後の両段にhide=1を確認。複製時に帯ごとの非表示・消音を継承し、履歴を移動したときは復帰する帯だけ下見設定を復元する。既存段の下見操作と作品データは分離。2解像度の実画面、関連試験、独立レビュー、範囲検査。

既存履歴試験が旧ウィンドウを参照し失敗。現行の検査パネルから履歴操作を検証する。

```scope
allow: prototypes/09_strategy/tests/editor_cutscene_history.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_clipboard.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_preview_copy.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-layer-preview-copy.md
allow: docs/codex/reports/images/issue-1645-layer-preview-copy.png
```
