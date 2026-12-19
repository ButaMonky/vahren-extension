# #2458 レンズブラー：五角形・六角形の辺数（範囲案）

- 担当：3番。起点：`prototypes-02-09` の `0a83c661c905723f444f4e96a03b1b25b49f102a`。
- 文書枝：`dot/2458-lens-pentagon-hexagon-scope-r1`。この Draft の公開差はこの文書だけ。
- 採択後に別途判断する製品枝候補：`dot/2458-lens-pentagon-hexagon-r2`。**この文書の Draft は製品公開・実行・取り込みを許可しない。**
- [先行受付](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7862522388)、[既存 #2458 の限定再現](https://github.com/ButaMonky/vahren-extension/pull/2458#issuecomment-7862330489)、関連 [#1650](https://github.com/ButaMonky/vahren-extension/issues/1650)・[#2443](https://github.com/ButaMonky/vahren-extension/issues/2443)。

## 対象

既存の通常［＋］→［ぼかし］→［レンズブラー］→［形状］で「五角形」「六角形」を選ぶと、専用シェーダーがそれぞれ四辺・五辺として描画する。通常メニュー、形状項目と共通の描画経路は正しいため、製品は専用シェーダーの辺数対応だけを戻し、既存の同梱試験に負・正対照を追加する。

製品候補の上限は次の2ファイル。採択後も、別の明示確認が無ければ変更を公開しない。

```scope
allow: docs/codex/tasks/ISSUE-2458-lens-blur-polygon-shape-regression.md
allow: prototypes/09_strategy/shaders/cutscene_object_filter_lens.gdshader
allow: prototypes/09_strategy/tests/cutscene_object_filters_blur.gd
```

四角形・三角形・円／他の形状、半径と光の重み、共通Chain・Canvas、色調補正、影、他のぼかし、#2463、#2510、既存の保護文書・CI定義・配布・保存は対象外。

## 実動の受入条件（この Draft では未実施）

同じ橙色PNGと既存試験を用い、再生用・編集下見用の両Canvasで、範囲160の五角形／六角形を同じ通常の付加行の形状値として比較する。上側の判別点で五角の辺の外が背景のまま、六角の頂点で陽性。別の左上点では正しい五角だけが陽性となり、回転あり／なしの誤った四角を拒否する。近くに効き、遠方へ漏れない既存対照を残す。独立の目OFF（幅160のまま）→再ON→有効で幅0を同じ試験内で判定する。

旧版は対象の形状判定だけが意図した失敗になり、新版では全判定を満たすこと。対応する自然終了・両EOFとシェーダー診断を別に確認する。既存の通常CIにこの専用画素試験は含まれない。成功しても通常マウス操作、実透明度、ゲーム内動作やA全体を確認済みとはしない。この文書だけの段階では構文・画素・実機の結果はすべて未確認。
