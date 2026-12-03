# ボーンの複数キーをまとめて編集する

## 1. まとめ

タイムラインで複数のキーを選び、移動、再生位置への複製、まとめて削除ができる。骨を選び直しても、すでに選んだキーは保持する。移動中は候補を表示し、はみ出すか同じ帯の他のキーとぶつかる場合は赤で知らせる。

## 2. 操作

1. 「ボーン・動き」の「動き」で、Shift＋クリックでキーを選択に加えたり外したりする。Shift＋ドラッグで枠内のキーを追加する。
2. 選んだキーをドラッグするか、上の欄に移動する秒数を入れて「時間をずらす」を押す。負の数で前へ動く。
3. 「再生位置へ複製」は最も早いキーを再生位置に合わせ、ほかのキーとの間隔を保つ。「キーをまとめて削除」「選択を解く」も同じ欄にある。

## 3. 決めたこと

- 元のキーの値、イージング、キーどうしの間隔はそのまま使う。複製したベジェの取っ手は別々に編集できる。
- クリップの外へ出る・他のキーに重なる操作は、全体を止める。槍の伸びに最後のキーが必要な場合も追加で選んだ骨のキーを削除しない。
- ドラッグで候補を表示し、離した時点で一度だけ履歴に入れる。既存の再生位置のシークと単独キーの数値編集を保った。
- 基点は `5c993ed`、作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-motion-key-select-dec03`。担当は #241。

![別々の骨を含む3個のキーを選んだ状態](images/motion-key-select.png)

## 4. 確認

| 確認 | 成功 | 失敗 |
|---|---:|---:|
| 1920×1080の操作、跨いだ骨の選択と移動、複製・削除、やり直し、保存後の姿勢 | 19 | 0 |
| 選択全体を変更する処理の確認（境界、衝突、元のキーとベジェの複製） | 14 | 0 |
| 既存の動き・イージング・IK・試験戦闘・戦闘モーション | 75 | 0 |

別の骨を選ぶと、その骨の項目がタイムラインに出る。以前選んだ骨のキーも上の選択数に含まれるので、骨を切り替えても一括移動を続けられる。

## 5. 変更範囲の検査

```
OK  docs/codex/reports/2026-12-03_motion-key-select.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/motion-key-select.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/motion_key_select.gd（許可：prototypes/09_strategy/scripts/editor/motion_key_select.gd）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/editor/motion_rig_timeline.gd（許可：prototypes/09_strategy/scripts/editor/motion_rig_timeline.gd）
OK  prototypes/09_strategy/tests/editor_motion_key_select.gd（許可：prototypes/09_strategy/tests/editor_motion_key_select.gd）
結果：OK 6 件、NG 0 件
```
