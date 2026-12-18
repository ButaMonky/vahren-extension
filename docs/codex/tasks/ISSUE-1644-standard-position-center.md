# ISSUE-1644：通常位置 X/Y を画面中央基準で編集する

[Issue #1644](https://github.com/ButaMonky/vahren-extension/issues/1644)、[作業宣言 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7854747604)。#2448統合後 `debd6b555c1495c79c6c6cbd0fdcab6999866d8b` が基準。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_center_origin_xy.gd
allow: docs/codex/reports/2026-12-19_ISSUE-1644-standard-position-center.md
```

通常の帯の位置 X/Y だけを中央0の表示と入力に揃える。内部座標は変えず、中心XYZ・回転支点、骨、既存作品や保存形式を変更しない。固定値、始点・終点、詳細キー、Undo/Redoを別に確認し、帯の伸縮やフレーム欄の挙動を保護する。通常文字・図形も同じ位置の換算を通るが、追加の操作試験が直接操作する素材はPNGのみ。
