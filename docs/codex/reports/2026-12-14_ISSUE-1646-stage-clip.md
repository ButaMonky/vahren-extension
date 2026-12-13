# #1646 プレビューの作品境界

[DotのAviUtl2 2.1.21a実機比較](https://github.com/ButaMonky/vahren-extension/issues/1646#issuecomment-7677074281)に合わせ、編集画面で作品面を越える絵を切り、余白に選択枠と操作点を残した。既存の描画部品と作品データは変更していない。

![50%表示で下端を越える白い素材と操作点](images/issue-1646-stage-clip.png)

Godot 4.7.2 隔離デスクトップ・無音。1920×1080の50%と25%、1366×768の25%で修正前は3条件とも直下が白。修正後は下端が白、直下が #404040、操作点が水色。別窓1200×800の50%でも境界を確認し、窓へのマウスイベント送信で余白の操作点から拡大と取り消しに成功。

- editor_issue_1646_stage_clip 22件
- editor_issue_1642_preview_zoom 51件
- editor_issue_1640_preview_row 25件
- editor_cutscene_object_guide 30件

計128件成功。独立静的レビューで必須修正なし。指摘の入力経路を別窓試験に追加。AviUtl2側で余白の操作点を実際につかめるかと作者による操作感の確認は未了。
