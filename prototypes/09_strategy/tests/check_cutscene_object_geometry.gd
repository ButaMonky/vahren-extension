# 舞台の縮小・カメラ・素材の支点を、それぞれ独立に計算した画面座標で確かめる。
extends SceneTree

const Geometry := preload("res://scripts/strategy/cutscene_object_geometry.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var art := "user://object-geometry-%d.png" % Time.get_ticks_usec()
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	_check(image.save_png(art) == OK, "8×8の試験絵を用意する")
	var view := Canvas.new()
	root.add_child(view)
	view.size = Vector2(960, 540)
	var actor := {"id": "actor", "kind": "portrait", "start": 0, "end": 3, "source": art,
			"properties": {"x": 1200.0, "y": 700.0, "scale": 3.0, "rotation": 90.0}}
	var wallpaper := {"id": "back", "kind": "background", "start": 0, "end": 3, "source": art,
			"pan_follow": 0.5, "properties": {"x": 20.0, "y": 30.0, "scale": 0.75}}
	var sheet := {"id": "sheet", "kind": "frame_clip", "start": 0, "end": 3,
			"properties": {"x": 1200, "y": 700, "scale": 1.0},
			"frame_clip": {"images": [{"source": art}], "frames": 2, "fps": 1, "foot": [1, 7]}}
	var caption := {"id": "words", "kind": "text", "start": 0, "end": 3, "speaker": "ミオ",
			"properties": {"text": "演出の灯", "x": 150, "y": 280}}
	var rig := {"id": "rig", "kind": "portrait", "start": 0, "end": 3,
			"source": "res://library/共通/motions/workshop_spearman/motion.json"}
	var hidden := actor.duplicate(true)
	hidden.id = "hidden"
	var locked := actor.duplicate(true)
	locked.id = "locked"
	locked.locked = true
	var faded := actor.duplicate(true)
	faded.id = "faded"
	faded.properties.opacity = 0.0
	var camera := {"id": "cam", "kind": "camera", "start": 0, "end": 3,
			"properties": {"x": 1000, "y": 600, "zoom": 2.0}}
	var shot := {"layer_order": "free", "duration": 3.0,
			"tracks": [caption, actor, wallpaper, sheet, rig, camera, hidden, locked, faded]}
	view.present(shot)
	view.set_preview_tracks({"hidden": true}, {}, "")
	view.seek(1.1)
	var items := Geometry.items(view, shot)
	var ids := items.map(func(item: Dictionary): return item.id)
	if _check(ids == ["words", "actor", "back", "sheet", "rig"], "描画順を保ち、非表示・ロック・完全透明を除く"):
		var png := items[1]
		_check(png.position == Vector2(1200, 700) and png.anchor.is_equal_approx(Vector2(680, 370)),
				"注目点と倍率、下見の縮小を通した立ち絵の支点")
		_check(png.quad[0].is_equal_approx(Vector2(692, 358)) and png.quad[2].is_equal_approx(Vector2(668, 382)),
				"絵の中央基準（AviUtl2 の画像ファイル）の8×8画像を３倍・90度回転した二つの対角")
		_check(png.texture.get_size() == Vector2(8, 8) and png.source_rect == Rect2(0, 0, 8, 8),
				"透明な画素を調べるための元画像と範囲")
		var back := items[2]
		_check(back.quad[0].is_equal_approx(Vector2(-480, -270)) and
				back.quad[2].is_equal_approx(Vector2(960, 540)) and back.get("rotation") == 0.0
				and back.get("scale") == 0.75,
				"追従半分の背景は画像寸法でなく舞台寸法を使う")
		var tile := items[3]
		_check(tile.source_rect == Rect2(4, 0, 4, 8) and tile.quad[0].is_equal_approx(Vector2(679, 363)),
				"コマ送りは現在の列と作者が指定した足元を使う")
		var text := items[0]
		_check(text.anchor == Vector2(75, 140) and text.quad[0].y < 112.5 and text.quad[2].y > 140 and
				text.get("scale") == 1.0 and text.get("rotation") == 0.0, "カメラを動かしても字幕の話者と本文を囲む")
		# #1563 O3：標準描画の拡大率・回転は、背景・テキストでも操作枠のアンカーで扱う。
		_check(back.pivot.is_equal_approx(Vector2(-480, -270).lerp(Vector2(960, 540), 0.5))
				and text.pivot == text.anchor and png.pivot.is_equal_approx(png.anchor),
				"中心点は背景で絵の中央、字幕と立ち絵で x・y の点")
		_check(items[4].quad.size() == 4 and Vector2(items[4].quad[2]).distance_to(items[4].quad[0]) > 12.0,
				"骨と画像の現在の姿勢を囲む")
	view.seek(3.0)
	view.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(art))
	print("演出の操作枠の座標　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("NG " + title)
	return ok
