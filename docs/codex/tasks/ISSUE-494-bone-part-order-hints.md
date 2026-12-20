# ISSUE-494 ボーン編集：画像前後移動ボタンの案内

承認・範囲: #494 comment-7882632447、#228 comment-7882632817。
画像の選択なし、選んだ画像が全て固定済み、画像を移動可能、の3状態で［前へ］［奥へ］の2本のヒントだけを更新する。ボタン可否、画像の重なり順、固定・表示、画面配置、作品・履歴・保存は変えない。
既存の隔離画像を使う通常入力と描画の回帰を流用する。

```scope
allow: prototypes/09_strategy/scripts/editor/motion_maker.gd
allow: prototypes/09_strategy/tests/editor_motion_part_layers.gd
```
