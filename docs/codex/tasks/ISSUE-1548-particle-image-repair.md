# ISSUE-1548 作品検査から埋め込みの粒子PNGを修復する

- Codex担当。起点 `f84f14ac`、枝 `codex/1548-embedded-particle-repair`。親 #1160、関連 #1137・#668。
- 通常の演出の直下と、その中に埋め込んだ演出で使う粒子帯のPNGを対象にする。粒子の設定と画像レイアウト情報が正常でPNG本体を読めない作品を、制作の「開く…」から開けるようにする。
- 作品検査で章・場面・帯のIDを使って該当する粒子帯を示し、既存の粒の絵の選択欄から差し替える。帯と親帯の鍵を尊重する。同じ表示名の他の帯や参照先の別場面は変更しない。
- 従来の検査で通常読込・保存・試遊・書き出しを守り、修復元は別名保存の対象とする。再検査、保存・再読込、移設後の描画、複数の欠落帯を順番に修復する経路を試験する。新しい機能の画面配置・操作は追加しない。GPU粒子の外部素材と戦場の技・戦場地図の粒子帯は別工程。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_authoring.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1548_particle_image_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1548_particle_image_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1548-particle-image-repair.md
```
