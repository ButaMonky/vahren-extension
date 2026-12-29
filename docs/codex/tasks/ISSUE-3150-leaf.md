# ISSUE-3150 桜とカエデの落下

作者追加依頼。本線 prototypes-02-09 1274b144。登録 codex/leaf-fall-spec、実装 #3148 と同じ codex/fire-smoke で独立レビュー後に本線とローカルへ統合。#228。

桜と紅葉の舞いを別々の姿と軌道にし、出火煙と同じ風を渡す。C++生成器で形状・動きの計算を事前に行う。表示中の対象樹だけに絞り、既存演出との重複を防ぐ。風・停止・破壊・対象外の木・画面外の負荷を検査。battle_view.gd は対象樹の描画連携と風の受渡し限定。影・反射の処理、DLL・地図・原本、戦闘計算は変更禁止。

```scope
allow: prototypes/09_strategy/tools/leaf_bake.cpp
allow: prototypes/09_strategy/scripts/leaf_pixels.gd
allow: prototypes/09_strategy/scripts/leaf_pixels.gd.uid
allow: prototypes/09_strategy/scripts/leaf_fall.gd
allow: prototypes/09_strategy/scripts/leaf_fall.gd.uid
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_3150_leaf.gd
allow: prototypes/09_strategy/tests/check_issue_3150_leaf.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/shaders/**
```
