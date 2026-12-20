# ISSUE-2261 明示した弾の絵だけ活動更新番号を使う

vt_native_anime_clock=true を持つ部品に限り、実弾の活動更新番号を通常戦闘と下見のコマ選択へ渡す。欠落、明示false、旧DLL、配列不一致では既存の秒換算を保つ。実配備の銃口アニメと無効時を比較。弾道、当たり判定、HP、音、寿命、同じ更新で完全消滅する表示、私用配備、旧セーブは変更しない。

```scope
allow: docs/codex/tasks/ISSUE-2261-original-muzzle-clock.md
allow: docs/codex/reports/2026-12-20_ISSUE-2261-original-muzzle-clock.md
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback.gd
allow: prototypes/09_strategy/scripts/strategy/classic_skill_playback_view.gd
allow: prototypes/09_strategy/tests/classic_native_animation_clock_test.gd
```
