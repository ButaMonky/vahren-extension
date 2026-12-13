# #1645 #1646 レイヤーの鍵とプレビューの操作枠
#1563 第1段階。[実機メニュー](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7675597292)、導入版2.1.21aの説明書・設定 LockLayerObjectAnchor と提供資料を照合。既定オン。レイヤー編集の余白、目盛り等で共有するオプションから変更。オフでロック帯にプレビュー操作枠を許可する。段の編集対象とは分離し、個別のアンカーの鍵と非表示は維持。切替は編集中の設定で、作品や編集履歴に書かない。

Godot 4.7.2、隔離・無音。editor_issue_1645_preview_lock 33件、editor_cutscene_object_guide 30件、editor_issue_1645_unfocused_selection 173件、editor_cutscene_property_panel 29件、計265件成功。1920×1080の余白メニューと操作枠を確認。ロック状態の移動、取り消し、再連動と混在選択を検査。

旧試験の自動キー2件は、非表示の補助操作バーを先に表示して解消。混在試験は空き段でメニューを開くよう修正。独立レビュー指摘の解除後に残る選択、別キー選択時の解除、回転基準と段操作の分離を修正して再確認。実機の連動オフでの直接ドラッグ、再起動後の設定保持、作者確認は未了。

![連動を切った段でのプレビュー選択](images/issue-1645-preview-lock.png)
