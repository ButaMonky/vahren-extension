# #1650 編集プレビュー限定：色調補正の判定から無効な付加を外す

[作者承認・担当宣言](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7809750477)。Dot 3。起点 `ebe0d24d76336581d9889df938af8d1f69eddc54`、独立枝 `dot/1650-preview-color-ignore-disabled-effects`。この仕様だけ先行する。既設の彩度・点滅仕様や他担当の範囲は変更しない。

## 契約

- 普通図形の編集プレビューのみ。有効な帯付加が既存の「色調補正」1件で、ほかの付加がすべて無効なら、無効な欄が前後どちらにあっても有効な色調補正を従来どおり反映する。通常の明るさ・コントラスト・彩度、色空間その他の既存条件と丸め、元素材α、帯不透明度、描画回数・キャッシュは変更しない。
- 有効0件、有効2件以上（同種・異種を問わない）、別種だけが有効、通常図形以外、既存のマスク・発光・合成等の除外では従来どおり。効果の有効値・順序・UI・Undo/Redoの契約、描画の進行時刻・選択・保存、共有Canvas・ゲーム・音、他の効果の処理は変更しない。新しい配列・描画面・シェーダーは作らず、2件以上の一覧を必要時だけ読み、成立しない時は早期終了する。

## 確認

- 同じ正式試験で、既存の帯メニュー→普通図形へ色調補正→彩度0入力→反転追加→反転のみ無効→Undo/Redo→並び順変更・削除を検査。暖色・寒色の元素材α128と完全透明のα0、帯0.5、別帯と共有描画を比較。二つとも有効（反転併用と色調補正同種）、有効0／別種だけは旧経路が保たれることを採点する。
- Cloudは同一正式試験の論理描画色・元α・編集履歴と既存彩度、反転・点滅の回帰。透明下地の実効αやFPSの測定とは分ける。必要なWindowsの本物の二寸法RGBA、所有と終了、最新CI、独立査読は別ゲート。ネイティブAviUtl2一致・ゲームFPSは主張しない。

```scope
allow: docs/codex/tasks/ISSUE-1650-preview-color-ignore-disabled-effects.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_color_ignore_disabled_effects.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1650-preview-color-ignore-disabled-effects.md
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
```
