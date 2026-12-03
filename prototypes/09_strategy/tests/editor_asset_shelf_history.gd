# 素材の履歴と、地図のキーボード履歴が混ざらないことを専用の世界で調べる。
extends "res://tests/editor_asset_search.gd"

var _other_world: String
var _other_folder: String


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1920, 1080)
	_fixture()
	_other_world = world + "_別世界"
	_other_folder = folder + "_別世界"
	DirAccess.make_dir_recursive_absolute(_other_folder)
	var other := Library.load_world(world)
	other.erase("tiles")
	other.world = _other_world
	var file := FileAccess.open(_other_folder.path_join("library.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(other))
	file.close()
	for name in ["frame1.png", "frame2.png"]:
		DirAccess.copy_absolute(folder.path_join(name), _other_folder.path_join(name))
	ed = EditorScene.instantiate()
	root.add_child(ed)
	await _settle()
	for tool in ed.tools:
		if tool.title == "素材":
			shop = tool
	var cell := Vector2i(5, 5)
	var before: int = ed.map.heights[ed.map.idx(cell)]
	ed.begin_edit()
	ed.set_cell(cell, "", before + 7, -1)
	ed.end_edit("試験の1マス")
	var after: int = ed.map.heights[ed.map.idx(cell)]
	var map_steps: int = ed.history.undo_count()
	_check("別の履歴に地図1マスの高さを記録", after != before and map_steps > 0)

	shop.world = world
	ed.set_mode("assets")
	await _settle()
	await _tab(1)
	await _type("anim_beta")
	await _choose("anim_beta")
	var fps := _node("AssetShelfAnimationFPS") as SpinBox
	var width := fps.size.x
	var search_width := _search().size.x
	var shelf_width := (_node("AssetShelfDetails") as Control).size.x
	fps._edit()
	fps.get_line_edit().text = "18"
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter, true)
	await _settle()
	_check("素材の値を既存の保存経路で変更", _fps(world) == 18)
	await _type("anim_alpha")
	await _choose("anim_alpha")
	await _shortcut(KEY_Z)
	_check("表示していない同名の連番だけをCtrl+Zで12に戻す",
		_fps(world) == 12 and _fps(world, "anim_alpha") == 12)
	_check("検索・選択と地図の高さ・履歴を保つ",
		_search().text == "anim_alpha" and _ids() == ["anim_alpha"] and shop.selected == "anim_alpha"
		and ed.map.heights[ed.map.idx(cell)] == after and ed.history.undo_count() == map_steps)
	await _shortcut(KEY_Z)
	_check("素材に戻す履歴が空でも地図は戻らない",
		_fps(world) == 12 and ed.map.heights[ed.map.idx(cell)] == after and ed.history.undo_count() == map_steps)
	await _shortcut(KEY_Y)
	_check("Ctrl+Yで元のIDだけを18にやり直す", _fps(world) == 18 and _fps(world, "anim_alpha") == 12)

	shop.world = _other_world
	ed._select_tool(ed.tool_i)
	await _settle()
	await _shortcut(KEY_Z)
	_check("他の世界の同一IDや元の世界を編集しない", _fps(_other_world) == 12 and _fps(world) == 18)
	shop.world = world
	ed._select_tool(ed.tool_i)
	await _settle()
	await _shortcut(KEY_Z, true)
	_check("長押しのキー反復も素材だけを戻す",
		_fps(world) == 12 and ed.history.undo_count() == map_steps)
	await _shortcut(KEY_Z, false, true)
	_check("Ctrl+Shift+Zも素材だけをやり直す", _fps(world) == 18 and ed.history.undo_count() == map_steps)

	var capture := OS.get_environment("VAHREN_ASSET_HISTORY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await _type("anim_beta")
		await _choose("anim_beta")
		await RenderingServer.frame_post_draw
		_check("連番の素材履歴を確認した実画面を保存", root.get_texture().get_image().save_png(capture) == OK)
	print("素材履歴の描画寸法 %s、設定パネル %.0f px、FPS欄 %.0f px、検索欄 %.0f px" % [str(root.size), shelf_width, width, search_width])

	var live := Library.load_world(world)
	var saved := live.duplicate(true)
	live.anims.erase("anim_beta")
	_write_fixture_library(live)
	await _shortcut(KEY_Z)
	_check("削除されたIDを復元せず理由を知らせ、地図を保つ",
		_fps(world) == 0 and shop.last_message.contains("anim_beta") and ed.history.undo_count() == map_steps)
	_write_fixture_library(saved)
	await _shortcut(KEY_Z)
	_check("失敗した操作は履歴を消費せず、台帳を戻すと再試行できる", _fps(world) == 12)
	await _shortcut(KEY_Y)
	await _type("anim_beta")
	await _choose("anim_beta")
	fps = _node("AssetShelfAnimationFPS") as SpinBox
	_drag_number(fps.bar)
	await _settle()
	_check("数値をドラッグし、離すとFPSを保存", _fps(world) != 18 and _fps(world) == int(fps.value))
	await _shortcut(KEY_Z)
	_check("ドラッグ中に変えた複数の値を一度のCtrl+Zで戻す", _fps(world) == 18)

	await _tab(0)
	await _type("obj_beta")
	await _choose("obj_beta")
	var category := _node("AssetShelfObjectCategory") as LineEdit
	category.text = "素材履歴の分類"
	category.text_submitted.emit(category.text)
	await _shortcut(KEY_Z)
	_check("確定した物の分類も設定だけ戻る", Library.load_world(world).objects.obj_beta.category == "元の分類")
	await _shortcut(KEY_Y)
	_check("物の分類のやり直しは同名の別IDに触れない",
		Library.load_world(world).objects.obj_beta.category == "素材履歴の分類"
		and Library.load_world(world).objects.obj_alpha.category == "元の分類")
	await _tab(3)
	await _type("tile_beta")
	await _choose("tile_beta")
	_check("地形タイルに任意項目を設定", shop.set_tile("tile_beta", "terrains", ["sand", "grass", "sand"]) == "")
	await _shortcut(KEY_Z)
	_check("もともとなかった項目を地形タイルから外す", not Tiles.tiles_of(world).tile_beta.has("terrains"))
	await _shortcut(KEY_Y)
	_check("やり直しで正規化済みの地形設定を戻す",
		Tiles.tiles_of(world).tile_beta.terrains == ["grass", "sand"]
		and not Tiles.tiles_of(world).tile_alpha.has("terrains"))

	ed.set_mode("height")
	await _settle()
	await _shortcut(KEY_Z)
	_check("地図に戻るとCtrl+Zは地図の高さだけを戻す", ed.map.heights[ed.map.idx(cell)] == before and _fps(world) == 18)
	await _shortcut(KEY_Y)
	_check("Ctrl+Yで地図をやり直す", ed.map.heights[ed.map.idx(cell)] == after)
	var map_path := "user://asset-history-%d.work.json" % OS.get_process_id()
	var original_map: RefCounted = ed.map
	_check("地図を作業ファイルに保存", ed._save(map_path))
	_check("保存したタブを閉じてから開き直す", ed.close_tab(ed.doc_i) and ed._find_path(map_path) < 0)
	ed._open_path(map_path)
	await _settle()
	_check("ファイルから再構築した地図が高さを保つ",
		ed.map != null and ed.map != original_map and ed.map.heights[ed.map.idx(cell)] == after)
	ed.set_mode("assets")
	await _settle()
	await _tab(1)
	await _type("anim_beta")
	await _choose("anim_beta")
	fps = _node("AssetShelfAnimationFPS") as SpinBox
	_check("保存済みの素材を作業画面に読み直して18FPSを表示", fps != null and fps.value == 18)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(map_path))
	for name in DirAccess.get_files_at(_other_folder):
		DirAccess.remove_absolute(_other_folder.path_join(name))
	DirAccess.remove_absolute(_other_folder)
	await _finish()


func _fps(where: String, id := "anim_beta") -> int:
	return int(Library.load_world(where).get("anims", {}).get(id, {}).get("fps", 0))


func _write_fixture_library(value: Dictionary) -> void:
	var file := FileAccess.open(folder.path_join("library.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(value))


func _drag_number(bar: Control) -> void:
	var origin := bar.get_global_transform_with_canvas().origin + Vector2(0, bar.size.y * 0.5)
	for fraction in [0.55, 0.8, 0.65, 0.7]:
		var position := origin + Vector2(bar.size.x * fraction, 0)
		if fraction in [0.55, 0.7]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = fraction == 0.55
			click.position = position
			click.global_position = position
			root.push_input(click, true)
		else:
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.position = position
			motion.global_position = position
			root.push_input(motion, true)


func _shortcut(code: Key, echo := false, shift := false) -> void:
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = true
	event.shift_pressed = shift
	event.echo = echo
	event.pressed = true
	root.push_input(event, true)
	event.echo = false
	event.pressed = false
	root.push_input(event, true)
	await _settle()
