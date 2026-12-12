# ISSUE-1459 技に同梱した壊れた粒子画像を作品検査から直す

- 担当 Codex、起点 `bd2d1aee`、枝 `codex/1459-repair-skill-particle-image`。親 #1137・#1160、関連 #668。
- 他の設定が有効な技の粒子プリセットに限り、埋め込んだPNGの破損を作者の修復用読込で受け付ける。PNG以外の形式・格子・動作値は通常どおり検証し、破損した元データは修復前に書き換えない。
- 作品検査から技名・ID・該当の粒子欄を示し、既存の技エディターを開く。作者は該当欄から正常なプリセットに置き換える。技の発射・命中などの他の粒子欄は保つ。
- 修復前の通常読込・試遊・保存・配布を拒否。修復版の別名保存、再配布、移設、通常戦闘の画像まで照合する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_particle_sprites.gd
allow: prototypes/09_strategy/scripts/combat_skill.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_authoring.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/tests/check_issue_1459_skill_particle_image_repair.gd
allow: prototypes/09_strategy/tests/check_issue_1459_skill_particle_image_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1459-skill-particle-image-repair.md
```
