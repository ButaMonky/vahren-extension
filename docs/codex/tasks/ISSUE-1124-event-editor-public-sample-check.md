# ISSUE-1124 公開見本の別 Windows 環境受入

- 担当 Codex。起点 `87aa9d7edf7d8866c8a84aa0b47fe630ceffc5d6`、枝 `verify/event-editor-sample-1124`。#1124 と #228 の記録を参照。
- 公開ZIPをそのままダウンロードしてハッシュを照合する。編集用シナリオの再読込、通常登録、両勢力の音声付き台詞のクリック待ち、F5の復帰をクリーンなWindowsホストで試す。
- 検証用の枝。既存のワークフロー・製品コード・公開ZIPを変更せず、本線取り込みは行わない。

```scope
allow: .github/workflows/event-editor-public-sample-check.yml
allow: prototypes/09_strategy/tests/verify_event_editor_public_sample.gd
```
