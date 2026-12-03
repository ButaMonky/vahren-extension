# 手前・奥の待機と槍突きを画面から透過シートにし、既存のコマ送りで読み直す。
extends "res://tests/check_motion_maker.gd"

const Atlas := preload("res://scripts/editor/motion_sprite_atlas.gd")
const Library := preload("res://scripts/library.gd")
const Clip := preload("res://scripts/map_anim_clip.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	var opener := maker.find_child("MotionAtlasOpen", true, false) as Button
	_verify("モーション編集画面からシート書き出しを開ける", opener != null)
	if opener == null:
		quit(1)
		return
	var prefix := "atlas_%d" % Time.get_ticks_usec()
	var outside := "user://" + prefix
	DirAccess.make_dir_absolute(outside)
	_verify("別の世界にある同名の既存アニメを保護する", not DirAccess.dir_exists_absolute(Library.ROOT.path_join("boulder"))
		and Atlas.destination_error(Library.ROOT, "boulder").contains("同じ名前のアニメーション"))
	var before: Dictionary = maker.draft.duplicate(true)
	var checked := {}
	for motion: String in ["idle", "spear"]:
		maker._select_clip(motion)
		for side: String in ["near", "far"]:
			maker._change_facing(side)
			opener.pressed.emit()
			var dialog := maker.get_node("MotionAtlasDialog")
			var fps := dialog.find_child("MotionAtlasFps", true, false) as SpinBox
			fps.value = 5
			var frame := dialog.find_child("MotionAtlasFrame", true, false) as SpinBox
			frame.value = 2
			var id := "%s_%s_%s" % [prefix, motion, side]
			var field := dialog.find_child("MotionAtlasName", true, false) as LineEdit
			field.text = id
			await _settle()
			while dialog._drawing:
				await process_frame
			var preview := dialog.find_child("MotionAtlasPreview", true, false)
			var preview_image: Image = preview.texture.get_image() if preview.texture != null else null
			_verify("コマの下見に絵と足元がある " + id, preview_image != null and preview.foot == Vector2(dialog._plan.foot))
			if motion == "spear" and side == "far":
				_verify("下見と設定が小さな窓に収まる", dialog.size.y <= 500)
				await _capture(dialog)
			var error := ""
			if motion == "idle" and side == "near":
				var button := dialog.find_child("MotionAtlasWrite", true, false) as Button
				button.pressed.emit()
				var picker := dialog.find_children("*", "FileDialog", false, false)[0] as FileDialog
				picker.dir_selected.emit(ProjectSettings.globalize_path(Library.ROOT))
				while dialog._exporting:
					await process_frame
				var label := dialog.find_child("MotionAtlasResult", true, false) as Label
				_verify("保存ボタンのフォルダー選択から実際に書き出す", label.text.begins_with("書き出しました"))
			else:
				error = await dialog.export_to(Library.ROOT)
			_verify("PNGと素材目録を書き出す " + id, error.is_empty())
			Clip.invalidate()
			var read := Clip.get_clip(id)
			if read.is_empty():
				_verify("既存のコマ送りで読み直す " + id, false)
				dialog.hide()
				_remove_pack(Library.ROOT, id)
				await process_frame
				continue
			var count := 6 if motion == "idle" else 4
			_verify("コマ順と下見の画素が一致 " + id, read.frames.size() == count and preview_image != null
				and read.images[1].get_data() == preview_image.get_data()
				and Clip.frame_at(read, 0.21, false) == 1)
			var info := Library.load_world(id).anims[id] as Dictionary
			var cell: Image = read.images[0]
			var box: Array = info.frame_rects[-1]
			var stored := Rect2i(int(box[0]), int(box[1]), int(box[2]), int(box[3]))
			var expected := Rect2i(Vector2i(cell.get_width() * (count - 1), 0), cell.get_size())
			_verify("透明な余白とフレーム矩形、共通の足元を保つ " + id,
				cell.get_pixel(0, 0).a == 0.0 and cell.get_used_rect().has_area()
				and stored == expected
				and read.foot == Vector2(dialog._plan.foot) and read.foot.x >= 4.0 and read.foot.y >= 4.0)
			checked[motion + side] = cell.get_data().hex_encode().sha256_text()
			if motion == "spear" and side == "far":
				_verify("途中までの最後のコマは0.18秒", is_equal_approx(read.times[-1], 0.18)
					and Clip.frame_at(read, 0.779, false) == 3)
				var repeated: String = await dialog.export_to(outside)
				var transferred := Library.load_anim(id, outside)
				_verify("別の親フォルダーに書き出しても同じPNGと設定を読める", repeated.is_empty()
					and not transferred.is_empty() and transferred.frame_rects == info.frame_rects
					and transferred.foot == info.foot and FileAccess.get_file_as_bytes(outside.path_join(id).path_join(id + ".png"))
					== FileAccess.get_file_as_bytes(Library.ROOT.path_join(id).path_join(id + ".png")))
				var original := FileAccess.get_file_as_bytes(outside.path_join(id).path_join(id + ".png"))
				var duplicate: String = await dialog.export_to(outside)
				_verify("同じ名前への保存を拒み、既存のPNGを保つ", not duplicate.is_empty() and not original.is_empty()
					and original == FileAccess.get_file_as_bytes(outside.path_join(id).path_join(id + ".png")))
				_remove_pack(outside, id)
			dialog.hide()
			_remove_pack(Library.ROOT, id)
			await process_frame
	_verify("待機・槍突きの双方で手前と奥の絵が異なる", checked.size() == 4
		and checked.idlenear != checked.idlefar and checked.spearnear != checked.spearfar)
	_verify("書き出し後も編集中の文書を保つ", maker.draft == before)
	await _semi_transparent(maker, outside)
	DirAccess.remove_absolute(outside)
	Clip.invalidate()
	editor.queue_free()
	await _settle()
	print("モーションのシート書き出し　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 半透明の画像はPNGに戻しても色と透明度を保つ。
func _semi_transparent(maker: Maker, folder: String) -> void:
	var path := folder.path_join("semi.png")
	var source := Image.create(6, 4, false, Image.FORMAT_RGBA8)
	source.fill(Color(0.8, 0.4, 0.2, 0.5))
	source.save_png(path)
	maker._new_draft()
	maker.add_part(path)
	var plan := Atlas.prepare(maker.draft, maker.document_path, "idle", "near", 1, 2)
	if _verify_ok(not plan.has("error"), "半透明の画像を足元付きで準備する"):
		var frames := await Atlas.render(maker, plan, 0, 1)
		if _verify_ok(Atlas.save_library(folder, "semi_clip", plan, frames).is_empty(), "半透明のコマをPNGに保存する"):
			var file := folder.path_join("semi_clip/semi_clip.png")
			var reread := Image.load_from_file(file)
			var color := reread.get_pixelv(reread.get_used_rect().get_center()) if reread != null else Color.TRANSPARENT
			_verify("PNGを再読込しても元の色と透明度を保つ（実際 %s）" % color, absf(color.r - 0.8) < 0.02
				and absf(color.g - 0.4) < 0.02 and absf(color.a - 0.5) < 0.02)
			_remove_pack(folder, "semi_clip")
	DirAccess.remove_absolute(path)


# 確認結果を記録してから後続処理を行えるようにする。
func _verify_ok(value: bool, caption: String) -> bool:
	_verify(caption, value)
	return value


# 試験が作った一組のファイルを片付ける。
func _remove_pack(parent: String, id: String) -> void:
	var pack := parent.path_join(id)
	DirAccess.remove_absolute(pack.path_join(id + ".png"))
	DirAccess.remove_absolute(pack.path_join("library.json"))
	DirAccess.remove_absolute(pack)


# 指定されたときだけ、足元と余白が見える画面を一枚保存する。
func _capture(dialog: Window) -> void:
	var path := OS.get_environment("VAHREN_ATLAS_CAPTURE")
	if not path.is_empty():
		await RenderingServer.frame_post_draw
		_verify("書き出しの下見を画像に記録する", dialog.get_texture().get_image().save_png(path) == OK)
