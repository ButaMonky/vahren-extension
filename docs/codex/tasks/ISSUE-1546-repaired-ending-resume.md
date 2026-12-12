# ISSUE-1546 作品検査で直した勝利結果を現行のF5保存から再開する

- Codex担当。起点 `5d89f4ea`、枝 `codex/1546-repaired-ending-resume`。親 #1160、関連 #668・#1132・#1121・#1151。
- 「返し潮の灯台」の試験用コピーで西側野戦勝利の次章参照を切り、通常の作者画面の作品検査から正しい結末へ移動し、`w_works` に差し替える。検査後の作品を保存・再読込し、別フォルダーへの書き出しと通常登録を経て通常戦闘を開始する。
- 西側野戦勝利の戦果画面で現行版のF5保存を作る。通常タイトルから同じ枠を二度開き、領有・兵数・経験・資金・戦果履歴が保存時と一致し、それぞれ修復先の章へ一度だけ進むことを確認する。
- 作者用の「開く…」で、存在しない章IDを参照する結末を読み込み、既存の作品検査から修復できるようにする。通常読込・保存・試遊・同梱は修復済みの作品に限る。既存の試験・見本・画面の仕様は維持する。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_authoring.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1546_repaired_ending_resume.gd
allow: prototypes/09_strategy/tests/editor_issue_1546_repaired_ending_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1546-repaired-ending-resume.md
```
