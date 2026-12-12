# ISSUE-1169 立ち絵を含む代表作品の複合修復

- 担当 Codex。起点 `6d07c0b755969d7b3cfa3536c131298eeda803a0`、枝 `codex/1169-repaired-portrait-acceptance`。#1450 の受入試験を拡張する。関連 #1137・#1160。
- 同じ代表作品の複製で立ち絵PNGの名前を変え、共用音声の破損、選択肢の行き先切れと同時に検出・修復する。元の作品を保つ。
- 別名保存、厳格読込、別フォルダーへ再配布、通常登録を通す。演出が登録先の立ち絵を読み出すことを画素で照合し、台詞の待ちとF5、4種の戦果を確認する。
- 既存の試験とその報告のみを変更する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_combined_repair.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1169-repaired-portrait-acceptance.md
```
