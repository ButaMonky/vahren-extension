# 元のフォルダーを失っても、自動保存からギミックの同梱画像と編集を復元する。
extends "res://tests/editor_autosave.gd"

const Sprites := preload("res://scripts/gimmick_sprite_assets.gd")
const GIMMICK := "gimmicks/recovery_fixture.json"
const MARKER := "復元する変更"


func _initialize() -> void:
	await settle()
	temp_dir = OS.get_temp_dir().path_join("vahren-autosave-sprites-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	var recovery_dir := temp_dir.path_join("automatic")
	var original := temp_dir.path_join("author")
	var moved := temp_dir.path_join("moved-author")
	var saved_as := temp_dir.path_join("saved-as")
	for folder: String in [recovery_dir, original, saved_as]:
		DirAccess.make_dir_recursive_absolute(folder)
	await _verify_recovery(original, moved, recovery_dir, saved_as)
	ed.queue_free()
	await settle()
	print("ギミック素材の自動保存と復元：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _verify_recovery(original: String, moved: String, recovery_dir: String, saved_as: String) -> void:
	await fresh_map()
	var source := original.path_join("sprite.work.json")
	if not ed._save(source):
		check("最初の作業を保存", false)
		return
	var model: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var image := Image.create_empty(48, 24, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 24, 24), Color("f622b2"))
	image.fill_rect(Rect2i(24, 0, 24, 24), Color("22e7f5"))
	check("作者の2コマを保存", image.save_png(original.path_join("fixture.png")) == OK)
	model.gimmicks = [GIMMICK]
	model.gimmick_scripts = {GIMMICK: {"format": "vahren-gimmick", "version": 1, "name": "復元の見本",
		"start": {"type": "time", "t": 0},
		"tracks": [{"type": "sprite", "anim": "test_recovery_sprite", "fps": 12, "paths": [[[0, 16, 12], [1, 16, 12]]],
		"appearance": {"bounce": 0, "shadow": false},
		"sprite_asset": {"id": "test_recovery_sprite", "sheet": "./fixture.png", "frames": 2, "foot": [12, 23]}}]}}
	ed.files.write_text(source, JSON.stringify(model))
	var original_json := FileAccess.get_file_as_bytes(source)
	var original_png := FileAccess.get_file_as_bytes(original.path_join("fixture.png"))
	var source_tab: int = ed._read_tab(source, false)
	check("作業を開いて2コマと足元を読める", source_tab >= 0 and _has_frames())
	if source_tab < 0:
		return
	ed.layer_stack.add(ed)
	ed.layer_stack.set_property(ed, 1, "name", MARKER)
	check("自動保存対象の編集を加える", ed.dirty)
	var service = ed.autosave
	service.directory = recovery_dir
	ed._height_ui.settings.autosave_keep = 1
	service.capture()
	await wait_write(service)
	var first := _snapshots(recovery_dir)
	check("最初の自動保存を確定", first.size() == 1)
	ed.layer_stack.set_property(ed, 1, "name", MARKER + "2")
	ed.gimmick_docs[0].data.name = "非表示のタブで編集した見本"
	ed.new_tab(32, 24)
	service.capture()
	await wait_write(service)
	var second := _snapshots(recovery_dir)
	check("同じ画像を使う新しい一件を保持し、古い作業を整理", second.size() == 1 and second != first)
	check("元の地図と画像に変更がない", FileAccess.get_file_as_bytes(source) == original_json
		and FileAccess.get_file_as_bytes(original.path_join("fixture.png")) == original_png)
	if second.is_empty():
		return
	ed.close_tab(source_tab, true)
	check("元の作業を別の場所へ移す", DirAccess.rename_absolute(original, moved) == OK)
	service.open_list(true)
	await settle()
	for button: Button in service.recovery.find_children("*", "Button", true, false):
		if button.text == "復元":
			button.pressed.emit()
			break
	await settle()
	check("復元一覧から編集したレイヤーを復元", ed.current_path.is_empty()
		and ed.layer_stack.layers[1].name == MARKER + "2")
	check("非表示のタブで編集した台本の名前も戻る",
		ed.map.gimmick_scripts[GIMMICK].name == "非表示のタブで編集した見本")
	var restored := _has_frames()
	check("復元後の2コマと足元が一致", restored)
	if not restored:
		return
	var recovery_id: String = ed.docs[ed.doc_i].autosave_id
	ed.layer_stack.set_property(ed, 1, "name", MARKER + "3")
	service.capture()
	await wait_write(service)
	var recovered_snapshots := _snapshots(recovery_dir)
	var recovered_copy := ""
	for file: String in recovered_snapshots:
		if file.begins_with(recovery_id + "-"):
			recovered_copy = file
			break
	check("元の場所が無い状態でも再自動保存して開ける", not recovered_copy.is_empty()
		and ed._read_tab(recovery_dir.path_join(recovered_copy), true) >= 0
		and ed.layer_stack.layers[1].name == MARKER + "3" and _has_frames())
	var next := saved_as.path_join("restored.work.json")
	check("復元した作業を別名保存して両コマを読める", ed._save(next)
		and ed._read_tab(next, false) >= 0 and _has_frames())
	var old_backup := recovery_dir.path_join("old.work.json")
	check("画像が欠けた古い作業も開ける", ed.files.write_text(old_backup, JSON.stringify(model))
		and ed._read_tab(old_backup, true) >= 0 and ed.current_path.is_empty())
	var track: Dictionary = ed.map.gimmick_scripts[GIMMICK].tracks[0]
	check("欠損した画像は従来の検査で案内", Sprites.read_sheet(track, {}).get("error") == "missing"
		and Sprites.issues(ed.map.to_dict()).size() == 1)


func _snapshots(folder: String) -> Array:
	return Array(DirAccess.get_files_at(folder)).filter(func(file: String) -> bool: return file.ends_with(".work.json"))


func _has_frames() -> bool:
	var script: Dictionary = ed.map.gimmick_scripts.get(GIMMICK, {})
	if script.is_empty():
		return false
	var art := Sprites.read_sheet(script.tracks[0], {})
	return art.get("frames") == 2 and art.foot == Vector2(12, 23) \
		and art.image.get_pixel(8, 8).is_equal_approx(Color("f622b2")) \
		and art.image.get_pixel(32, 8).is_equal_approx(Color("22e7f5"))
