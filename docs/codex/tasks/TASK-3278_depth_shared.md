# TASK-3278　同じ素材の遮蔽候補の準備

#3278 #228。描画高速化Codex。起点84b87b1c、codex/depth-shared-art。作者の地形描画高速化、仕様登録と独立レビュー後の取り込み許可に基づく。

破壊・窓の再描画で、同じ定義を使う通常の静物の描画情報を1回の遮蔽描画内で共用する。個々の高さ・配置・表示範囲を照合し、同じ奥行きの順序を含めて本線の再整列と描画を保つ。橋や組み物、状態、連番の個別処理を守る。候補と画面・深度の比較、独立レビュー、範囲検査を行う。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_depth_shared.gd
allow: prototypes/09_strategy/tests/check_depth_shared.gd.uid
deny: prototypes/09_strategy/data/**
```
