# ISSUE-2293 権利気弾の警告だけを原作の時刻で描く

完全な移植参照、画像、既知の値に一致する権利気弾の無威力警告だけ、原作式の明滅と射程到達後の終了を使う。明示falseや非boolは自動で有効にしない。火柱の発生と弾道、被害、次の発火、他の警告、既存配備、旧セーブは変更しない。

```scope
allow: docs/codex/tasks/ISSUE-2293-kenri-warning-clock.md
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/native/core_tests/classic_warning_post_range_test.cpp
allow: prototypes/09_strategy/tests/check_issue_2293_warning_scope.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
```
