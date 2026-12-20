# ISSUE-1128 ゲーム登録前の役割IDの案内

通常のゲーム登録画面で、各シナリオに遊べる勢力または人材の役割IDを1つ以上指定する条件を書き出す前に示す。未入力のシナリオだけ一覧と書き出し欄付近に案内し、入力中は既存の値と対応を変更しない。登録の検証・拒否、入力した役割の対応、書き出し、現用版・旧保存は従来どおり。

管理記録: #1128 comment-7881798845 / #228 comment-7881799218。起点 daf4fd84326a4281a4541dc4410950a0891a31e3。

```scope
allow: prototypes/09_strategy/scripts/strategy/game_registration_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_1128_registration_role_requirement.gd
allow: docs/codex/tasks/ISSUE-1128-registration-role-requirement.md
allow: docs/codex/reports/2026-12-20_ISSUE-1128-registration-role-requirement.md
```
