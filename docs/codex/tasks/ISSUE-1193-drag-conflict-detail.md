# #1193 / #2508: 拒否した目印ドラッグに衝突相手を表示

[課題の事前登録](https://github.com/ButaMonky/vahren-extension/issues/1193#issuecomment-7883892660)／[管理 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7883893048)。起点 `6d805d3a2a084c49abb480ac95e12676ad7d7c34`、旧候補 `2ce195080929ab14f3c6728ec362fdec545f65bb`。既存の一般案内の仕様 `ISSUE-1193-marker-duplicate-stop-notice.md` は書き換えない。[観測と対照](https://github.com/ButaMonky/vahren-extension/issues/1193#issuecomment-7883222723) を受入根拠とし、最新で同じ通常入口を確認する。

クリック待ちの目印ドラッグが既存の重複保護で拒否されたときだけ、いま存在する目印帯の通知に、衝突相手の時刻（秒・小数第3位）と名前を出す。収まらなければ従来の一般文言、従来の短文、従来の非表示の順。対象は既存ドラッグ拒否から通知へ渡す文字列とその描画だけ。非ドラッグの通知、拒否条件、時刻、作品、履歴、Undo/Redo、有効なドラッグ、通過メモ、フォーカス、ログ、既存2.5秒とEsc/離脱/次の操作による消去は不変。物理入力・高DPI・本編・現用品は対象外。

保護試験に対するこの仕様だけの例外は、`editor_issue_1193_marker_duplicate_stop_notice.gd` の `_case`、起点L162–165・L227–233・L237–244の3箇所に限る。中央と左端で一般文言期待を衝突先時刻・名前の完全一致へ更新し、右端は長名を置き、描画フォントから詳細が幅超過することを確認した上で同じ一般文言の完全一致を検査する。いずれの通知も既存の矩形内に残る。サイズ、既存ドラッグ入力、成功判定を弱めない。元のコード、テストの終了条件、タイマー・履歴・時刻・入力変更の対照は無変更。1920×1080 / 1366×768のWindows実描画で最新の同一試験による赤緑、公式CIとは別に実終了とログを確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1193_marker_duplicate_stop_notice.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1193-drag-conflict-detail.md
```
