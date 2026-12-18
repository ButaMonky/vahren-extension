# ISSUE-2444：同じ帯の長さを変えるとき右の設定欄を再利用する

- [不具合 #2444](https://github.com/ButaMonky/vahren-extension/issues/2444)、[担当範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7852990996)。
- 公式再現起点 `934d27fd921f5b219b629ac5784e157d0d61e60f`。作業枝の起点 `11dd96884ba243f29f80c2f298404c73b8ec6e52` は対象ファイルの前像が同一。
- 同じ通常の文字または静止PNGの帯を選択したまま左右端を動かし、長さの変更だけを確定できる場合、結合中の同一設定欄を再利用し、秒とフレーム表示、数値範囲を更新する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_band_trim_inspector_reuse.gd
allow: docs/codex/reports/2026-12-19_ISSUE-2444-trim-inspector-reuse.md
```

## 対象外
選択・欄構成が変わる場合、キー付き・分割・隣接端・施錠・特殊素材・変更なしの操作は従来の経路を維持する。既存の吸着・左右端の時間制約・再生位置と停止仕様・Undo/Redoを変更しない。保存、効果、描画、既存の回帰試験は変更しない。

## 受入
- 同一の通常文字・通常PNGを対象に、既存の4個の時刻欄が同じ個体を保ち、開始・終了の秒・フレームが一致し、確定は1件だけ。新旧の同一操作で確定CPUと欄再構築回数を比較する。
- キー付きの同じ帯、別帯、隣接、吸着、変更なしを対照にし、無変更・キー時刻・再生・Undo/Redoの既存結果を確認する。
- 変更後のWindowsで通常の左右端を操作し、設定欄からのEnter操作、履歴、別帯の説明と実画面を確認する。クラウドのイベント処理時間は物理画面の速度と分けて記録する。
