# ISSUE-2239 落下効果を選択した対象に生成時一度だけ適用する

担当1番、起点 `49d94a62ef5faa01e4c5e70b0310eac93adce376`。明示指定された厳密な落下ステータス部品だけ、生成時に有効な対象へ能力変化を一度適用する。落下中や着地で重複適用せず、無印、別の効果、数値・耐性・乱数、見た目と軌跡、既存配備、旧セーブには拡げない。素材不要の時系列、通常戦闘、死亡・移動・対象なし・固定物・無印・plainの対照と両OS CIを確認する。Windows DLLは当該ソースから公式CIで生成、検証できたもののみ別コミットで同梱する。

```scope
allow: docs/codex/tasks/ISSUE-2239-drop-selected-stat.md
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core_tests/drop_selected_stat_timing_test.cpp
allow: prototypes/09_strategy/tests/check_2239_drop.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
```
