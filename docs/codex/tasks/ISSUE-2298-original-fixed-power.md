# ISSUE-2298 原作移植の正の固定威力を保持する

- 起点 `1334d60f180873e7d40ee0c37c972a0fedce43fc`、枝 `dot/2298-original-fixed-power`。既存 #2298 の限定修正。
- 原作データ変換側が移植した Classic 部品に真偽値 true の `vt_fixed_power` を明示し、固定威力が正、かつ回復ではない場合のみ、耐性段階1〜9の倍率を掛けず固定威力に従う。段階0と10、威力ゼロ・負値、距離補正、攻撃倍率、無印の自作技は従来どおり。真偽値以外は無効。
- 通常の編集欄に原作内部設定を追加せず、既存の部品メタデータとして保持。保存形式・旧セーブ互換・既存移植素材・配備データは変更しない。
- 受入：元の固定威力、耐性0〜10、既定、非Classic、回復、命中通知、移動、乱数の対照。Godot の実技登録経由でも同じ結果を確認する。Windows/Linux CI に加え、使用する Windows DLL は変更コミットの公式CIから取得してテストする。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_damage.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core_tests/issue_2298_explicit_fixed_opt_in_test.cpp
allow: prototypes/09_strategy/tests/check_issue_2298_fixed_opt_in_parse.gd
allow: prototypes/09_strategy/tests/check_issue_2298_fixed_opt_in_parse.gd.uid
allow: prototypes/09_strategy/tests/check_issue_2298_fixed_opt_in_battle.gd
allow: prototypes/09_strategy/tests/check_issue_2298_fixed_opt_in_battle.gd.uid
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2298-original-fixed-power.md
allow: docs/codex/reports/2026-12-20_ISSUE-2298-original-fixed-power.md
```
