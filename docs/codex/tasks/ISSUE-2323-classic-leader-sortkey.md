# ISSUE-2323 sortkey付きの原作式技能を隊長に登録できるようにする

- 担当5番、起点 `9c3883236185d830080138cdd829a3d49c413e7d`、枝 `dot/2323-classic-leader-sortkey`、関連 #1491 #2295。
- 兵種側では発動する同じ技が、隊長側で技本体の `sortkey` を含むだけで入力検査に落ちる。登録時に有限数値を許可する。それ以外の未知欄、不正値・型の拒否、伝達や並べ替え、既存EXの別方式は変更しない。
- Windows Godotで同じ原作式の技をJSON経由で隊長と兵種へ登録し、`sortkey` 省略および -500/0/17/1.5 で同じ発射を確認する。不正値を拒否し、同値順と元の値を保つ。既存作品、旧セーブの移行、保存形式は対象外。

```scope
allow: prototypes/09_strategy/scripts/combat_skill.gd
allow: prototypes/09_strategy/tests/check_issue_2323_sortkey.gd
allow: prototypes/09_strategy/tests/check_issue_2323_sortkey.gd.uid
allow: docs/codex/tasks/ISSUE-2323-classic-leader-sortkey.md
allow: docs/codex/reports/2026-12-20_ISSUE-2323-classic-leader-sortkey.md
```
