# 「データ」の窓に地形の識別名と表示名を並べる、閲覧用のパネル。
extends "res://scripts/editor/editor_panel.gd"


# タブに表示する名前を決める。
func _init() -> void:
	title = "地形の一覧"


# 編集で使う地形と同じ順で、識別名と名前を一行ずつ表示する。
func build(box: VBoxContainer) -> void:
	# 全地形を小さい窓でも最後まで読めるようにする。
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var rows := VBoxContainer.new()
	scroll.add_child(rows)
	for id in editor.terrain_ids():
		var row := Label.new()
		row.text = "%s　%s" % [id, editor.data["terrains"][id].get("name", "")]
		rows.add_child(row)
