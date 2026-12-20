# ISSUE-2237 明示した部品の命中では成功側の子弾を出す

厳密な真偽値を明示し、確認済みの形の部品だけ、命中で終了した場合の成功側を選ぶ。初撃、時間切れと空振り、未指定や誤った型、対象外の部品、全体の寿命、旧セーブ、配備データは変更しない。成功の子弾自体による後続攻撃は本来どおり発生する。

```scope
allow: docs/codex/tasks/ISSUE-2237-contact-success-optin.md
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/tests/check_contact_optin_2237.gd
```

公式Windows Native 50570245967 / SHA256 E412024C0068794CC0E376B9B083E68858EC21B62A811E2226DC2CE1B4C634A7。合成22/22、既存の銃口アニメ回帰を維持。
