# 「物を作る」の見た目の場面（定義の look。決まりは res://scripts/object_look.gd）。
#   「カットエディターで見た目を作る…」で、物の絵を置いた場面をカットエディター（演出の編集画面そのもの）で開く。
#   図形・テキスト・画像のレイヤー、フィルタ効果、合成モード（通常・加算・乗算など）はカットエディターと同じに使える。
#   「保存して絵にする」で場面を描き、加算のレイヤーだけを光の絵（glow）、それ以外を物の絵（image）に焼く。
#   「動きのコマ数」を 2 以上にすると、場面の長さを等分した時刻ごとに描き、物の動き（台帳の anims）と光の絵の動きにする。
#   カットエディターの部品（cutscene_editor.gd・cutscene_frame_render.gd）は呼ぶだけで、中身には手を入れない。
extends RefCounted

const Look := preload("res://scripts/object_look.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Render := preload("res://scripts/strategy/cutscene_frame_render.gd")
const Library := preload("res://scripts/library.gd")
const Manage := preload("res://scripts/editor/object_maker_library.gd")
const MapAnimClip := preload("res://scripts/map_anim_clip.gd")
const MAX_FRAMES := 32

var maker
var window: Window
var board
var _base_path := ""      # 開いている場面の元の絵（絶対パス）
var _base_size := Vector2i.ZERO
var _base_foot := Vector2.ZERO
var _status: Label
var frames_box: SpinBox


func _init(p_maker) -> void:
	maker = p_maker


func folder() -> String:
	return maker.root.path_join(maker.world)


func build(form: VBoxContainer) -> void:
	form.add_child(maker._heading("見た目の場面（カットエディター）"))
	form.add_child(maker.editor.make_note("物の絵をカットエディターの場面に置き、図形・文字・画像のレイヤー、フィルタ効果、合成モードを重ねて見た目を作ります。加算のレイヤーは、戦闘で周りの地面や兵も照らす光になります。保存のときに絵にするので、戦闘の重さは変わりません。"))
	var look := Look.look_of(maker.draft)
	var row := HBoxContainer.new()
	var open_button := Button.new()
	open_button.name = "ObjectMakerLookOpen"
	open_button.text = "カットエディターで見た目を直す…" if not look.is_empty() else "カットエディターで見た目を作る…"
	open_button.disabled = maker.draft.has("block") or bool(maker.draft.get("decal", false)) or maker.selected_id == ""
	open_button.pressed.connect(func() -> void: open())
	row.add_child(open_button)
	if not look.is_empty():
		var drop := Button.new()
		drop.name = "ObjectMakerLookRemove"
		drop.text = "場面を外す（元の絵に戻す）"
		drop.pressed.connect(func() -> void: remove())
		row.add_child(drop)
	form.add_child(row)
	if not look.is_empty() and String(look.get("glow", "")) != "":
		var when := OptionButton.new()
		when.name = "ObjectMakerLookGlowWhen"
		when.add_item("加算のレイヤー：いつも出す")
		when.add_item("加算のレイヤー：暗いときだけ（明かりと同じく暗さで強く）")
		when.select(1 if look.glow_when == "dark" else 0)
		when.item_selected.connect(func(i: int) -> void: set_glow_when("dark" if i == 1 else "always"))
		form.add_child(when)


func set_glow_when(value: String) -> void:
	var look: Dictionary = (maker.draft.get("look", {}) as Dictionary).duplicate()
	if look.is_empty(): return
	look["glow_when"] = value
	maker._put("look", look)


# 元の絵（場面に置く絵）：場面があればその元の絵、無ければ今の絵（アトラスの物は絵のファイルに書き出す）
func base_image() -> Array:
	var look := Look.look_of(maker.draft)
	if not look.is_empty():
		var p := Look.resolve(folder(), String(look.get("base", "")))
		var img := Image.load_from_file(p) if FileAccess.file_exists(p) else null
		var f: Array = look.get("base_foot", maker.draft.get("foot", [0, 0]))
		return [img, p, Vector2(float(f[0]), float(f[1]))]
	var tex: Texture2D = maker.preview_texture()
	if tex == null: return [null, "", Vector2.ZERO]
	var img: Image = tex.get_image()
	var path := String(maker.draft.get("image", ""))
	if path == "" or not FileAccess.file_exists(Look.resolve(folder(), path)):
		DirAccess.make_dir_recursive_absolute(folder().path_join("objects"))
		path = folder().path_join("objects").path_join(maker.selected_id + "_base.png")
		img.save_png(path)
	else:
		path = Look.resolve(folder(), path)
	var f: Array = maker.draft.get("foot", [0, 0])
	return [img, path, Vector2(float(f[0]), float(f[1]))]


func _scene() -> Dictionary:
	var look := Look.look_of(maker.draft)
	if not look.is_empty():
		var p := Look.resolve(folder(), String(look.scene))
		if FileAccess.file_exists(p):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if data is Dictionary: return data
	return Look.new_scene(_base_size, _base_path)


# 場面をカットエディターで開く
func open() -> bool:
	var base := base_image()
	if base[0] == null:
		maker._message.text = "元の絵がありません"
		return false
	_base_path = base[1]
	_base_size = (base[0] as Image).get_size()
	_base_foot = base[2]
	var scene := _scene()
	Look.point_base(scene, _base_path)
	if window == null or not is_instance_valid(window):
		window = Window.new()
		window.name = "ObjectLookWindow"
		window.title = "物の見た目の場面（カットエディター）"
		window.size = Vector2i(1500, 860)
		window.close_requested.connect(func() -> void: close())
		var box := VBoxContainer.new()
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		window.add_child(box)
		var bar := HBoxContainer.new()
		var save := Button.new()
		save.name = "ObjectLookSave"
		save.text = "保存して絵にする"
		save.pressed.connect(func() -> void: await bake())
		bar.add_child(save)
		var shut := Button.new()
		shut.name = "ObjectLookClose"
		shut.text = "閉じる（保存しない）"
		shut.pressed.connect(func() -> void: close())
		bar.add_child(shut)
		var frames_label := Label.new()
		frames_label.text = "動きのコマ数（0 で止まった絵）"
		bar.add_child(frames_label)
		frames_box = SpinBox.new()
		frames_box.name = "ObjectLookFrames"
		frames_box.min_value = 0
		frames_box.max_value = MAX_FRAMES
		frames_box.tooltip_text = "2 以上にすると、場面の長さをこの数に分けた時刻ごとに描いて、物の動き（繰り返し）にします"
		bar.add_child(frames_box)
		_status = Label.new()
		_status.text = "加算（合成モード）にしたレイヤーは、戦闘で周りも照らす光になります。"
		bar.add_child(_status)
		box.add_child(bar)
		board = Board.new()
		board.name = "ObjectLookBoard"
		board.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(board)
		maker.add_child(window)
	board.edit_shot(scene)
	frames_box.set_value_no_signal(int(Look.look_of(maker.draft).get("frames", 0)))
	window.popup_centered()
	return true


func close() -> void:
	if window != null and is_instance_valid(window): window.queue_free()
	window = null
	board = null


# 場面を描いて、物の絵と光の絵にする。戻り値は保存できたか
func bake() -> bool:
	if board == null: return false
	var scene: Dictionary = board.shot
	var glow_ids := Look.glow_tracks(scene)
	var hide_glow := {}
	for id in glow_ids: hide_glow[id] = true
	var only_glow := {}
	for t: Variant in scene.get("tracks", []):
		if t is Dictionary and not String(t.get("id", "")) in glow_ids: only_glow[String(t.id)] = true
	var count := int(frames_box.value) if frames_box != null else 0
	if count < 2: count = 1
	var duration := maxf(0.01, float(scene.get("duration", 1.0)))
	var bodies: Array[Image] = []
	var glows: Array[Image] = []
	var r := Render.new()
	r.open(board, true)
	for i in count:
		var at := duration * float(i) / float(count)
		r._canvas.set_preview_tracks(hide_glow, {}, "")
		bodies.append(await r.frame(at))
		if not glow_ids.is_empty():
			r._canvas.set_preview_tracks(only_glow, {}, "")
			glows.append(await r.frame(at))
	r.close()
	var body: Image = bodies[0] if not bodies.is_empty() else null
	var glow: Image = glows[0] if not glows.is_empty() else null
	if body == null or bodies.has(null) or glows.has(null):
		if _status: _status.text = "絵にできませんでした"
		return false
	var dir := folder().path_join("objects")
	DirAccess.make_dir_recursive_absolute(dir)
	var id: String = maker.selected_id
	var scene_path := dir.path_join(id + "_look.json")
	var stored := scene.duplicate(true)
	Look.point_base(stored, _relative(_base_path))
	var f := FileAccess.open(scene_path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(stored, "\t"))
	f.close()
	var image_path := dir.path_join(id + "_look.png")
	body.save_png(image_path)
	var look := {"scene": _relative(scene_path), "base": _relative(_base_path), "base_foot": [_base_foot.x, _base_foot.y],
		"glow_when": String(Look.look_of(maker.draft).get("glow_when", "always"))}
	var any_glow := glows.any(func(g: Image) -> bool: return g.get_used_rect().has_area())
	if glow != null and any_glow:
		var glow_path := dir.path_join(id + "_glow.png")
		glow.save_png(glow_path)
		look["glow"] = _relative(glow_path)
	var foot := Look.baked_foot(scene, _base_size, _base_foot)
	var anim_id := id + "_look"
	if count >= 2:
		# 動き：物の絵は台帳の anims に、光の絵は look.glow_frames に、同じ速さで並べる
		var fps := float(count) / duration
		var seq: Array = []
		var adir: String = maker.root.path_join(maker.world).path_join("anims").path_join(anim_id)
		DirAccess.make_dir_recursive_absolute(adir)
		for i in count:
			var p: String = adir.path_join("%03d.png" % (i + 1))
			bodies[i].save_png(p)
			seq.append(_relative(p))
		var err := _register_anim(anim_id, {"name": "%s の見た目の場面" % String(maker.draft.get("name", id)), "sequence": seq, "fps": clampf(fps, 1.0, 60.0), "foot": [int(round(foot.x)), int(round(foot.y))]})
		if err != "":
			if _status: _status.text = err
			return false
		look["frames"] = count
		look["fps"] = clampf(fps, 1.0, 60.0)
		if any_glow:
			var gseq: Array = []
			var gdir := dir.path_join(id + "_glow")
			DirAccess.make_dir_recursive_absolute(gdir)
			for i in count:
				var p := gdir.path_join("%03d.png" % (i + 1))
				glows[i].save_png(p)
				gseq.append(_relative(p))
			look["glow_frames"] = gseq
		var old := String(maker.draft.get("anim", ""))
		if old != "" and old != anim_id: look["base_anim"] = old   # 場面を外したときに戻す
		elif Look.look_of(maker.draft).has("base_anim"): look["base_anim"] = Look.look_of(maker.draft).base_anim
		maker.draft["anim"] = anim_id
	elif String(maker.draft.get("anim", "")) == anim_id:
		maker.draft.erase("anim")   # 前に動きにしていた場面を、止まった絵に戻した
	maker.draft.erase("atlas")
	maker.draft["image"] = image_path
	maker.draft["foot"] = [int(round(foot.x)), int(round(foot.y))]
	maker.draft["look"] = look
	maker._loaded_path = ""
	maker._changed("look")
	maker._show_record()
	if _status: _status.text = "絵にしました（%d×%d%s）。物を作る画面で「この世界に保存」してください" % [body.get_width(), body.get_height(), "・光の絵あり" if look.has("glow") else ""]
	return true


# 場面を外す：元の絵と足元に戻す（場面のファイルは残す）
func remove() -> void:
	var look := Look.look_of(maker.draft)
	if look.is_empty(): return
	maker.draft["image"] = Look.resolve(folder(), String(look.base))
	var f: Array = look.get("base_foot", maker.draft.get("foot", [0, 0]))
	maker.draft["foot"] = [int(f[0]), int(f[1])]
	if String(maker.draft.get("anim", "")) == maker.selected_id + "_look":
		if look.has("base_anim"): maker.draft["anim"] = look.base_anim
		else: maker.draft.erase("anim")
	maker.draft.erase("look")
	maker._loaded_path = ""
	maker._changed("look")
	maker._show_record()


# 台帳の anims に動きを書く（物を作るのシートを分ける道具と同じ書き方）
func _register_anim(anim_id: String, rec: Dictionary) -> String:
	var lib_path: String = folder().path_join("library.json")
	var lib := Library.load_world(maker.world, maker.root)
	if lib.is_empty(): lib = {"format": "vahren-library", "version": 1, "world": maker.world, "objects": {}, "anims": {}}
	if not lib.get("anims") is Dictionary: lib["anims"] = {}
	lib.anims[anim_id] = rec
	Manage.backup(lib_path, maker.world)
	var text := JSON.stringify(lib, "	", false) + "\n"
	var ok: bool = maker.editor.files.write_text(lib_path, text) if maker.editor.get("files") != null else maker._write_plain(lib_path, text)
	if not ok: return "台帳を保存できません：" + lib_path
	MapAnimClip.invalidate()
	maker._library = Library.load_world(maker.world, maker.root)
	maker._clip_ids = maker._frame_sources()
	return ""


func _relative(path: String) -> String:
	var base := folder() + "/"
	return path.substr(base.length()) if path.begins_with(base) else path
