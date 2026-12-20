# ISSUE-1198 位置キーで画面外に出る本文も検査

- [既存課題 #1198](https://github.com/ButaMonky/vahren-extension/issues/1198#issuecomment-7883048755) / [担当台帳 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7883048922)。検証起点 `49e43ec4`、提出基準 `d38ffb76`。
- 帯の開始時に警告がない通常テキスト、位置X/Yだけのキーが対象。可視な帯内の各軸の最小・最大キー到達時刻（最大4点）を既存の画面見切れ判定に通し、はみ出す地点の時刻を既存の注意・編集移動へ渡す。画面の外だけ。一つの帯に重複通知を足さない。
- 開始時の警告、画面内での移動、透明、静止の窓・文字、保存・配布条件、描画、Undo・再生はそのまま。回転・拡縮・時間経路の独自指定があるもの、任意フレームの全点走査は対象外。キー間の瞬間まですべて検出するとは扱わない。
- 既存回帰にX/Y、画面内移動、透明、開始時警告、400キー×12帯を追加。通常作者画面で［作品の検査］と［問題の場所へ］を別に照合する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd
allow: prototypes/09_strategy/tests/check_issue_1198_text_fit.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1198-keyed-text-overflow.md
```
