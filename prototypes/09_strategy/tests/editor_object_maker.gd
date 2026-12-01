# 「物を作る」タブ：一覧・複製・中身の編集・保存（一時の素材ライブラリへ）・削除を確かめる。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	check("物を作るタブが開く", ed.mode == "object_maker" and maker != null and maker.is_visible_in_tree())
	check("地図の代わりに作成画面が出る", not ed._map_space.is_visible_in_tree())
	check("一覧に家がある", maker.objects().has("house"))
	maker.select_object("house")
	await settle()
	check("家を選ぶと中身が出る", maker.find_child("ObjectMakerName", true, false).text == "家")
	check("足元の形は2×2", maker.draft.cells.size() == 4)
	maker.duplicate_object()
	await settle()
	var id: String = maker.selected_id
	check("複製で新しいIDになる（%s）" % id, id != "house" and maker.draft.name == "家の複製")
	var name_edit: LineEdit = maker.find_child("ObjectMakerName", true, false)
	name_edit.text = "燃えにくい家"
	name_edit.text_changed.emit(name_edit.text)
	var burn: CheckBox = maker.find_child("ObjectMakerBurnable", true, false)
	burn.button_pressed = false
	var hp = maker.find_child("ObjectMakerHp", true, false)
	hp.value = 900
	var cell: Button = maker.find_child("Cell_2_0", true, false)
	cell.button_pressed = true
	check("足元のマスを足せる", maker.draft.cells.size() == 5)
	check("保存できる", maker.save_current())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var rec: Dictionary = saved.objects.get(id, {})
	check("保存した中身", rec.get("name") == "燃えにくい家" and rec.get("burnable") == false and int(rec.get("hp", 0)) == 900 and rec.cells.size() == 5)
	check("元の家は変わらない", saved.objects.house.get("burnable") == true and int(saved.objects.house.hp) == 500)
	check("ほかの項目（コマ送り・音）は残る", saved.has("anims") and saved.has("sounds"))
	maker.new_object()
	await settle()
	check("新規は名前つきの下書き", maker._new and maker.draft.name == "新しい物")
	maker.draft.name = ""
	check("名前が空なら保存しない", not maker.save_current())
	maker.draft.name = "新しい物"
	maker._original = maker.draft.duplicate(true)
	maker._new = false
	maker.select_object(id)
	maker._delete_confirmed()
	saved = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("削除すると世界から消える", not saved.objects.has(id) and saved.objects.has("house"))
	check("一時の素材ライブラリだけを書き換え、元のライブラリは同じ", not JSON.parse_string(FileAccess.get_file_as_string("res://library/共通/library.json")).objects.has(id))
	ed.set_mode("object")
	await settle()
	check("物のモードに戻ると地図が出る", ed._map_space.is_visible_in_tree() and not maker.is_visible_in_tree())
	await finish("物を作る")
