# ISSUE-2246 能力が実際に増減した対象に矢印を出す

- #2246のうち直接効果のUp/Down表示のみ。対象の能力が実際に変化した場合に符号付きの表示通知を発行する。HP・MP・状態異常は対象外、従来の到達アイコンは従来どおり。対象選択・計算・HP・移動・乱数・旧セーブ互換は変更しない。
- 描画は明示真偽値の vt_direct_support_icons が true、かつ該当能力と符号に対応する画像を持つステージ限定。未指定、false、誤型、画像なしに自動適用しない。既存配備や素材・ユーザーPCは変更しない。
- Windowsの公式ビルドで増減・上限下限・到達アイコン、HP/MP非対象、実データの通知・戦闘結果、素材不要の回帰とWindows/Linux CIを確認する。

```scope
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core_tests/issue_2246_signed_support_icons_test.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_issue_2246_signed_support_icons.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2246-signed-support-icons.md
allow: docs/codex/reports/2026-12-20_ISSUE-2246-signed-support-icons.md
```
