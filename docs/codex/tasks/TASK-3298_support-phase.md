# TASK-3298　攻撃後の状態治療の候補を再集計する

#3298 #3290 #228。描画高速化Codex、起点547f1d9d、codex/support-phase-cures。作者の乱戦高速化、C++とWindows DLLの実装、独立レビュー後の取り込み許可による。

個別行動のための状態治療候補の集計を、状態回復・飛び道具の後、味方支援の直前にやり直す。陣営別、単体は負値、範囲はゼロ以下を記録。支援中の状態変化も従来の追加処理を有効にし、支援直後に解除する。候補のない治療のみ探索を省き、候補がいる場合と台本等の対象外の場合は従来通り。支援の制限、技の範囲、選ぶ順番、乱数、戦闘結果を維持。決定性、回復・攻撃の既存検査、実戦の画像・状態・計測と限界を報告する。

```scope
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
