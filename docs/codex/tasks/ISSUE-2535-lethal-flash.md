# ISSUE-2535 直撃で倒れた際の命中点滅だけを止める

- 原作式の弾のHP直接ダメージで、その接触の処理中に対象が死亡した場合だけ、その接触で追加した命中点滅を描画通知から除外。HP/ダメージ、死亡通知・後続の順、状態即死時や既存の踏みとどまりは変更しない。
- 同じ更新内で先に受けた非致死の点滅を消さない。別対象、その後の非致死弾、地形や保存は対象外。
- 受け入れ：直撃致死だけ点滅なし、非致死・踏みとどまり・状態での即死は旧来どおり。死亡と後続イベントの並びを維持。

```scope
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core_tests/issue_2535_lethal_flash_scope_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2535-lethal-flash.md
allow: docs/codex/reports/2026-12-20_ISSUE-2535-lethal-flash.md
```
