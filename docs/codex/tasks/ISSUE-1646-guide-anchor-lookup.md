# #1646　大量選択時のプレビューアンカー判定

対象の記録：[作業範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7805780148)。起点 `a7b94c9c32f629f02af7f4517588fdaa47c8b4ee`。

プレビューの操作ガイドで選択が100件以上のときだけ、現在のアンカー探索中に選択IDと最初に現れた形状を一時的に索引化する。0〜99件は従来の一覧とアンカー値取得の経路を保つ。重複IDは従来の最初の形状、形状の順序・逆方向の探索・同距離の扱い、頂点と回転の優先、回転の半径を保つ。索引は入力ごとに破棄し、次の選択・表示に持ち越さない。

描画、当たり判定のうち画像の透過部分、操作とキー・履歴、Canvas、Editor、外部依存は変更しない。99/100件境界、同距離、重複ID、未選択、100/1024件、既存ガイド試験を照合する。速度はアンカー探索のCPU時間だけを測り、描画FPS・Windows物理入力・AviUtl2実機比較とはしない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
allow: prototypes/09_strategy/tests/editor_issue_1646_guide_lookup_cost.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1646-guide-anchor-lookup.md
```
