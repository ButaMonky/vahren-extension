# ISSUE-3171　橋の手前の欄干
作者依頼 #228 #3171。起点 prototypes-02-09 37fce5a046f47f40617dfd9a1c6ef91341142499。登録 codex/rail-3171-scope、実装 codex/rail-3171（登録取り込み後の起点はIssueに記録）。独立レビュー後に作者許可で取り込む。

## 目的
一枚絵の歩行床の手前側の欄干を識別し、橋上の兵との重なりを改善する。欄干なし、橋下、破壊・置換後、再入時の表示を保つ。本線の移動と戦闘、影、素材は変更しない。ローカルEXの #49 二層通行移植とDLL再構築は別コピーで行い、本線へ逆輸入しない。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/bridge_rail.gd
allow: prototypes/09_strategy/scripts/bridge_rail.gd.uid
allow: prototypes/09_strategy/tests/check_issue_3171_rail.gd
allow: prototypes/09_strategy/tests/check_issue_3171_rail.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/assets/**
deny: prototypes/09_strategy/data/**
```

## 試験
Godot 4.7.2 変更スクリプトの構文、専用試験、既存 check_bridge_under_look・check_bridge_two_level・check_issue_3163_bridge。複数の試験地図で上下同時通行、破壊、カメラ再入を確認し、制作データと試験条件の違いを報告する。git diff --check と tools/check_scope.py の実装差分 NG 0。
