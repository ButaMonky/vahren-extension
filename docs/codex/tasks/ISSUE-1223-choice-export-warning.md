# #1223：空欄が混じる選択肢の下見と配布の案内を分ける

正式起点 `f72c5659d4c0f6ed9353a404603366116772cbfa`。[担当範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7844354327)。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_choice_export_warning.gd
allow: docs/codex/reports/2026-12-19_ISSUE-1223-choice-export-warning.md
```

## 限定する挙動

イベントの選択肢に空欄があるときの、作者用の注意ラベルだけを変更する。空欄は本編に表示されない。作者の下見は空欄が一行でもあると止まる。配布は、選べる行が一つもない場合にこの検査で止まる。別の配布エラーや作業用保存には触れない。従来の選択肢の処理、検査、配布判定は変えない。

## 検証

公式 Godot 4.7.2 の分離プロファイルで、通常の作品検査から混在と全空欄の該当入力欄へ移動し、表示された文言、既存の下見拒否、作業データ不変を確認する。旧版で意図した混在文言の失敗だけ、新版で専用30項目すべてを確認する。既存の本編・配布の試験は別に実行し、全空欄拒否、混在配布成功、作業保存を保護する。物理入力や画素の検証とは区別する。
