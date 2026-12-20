# ISSUE-2262 単発の開始音を待機終了に合わせる

担当2番。開始 `a3bab37f5d852479f90b3895aaffcd298aaf904e`、隔離 `dot/issue-2262-wait-end-sound`。

移植単発で明示 true、実効・宣言の待ちが正の場合だけ、既存の発音通知を待機終了時に一度出す。無印/誤型、待ち0、複数発、無音、失効、戦闘終了、同時別技を対照にし、既存の音選択値、乱数と弾の発生/当たり、HP、旧セーブは変えない。実配備の正規再生入口から隔離Windows PCMと描画発生を比較し、原作は局所の音選択時刻のみであることを区別する。私用配備・原素材・風弾の連射音は含めない。正式CIのWindows DLLを使う場合は同一ソース・公式成果物と照合し別コミットにする。

```scope
allow: docs/codex/tasks/ISSUE-2262-wait-end-sound.md
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core_tests/classic_sound_wait_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
```
