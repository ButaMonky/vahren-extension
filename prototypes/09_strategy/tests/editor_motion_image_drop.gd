# 動きの制作画面へ画像を落とし、保存した文書を別の場所から開き直す。
extends SceneTree

const Maker := preload("res://scripts/editor/motion_maker.gd")
const Rig := preload("res://scripts/motion_rig.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var base := ProjectSettings.globalize_path("user://motion-image-drop-%d" % OS.get_process_id())
	var input := base.path_join("input")
	var parts := input.path_join("parts/roles")
	DirAccess.make_dir_recursive_absolute(parts)
	DirAccess.make_dir_recursive_absolute(base.path_join("work"))
	var hand := input.path_join("手.png")
	var second := parts.path_join("羽2.PNG")
	var tenth := parts.path_join("羽10.png")
	var corrupt := input.path_join("壊れた.png")
	_write_png(hand, Vector2i(6, 8), Color.CRIMSON)
	_write_png(second, Vector2i(10, 12), Color.ROYAL_BLUE)
	_write_png(tenth, Vector2i(16, 14), Color.GOLD)
	FileAccess.open(corrupt, FileAccess.WRITE).store_string("PNGではない")
	FileAccess.open(parts.path_join("説明.txt"), FileAccess.WRITE).store_string("説明")

	var editor = (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	var maker: Maker = editor.motion_maker
	maker._new_draft()
	var original := maker.draft.duplicate(true)
	editor.set_mode("height")
	root.files_dropped.emit(PackedStringArray([hand]))
	_check(maker.draft == original, "閉じている動きの画面には画像を足さない")
	editor.set_mode("motion_maker")
	# 壊れたPNGは見込んだ失敗なので、作者に出すファイル名の案内を確認する。
	var print_errors := Engine.print_error_messages
	Engine.print_error_messages = false
	root.files_dropped.emit(PackedStringArray([hand, corrupt]))
	Engine.print_error_messages = print_errors
	_check(maker.draft == original and maker._undo.is_empty() and "壊れた.png" in maker._status.text,
		"開けない画像を知らせ、まとめて追加した変更は残さない")

	root.files_dropped.emit(PackedStringArray([hand, input.path_join("parts"), second]))
	if not _check(maker.draft.parts.size() == 3, "一枚とフォルダーから三枚を重複なく追加する"):
		_finish(editor)
		return
	var names: Array = maker.draft.parts.map(func(part: Dictionary): return part.name)
	_check(names == ["手", "羽2", "羽10"], "指定された順番とフォルダー内の自然順を保つ")
	_check(maker.draft.parts[0].bone == maker.bone_id and maker.draft.parts[0].pivot == [3.0, 4.0]
		and maker.draft.parts[1].pivot == [5.0, 6.0], "選択中の骨と画像ごとの中央の支点を保つ")
	_check(maker._undo.size() == 1 and maker._part_selection.size() == 3, "三枚を一回の編集として記録して選択する")
	maker.undo()
	_check(maker.draft == original, "一回の取り消しで追加した全画像を外す")
	maker.redo()
	_check(maker.draft.parts.size() == 3, "やり直しで画像が戻る")

	var saved := base.path_join("work/動き.json")
	maker._save_to(saved)
	if not _check(FileAccess.file_exists(saved), "通常の動き文書として保存できる"):
		_finish(editor)
		return
	var before_scene := FileAccess.get_sha256(saved)
	var child := Window.new()
	child.hide()
	child.force_native = true
	root.add_child(child)
	var scene_maker := Maker.new()
	child.add_child(scene_maker)
	if not _check(scene_maker.open_scene_motion(saved, {"facing": "near", "expression": "", "mouth": "", "clip": "idle"}, 0.0),
			"演出から使う子ウィンドウで同じ動きを開く"):
		child.queue_free()
		_finish(editor)
		return
	child.files_dropped.emit(PackedStringArray([tenth]))
	_check(scene_maker.draft.parts.size() == 3, "非表示の子ウィンドウでは画像を追加しない")
	child.show()
	await process_frame
	if DisplayServer.get_name() != "headless":
		_check(not child.is_embedded() and child.get_window_id() != root.get_window_id(),
			"子ウィンドウに独立したドロップ先がある")
	child.files_dropped.emit(PackedStringArray([tenth]))
	_check(scene_maker.draft.parts.size() == 4 and maker.draft.parts.size() == 3,
		"子ウィンドウへのドロップはその画面だけに届く")
	var copied := base.path_join("work/演出用.json")
	scene_maker._save_to(copied)
	_check(FileAccess.file_exists(copied) and FileAccess.get_sha256(saved) == before_scene,
		"演出から別名保存しても元の動きは変わらない")
	child.queue_free()

	_check(DirAccess.rename_absolute(input, base.path_join("入力を移動")) == OK, "取り込み元のフォルダーを移せる")
	_check(_reopen(saved, 3) and _reopen(copied, 4), "移動後も両方の文書から同梱画像を開ける")
	_finish(editor)


func _write_png(path: String, dimensions: Vector2i, color: Color) -> void:
	var png := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	png.fill(color)
	png.save_png(path)


func _reopen(path: String, expected: int) -> bool:
	var document := Rig.load_file(path)
	if document.is_empty() or document.parts.size() != expected:
		return false
	for part: Dictionary in document.parts:
		if String(part.image).is_absolute_path() or Rig.read_image(path, part.image) == null:
			return false
	return Rig.read_image(path, document.parts[0].image).get_image().get_pixel(0, 0).to_html(false) == Color.CRIMSON.to_html(false)


func _check(condition: bool, message: String) -> bool:
	passed += int(condition)
	failed += int(not condition)
	print("OK " if condition else "NG ", message)
	return condition


func _finish(editor: Node) -> void:
	editor.queue_free()
	print("動きの画面への画像ドロップ：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
