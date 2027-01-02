# TASK-3292　連番と破壊コマの画像照合を共有

#3292 #228 #3212。描画高速化Codex。起点18899378、codex/frame-atlas-reuse。作者の大量破壊・カメラ移動の停止改善、仕様書、独立レビュー後の取り込み許可による。

戦闘の連番・破壊でコマだけが変わる更新に限り、画像登録の確認で得た情報を同一更新内で再利用。遮蔽の種類と並び、看板・子・破壊後の絵、再入時の全登録、編集画面の上書き、時間と戦闘結果を維持する。全登録時との描画像比較と既存の試験、性能と限界を報告する。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_partial_statics.gd
deny: prototypes/09_strategy/data/**
```
