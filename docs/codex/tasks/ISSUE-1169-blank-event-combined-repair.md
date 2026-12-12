# ISSUE-1169 同じ代表作品で素材と行き先を修復

- 担当 Codex。起点 `2bd582d2`、枝 `codex/1169-blank-event-combined-repair`。関連 #1137・#668・#1160。先行 #1449・#1445・#1405。
- 白紙から制作・保存・移設した編集用代表作品の複製に、同梱された声の破損と「出撃する」の行き先の欠落を同時に作る。元作品と他の分岐を保つ。
- 通常の「開く…」と作品検査から両方の該当箇所を選び、既存の修復操作を通す。片方だけ直した状態の配布を止め、両方を直した作品を再検査・別名保存・厳格読込・再配布する。
- 元の交換音声を外して再移設し、通常登録から同梱の声付き台詞とクリック待ち、出撃と見送り、保存再開を確認する。製品・既存試験・仕様UIは変更しない。

```scope
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_combined_repair.gd
allow: prototypes/09_strategy/tests/check_issue_1169_blank_event_combined_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1169-blank-event-combined-repair.md
```
