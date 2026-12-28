# 物の明かり（定義の light）。マップギミックの「画面の暗さ」で暗くした戦場で、物のまわりを足し算の光で照らす。
#   light = {"radius": 照らす半径（マス）, "color": "#ffc870", "strength": 0〜1, "flicker": ゆらぎ 0〜1, "height": 光の高さ（px）,
#            "off_when_stopped": true なら、地図で「止めている」にした物の明かりは消える（消した街灯・閉めた店）}
#   壊れた物の明かりは消える。差し替えで明かりの無い物に変わった時も消える。昼（暗さ 0）は何も描かない。
# 光は暗さの掛からない層（CanvasLayer 1）に、地図と同じ座標で描く。物ごとに1枚の丸い絵を足すだけなので数百個でも軽い。
# 見た目の場面（object_look.gd）の光の絵（加算のレイヤー）も同じ層に足し算で描く（look.glow_when：いつも／暗いときだけ）。
extends Node2D

const ObjectChildren := preload("res://scripts/object_children.gd")
const ObjectLook := preload("res://scripts/object_look.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const TEX_SIZE := 128
const CELL_PX := 32.0

static var _texture: Texture2D

var view
var _layer: CanvasLayer
var _rows: Array = []   # [置いた物, 絵, 揺れの位相, 重なりで弱める割合]
var _glows: Array = []  # [置いた物, 光の絵の Sprite2D]（見た目の場面の加算のレイヤー）
var _flashes: Array = []  # [置いた物, Sprite2D, 残りの秒, 強さ]（当たると光る：定義の hit_flash）
var _flash_textures := {}  # 物の絵の鍵 → ImageTexture
var _last_time := 0.0
const FLASH_TIME := 0.15


# 定義の light を読み、欠けた欄を既定で埋める。明かりの無い物は空。
static func light_of(def: Dictionary) -> Dictionary:
	var raw: Variant = def.get("light")
	if not raw is Dictionary: return {}
	var radius := _num(raw.get("radius"), 3.0, 0.25, 32.0)
	return {"radius": radius, "color": Color.from_string(str(raw.get("color", "#ffc870")), Color("#ffc870")),
		"strength": _num(raw.get("strength"), 0.8, 0.0, 1.0), "flicker": _num(raw.get("flicker"), 0.0, 0.0, 1.0),
		"height": _num(raw.get("height"), 16.0, -256.0, 1024.0), "off_when_stopped": bool(raw.get("off_when_stopped", false))}


# 見た目の場面の光の絵：物の絵と同じ所に、足元の点を合わせて描く。壊れた・燃え尽きた・隠した物では消す
func _update_glows(darkness: float, time := 0.0) -> void:
	for row: Array in _glows:
		var ob: Dictionary = row[0]
		var g: Sprite2D = row[1]
		var frames: Dictionary = row[2]
		var textures: Dictionary = row[3]
		var def: Dictionary = ob.def
		var st := ObjectStates.art_state(ob)
		var dir := int(ob.get("dir", 0))
		var key := ObjectLook.glow_key(def, st, dir, dir != 0 and not ObjectStates.dir_art(def, dir).is_empty())
		var look := ObjectLook.variant_of(def, key) if key != "" else {}
		var a := 1.0 if String(look.get("glow_when", "always")) == "always" else clampf(darkness / 0.6, 0.0, 1.0)
		var hide: bool = key == "" or look.is_empty() or not textures.has(key) or view.sim.map.hidden_in_editor(ob) \
				or (stoppable(def) and bool(ob.get("stopped", false)))
		g.visible = not hide and a > 0.005
		if not g.visible: continue
		g.texture = textures[key]
		if frames.has(key):
			var list: Array = frames[key]
			# 物の絵の動き（同じ場面から焼いたコマ）と同じコマを見せる。物ごとの位相・速さ・再生の仕方も本体に合わせる
			var frame: int = view._loop_frame(ob) if view.has_method("object_loop_active") and view.object_loop_active(ob) else int(floor(time * float(look.get("fps", 6.0))))
			g.texture = list[posmod(frame, list.size())]
		# 足元の点：その姿の絵の足元（状態・向きの絵は、その絵の foot）
		var foot: Array = def.get("foot", [0, 0])
		if key.begins_with("state:"): foot = ObjectStates.extra(def, key.substr(6)).get("foot", foot)
		elif key.begins_with("dir:"): foot = ObjectStates.dir_extra(def, int(key.substr(4))).get("foot", foot)
		var p: Vector2 = view._object_render_anchor(ob)
		var lift := float(view.sim.map.object_lift(ob))
		var k := float(ob.get("scale", 1.0))
		g.position = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y) + float(ob.get("base", 0)) + lift)
		g.offset = -Vector2(float(foot[0]), float(foot[1]))
		g.scale = Vector2(k, k)
		g.rotation = deg_to_rad(float(ob.get("angle", 0.0)))
		g.modulate = Color(a, a, a, 1.0)


