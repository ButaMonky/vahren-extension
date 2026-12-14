# #1644 テキスト本文下の3項目と表示速度

第1段階。wave1226 f3c40dfd。作者提供の2.1.21a画面と説明書、文字列参照の順を確認。本文の下に文字毎に個別オブジェクト・自動スクロール・オブジェクトの長さを自動調節を配置。クリック・キー、展開、帯を選び直したときの状態、取り消し、やり直し、設定の保存を確認。表示速度0の行だけ --- と表示。個別演出・スクロール再生・長さの計算はこのUI段階の対象外。開発版2解像度で実描画、比較画像、独立レビューとCI。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_text_style.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_track_bar.gd
allow: prototypes/09_strategy/tests/editor_issue_1644_text_options.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1644-text-options.md
allow: docs/codex/reports/images/issue-1644-text-options.png
```
