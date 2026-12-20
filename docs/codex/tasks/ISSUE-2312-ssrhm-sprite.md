# ISSUE-2312 SSRHMの押し出し動作での画像反転を抑える

担当6番、起点 `49d94a62ef5faa01e4c5e70b0310eac93adce376`、隔離 `dot/2312-ssrhm-sprite`。厳密一致のボス・弱体の該当部品だけ本人更新前の表示向きを保持し、通常方向の設定時に解除する。一時状態と描画へ限定し、実体の方向・座標・HP・弾発生・当たり・サイズ・足元・既存配備・旧セーブを変えない。対象外・左/右・別技を公開用自作素材で試し、通常戦闘のゲーム状態が一致することを確認する。#2239が先に取り込まれるため、最終同期後に再検証。正式Windows DLLのみCI成功後に別コミットで同梱する。ワークフロー変更は今回の範囲外。

```scope
allow: docs/codex/tasks/ISSUE-2312-ssrhm-sprite.md
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/core/battle_movement.cpp
allow: prototypes/09_strategy/native/core/battle_unit.cpp
allow: prototypes/09_strategy/native/core/battle_shots.cpp
allow: prototypes/09_strategy/native/core/battle_summon.cpp
allow: prototypes/09_strategy/native/core/battle_support.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/native/godot/sprite_batch.cpp
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_issue_2312_ssrhm_mirror.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
```
