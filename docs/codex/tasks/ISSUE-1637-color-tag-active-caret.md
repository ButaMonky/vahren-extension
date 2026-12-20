# ISSUE-1637 色候補は対象のカーソルだけに適用する

管理承認: #1637 comment-7882804989 / #228 comment-7882805290。
色候補を開いた対象の文字色タグだけに値を入れる。他カーソル・選択・行を変更せず、通常の複数入力は従来どおり。単一カーソル、キャンセル、元に戻す一回、本文・帯の参照と既存色文法を維持。保存や旧データの動作は変えない。
通常テキスト編集の実入力を二幅で確認する。新しい色候補や設定は導入しない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_color_tag_hint.gd
allow: prototypes/09_strategy/tests/editor_issue_1563_color_tags.gd
```
