# ISSUE-1159 長いタイムラインの行を組み立てる時間を減らす

- 担当 Codex。起点 `87aa9d7edf7d8866c8a84aa0b47fe630ceffc5d6`、枝 `codex/1159-timeline-row-index`。#1159・#1160。
- 帯を所属段ごとに一度だけ分類して表示行を作る。段番号のない旧作品、同じ段にある複数帯、展開したキー行、選択、空き行の順序を保つ。
- 100帯、疎な多段、旧形式で同じデータの行組み立てを計測する。可視行、マウス操作、100段目の保存と再生を照合する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layers.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1159-timeline-row-index.md
```
