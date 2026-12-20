# ISSUE-2603 幅0の表示回帰の試験初期化を修正

担当4番、開始 `ec3c574dfa734bdb444c67d201fd3561350f0908`、隔離 `codex/2603-collapse-test-fixture`。

既存の素材なし試験で描画キャッシュを直接注入せず、製品同様の classic_part_looks 入力を使う。初回の3件の誤失敗を解消し、地図切替・新規戦闘でも正→0の表示抑止と初回0寸法対照を確認する。本体・素材・配備・Native/CI設定・保存形式は変更せず、#2601の製品変更に混ぜない。

```scope
allow: docs/codex/tasks/ISSUE-2603-collapse-test-fixture.md
allow: prototypes/09_strategy/tests/check_issue_2532_collapse.gd
```
