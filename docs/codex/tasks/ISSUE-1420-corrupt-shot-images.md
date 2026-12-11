# ISSUE-1420 読めない演出画像を帯ごとに検査し修復する

- 担当 Codex、起点 `0df4e5357ee9f7c27007a602c405d6374ed7624a`、枝 `codex/1420-corrupt-shot-images`。親 #1137、関連 #668、#1160。
- 作品の演出の通常の画像参照を、ファイルの存在に加えて読み取れるか検査する。同じ壊れたPNGを背景と立ち絵の両方が使う場合は両方の帯を一覧に出す。欠落と読めない画像の案内を区別し、既存の素材修復から選んだ帯ごとに直せる。
- 下書きは編集用に開けるよう維持する。破損画像のままの配布を拒否する。同梱画像が配布後に壊れた場合は、厳格読込で指摘し、編集用読込と修復を通す。
- 戦場内部素材、音の帯、表示・操作設計は今回の変更対象外。専用回帰、既存の関連試験、独立レビュー、範囲検査を記録する。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/tests/editor_issue_1420_corrupt_shot_images.gd
allow: prototypes/09_strategy/tests/editor_issue_1420_corrupt_shot_images.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1420-corrupt-shot-images.md
```
