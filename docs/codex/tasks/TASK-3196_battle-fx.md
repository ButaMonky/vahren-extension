# TASK-3196　乱戦での技の描画と負荷試験
作者の依頼と明示許可により登録。#3183（天候）と #3188（地形）の追補は各仕様で別に検査する。
同じ粒子演出と経過時間の計算を描画中だけ共有する。中心、色、順序、表示時間、画素を維持する。
夜の雨の中で違う兵種・技を持つ2000体を戦わせ、カメラ移動・弾・演出・処理時間を確認する。
実編成はローカルのみ。保存データ・配布素材・戦闘計算・乱数は変更しない。独立レビューと回帰検査を行う。
原作式の弾の見た目の照会を ClassicShotLayer 内で共用し、未登録・後からの登録・同じ番号への複数の参照を検査する。
大編成で65535を超えた部品番号も見た目の登録・初期化と照会に限定して疎に保持する。戦闘の計算は変えない。
```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_classic_part_looks.gd
allow: prototypes/09_strategy/scripts/battle_skill_particles.gd
allow: prototypes/09_strategy/tests/bench_battle_fx.gd
allow: prototypes/09_strategy/tests/bench_battle_fx.gd.uid
deny: prototypes/09_strategy/data/**
```
