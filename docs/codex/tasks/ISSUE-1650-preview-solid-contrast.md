# #1650 編集下見限定: 通常図形のコントラスト

[作者承認・担当宣言](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7792314657)。2026-12-17 11:00 JST、Dot 3。起点 `631fe903445fa6d549cc7ec19a697e3b56c10ed3`、枝 `dot/1650-preview-solid-contrast`。#1650 全体の解除・完了ではない。

## 振る舞い
- 対象は通常の編集下見、通常図形 1 帯と、その帯の既存「色調補正」1 件。「コントラスト」`filter_00_02` の既存 0〜200、0.01 刻み、既定 100 を使う。設定欄・データ・保存形式を追加しない。
- #895 を参照した正規化 RGB 近似を採る。まず元 RGB に明るさ / 100 を掛け、0.5 を中心にコントラスト / 100 を掛け、RGB 各成分を最後に 0〜1 へ収める。途中で clamp しない。コントラスト 100 なら現行 #2360 の明るさを画素・経路とも保ち、効果無効なら元の絵。
- 新しいコントラストは、残る未対応パラメーターが既定（YUV・飽和するオン、ガンマ 0、色相 0、輝度 100、彩度 100）の場合だけ適用。非既定なら従来の明るさへ戻す。「YUVの処理を再現した」ことは意味しない。AviUtl2 画素一致、他のパラメーター、動画・画像・画面効果、複合描画、共有 Canvas、別再生、本編、ゲーム、保存は対象外。
- 同じ形・素材αの白い図形を既存キャッシュから使い、RGB のみを描画色に反映する。帯 opacity は既存のまま。追加シェーダー/材料/子画面、値ごとの画像、常時再描画、追加の音声同期・seek、履歴や他帯への副作用は入れない。既存のクリップ・マスク・残像・加算・発光除外を維持。

## 受け入れ
1. Godot 4.7.2 Compatibility/Dummy、専有隔離で、要求 1920×1080 と 1366×768 の2寸法。既存帯メニュー、実設定欄、効果の見出し、Undo の信号・メソッドを使う。100 と別帯・共有 Canvas が正しく、50 に変えても対象画素が100のままなら正規 RED。基準の誤採取・他の警告やエラーを RED としない。
2. 元素材 RGB (208,96,48)・α128/255・帯の不透明度 .5 を暗・明の背景にまたがせる。各成分・実効α・別帯を測る。0/50/100/150/200/125.25、明るさ150/コントラスト50、無効/Undo、非既定設定、履歴・選択・時間、複数回値変更後のキャッシュ保持数/画素数を確かめる。元RGB と素材α、帯 opacity は更新しない。
3. 既存 `editor_issue_1650_preview_solid_brightness`・`editor_issue_1645_attached_effects`・`editor_issue_1645_effect_menus` を回帰。性能は既存 #2360 の補助測定形式を使い、専用枠でp50/p95・描画回数・キャッシュの変化を確認する。色空間や旧版との速度差、実ゲーム fps は未確認と区別する。
4. 仕様 1 本を作者承認により単独で記録し、元起点と仕様追加後の scope/実変更パスを検査する。全体禁止は仕様の承認1本を除き変更しない。対象画素・α・別帯、負荷・専有・音声、共有範囲のいずれかが崩れたら停止。独立査読後に Draft PR。

```scope
allow: docs/codex/tasks/ISSUE-1650-preview-solid-contrast.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_solid_contrast.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1650-preview-solid-contrast.md
```
