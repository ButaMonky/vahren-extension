# ISSUE-2253 明示した少数の残像をカットインに表示する

- 担当5番。起点 `4711e6ea905e304c6cacb2ff19050bcd445ed4dd`、枝 `dot/2253-explicit-phantom`。親 #1491。
- カットインの `phantom` または旧綴り `fantom` を明示し、既存解析後の個数が1〜3のときだけ、親画像の背面に個数分の残像を描く。子は5更新ずつ間隔を空けて現れ、別々に移動・透明度補間をする。既存の親の位置、寿命、戦闘停止とその解除時刻は変えない。
- 旧EXの既定・明示0・4以上、および画像なし／`nopic`／タイプ3は変更しない。残像自体が親を長生きさせることもない。原作の独立待機・終了順や旧セーブ、データの変更は別。
- 受入：自作画像で明示1/2/3、旧綴り、指定なし、明示0、4、25、画像なし系を比較。実配備の3指定例は親→親と残像3、親位置と再開は前後一致。素材を公開しない。CPU描画・GPU実画面は区別する。

```scope
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/scripts/battle_cutin.gd
allow: prototypes/09_strategy/tests/check_issue_2253_phantom_narrow.gd
allow: docs/codex/tasks/ISSUE-2253-explicit-phantom.md
allow: docs/codex/reports/2026-12-20_ISSUE-2253-explicit-phantom.md
```
