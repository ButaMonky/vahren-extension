# 一枚も地図を開いていない時の編集画面。
# 新規作成と開くには、通常のメニューと同じダイアログを使う。
extends VBoxContainer

const INITIAL_NOTE := "地図が開いていません。ファイルから新規作成するか、地図を開いてください。"
var note := Label.new()


# 上端のファイルメニューと、画面中央の案内を作る。
func setup(ed) -> void:
	name = "EmptyWorkspace"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bar := HBoxContainer.new()
	add_child(bar)
	var menu := MenuButton.new()
	menu.name = "EmptyFileMenu"
	menu.text = "ファイル"
	menu.set_disable_shortcuts(true)
	bar.add_child(menu)
	var popup := menu.get_popup()
	popup.add_item("新規作成")
	popup.add_item("開く")
	for i in popup.item_count:
		ed._height_ui.Catalog.menu_hint(popup,i,ed._height_ui.Catalog.menu_key(popup.get_item_text(i),ed.mode))
	popup.id_pressed.connect(func(i: int) -> void: ed.height_command("new" if i == 0 else "open"))
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(center)
	note.text = INITIAL_NOTE
	center.add_child(note)