# 地図で「止めている」を選べる明かりか
static func stoppable(def: Dictionary) -> bool:
	var raw: Variant = def.get("light")
	return raw is Dictionary and bool((raw as Dictionary).get("off_when_stopped", false))


static func _num(value: Variant, fallback: float, lo: float, hi: float) -> float:
	if (value is int or value is float) and is_finite(float(value)): return clampf(float(value), lo, hi)
	return fallback


# 暗さに対する明るさ。暗さ 0.6 で最大。
static func intensity(light: Dictionary, darkness: float, flick := 0.0) -> float:
	var a := float(light.strength) * clampf(darkness / 0.6, 0.0, 1.0)
	return a * (1.0 - float(light.flicker) * clampf(flick, 0.0, 1.0))


static func glow_texture() -> Texture2D:
	if _texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = TEX_SIZE
		t.height = TEX_SIZE
		_texture = t
	return _texture


func setup(p_view) -> void:
	view = p_view
	name = "ObjectLights"
	_layer = CanvasLayer.new()
	_layer.name = "ObjectLightLayer"
	_layer.layer = 1
	_layer.follow_viewport_enabled = true
	view.add_child(_layer)
	_layer.add_child(self)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	visible = false


# 地図の物が変わったときに作り直す（明かりのある物、差し替えで明かりを持つ物だけ）。
func rebuild() -> void:
	for row: Array in _rows: (row[1] as Node).queue_free()
	_rows.clear()
	for row: Array in _glows: (row[1] as Node).queue_free()
	_glows.clear()
	for row: Array in _flashes: (row[1] as Node).queue_free()
	_flashes.clear()
	_flash_textures.clear()
	if view == null or view.sim == null: return
	var defs: Dictionary = view.sim.map.object_defs
	var glow_textures := {}
	for ob: Dictionary in view.sim.map.objects:
		var odef: Dictionary = ob.def
		var gimg: Variant = odef.get("_glow_img")
		var variants: Variant = odef.get("_glow_variants")
		if not gimg is Image and not variants is Dictionary: continue
		# 光の絵：ふだん（normal）と、向き・状態ごとの場面（同じ絵は物どうしで使い回す）
		var textures := {}
		if gimg is Image:
			if not glow_textures.has(gimg): glow_textures[gimg] = ImageTexture.create_from_image(gimg)
			textures["normal"] = glow_textures[gimg]
		if variants is Dictionary:
			for key: String in variants:
				var vi: Image = variants[key]
				if not glow_textures.has(vi): glow_textures[vi] = ImageTexture.create_from_image(vi)
				textures[key] = glow_textures[vi]
		var g := Sprite2D.new()
		g.centered = false
		g.use_parent_material = true
		g.visible = false
		add_child(g)
		# 動きのある場面の光：姿ごとのコマの絵（"normal" はふだんの姿）
		var frames := {}
		var sets := {}
		if odef.get("_glow_frames") is Array: sets["normal"] = odef._glow_frames
		if odef.get("_glow_variant_frames") is Dictionary: sets.merge(odef._glow_variant_frames)
		for key: String in sets:
			var list: Array = []
			for fi: Variant in sets[key]:
				if not glow_textures.has(fi): glow_textures[fi] = ImageTexture.create_from_image(fi)
				list.append(glow_textures[fi])
			if list.size() >= 2: frames[key] = list
		_glows.append([ob, g, frames, textures])
	for ob: Dictionary in view.sim.map.objects + view.sim.map.child_objects:
		if not _may_light(ob.def, defs): continue
		var s := Sprite2D.new()
		s.texture = glow_texture()
		s.use_parent_material = true
		s.visible = false
		add_child(s)
		_rows.append([ob, s, float((int(ob.x) * 31 + int(ob.y) * 17) % 97) * 0.37, 1.0])
	_soften_crowds(defs)


# 明かりが密に並ぶと足し算で真っ白になるので、重なる明かりの数に合わせて一つずつを弱める。
# 重なりの重み w = 1 − 距離 /（半径の和）の合計を n として、強さに 1/√(1+n) を掛ける（下限 0.35）。
# 近くだけを調べるため、4 マスの升に分けて隣の升まで見る
func _soften_crowds(defs: Dictionary) -> void:
	var cells := {}
	var info: Array = []
	for i in _rows.size():
		var ob: Dictionary = _rows[i][0]
		var light := light_of(ob.def)
		if light.is_empty():
			for id: Variant in (ob.def.get("transitions", {}) as Dictionary).values():
				if defs.has(id) and not light_of(defs[id]).is_empty():
					light = light_of(defs[id])
					break
		var pos := Vector2(float(ob.x) + float(ob.get("dx", 0.0)), float(ob.y) + float(ob.get("dy", 0.0)))
		var r := float(light.get("radius", 3.0))
		info.append([pos, r])
		var key := Vector2i(floori(pos.x / 4.0), floori(pos.y / 4.0))
		if not cells.has(key): cells[key] = []
		(cells[key] as Array).append(i)
	for i in _rows.size():
		var pos: Vector2 = info[i][0]
		var r: float = info[i][1]
		var key := Vector2i(floori(pos.x / 4.0), floori(pos.y / 4.0))
		var n := 0.0
		var reach := ceili(r * 2.0 / 4.0) + 1
		for gy in range(-reach, reach + 1):
			for gx in range(-reach, reach + 1):
				for j: int in cells.get(key + Vector2i(gx, gy), []):
					if j == i: continue
					var d := pos.distance_to(info[j][0])
					n += maxf(0.0, 1.0 - d / (r + float(info[j][1])))
		_rows[i][3] = maxf(0.35, 1.0 / sqrt(1.0 + n))


