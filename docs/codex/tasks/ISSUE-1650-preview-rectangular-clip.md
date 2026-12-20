# #1650 編集下見の矩形クリッピング

## 対象と動き

- 普通図形と、PNGを普通に取り込んでできた静止立ち絵の編集下見だけ。既存メニューの「クリッピング」を単独・有効・「中心の位置を変更」OFFで付けたとき、素材の上・下・左・右を設定されたピクセル数だけ除く。
- 値は既存欄の0〜4000・整数、既定0。全て0の時は元の描画を変更しない。残る素材の寸法が0以下なら描かない。残る座標は元の拡大・回転・支点に合わせ、元の質感・穴・半透明・図形自体の角丸・帯の不透明度を一度だけ使う。画像複製、追加の描画面、シェーダーは不用。
- 停止中の欄編集・Undo/Redoをその時刻の描画に反映する。素材を保存し直さず、データ、選択、履歴、当たり領域、描画対象外の見え方は変えない。
- 背景、字幕、動画、リグ、中心変更ON、複数効果、既存のマスク・別帯による切り抜き（PSD含む）、別描画面・特殊合成の帯、ゲーム／共有描画／出力は対象外。従来の表示と履歴のままとする。旧部品と既存の仕様は変更しない。AviUtl2の中心ON・回転時と実機画素は未確認で、完全互換ではない。

## 試験と作業の順

- [担当宣言 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7797919836)。新規ファイルと専用試験を先に作る。接続先の既存プレビューは映像フェードの取り込みと排他解除後に書く。新規仕様の1コミットは実装と分ける。
- 4辺、全て0、合計で全消し、負値は既存欄の丸めと既存不正値検査、非対称と回転倍率、PNGの穴と半透明、図形の元の角丸。既存欄と元の値・支点、Undo/Redoと対照帯を比較する。既存マスク／字幕／PSD／共有は変更なし。
- 1920×1080と1366×768の実画素と描画0または1命令、停止再適用時の描画要求追加0、前後の既存効果回帰と独立レビューを確認する。

```scope
allow: docs/codex/tasks/ISSUE-1650-preview-rectangular-clip.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_rectangular_clip.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_rectangular_clip.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1650-preview-rectangular-clip.md
```
