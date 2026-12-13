# #1646 プレビュー編集の右4ボタン
#1563 第1段階。Dotの[対応表](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7676389281)と[実機メニューの測定](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7676529477)に基づく。5・6は選択帯の前後セクション、7・8は範囲開始・終了に接続。独立した目印操作は維持。端での無効表示は移動先の有無に基づく。実機ボタンの直接押下と無効条件の照合、作者確認は未了。

Godot 4.7.2 隔離・無音。editor_issue_1640_preview_row 25件、editor_issue_1645_sections 36件、editor_cutscene_toolbar 40件成功。独立レビューで編集終了後の操作を修正し再確認済み。初期化時にタイムライン未生成で起きたエラーも解消し、再試験でエラーなし。

[実測資料](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7675833682)に合わせ、1920×1080と1366×768の実寸で外枠28px・間隔34px。ボタン1、2、4、7、8の記号は順に13×18、14×14、18×18、21×20、21×20で両解像度とも資料と一致。明るい画素数は122、196、184、202、198で、実機の133、196、191、198、202と輪郭差が残る。

![プレビューとレイヤー編集](images/issue-1646-preview-sections.png)