static func _may_light(def: Dictionary, defs: Dictionary) -> bool:
	if not light_of(def).is_empty(): return true
	var transitions: Variant = def.get("transitions")
	if transitions is Dictionary:
		for id: Variant in transitions.values():
			if defs.has(id) and not light_of(defs[id]).is_empty(): return true
	return false


# 当たった物を一瞬光らせる：今の物の絵をそのまま足し算で重ね、すぐ薄くする
func flash(ob: Dictionary, strength: float) -> void:
	if strength <= 0.0: return
	var key: String = view.ob_key(ob)
	var img: Variant = view._obj_img.get(key)
	if not img is Image or (img as Image).is_empty(): return
	if not _flash_textures.has(key): _flash_textures[key] = ImageTexture.create_from_image(img)
	for row: Array in _flashes:
		if is_same(row[0], ob):
			row[2] = FLASH_TIME
			row[3] = strength
			return
	var s := Sprite2D.new()
	s.centered = false
	s.use_parent_material = true
	add_child(s)
	_flashes.append([ob, s, FLASH_TIME, strength])
	var row: Array = _flashes[-1]
	(row[1] as Sprite2D).texture = _flash_textures[key]


func _update_flashes(delta: float) -> void:
	for i in range(_flashes.size() - 1, -1, -1):
		var row: Array = _flashes[i]
		var ob: Dictionary = row[0]
		var s: Sprite2D = row[1]
		row[2] = float(row[2]) - delta
		if float(row[2]) <= 0.0 or String(ob.get("state", "")) == "broken":
			s.queue_free()
			_flashes.remove_at(i)
			continue
		var key: String = view.ob_key(ob)
		var p: Vector2 = view._object_render_anchor(ob)
		var lift := float(view.sim.map.object_lift(ob))
		var k := float(ob.get("scale", 1.0))
		s.position = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y) + float(ob.get("base", 0)) + lift) + Vector2(float(ob.get("_shake_dx", 0.0)), 0.0)
		s.offset = -view.batcher_foot(key, ob.def)
		s.scale = Vector2(k, k)
		s.rotation = deg_to_rad(float(ob.get("angle", 0.0)))
		var a := float(row[3]) * float(row[2]) / FLASH_TIME
		s.modulate = Color(a, a, a, 1.0)


func update_lights(darkness: float, time: float) -> void:
	var on := darkness > 0.01 and not _rows.is_empty()
	var delta := clampf(time - _last_time, 0.0, 0.1)
	_last_time = time
	visible = on or not _glows.is_empty() or not _flashes.is_empty()
	if not visible: return
	transform = view.get_global_transform()
	_update_glows(darkness, time)
	_update_flashes(delta)
	if not on:
		for row: Array in _rows: (row[1] as Sprite2D).visible = false
		return
	for row: Array in _rows:
		var ob: Dictionary = row[0]
		var s: Sprite2D = row[1]
		var light := light_of(ob.def)
		if light.is_empty() or String(ob.get("state", "")) == "broken" or view.sim.map.hidden_in_editor(ob) \
				or (bool(light.off_when_stopped) and bool(ob.get("stopped", false))) \
				or (ob.has("_parent") and not ObjectChildren.visible(ob, darkness)):
			s.visible = false
			continue
		var phase: float = row[2]
		var flick := 0.5 + 0.5 * sin(time * 11.0 + phase) * sin(time * 7.3 + phase * 2.0)
		var a := intensity(light, darkness, flick) * float(row[3])
		s.visible = a > 0.005
		if not s.visible: continue
		var p: Vector2 = view._object_render_anchor(ob)
		var lift := float(view.sim.map.object_lift(ob))
		s.position = view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y) + float(ob.get("base", 0)) + lift) - Vector2(0, float(light.height))
		var px := float(light.radius) * CELL_PX * 2.0 / TEX_SIZE
		s.scale = Vector2(px, px * 0.6)
		var c: Color = light.color
		s.modulate = Color(c.r * a, c.g * a, c.b * a, 1.0)
