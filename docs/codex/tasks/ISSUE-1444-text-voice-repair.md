# ISSUE-1444 テキスト帯の台詞の声を作品検査から修復

- 担当 Codex。起点 `5abb4375`、枝 `codex/1444-text-voice-repair`。親 #1137、先行 #1422・#1442、関連 #668・#1160。
- 演出のテキスト帯の声を、他の音の帯と同じ読込可否で検査する。参照元の帯と項目を識別し、既存の素材修復窓から対象の声を差し替える。本文、クリック待ち、他の帯を保つ。
- 破損時の配布と同梱破損の厳格読込を止め、編集用読込では修復する。修復後の保存、配布、移設と同梱音声の下見読込を確認する。
- 既存の表示文言・パネル・保存形式を使う。専用回帰、関連試験、報告、独立レビュー。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/tests/editor_issue_1444_text_voice_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1444_text_voice_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1444-text-voice-repair.md
```
