# ISSUE-1455 ドラッグ中の帯を段の入れ替え後も識別する

- 担当 Codex。起点 `ab5aa34f`、枝 `codex/1455-stable-band-drag`。親 #47・#1160、関連 #1158・#1162・#1222、先行 #1295・#1437。
- 演出タイムラインのドラッグでは、開始時につかんだ帯をIDで保持する。途中の段の入れ替えで帯の配列順が変わっても、仮表示と確定に同じ帯を使う。別の帯を編集しない。対象がなくなるか固定された場合は今のドラッグを終了する。
- 段の入れ替え、同段の重なり判定、開始・終了・キー、分割帯の素材内時刻、Esc、履歴、通常のドラッグを回帰試験で照合する。複数の帯を時間方向に動かす #1158 は今回扱わない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1455_band_drag_identity.gd
allow: prototypes/09_strategy/tests/check_issue_1455_band_drag_identity.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1455-band-drag-identity.md
```
