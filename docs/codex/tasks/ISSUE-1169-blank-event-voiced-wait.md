# ISSUE-1169 代表作品の声付き台詞の待ちと編集可能な配布物

- 担当 Codex。起点 `752d0de0`、枝 `codex/1169-blank-event-voiced-wait`。先行 #1448・#1439、関連 #1141・#1160・#1124。
- 同じ白紙制作作品に既存の欄から台詞の声と `<p>` を設定。下見・移設後の作者画面、登録後の通常プレイで元の音を外して同梱音声を使う。決定まで待ち、F5の後も同じ待ちに戻って既存の二択へ進む。
- 四つの戦闘結果と戦果再開は引き継いだ受入で確認する。編集用シナリオと素材、および登録用配布物を検証後にローカルに残す。診断音は自作PCM。
- 共通受入試験には保存済み本文の期待値を渡す差分のみを許可し、既存試験単独実行の判定を保つ。製品コード、画面と操作仕様は対象外。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_release.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_voiced_wait.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_voiced_wait.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1169-blank-event-voiced-wait.md
```
