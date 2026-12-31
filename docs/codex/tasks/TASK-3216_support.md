# TASK-3216　自動支援技の候補選択の高速化
作者依頼 #3212 の既承認範囲から #3216 に分離。担当 Codex、#228、起点 ab7d601e。TASK-3212_cpu の戦闘計算・乱数・画質維持条件を継承する。
自動支援でゲージ不足の兵を先に判定し、明示命令と兵0の経路を保つ。単体支援の先頭4人と射程内最優先を安定順で求める。候補5人以上の乱数3回・同点・全体技の適用順を維持する。ステージ、素材、技データ、瓦礫判定は変更しない。
Windows DLLは規定のコマンドで再作成。独立レビュー、同じ種の照合、回復・強化試験、候補比較、別ローカルの移植兵2000体と画像確認を行う。親の平均30fps・目標60fpsは未達の場合も継続。
```scope
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/battle_support.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
