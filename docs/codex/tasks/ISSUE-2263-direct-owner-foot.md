# ISSUE-2263 指定された原作の直接付着弾を術者の足元に合わせる

- 起点 `112dcb4dccb03674dba27336714023d1647f2ab6`。関連 #2263 のうち #2557 の子弾とは別。原作移植の明示 `vt_direct_owner_foot_anchor=true` ＋ `center=off` の通常登録済み直接スキルだけを対象にする。
- 対象は生存術者・ユニットへの照準・正の射程を持つ、非回転・静止・通常homingの特殊攻撃の起点部品。既存処理が術者へ付着させるフレームでだけ、同じ描画・当たり矩形のY下端を術者の足に揃える。X、角度、威力、発生/終了時間、座標指定、Lua単独部品、連鎖からの弾、回転、保存、既存データは範囲外。
- 原作の出生時の横射程位置と実初更新の術者への戻りは別。初更新で確認した足元への付着だけを再現する。素材なしGodot旧10/18→候補18/18、別実配備旧5/10→候補10/10。89フレームの歩行/停止/標的撃破対照と、マップ切替時に消える既存動作を確認。原作全GUI・GPU・同一マップの瞬間移動・恐怖や絶対ダメージは未確認。
- 正式Windows DLLで上記と子弾・固定威力を再試験し、Windows/Linux最終CI後に統合する。現用ステージに指定を付ける作業や原作素材はこのPRに含めない。

```scope
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/tests/check_issue_2263_direct_owner_foot.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2263-direct-owner-foot.md
allow: docs/codex/reports/2026-12-20_ISSUE-2263-direct-owner-foot.md
```
