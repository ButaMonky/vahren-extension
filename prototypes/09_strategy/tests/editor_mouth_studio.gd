# 表情と別に口の画像を登録し、動きの文書と素材を一緒に保存して開き直す。
extends "res://tests/check_motion_maker.gd"

const PORTRAIT_SIZE := Vector2i(56, 54)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	var maker: Maker = editor.motion_maker
	maker._new_draft()
	maker.draft.name = "水路の灯守"
	var base := "user://mouth-studio-%d" % Time.get_ticks_usec()
	var source := base.path_join("source")
	var output := base.path_join("output")
	DirAccess.make_dir_recursive_absolute(source)
	DirAccess.make_dir_recursive_absolute(output)
	_make_portrait(source)
	await _author(maker, source, output)
	for folder: String in [source, base.path_join("元の画像"), output.path_join("motion_parts"), output]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(base)
	editor.queue_free()
	await _settle()
	print("口の形の制作：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _author(maker: Maker, source: String, output: String) -> void:
	maker.add_part(source.path_join("face.png"))
	maker.draft.parts[0].name = "顔"
	maker.add_part(source.path_join("eyes.png"))
	var eyes := maker.part_id
	maker.draft.parts[1].name = "目"
	var has_expression := await _variant(maker, "表情", "驚き", source.path_join("alert.png"))
	_verify("表情の窓で目の画像を登録する", has_expression)
	maker.add_part(source.path_join("closed.png"))
	var mouth := maker.part_id
	maker.draft.parts[2].name = "口"
	var has_open := await _variant(maker, "口の形", "開く", source.path_join("open.png"))
	_verify("口の形を追加し、選んだ口パーツだけのPNGを登録する", has_open)
	if not has_open:
		return
	_verify("目の表情を保ったまま口だけが開く",
		_picture(maker, eyes) == "alert.png" and _picture(maker, mouth) == "open.png")
	_verify("2つ目の口を登録する", await _variant(maker, "口の形", "丸める", source.path_join("round.png")))
	_verify("口の形を次に切り替えても同じ目を使う",
		_picture(maker, eyes) == "alert.png" and _picture(maker, mouth) == "round.png")
	maker.undo()
	_verify("口の画像の登録だけを取り消して基本の口に戻す",
		_picture(maker, eyes) == "alert.png" and _picture(maker, mouth) == "closed.png")
	maker.redo()
	var picker := maker.find_child("MotionMouthPicker", true, false) as OptionButton
	_select_variant(picker, "")
	_verify("基本の口を選んでも表情の選択は保たれる", maker.expression_id == "驚き"
		and _picture(maker, eyes) == "alert.png" and _picture(maker, mouth) == "closed.png")
	_select_variant(picker, "開く")
	await _settle()
	var capture := OS.get_environment("VAHREN_MOUTH_STUDIO_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_verify("表情と口の形を実際の画面で確認", root.get_texture().get_image().save_png(capture) == OK)

	var path := output.path_join("motion.json")
	maker._save_to(path)
	var saved := Rig.load_file(path)
	if saved.is_empty():
		_verify("登録した口の形を保存できる", false)
		return
	var opened: String = saved.mouths["開く"][mouth]
	var rounded: String = saved.mouths["丸める"][mouth]
	_verify("動きと2枚の口の差分を相対パスに保存する",
		not opened.is_absolute_path() and not rounded.is_absolute_path() and FileAccess.file_exists(Rig.image_path(path, opened))
		and FileAccess.file_exists(Rig.image_path(path, rounded)) and saved.expressions["驚き"].has(eyes))
	var hidden := source.get_base_dir().path_join("元の画像")
	_verify("元のPNGを元の場所から読めない状態にする", DirAccess.rename_absolute(source, hidden) == OK
		and not FileAccess.file_exists(source.path_join("open.png")))
	maker._load_draft(path, false)
	_select_variant(maker._expression_picker, "驚き")
	_select_variant(maker._mouth_picker, "開く")
	var image_path: String = _asset(maker, mouth)
	_verify("開き直した文書が同梱した目と口を使う",
		_asset(maker, eyes) == Rig.image_path(path, saved.expressions["驚き"][eyes])
		and image_path == Rig.image_path(path, opened) and maker.part_texture(image_path) != null)
	maker.select_handle("part", mouth)
	maker._remove_selected()
	_verify("口パーツを削除しても口の差分に壊れた参照を残さない",
		not maker.draft.mouths["開く"].has(mouth) and not maker.draft.mouths["丸める"].has(mouth)
		and Rig.validate(maker.draft).is_empty())


# 追加の入力窓とPNGの選択窓を使う。
func _variant(maker: Maker, label: String, title: String, file: String) -> bool:
	if not _press_button(maker._toolbar, label + "を追加…"):
		return false
	for node: Node in maker.get_children():
		if node is ConfirmationDialog and node.title == label + "を追加":
			var field := node.get_child(node.get_child_count() - 1) as LineEdit
			if field == null:
				return false
			field.text = title
			node.get_ok_button().pressed.emit()
			break
	await _settle()
	if not _press_button(maker._inspector, label + "の PNG を選ぶ…"):
		return false
	for node: Node in maker.get_children():
		if node is FileDialog:
			node.hide()
			node.file_selected.emit(file)
			await _settle()
			return true
	return false


func _press_button(container: Control, label: String) -> bool:
	for node: Node in container.find_children("*", "Button", true, false):
		if node is Button and node.text == label:
			node.pressed.emit()
			return true
	return false


func _select_variant(picker: OptionButton, id: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return


func _asset(maker: Maker, id: String) -> String:
	for part: Dictionary in maker.current_pose().parts:
		if part.id == id:
			return part.image
	return ""


func _picture(maker: Maker, id: String) -> String:
	return _asset(maker, id).get_file()


# 目と口を独立して確認できる、自作の小さな灯守の絵。
func _make_portrait(folder: String) -> void:
	var face := _surface()
	for y in PORTRAIT_SIZE.y:
		for x in PORTRAIT_SIZE.x:
			var dist := Vector2((float(x) - 27.5) / 20.0, (float(y) - 28.0) / 22.0)
			if dist.length_squared() > 1.0:
				continue
			var swatch := Color("#f3ca8d") if x < 38 else Color("#cf8d6a")
			if dist.length_squared() > 0.88 or x < 13 or (x > 39 and y < 44) or y < 14 + floori(float(absi(x - 28)) / 4.0):
				swatch = Color("#203546") if x > 22 else Color("#355464")
			face.set_pixel(x, y, swatch)
	face.fill_rect(Rect2i(11, 15, 34, 3), Color("#2d6870"))
	face.fill_rect(Rect2i(18, 13, 11, 2), Color("#a6e5c4"))
	face.fill_rect(Rect2i(10, 46, 35, 4), Color("#186e67"))
	face.fill_rect(Rect2i(18, 49, 20, 3), Color("#dfad55"))
	face.fill_rect(Rect2i(13, 32, 4, 2), Color("#d68d76"))
	face.fill_rect(Rect2i(38, 32, 4, 2), Color("#d68d76"))
	face.save_png(folder.path_join("face.png"))
	_eyes(false).save_png(folder.path_join("eyes.png"))
	_eyes(true).save_png(folder.path_join("alert.png"))
	for filename: String in ["closed", "open", "round"]:
		var mouth := _surface()
		var box := Rect2i(23, 37, 10, 3) if filename == "closed" else (
			Rect2i(21, 35, 14, 9) if filename == "open" else Rect2i(24, 34, 8, 10))
		mouth.fill_rect(box, Color("#563234"))
		if filename != "closed":
			mouth.fill_rect(Rect2i(box.position + Vector2i(2, 1), Vector2i(box.size.x - 4, 2)), Color("#fce0aa"))
			mouth.fill_rect(Rect2i(box.position + Vector2i(2, box.size.y - 3), Vector2i(box.size.x - 4, 2)), Color("#d9706c"))
		mouth.save_png(folder.path_join(filename + ".png"))


func _surface() -> Image:
	return Image.create(PORTRAIT_SIZE.x, PORTRAIT_SIZE.y, false, Image.FORMAT_RGBA8)


func _eyes(alert: bool) -> Image:
	var image := _surface()
	for x in [18, 32]:
		var height := 8 if alert else 4
		image.fill_rect(Rect2i(x, 25, 7, height), Color("#faf4cc"))
		image.fill_rect(Rect2i(x + 3, 26, 3, height - 1), Color("#193147"))
		image.fill_rect(Rect2i(x - 1, 21 if alert else 23, 8, 2), Color("#5f4d47"))
	return image
