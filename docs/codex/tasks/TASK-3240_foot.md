# TASK-3240　乱戦の物の再構築で占有マスと状態を再利用

#228 #3212 #3240。担当Codex、起点fe4ede00。作者依頼の乱戦高速化と仕様登録・独立レビュー後の取り込み。rebuild_objects と object_footprint の同一物・同一呼び出し内に限定して占有と状態の再取得を省く。マス別の足場指定がない通常物で中間配列を省く。移動費用・足場・門・状態・破壊途中・子・接続・エディターの仕様は保持。旧計算との結果比較、実機測定と既存検査を行う。ローカル版は既に別の専用C++処理のため本線のみ。

```scope
allow: prototypes/09_strategy/scripts/battle_map.gd
allow: prototypes/09_strategy/tests/check_footprint_reuse.gd
deny: prototypes/09_strategy/data/**
```
