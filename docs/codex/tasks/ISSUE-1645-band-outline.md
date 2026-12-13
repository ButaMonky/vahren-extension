# #1645 選択した帯の枠を実測に合わせる
#1563 第1段階。6b3181f1 起点。AviUtl2 2.1.21aの実機画像と作者提供画像で選択枠の色、周期、四辺のつながりを計測。帯の左上を起点にし、横スクロール時も位相を保つ。明示した帯がある場合は対象外の設定帯に同じ破線を重ねない。2解像度で描画結果、細い帯と選択・解除を確認。独立レビュー、範囲検査、CI、報告。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_outline.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_outline.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-band-outline.md
allow: docs/codex/reports/images/issue-1645-band-outline.png
```
