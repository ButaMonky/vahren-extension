# TASK-3264　地形更新と描画範囲の移動が重なる時の静物登録

#228 #3264 #3212。担当Codex。起点ab311aa3、codex/terrain-registration。作者の地形描画高速化・仕様書登録と独立レビュー後の統合依頼に基づく。

地形変更で静物登録が必要なとき、同じ描画フレームで移動する旧範囲への登録を省き、確定した描画範囲で一度登録する。アトラス再構築、破壊深度、単独呼出、子オブジェクトと遮蔽設定を維持する。素材・地形・戦闘仕様は変更しない。実機の画面・深度・登録件数を旧方式と照合し、決定性・範囲・独立レビュー・必須CIを確認する。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_terrain_registration3264.gd
deny: prototypes/09_strategy/data/**
```
