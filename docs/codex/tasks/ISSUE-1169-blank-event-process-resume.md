# ISSUE-1169 白紙から制作した登録作品を別の起動から再開する

- 担当 Codex。起点 `70d197d3`、枝 `codex/1169-blank-event-process-resume`。親 #1160・#1169、関連 #1132・#1124、先行 #1435。
- #1435 の作者操作を使い、白紙から作った作品を下見・保存・移設し、通常登録した作品で選択待ちを実F5保存する。
- 順に別のGodotプロセスで通常タイトルの続きから開く。選択待ちの続きから出撃し、同梱戦場の戦闘途中でF5。もう一度再起動して同じ戦闘の刻み・チェックポイントから実際に勝敗を決め、戦果でF5。別の起動で同じ勝敗の結末へ進む。
- 開き直すたびに保存ファイル・登録IDと別のPIDを確認。製品や既存試験を変更しない。試験用プロフィールを使い、別PC・実マウス・映像と実音の確認とは区別する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_process_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_process_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1169-blank-event-process-resume.md
```
