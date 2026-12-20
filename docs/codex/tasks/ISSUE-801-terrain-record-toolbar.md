# #801 地形記録中の操作帯を前面に表示する

対象は既存の「変化後の形を描く」から開く記録帯の描画とボタン入力だけ。1366×768 と 960×600 でミニマップと重なっても、「決定」「やめる」を通常クリックできること。

- 決定：仮の地形を基礎地形へ戻し、台本の当該トラックだけに記録を反映する。
- やめる：基礎地形と台本を記録開始前のままにする。
- 確定後の通常Undo、記録終了後のミニマップクリック、従来の台本再生を変えない。
- 地形・台本・保存・履歴内部、他のパネル、素材の変更は範囲外。

## scope
- prototypes/09_strategy/scripts/editor/editor_main.gd
- prototypes/09_strategy/tests/editor_a01_gimmick_rehearsal.gd

#801（コメント 7881932315）、担当管理 #228（コメント 7881932668）。

```scope
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/tests/editor_a01_gimmick_rehearsal.gd
allow: docs/codex/reports/2026-12-20_ISSUE-801-terrain-record-toolbar.md
```