# 口の PNG が足りないときの代替画像を、各素材の支点の実画素で確かめる。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const BASE := Color("#ee7b3b")
const FAR := Color("#b662ea")
const FACE := Color("#37a0ff")
const MOUTH := Color("#39e8a8")
const SCALE := 6.0

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := "user://mouth-fallback-pivot-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var assets := [["near.png", Vector2i(20, 12), BASE], ["far.png", Vector2i(32, 18), FAR],
		["face.png", Vector2i(6, 6), FACE], ["mouth.png", Vector2i(6, 6), MOUTH]]
	for art: Array in assets:
		var png := Image.create_empty(48, 36, false, Image.FORMAT_RGBA8)
		png.fill_rect(Rect2i(art[1] + Vector2i(1, 1), Vector2i(4, 4)), art[2])
		png.save_png(folder.path_join(art[0]))
	var part := {"id":"face", "bone":"root", "image":"near.png", "image_far":"far.png",
		"pivot":[6, 6], "pivot_near":[20, 12], "pivot_far":[32, 18]}
	part.mesh_topology = Rig.topology_from_part(part)
	var rig := {"format":Rig.FORMAT, "version":Rig.VERSION, "name":"向きで元の絵が異なる顔",
		"bones":[{"id":"root"}], "parts":[part], "clips":{},
		"expressions":{"bright":{"face":"face.png"}},
		"mouths":{"open":{"face":"mouth.png"}, "lost":{"face":"missing.png"}}}
	var path := folder.path_join("actor.json")
	var save_error := Rig.save_file(path, rig)
	var saved := Rig.load_file(path)
	_check(save_error == OK and not saved.is_empty() and float(saved.parts[0].pivot_far[0]) == 32.0
		and float(saved.parts[0].pivot_far[1]) == 18.0 and saved.mouths.lost.face == "missing.png",
		"向き別に支点のある立ち絵と、欠けた口の参照を読み込む")
	var old_path := folder.path_join("old.json")
	var old := rig.duplicate(true)
	old.parts[0].erase("pivot_near")
	old.parts[0].erase("pivot_far")
	_check(Rig.save_file(old_path, old) == OK and not Rig.load_file(old_path).is_empty(),
		"向きごとの支点を省いた以前の文書も読み直せる")
	if DisplayServer.get_name() != "headless":
		await _render(path, old_path)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("口の代替画像　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _render(path: String, old_path: String) -> void:
	var tracks := [
		_portrait(path, "near", Vector2(220, 260), "near"),
		_portrait(path, "far", Vector2(540, 260), "far"),
		_portrait(path, "expression", Vector2(860, 260), "near", "bright"),
		_portrait(path, "valid_mouth", Vector2(1180, 260), "far", "bright", "open"),
		_portrait(old_path, "legacy", Vector2(1500, 260), "near"),
	]
	tracks[1].frame = {"mode":"inside", "x":520, "y":240, "width":200, "height":160}
	var shot := {"duration":2.0, "tracks":tracks}
	_check(Cuts.validate(shot).is_empty(), "口のキーと、奥向きの任意メッシュ用の枠を作る")
	var view := Canvas.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.present(shot)
	var before := await _snapshot()
	var near := Vector2(238, 278)
	var far := Vector2(558, 278)
	var face := Vector2(878, 278)
	var mouth := Vector2(1198, 278)
	var legacy := Vector2(1602, 314)
	_check(_matches(before, near, BASE) and _matches(before, far, FAR),
		"口のキーより前は手前・奥のPNGが向きごとの支点に描かれる")
	view.seek(0.75)
	var after := await _snapshot()
	var capture := OS.get_environment("VAHREN_MOUTH_FALLBACK_CAPTURE")
	if not capture.is_empty():
		after.save_png(capture)
	_check(_matches(after, near, BASE) and _pixel(after, near) == _pixel(before, near),
		"口の PNG が欠けた手前は差し替え後の同じ支点から描く")
	_check(_matches(after, far, FAR) and _pixel(after, far) == _pixel(before, far),
		"口の PNG が欠けた奥は枠付き任意メッシュでも同じ支点から描く")
	_check(_matches(after, face, FACE) and _pixel(after, face) == _pixel(before, face),
		"表情が指定されている場合は表情画像を共通支点から描く")
	_check(_matches(after, mouth, MOUTH) and _matches(before, mouth, FACE)
		and _matches(after, legacy, BASE), "口のPNGがあれば従来の支点で切り替え、旧文書も同じ位置に描く")
	view.seek(0.25)
	var rewind := await _snapshot()
	_check(_pixel(rewind, near) == _pixel(before, near) and _pixel(rewind, far) == _pixel(before, far)
		and _pixel(rewind, mouth) == _pixel(before, mouth), "巻き戻すと口のキー前の画素へ戻る")
	view.free()


func _portrait(path: String, id: String, at: Vector2, side: String, expression := "", cue := "lost") -> Dictionary:
	return {"id":id, "kind":"portrait", "source":path, "start":0.0, "end":2.0,
		"properties":{"x":at.x, "y":at.y, "scale":SCALE, "facing":side, "expression":expression},
		"keys":{"mouth":[[0.5, cue]]}}


func _snapshot() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _pixel(image: Image, position: Vector2) -> Color:
	var scale := Vector2(image.get_size()) / Canvas.FRAME
	return image.get_pixelv(Vector2i(position * scale))


func _matches(image: Image, position: Vector2, expected: Color) -> bool:
	var actual := _pixel(image, position)
	return Vector3(actual.r - expected.r, actual.g - expected.g, actual.b - expected.b).length() < 0.1


func _check(condition: bool, message: String) -> void:
	if condition:
		_ok += 1
		print("OK  ", message)
	else:
		_ng += 1
		print("NG  ", message)
