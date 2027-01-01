# TASK-3260　破壊再生の検索を共有

#228 #3260 #3212 #3244。担当Codex、起点47a1b7ed、codex/break3260。作者の大量破壊時の停止解消依頼、AGENTS.md §2の仕様登録と独立レビュー後の取り込み許可。再生リストが確定した更新の中でのみ候補を座標で絞り、同一個体の確認と元順を守る。表示、破壊イベント、子部品、ステージ・戦闘仕様は変更しない。#2622の飾りの範囲は触れない。比較試験、実機描画、決定性、独立レビュー、CIで確認。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_break_index3260.gd
deny: prototypes/09_strategy/data/**
```
