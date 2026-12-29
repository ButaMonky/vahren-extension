# ISSUE-3163　橋上の兵の表示

作者依頼により描画担当が登録・実装し、独立レビュー後に取り込む。#228、#3163。prototypes-02-09 起点 47f7110e918b538e1fd61b596461165b24854020、登録 codex/bridge-3163-scope、実装 codex/bridge-3163（登録取り込み後の起点をIssueに記録）。

## 目的と範囲
広い歩行床の上に立つ兵が床に隠れないように、battle_view.gd の物の描画順と遮蔽用奥行きをそろえる。下を通れる橋の上下の描き分けを保つ。#521 の再利用の方式・#49 の移動計算・影・反射・煙・地形窓は変更しない。ステージや素材、DLL、C++ソース、他担当の変更を保全する。競合時は #228 に戻す。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_3163_bridge.gd
allow: prototypes/09_strategy/tests/check_issue_3163_bridge.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/assets/**
deny: prototypes/09_strategy/data/**
```

## 検査
Godot 4.7.2 で変更スクリプトの --headless --check-only、画面あり --script res://tests/check_issue_3163_bridge.gd、既存 check_bridge_under_look と check_bridge_two_level を実行。実機で複数地図・橋上の兵の表示・下を通る兵の遮蔽・同時刻再入を確認。非対応の環境では本線との違いを報告。git diff --check と tools/check_scope.py で実装差分 NG 0、報告と独立レビューを確認する。
