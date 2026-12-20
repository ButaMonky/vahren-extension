# #1635 シーンリスト：右ボタンを押したままホイールで送った後の誤操作を防ぐ

- 担当：Dot。起点 `prototypes-02-09` の `c30355e8`、作業ブランチ `dot/1635-scene-right-wheel`。
- [再現記録](https://github.com/ButaMonky/vahren-extension/issues/1635#issuecomment-7741964384)・[担当宣言](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7746754280)。2026-12-16 作者がこの仕様書1枚の新設と修正を明示承認。仕様書は保護文書のため別途、対象と差分を検査して独立レビューに渡す。

## 条件と試験

1. シーンリストで右押下中に縦ホイールを回したら、右を離してもシーンを開かずメニューも出さない。中央だけでなく上下端で送り量が0でも同じ。編集中のシーン、時刻、選択、履歴、未保存状態と作品内容を保つ。
2. ホイールの送り量・端の制限を維持。右ドラッグ中もホイールを回したら前のドラッグを打ち切り、微動で送りを巻き戻さない。次に押し直せば通常の右クリックができる。
3. ホイール単独、通常の右クリックと右ドラッグ、他の一覧の操作は変えない。表示、保存形式、他パネルの機能追加は対象外。
4. Godot 4.7.2で変更したスクリプトの構文を確認し、専用試験で修正前後を比較。既存の `editor_issue_1635_scene_order.gd`、`editor_issue_1635_object_frame.gd`、`editor_issue_1636_mark_drag.gd` で回帰を確認。実機の観測と合成入力を区別する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_right_wheel.gd
allow: docs/codex/reports/2026-12-16_ISSUE-1635-scene-right-wheel.md
```
