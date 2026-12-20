# ISSUE-1645 通常文字・静止PNGの同段横移動

- [対象Issue](https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7882457364) / [担当台帳](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7882457569)。起点 `2e847c92`、検証基準 `ed2822bd`。
- 選択済み単独・通常文字／静止PNG、キー・効果・クリップ等なし、帯本体を同段で移動し場面の長さは変更しない場合。正規の移動や検査・履歴を通し、既存の時間欄同期で秒とフレームだけ更新する。
- 従来どおりの対象：別帯の選択、段の移動、キー・複数・連結の帯、端の伸縮、元の場所で離す場合、音声、画像再読込、現用・旧保存。候補は #2448 の端、#2589 の音声、#2636 の画像再読込に変更を広げない。
- 正式試験：実ビューポートで同段右/左の文字・静止PNGと、キー・別帯・段移動をそれぞれ実操作。隣の帯、本人の選択、再生位置、秒/フレーム、後の入力とUndo/Redoを照合。既済の端操作回帰も再実行。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_1645_same_layer_body_move.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1645-same-layer-body-move.md
```
