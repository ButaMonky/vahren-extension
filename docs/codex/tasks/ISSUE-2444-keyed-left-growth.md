# ISSUE-2444 キー付き通常文字帯の左伸長と設定欄

- 調整：[対象Issue](https://github.com/ButaMonky/vahren-extension/issues/2444#issuecomment-7882050255)、[担当台帳](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7882050402)。起点 `82ed1a10`、実適用基準 `087d665f`（対象コード・試験の前提に変更なし）。
- 既選択の単独の普通文字帯で、右端を変更せず左端を伸ばし、明示キー起点・尺・曲線・効果などを持たず、すべてのXキーがもとの帯内で選択されていない場合のみ。現にある設定欄の状態とキー一覧の個数が合わなければ従来の再構築。
- 正規の編集・履歴・波形・再生・曲線の規則は変えない。時間欄の秒/フレームは既存同期、一覧は既存のキー表記で絶対時刻だけ更新。新規に帯内へ入るキー、右端と連結、左短縮、曲線、他種類、保存は対象外。
- 試験：通常マウスのビューポート入力で時秒/フレーム、選択、キー一覧からの移動、相対キー、Undo/Redo、左短縮・曲線・既修正右伸長を照合。Windows Compatibilityで次の描画を計測。

## 許可パス
- `prototypes/09_strategy/scripts/strategy/cutscene_editor.gd`
- `prototypes/09_strategy/tests/acceptance/author_2444_keyed_left_growth.gd`
- `docs/codex/reports/2026-12-20_ISSUE-2444-keyed-left-growth.md`

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_2444_keyed_left_growth.gd
allow: docs/codex/reports/2026-12-20_ISSUE-2444-keyed-left-growth.md
```
