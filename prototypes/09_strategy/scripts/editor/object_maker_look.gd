# 「物を作る」の見た目の場面（定義の look。決まりは res://scripts/object_look.gd）。
#   「カットエディターで見た目を作る…」で、物の絵を置いた場面をカットエディター（演出の編集画面そのもの）で開く。
#   図形・テキスト・画像のレイヤー、フィルタ効果、合成モード（通常・加算・乗算など）はカットエディターと同じに使える。
#   「保存して絵にする」で場面を描き、加算のレイヤーだけを光の絵（glow）、それ以外を物の絵（image）に焼く。
#   「動きのコマ数」を 2 以上にすると、場面の長さを等分した時刻ごとに描き、物の動き（台帳の anims）と光の絵の動きにする。
#   「どの姿」で向き（1〜3）・状態（壊れかけ・燃える・壊れた・燃え尽きた・足せる状態）を選ぶと、その姿の場面を作り、
#   今までの向きの絵（dirs）・状態の絵（states）に焼く（定義の look_variants）。動きのコマ数を 2 以上にすると、
#   その向き・状態の動き（dirs[k].anim・states[st].anim）と、その姿の光の絵のコマにする。
#   カットエディターの部品（cutscene_editor.gd・cutscene_frame_render.gd）は呼ぶだけで、中身には手を入れない。
extends RefCounted

