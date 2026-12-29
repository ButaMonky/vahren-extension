# ISSUE-3174　低い橋の遮蔽と岸接続の確認
作者依頼 #228 #3174。起点 prototypes-02-09 946d4cf99472319632768eab21ed7fd121c407b2。登録 codex/bank-3174-scope、実装 codex/bank-3174。独立レビュー後に作者許可で取り込む。

## 目的
通行用の下層が成立しない橋を橋下の描画順調整から外す。既定値・明示設定、物理判定、素材、配置は維持。収録地図の橋を持ち上げず岸との接続を実機確認。高い橋の上下移動は専用地図で検査。
```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/object_under.gd
allow: prototypes/09_strategy/tests/check_issue_3174_bank.gd
allow: prototypes/09_strategy/tests/check_issue_3174_bank.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/assets/**
deny: prototypes/09_strategy/data/**
```

## 検査
Godot 4.7.2 低い橋、境界値、坂、橋上・橋下、破壊、再入を検査。git diff --check、tools/check_scope.py 実装差分 NG 0。
