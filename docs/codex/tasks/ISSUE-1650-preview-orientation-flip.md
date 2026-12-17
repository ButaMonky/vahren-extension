# #1650 編集下見の左右・上下反転

- [担当宣言 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7799193278)。通常PNG立ち絵と普通図形（背景以外）の編集下見だけが対象。既存の単独付加「反転」の左右と上下の二つのチェックを描画に反映する。両方OFF・無効は従来どおり。輝度・色相・透明度反転のいずれかがON、型が不正、複数の付加効果がある場合は変更しない。
- 見えている絵の元の矩形の中で画素の対応を入れ替え、その後に今までの位置・倍率・支点・回転を使う。元のテクスチャ・RGB・αと既存の帯の透明度をそのまま使う。帯・時刻・当たり領域・選択を書き換えない。停止中の既存チェック・Undo/Redoで同じ時刻の絵を更新する。シェーダー、追加の描画面、テクスチャ複製は不要。
- 別帯のフェード・矩形クリップを適用する順序、発光などの別合成経路は維持。動画、連番、リグ、背景図形、字幕、別合成、マスク、既存特殊効果との併用、ゲーム・共有Canvasは対象外。AviUtl2の反転支点や合成順と完全一致すると主張しない。
- 2寸法の内部透明画面で通常PNGの四色・半透明・穴と回転時、三角形の上下を比較する。反転前と同じ空基準＋1描画、停止350回で再描画要求の追加0、Undo/Redo、不正・対象外を確認する。既存フェード、矩形、発光／白黒も対照にする。
- 矩形#2382が合流した起点から開始。仕様だけを先に別コミット。動画の `_frame_clip_art` への将来の接続は本作業の統合・排他解除後。今回の動画独立部品とはファイルが重ならない。

```scope
allow: docs/codex/tasks/ISSUE-1650-preview-orientation-flip.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_orientation_flip.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_orientation_flip.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1650-preview-orientation-flip.md
```