const Look := preload("res://scripts/object_look.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Render := preload("res://scripts/strategy/cutscene_frame_render.gd")
const Library := preload("res://scripts/library.gd")
const Manage := preload("res://scripts/editor/object_maker_library.gd")
const MapAnimClip := preload("res://scripts/map_anim_clip.gd")
const MAX_FRAMES := 32
const ObjectStates := preload("res://scripts/object_states.gd")

var maker
var window: Window
var board
var _base_path := ""      # 開いている場面の元の絵（絶対パス）
var _base_size := Vector2i.ZERO
var _base_foot := Vector2.ZERO
var _status: Label
var frames_box: SpinBox
var variant := "normal"   # 作る姿："normal"（ふだん）・"dir:1"〜"dir:3"・"state:<状態>"


func _init(p_maker) -> void:
	maker = p_maker


func folder() -> String:
	return maker.root.path_join(maker.world)


func build(form: VBoxContainer) -> void:
	form.add_child(maker._heading("見た目の場面（カットエディター）"))
	form.add_child(maker.editor.make_note("物の絵をカットエディターの場面に置き、図形・文字・画像のレイヤー、フィルタ効果、合成モードを重ねて見た目を作ります。加算のレイヤーは、戦闘で周りの地面や兵も照らす光になります。保存のときに絵にするので、戦闘の重さは変わりません。"))
	var keys := variants()
	if not variant in keys: variant = "normal"
	if keys.size() > 1:
		var pick := OptionButton.new()
		pick.name = "ObjectMakerLookVariant"
		for k in keys:
			pick.add_item(variant_name(k) + ("（場面あり）" if not Look.variant_of(maker.draft, k).is_empty() else ""))
			pick.set_item_metadata(pick.item_count - 1, k)
		pick.select(keys.find(variant))
		pick.item_selected.connect(func(i: int) -> void:
			variant = String(pick.get_item_metadata(i))
			maker._show_record())
		form.add_child(pick)
	var look := current_look()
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


# 作れる姿の一覧：ふだん、向き（向きごとの絵を使う物）、状態（体力のある物・足せる状態）
func variants() -> Array:
	var out: Array = ["normal"]
	if bool(maker.draft.get("directional", false)):
		for d in [1, 2, 3]: out.append("dir:%d" % d)
	if int(maker.draft.get("hp", 0)) > 0:
		for st in ["damaged", "burning", "broken", "burnt"]:
			if st in ["burning", "burnt"] and not bool(maker.draft.get("burnable", false)): continue
			out.append("state:" + st)
	for c: Dictionary in ObjectStates.custom_states(maker.draft): out.append("state:" + String(c.id))
	return out


func variant_name(key: String) -> String:
	if key == "normal": return "ふだんの姿"
	if key.begins_with("dir:"): return "向き %s の姿" % key.substr(4)
	return "%sの姿" % ObjectStates.name_of(maker.draft, key.substr(6))


func current_look() -> Dictionary:
	return Look.variant_of(maker.draft, variant)


# 向き・状態の場面を下書きに書く（空なら消す）
func _put_variant(key: String, value: Dictionary) -> void:
	var all: Dictionary = (maker.draft.get("look_variants", {}) as Dictionary).duplicate(true) if maker.draft.get("look_variants") is Dictionary else {}
	if value.is_empty(): all.erase(key)
	else: all[key] = value
	if all.is_empty(): maker.draft.erase("look_variants")
	else: maker.draft["look_variants"] = all


func set_glow_when(value: String) -> void:
	var look: Dictionary = current_look()
	if look.is_empty(): return
	look["glow_when"] = value
	if variant == "normal":
		maker._put("look", look)
	else:
		_put_variant(variant, look)
		maker._changed("look_variants")


# その姿の今の絵 [Image, 足元]：向きの絵・状態の絵（無ければ下見と同じ自動の絵）・ふだんの元の絵
func _variant_art() -> Array:
	if variant.begins_with("dir:"):
		var e := ObjectStates.dir_extra(maker.draft, int(variant.substr(4)))
		if e.has("image"):
			var p := Look.resolve(folder(), String(e.image))
			if FileAccess.file_exists(p):
				var f: Array = e.get("foot", maker.draft.get("foot", [0, 0]))
				return [Image.load_from_file(p), Vector2(float(f[0]), float(f[1])), p]
		return []
	var st := variant.substr(6)
	var v: Dictionary = maker.state_view(st)
	if v.texture == null: return []
	var e2 := ObjectStates.extra(maker.draft, st)
	var path := Look.resolve(folder(), String(e2.get("image", ""))) if e2.has("image") else ""
	return [(v.texture as Texture2D).get_image(), v.foot, path]


# 元の絵（場面に置く絵）：場面があればその元の絵、無ければ今の絵（アトラスの物は絵のファイルに書き出す）
func base_image() -> Array:
	var look := current_look()
	if variant != "normal" and look.is_empty():
		var art := _variant_art()
		if art.is_empty() or art[0] == null:
			# 向きの絵が無い：ふだんの元の絵から始める
			var saved := variant
			variant = "normal"
			var normal := base_image()
			variant = saved
			return normal
		var path: String = art[2]
		if path == "" or not FileAccess.file_exists(path):
			DirAccess.make_dir_recursive_absolute(folder().path_join("objects"))
			path = folder().path_join("objects").path_join("%s_%s_base.png" % [maker.selected_id, _slug()])
			(art[0] as Image).save_png(path)
		return [art[0], path, art[1]]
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
	var look := current_look()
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
	window.title = "物の見た目の場面（カットエディター）：" + variant_name(variant)
	frames_box.set_value_no_signal(int(current_look().get("frames", 0)))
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
	var stem := id if variant == "normal" else "%s_%s" % [id, _slug()]
	var scene_path := dir.path_join(stem + "_look.json")
	var stored := scene.duplicate(true)
	Look.point_base(stored, _relative(_base_path))
	var f := FileAccess.open(scene_path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(stored, "\t"))
	f.close()
	var image_path := dir.path_join(stem + "_look.png")
	body.save_png(image_path)
	var look := {"scene": _relative(scene_path), "base": _relative(_base_path), "base_foot": [_base_foot.x, _base_foot.y],
		"glow_when": String(current_look().get("glow_when", "always"))}
	var any_glow := glows.any(func(g: Image) -> bool: return g.get_used_rect().has_area())
	if glow != null and any_glow:
		var glow_path := dir.path_join(stem + "_glow.png")
		glow.save_png(glow_path)
		look["glow"] = _relative(glow_path)
	var foot := Look.baked_foot(scene, _base_size, _base_foot)
	var anim_id := stem + "_look"
	if count >= 2:
		# 動き：物の絵は台帳の anims に、光の絵は look.glow_frames に、同じ速さで並べる
		var err := _write_frames(anim_id, stem, bodies, glows if any_glow else [], foot, duration, look)
		if err != "":
			if _status: _status.text = err
			return false
	if variant != "normal":
		return _store_variant(look, image_path, foot, body, anim_id if count >= 2 else "")
	if count >= 2:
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


# 動きのコマを書く：物の絵のコマは台帳の anims（anim_id）、光の絵のコマは objects/<stem>_glow/。look に frames・fps・glow_frames を足す
func _write_frames(anim_id: String, stem: String, bodies: Array[Image], glows: Array, foot: Vector2, duration: float, look: Dictionary) -> String:
	var count := bodies.size()
	var fps := clampf(float(count) / duration, 1.0, 60.0)
	var seq: Array = []
	var adir: String = maker.root.path_join(maker.world).path_join("anims").path_join(anim_id)
	DirAccess.make_dir_recursive_absolute(adir)
	for i in count:
		var p: String = adir.path_join("%03d.png" % (i + 1))
		bodies[i].save_png(p)
		seq.append(_relative(p))
	var title := "%s の見た目の場面" % String(maker.draft.get("name", maker.selected_id))
	if variant != "normal": title += "（%s）" % variant_name(variant)
	var err := _register_anim(anim_id, {"name": title, "sequence": seq, "fps": fps, "foot": [int(round(foot.x)), int(round(foot.y))]})
	if err != "": return err
	look["frames"] = count
	look["fps"] = fps
	if not glows.is_empty():
		var gseq: Array = []
		var gdir := folder().path_join("objects").path_join(stem + "_glow")
		DirAccess.make_dir_recursive_absolute(gdir)
		for i in count:
			var p := gdir.path_join("%03d.png" % (i + 1))
			(glows[i] as Image).save_png(p)
			gseq.append(_relative(p))
		look["glow_frames"] = gseq
	return ""


# 向き・状態の場面を焼いた絵を、その向きの絵（dirs）・状態の絵（states）に書く。anim_id があれば、その姿の動きにする
func _store_variant(look: Dictionary, image_path: String, foot: Vector2, body: Image, anim_id := "") -> bool:
	var prev := current_look()
	var group := "dirs" if variant.begins_with("dir:") else "states"
	var key := variant.substr(4) if group == "dirs" else variant.substr(6)
	var all: Dictionary = (maker.draft.get(group, {}) as Dictionary).duplicate(true) if maker.draft.get(group) is Dictionary else {}
	var e: Dictionary = all.get(key, {}) if all.get(key) is Dictionary else {}
	# 外すときに戻すため、前の絵と足元を控える（前から場面なら、その控えをそのまま使う）
	if prev.is_empty():
		look["had_image"] = e.has("image")
		if e.has("image"): look["prev_image"] = e.image
		if e.has("foot"): look["prev_foot"] = e.foot
		if e.has("anim"): look["prev_anim"] = e.anim
	else:
		for k in ["had_image", "prev_image", "prev_foot", "prev_anim"]:
			if prev.has(k): look[k] = prev[k]
	e["image"] = _relative(image_path)
	e["foot"] = [int(round(foot.x)), int(round(foot.y))]
	if anim_id != "": e["anim"] = anim_id
	elif look.has("prev_anim"): e["anim"] = look.prev_anim   # 止まった絵に戻した：前の動きに
	else: e.erase("anim")
	all[key] = e
	maker.draft[group] = all
	_put_variant(variant, look)
	maker._state_textures.clear()
	if maker.states_section != null: maker.states_section._textures.clear()
	if maker.sprite_tools != null: maker.sprite_tools._textures.clear()
	maker._changed("look_variants")
	maker._show_record()
	if _status: _status.text = "%sの絵にしました（%d×%d%s）。物を作る画面で「この世界に保存」してください" % [variant_name(variant), body.get_width(), body.get_height(), "・光の絵あり" if look.has("glow") else ""]
	return true


func _slug() -> String:
	return variant.replace(":", "_")


# 場面を外す：元の絵と足元に戻す（場面のファイルは残す）
func remove() -> void:
	if variant != "normal":
		_remove_variant()
		return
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


func _remove_variant() -> void:
	var look := current_look()
	if look.is_empty(): return
	var group := "dirs" if variant.begins_with("dir:") else "states"
	var key := variant.substr(4) if group == "dirs" else variant.substr(6)
	var all: Dictionary = (maker.draft.get(group, {}) as Dictionary).duplicate(true) if maker.draft.get(group) is Dictionary else {}
	var e: Dictionary = all.get(key, {}) if all.get(key) is Dictionary else {}
	if bool(look.get("had_image", false)):
		e["image"] = look.get("prev_image", "")
		if look.has("prev_foot"): e["foot"] = look.prev_foot
		else: e.erase("foot")
	else:
		e.erase("image")
		e.erase("foot")
	if look.has("prev_anim"): e["anim"] = look.prev_anim
	else: e.erase("anim")
	if e.is_empty(): all.erase(key)
	else: all[key] = e
	if all.is_empty(): maker.draft.erase(group)
	else: maker.draft[group] = all
	_put_variant(variant, {})
	maker._state_textures.clear()
	if maker.states_section != null: maker.states_section._textures.clear()
	if maker.sprite_tools != null: maker.sprite_tools._textures.clear()
	maker._changed("look_variants")
	maker._show_record()


func _relative(path: String) -> String:
	var base := folder() + "/"
	return path.substr(base.length()) if path.begins_with(base) else path
