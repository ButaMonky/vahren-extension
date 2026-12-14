# #1643 色の設定行の実寸と操作

第1段階。wave1226 2ee871c5。AviUtl2 2.1.21a 作者提供の文字色 #efef00 と影・縁色 #000000 の2行を実測し、幅96のコード、2pxの隙間、22pxのスポイト、6pxの隙間、22pxの色見本、RGB値と見出しを合わせる。狭い欄での入力と登録色、既存の色設定呼出しも維持。プリセット矢印は通常画面の実機にないためホバー・フォーカスで表示。実機のホバーは未確認。2解像度、画像比較、独立レビュー、CI。

色設定の開閉・右欄の縮小後に編集元の色行が下へ隠れないよう表示位置を調整する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_row.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_eyedropper.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_number_caption.gd
allow: prototypes/09_strategy/tests/editor_issue_1643_color_layout.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1643-color-layout.md
allow: docs/codex/reports/images/issue-1643-color-layout.png
```
