# ISSUE-2237 明示した部品の命中では成功側の子弾を出す

厳密な真偽値を明示し、確認済みの形の部品だけ、命中で終了した場合の成功側を選ぶ。初撃、時間切れと空振り、未指定や誤った型、対象外の部品、全体の寿命、旧セーブ、配備データは変更しない。成功の子弾自体による後続攻撃は本来どおり発生する。

```scope
allow: docs/codex/tasks/ISSUE-2237-contact-success-optin.md
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/tests/check_contact_optin_2237.gd
```
