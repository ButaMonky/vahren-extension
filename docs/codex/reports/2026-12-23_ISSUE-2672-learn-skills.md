# Issue #2672 レベルで覚える技（兵種の欄 learn）

## 作ったもの
- 兵種の任意の欄 `learn`（形と決まりは作者が 2026-12-23 に決定。`docs/classic-skill-guide.md` の8節）。
- `scripts/classic_learn.gd`：欄の読み込みと、レベルごとの技の並びを決める。
- `scripts/battle_sim.gd`：戦闘の開始時に、覚えるレベルごとの型を先に作る。開始時はレベルに合う型で出撃し、レベルアップ・召喚・変身の後は `switch_skill_profile`（詠唱・MP・行動待ちを保つ）で型を替える。C++ と保存の版は変えていない。

## 召喚されたユニット
`transform_unit` は召喚物に使えないが、`switch_skill_profile` は使える（同じ兵種の技違いの型だけ）。そのため召喚物も、呼ばれた時のレベルで覚えた技を持つ。

## 覚えた技へ替える方法を transform_unit にしなかった理由
`transform_unit` は行動待ち・詠唱・飛んでいる弾を作り直し、召喚物には使えないため。

## 試験（Linux、Godot 4.7.2）
- `tests/check_issue_2672_learn_skills.gd`：成功 61、失敗 0（新方式 vt と旧方式 ex の両方）。
- 回帰：check_growth_exp / growth_lua / battle_checkpoint / determinism / switch / strategy / climb / effects / terrain_effects / move_types / classic_share / issue_2089 / test_death_grants / classic_type_skills / checkpoint_after_switch / growth_battle / growth_class_change / issue_2530 はすべて終了コード 0。
- 召喚・技・覚醒・変身・原作式の試験 約160本を実行。失敗や「leaked / resources still in use」が出たもの（check_ground_skill の失敗、check_growth_lua などの leaked）は、変更前のコードでも同じ終了コードと同じ数の leaked の行が出る（check_ground_skill の失敗の内訳までは比べていない）。check_issue_2229_flash_erase_gpu は GPU が必要で未実行扱い（終了コード 77）。

## 残った制限
- 人材の技が原作式でない隊長は覚えない（警告を出す）。
- 情報の窓の技の一覧（兵種の profile）には、覚えた技が出ない。
- 覚えた技は、リーダースキル（classic_leader_marks）・アシストスキルの配り先の計算に入らない。
- 戦闘中に覚えた「常に出る光」の技は、その戦闘では始まらない。
- `troop_ranks` の無い兵は Lv1 として扱う（兵の classic_level は使わない）。
- Windows では未確認。
