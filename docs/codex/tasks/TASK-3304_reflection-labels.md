# TASK-3304　反射材の文字列解析を再利用する

#3304 #228。描画高速化Codex。起点c4f4f379、codex/reflection-labels。作者の地形・反射の高速化、独立レビュー後の取り込み許可による。

地図定義の変更を毎回確認し、反射面の判定を同じ文字列なら共有する。地形名、明示無効や定義追加・削除を反映する。編集で異なる名前が増えた場合は古い表を破棄。水、鏡、氷、磨かれた床の反射・窓再入と定義変更を確認。

```scope
allow: prototypes/09_strategy/scripts/surface_reflections.gd
allow: prototypes/09_strategy/tests/check_issue_3146_reflection.gd
deny: prototypes/09_strategy/data/**
```
