# 物の取り込みから調整・再読込まで、実際のエディターと台帳で確かめる。
extends SceneTree

const Library := preload("res://scripts/library.gd")
var _passed := 0
var _failed := 0


# GUIの生成と解放を待つ。
func _settle() -> void:
	for frame in 4:
		await process_frame


# 作者の素材には触らず、この試験専用の世界と画像を使う。
func _initialize() -> void:
	await process_frame
	var ed: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await _settle()
	ed.new_tab(24, 16)
	ed.set_mode("assets")
	await _settle()
	var tool = ed.tools[ed._tool_numbers.tool_assets]
	var world := "__object_adjust_%d" % OS.get_process_id()
	var folder := ProjectSettings.globalize_path(Library.root_dir().path_join(world))
	tool.world = world
	ed._select_tool(ed.tool_i)
	await _settle()
	var search: LineEdit = ed.find_child("AssetShelfSearch", true, false)
	search.text = "一致しない素材の名前"
	search.text_changed.emit(search.text)
	var first := _png("object_adjust_first.png", Vector2i(68, 70))
	var second := _png("object_adjust_second.png", Vector2i(20, 30))
	var transparent := _png("object_adjust_transparent.png", Vector2i(64, 64), Color.TRANSPARENT)
	var blocked := folder + "_blocked"
	var file := FileAccess.open(blocked, FileAccess.WRITE)
	file.store_string("保存先を作れない場合を再現")
	file.close()
	tool.world = blocked.get_file()
	tool._import_objects(PackedStringArray([first]))
	_check(ed.get_node_or_null("ObjectImportAdjust") == null and tool.last_imported.is_empty(),
		"画像保存が失敗したときは調整窓を開かず、取り込み済みにならない")
	DirAccess.remove_absolute(blocked)
	tool.world = world
	tool._import_objects(PackedStringArray([transparent]))
	await _settle()
	var transparent_dialog: AcceptDialog = ed.get_node_or_null("ObjectImportAdjust")
	_check(transparent_dialog == null and not DirAccess.dir_exists_absolute(folder) and tool.last_imported.is_empty(),
		"完全に透明なPNGだけなら台帳も画像も作らず調整窓を開かない")
	if transparent_dialog != null:
		transparent_dialog.queue_free()
		await _settle()
	tool.world = world
	tool._import_objects(PackedStringArray([first, second, transparent]))
	await _settle()
	var dialog: AcceptDialog = ed.get_node_or_null("ObjectImportAdjust")
	_check(dialog != null and dialog.visible, "絞り込み中でも、保存後に同じ窓で調整できる")
	if dialog != null:
		var choice: OptionButton = dialog.find_child("ImportedObjects", true, false)
		var displayed_world: Label = dialog.find_child("ImportWorld", true, false)
		_check(displayed_world != null and displayed_world.tooltip_text == world and not choice.fit_to_longest_item,
			"保存先の世界を確認でき、素材名の長さで調整窓の最小幅が広がらない")
		_check(choice.item_count == 2 and Library.load_world(world).objects.size() == 2, "完全に透明なPNGを除く画像2枚と見積もりは開いた時点で保存済み")
		var x: SpinBox = dialog.find_child("FootX", true, false)
		var depth: SpinBox = dialog.find_child("OccupiedDepth", true, false)
		var height: SpinBox = dialog.find_child("ObjectHeight", true, false)
		var passable: CheckBox = dialog.find_child("Passable", true, false)
		_set_number(x, 28)
		_set_number(depth, 3)
		_set_number(height, 12)
		passable.button_pressed = true
		choice.select(1)
		choice.item_selected.emit(1)
		_set_number(height, 4)
		choice.select(0)
		choice.item_selected.emit(0)
		_check(int(x.value) == 28 and int(depth.value) == 3 and int(height.value) == 12 and passable.button_pressed,
			"別の物へ切り替えても足元・占有・高さ・通行の下書きが残る")
		var manifest := folder.path_join("library.json")
		var moved := manifest + ".test-backup"
		DirAccess.rename_absolute(manifest, moved)
		dialog.get_ok_button().pressed.emit()
		await _settle()
		var status: Label = dialog.find_child("SaveStatus", true, false)
		_check(dialog.visible and not status.text.is_empty() and int(height.value) == 12,
			"調整の保存に失敗しても窓と入力を残し、再試行できる")
		DirAccess.rename_absolute(moved, manifest)
		dialog.get_ok_button().pressed.emit()
		await _settle()
		var objects: Dictionary = Library.load_world(world).objects
		var adjusted: Dictionary = objects["object_adjust_first"]
		_check(ed.get_node_or_null("ObjectImportAdjust") == null and adjusted.foot[0] == 28
			and adjusted.cells.size() == 6 and adjusted.height == 12 and adjusted.passable
			and objects["object_adjust_second"].height == 4,
			"保存後に閉じ、両方の調整が台帳に残る（窓 %s、足元 %s、マス %s、高さ %s、通行 %s、2枚目 %s）" % [
				ed.get_node_or_null("ObjectImportAdjust") != null, adjusted.foot, adjusted.cells.size(),
				adjusted.get("height"), adjusted.passable, objects["object_adjust_second"].get("height")])
		var current_search: LineEdit = ed.find_child("AssetShelfSearch", true, false)
		_check(current_search.text == "一致しない素材の名前", "素材一覧の検索語を保持する")
	tool._import_objects(PackedStringArray([first]))
	await _settle()
	dialog = ed.get_node_or_null("ObjectImportAdjust")
	_check(dialog != null, "同じ画像を再度取り込んでも調整窓を開く")
	if dialog != null:
		var height: SpinBox = dialog.find_child("ObjectHeight", true, false)
		_set_number(height, 15)
		var cancel: Button = dialog.find_child("KeepEstimate", true, false)
		cancel.pressed.emit()
		await _settle()
		var estimate: Dictionary = Library.load_world(world).objects[tool.last_imported]
		_check(ed.get_node_or_null("ObjectImportAdjust") == null and estimate.get("height", 0) == 0
			and estimate.cells.size() == 4 and not estimate.passable, "見積もりのまま閉じても画像と初期値が残る")
	ed.queue_free()
	await _settle()
	for filename: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(filename))
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(first)
	DirAccess.remove_absolute(second)
	DirAccess.remove_absolute(transparent)
	print("取り込んだ物の調整　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 入力欄の文字入力と確定を通す。
func _set_number(field: SpinBox, value: int) -> void:
	field.get_line_edit().text = str(value)
	field.apply()


# テスト用の単色PNGを作る。
func _png(filename: String, size: Vector2i, color := Color.ORANGE) -> String:
	var path := ProjectSettings.globalize_path("user://%d_%s" % [OS.get_process_id(), filename])
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(path)
	var named := path.get_base_dir().path_join(filename)
	DirAccess.rename_absolute(path, named)
	return named


# 試験結果を集計する。
func _check(passed: bool, label: String) -> void:
	if passed:
		_passed += 1
	else:
		_failed += 1
	print("OK " if passed else "NG ", label)
