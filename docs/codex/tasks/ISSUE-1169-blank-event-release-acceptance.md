# ISSUE-1169 白紙から作った戦略イベントの下見・通常登録・再開

- 担当 Codex。起点 `eb9d0795`、枝 `codex/1169-blank-event-release-acceptance`。親 #1160、関連 #1117・#1121・#1124、先行 #1434。
- 白紙の戦略地図と新しい戦闘地図から、作者画面で会話、テキスト演出、二択、出撃、勝敗と戦わない結末をLuaなしでつなぐ。両方の選択、出撃した場合の勝利と敗北を下見する。
- 作品を保存して書き出し、元ファイルを外し、別フォルダーの登録用の作品を通常タイトルで開始する。選択中のF5と、実戦から戻った戦果のF5を同じ作品で検証。勝利・敗北の専用結末、戦わずに閉じる選択、同梱された戦場を照合する。
- 試験と報告書のみ。既存の本体、案内文・UI、合格試験は編集しない。初見の本人操作と別PCは結果と分けて記録。製品不具合は再現条件を別Issueへ記録する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_release.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_release.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1169-blank-event-release-acceptance.md
```
