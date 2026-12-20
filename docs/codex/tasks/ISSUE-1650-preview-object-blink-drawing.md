# #1650　編集プレビューで通常の図形と静止PNGを点滅させる

## 範囲
既存の追加メニューから通常図形または通常のドロップで入れた静止PNGの帯に、単独で有効な付加「点滅」を足した場合、編集プレビューにだけ反映する。「点滅して登場」・独立した効果帯・複数付加、動画、別形式の画像、文字、PSD、子シーン、残像、マスク、特殊合成は既存のまま。グループ制御・フレームバッファ・別時計・画面効果の合成を使う経路では従来の表示を保つ。別帯の既存フェード・切り抜き・反転・色調補正の適用は変更しない。

## 動き
速さ・点滅割合・点灯速度・消灯速度は既存欄をそのまま使う。正しい有限値でない場合と速さ0では元表示。速さが正なら割合0は消灯、100は常に点灯。割合の中間では既存の編集60 fpsを基準とした帯の時間で、点灯区間と消灯区間を繰り返す。帯を分割しても元のキー起点からの周期をつなぐ。点灯・消灯の傾きは既存の対応する設定値で決める。停止時も既存の数値欄変更とUndo/Redoで同じ時刻の絵を更新する。

素材のRGB・抜け・半透明・位置を保ち、今回採時した描画姿勢の透明度に係数を1回掛ける。元素材、作品の不透明度、保存形式、ゲーム本編、共有の再生画面・音・クリック待ちは変更しない。既存描画を使い、描画面・タイマー・シェーダーを追加しない。既存描画が透明な帯を提出する経路は変えない。これはEXの限定実装であり、AviUtl2の全端点・合成順・実画素の一致は主張しない。

## 検証
通常追加メニューから同じ付加を入れ、既存入力欄・Undo/Redoから操作して、図形と実PNG両方で点灯・消灯・途中の透明度を比べる。速さ0、割合の両端、分割、別効果とグループ等の対象外、作品/共有再生/同時計時の差分なしを対照に含める。実描画は別に、PNGの穴と半透明、通常図形の半透明、2寸法、描画回数と追加面を実測する。モデルや疑似画像の結果をGPUやFPSの証明にしない。

担当・範囲：[管理 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7806194079)。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_object_blink.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_object_blink_drawing.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1650-preview-object-blink-drawing.md
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
```
