# ギミックの台本のうち「見た目と音」の部分を動かす（計算には一切さわらない）。
#   rain       … 雨（画面の粒子）と、地面に跳ねる波紋（戦場の粒子）
#   screen     … 画面の暗さ（darken）と色合い（tint）
#   lightning  … 雷の光と稲妻（at に並べた秒）。sound_each_lightning で雷鳴を少し遅れて鳴らす
#   sound      … 効果音（at 秒に鳴らし始め、volume のキーフレームで音量を変える）
#   shake      … 画面の揺れ（keys = 揺れの大きさ（ピクセル））
#   particles  … 粒子（preset = dust 土煙 / debris 土砂のかけら）。area のマスの地面から出す
#   sprite     … コマ送りの絵（anim = boulder 転がる岩）。paths の点をつないで動かす
#   flood      … 水につかったばかりのマスに、しぶきを出す
# 時間は「ギミックが始まってからの秒」。計算の刻みから求めるので、一時停止・倍速にも合う。
extends Node2D

const Keyframes := preload("res://scripts/keyframes.gd")
const Library := preload("res://scripts/library.gd")

var view
var sim
var runner
var camera: Camera2D
var _layer: CanvasLayer
var _modulate: CanvasModulate
var _flash: ColorRect
var _bolt: BoltDrawer
var _rain: GPUParticles2D
var _snow := false                   # 雨の代わりに雪を降らせる（rain の kind = "snow"）
var _ripples: GPUParticles2D
var _ripple_mat: ParticleProcessMaterial
var _splash: GPUParticles2D
var _splash_mat: ParticleProcessMaterial
var _splash_pts: Array[Vector2] = []
var _splash_hold := 0.0
var _items: Array = []         # 台本の各トラック {"g": 始まりの秒, "tr": トラック, ...動かす物}
var _lightning: Array = []     # [始まりの秒 + 雷の秒, ...]
var _thunder := {}             # sound_each_lightning のトラック
var _fired := {}
var _bolt_seed := 0
var _tex := {}
var _anims := {}
var _sounds := {}


class BoltDrawer extends Control:
	var alpha := 0.0
	var pts := PackedVector2Array()
	func _draw() -> void:
		if alpha <= 0.0 or pts.size() < 2:
			return
		draw_polyline(pts, Color(0.75, 0.85, 1.0, alpha * 0.5), 7.0)
		draw_polyline(pts, Color(1, 1, 1, alpha), 2.5)


# p_runner：台本を動かしている係（省略すると戦闘の計算のもの）。エディターの再生では別の係を渡す
func setup(p_view, p_camera: Camera2D, p_runner = null) -> void:
	view = p_view
	sim = view.sim
	camera = p_camera
	runner = p_runner if p_runner != null else sim.gimmicks
	for ch in get_children():
		ch.queue_free()
	_items.clear()
	_lightning.clear()
	_fired.clear()
	_thunder = {}
	_make_textures()
	_anims = Library.load_anims()
	_sounds = Library.sound_paths()
	_modulate = CanvasModulate.new()
	add_child(_modulate)
	_layer = CanvasLayer.new()
	_layer.layer = 1
	add_child(_layer)
	_bolt = BoltDrawer.new()
	_bolt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_bolt)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(0.85, 0.9, 1.0, 0.0)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flash.material = add
	_layer.add_child(_flash)
	for g in runner.gimmicks:
		var start: float = float(g["start"]) / float(runner.rate)
		for tr in g["data"].get("tracks", []):
			var it := {"g": start, "tr": tr}
			match String(tr["type"]):
				"rain":
					_make_rain(String(tr.get("kind", "rain")))
				"lightning":
					for a in tr["at"]:
						_lightning.append(start + float(a))
				"sound_each_lightning":
					_thunder = tr
				"sound":
					var p := AudioStreamPlayer.new()
					p.bus = "SE" if AudioServer.get_bus_index("SE") >= 0 else "Master"   # 効果音の音量の設定に従う
					p.stream = _load_sound(String(tr["sound"]), bool(tr.get("loop", false)))
					add_child(p)
					it["player"] = p
				"particles":
					var pp := _make_particles(String(tr["preset"]))
					add_child(pp)
					it["node"] = pp
					it["ready"] = false
				"sprite":
					var list: Array = []
					var anim := String(tr["anim"])
					var lib_anim: Dictionary = _anims.get(anim, {})
					for path in tr["paths"]:
						if path.is_empty():
							continue
						var s := Sprite2D.new()
						if not lib_anim.is_empty() and lib_anim.get("_img") != null:
							s.texture = ImageTexture.create_from_image(lib_anim["_img"])
							s.hframes = maxi(1, int(lib_anim.get("frames", 1)))
						else:
							s.texture = _tex.get(anim, _tex["boulder"])
							s.hframes = 8
						if tr.has("appearance"):
							var size := s.texture.get_size() / Vector2(s.hframes, 1)
							var foot: Array = lib_anim.get("foot", [size.x * 0.5, size.y - 2])
							s.centered = false
							s.offset = -Vector2(foot[0], foot[1])
							s.scale = Vector2.ONE * clampf(float(tr.appearance.get("scale", 1)), 0.1, 8.0)
						s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
						s.z_index = 1
						s.visible = false
						var sh := Sprite2D.new()
						sh.texture = _tex["shadow"]
						sh.z_index = 0
						sh.visible = false
						sh.modulate = Color(1, 1, 1, 0.55)
						add_child(sh)
						add_child(s)
						list.append({"path": path, "node": s, "shadow": sh})
					it["sprites"] = list
				"flood":
					if bool(tr.get("splash", true)) and _splash == null:
						_make_splash()
			_items.append(it)


# ---------- 毎フレーム ----------
# t = 戦闘が始まってからの秒（計算の刻み＋端数）
func update(t: float, delta: float) -> void:
	var darken := 0.0
	var tint := Color.WHITE
	var shake := 0.0
	for it in _items:
		var tr: Dictionary = it["tr"]
		var tl: float = t - float(it["g"])
		match String(tr["type"]):
			"rain":
				var r: float = Keyframes.sample(tr["keys"], tl)
				_rain.emitting = r > 0.01
				_rain.amount_ratio = clampf(r, 0.0, 1.0)
				_ripples.emitting = r > 0.05 and not _snow
				_ripples.amount_ratio = clampf(r, 0.0, 1.0)
			"screen":
				if tr.has("darken"):
					darken = Keyframes.sample(tr["darken"], tl)
				if tr.has("tint"):
					tint = Keyframes.sample(tr["tint"], tl)
			"sound":
				var p: AudioStreamPlayer = it["player"]
				if tl >= float(tr["at"]) and not p.playing and not it.get("started", false):
					p.play()
					it["started"] = true
				if tr.has("volume"):
					p.volume_db = Keyframes.sample(tr["volume"], tl)
			"shake":
				shake = maxf(shake, Keyframes.sample(tr["keys"], tl))
			"particles":
				var pp: GPUParticles2D = it["node"]
				var on: bool = tl >= float(tr["t0"]) and tl < float(tr["t1"])
				if on and not it["ready"]:
					_set_points(pp, _area_points(tr["area"]))
					it["ready"] = true
				pp.emitting = on
				if on and tr.has("rate"):
					pp.amount_ratio = clampf(Keyframes.sample(tr["rate"], tl), 0.0, 1.0)
			"sprite":
				for sp in it["sprites"]:
					_move_sprite(sp, tl, tr)
	# 雷
	var flash := 0.0
	for lt in _lightning:
		var d: float = t - lt
		if d < 0.0 or d > 0.7:
			continue
		# 2回ちらつく光
		var f := maxf(0.0, 1.0 - d / 0.12) + maxf(0.0, 0.7 - absf(d - 0.22) / 0.08) * 0.8
		flash = maxf(flash, f * maxf(0.0, 1.0 - d / 0.7))
		if not _fired.has(lt):
			_fired[lt] = true
			_new_bolt()
			if not _thunder.is_empty():
				_play_later(String(_thunder["sound"]), float(_thunder.get("delay", 0.5)), float(_thunder.get("volume", 0)))
	_flash.color.a = flash * 0.55
	_bolt.alpha = clampf(flash * 1.5, 0.0, 1.0)
	_bolt.queue_redraw()
	var c := tint.lerp(Color.BLACK, darken)
	_modulate.color = c.lerp(Color(1.3, 1.3, 1.4), clampf(flash * 0.8, 0.0, 1.0))
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake if shake > 0.05 else Vector2.ZERO
	# 雨の波紋は、カメラが映している範囲に出す
	if _ripples != null:
		var vs := get_viewport_rect().size / camera.zoom
		_ripples.position = camera.position
		_ripple_mat.emission_box_extents = Vector3(vs.x / 2 + 32, vs.y / 2 + 32, 0)
	# 氾濫のしぶき：新しく水につかったマスから出す
	if _splash != null:
		var fresh: Array[Vector2i] = runner.flooded_recent
		if not fresh.is_empty():
			for cc in fresh:
				var p := Vector2(cc) + Vector2(0.5, 0.5)
				_splash_pts.append(view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y)))
			fresh.clear()
			while _splash_pts.size() > 96:
				_splash_pts.pop_front()
			_set_points(_splash, _splash_pts)
			_splash_hold = 0.8
		_splash_hold -= delta
		_splash.emitting = _splash_hold > 0.0


# ---------- 雨 ----------
func _make_rain(kind := "rain") -> void:
	if _rain != null:
		return
	_snow = kind == "snow"
	var vs := get_viewport_rect().size
	_rain = GPUParticles2D.new()
	_rain.amount = 1400
	_rain.lifetime = 0.9
	_rain.preprocess = 1.0
	_rain.texture = _tex["rain"]
	_rain.position = Vector2(vs.x / 2 + 120, -40)
	_rain.visibility_rect = Rect2(-vs.x, -100, vs.x * 2, vs.y + 300)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(vs.x / 2 + 300, 20, 0)
	m.direction = Vector3(-0.22, 1, 0)
	m.spread = 2.0
	m.initial_velocity_min = 1150
	m.initial_velocity_max = 1400
	m.gravity = Vector3.ZERO
	m.particle_flag_align_y = true
	m.scale_min = 0.7
	m.scale_max = 1.2
	m.color = Color(0.8, 0.88, 1.0, 0.55)
	if _snow:
		# 雪：ゆっくり、ふらふら落ちる白い粒
		var dot := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
		dot.fill(Color(1, 1, 1, 1))
		_rain.texture = ImageTexture.create_from_image(dot)
		_rain.amount = 900
		_rain.lifetime = 7.0
		_rain.preprocess = 7.0
		m.direction = Vector3(0.12, 1, 0)
		m.spread = 18.0
		m.initial_velocity_min = 90
		m.initial_velocity_max = 170
		m.particle_flag_align_y = false
		m.turbulence_enabled = true
		m.turbulence_noise_strength = 2.0
		m.turbulence_influence_min = 0.05
		m.turbulence_influence_max = 0.15
		m.scale_min = 1.0
		m.scale_max = 2.0
		m.color = Color(1, 1, 1, 0.9)
		_rain.visibility_rect = Rect2(-vs.x, -100, vs.x * 2, vs.y * 2)
	_rain.process_material = m
	_rain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layer.add_child(_rain)
	_layer.move_child(_rain, 0)
	# 地面の波紋（戦場の中の粒子。カメラについて動く）
	_ripples = GPUParticles2D.new()
	_ripples.amount = 500
	_ripples.lifetime = 0.45
	_ripples.texture = _tex["ripple"]
	_ripples.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ripples.visibility_rect = Rect2(-4000, -4000, 8000, 8000)
	_ripples.z_index = 2
	_ripple_mat = ParticleProcessMaterial.new()
	_ripple_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_ripple_mat.emission_box_extents = Vector3(800, 500, 0)
	_ripple_mat.gravity = Vector3.ZERO
	_ripple_mat.initial_velocity_min = 0
	_ripple_mat.initial_velocity_max = 0
	_ripple_mat.scale_curve = _curve([[0.0, 0.3], [1.0, 1.3]])
	_ripple_mat.color_ramp = _ramp([[0.0, Color(0.85, 0.92, 1.0, 0.0)], [0.15, Color(0.85, 0.92, 1.0, 0.5)], [1.0, Color(0.85, 0.92, 1.0, 0.0)]])
	_ripples.process_material = _ripple_mat
	_ripples.emitting = false
	add_child(_ripples)


func _make_splash() -> void:
	_splash = GPUParticles2D.new()
	_splash.amount = 260
	_splash.lifetime = 0.7
	_splash.texture = _tex["drop"]
	_splash.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_splash.visibility_rect = Rect2(-8000, -8000, 16000, 16000)
	_splash.z_index = 2
	_splash_mat = ParticleProcessMaterial.new()
	_splash_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	_splash_mat.direction = Vector3(0, -1, 0)
	_splash_mat.spread = 55.0
	_splash_mat.initial_velocity_min = 40
	_splash_mat.initial_velocity_max = 110
	_splash_mat.gravity = Vector3(0, 320, 0)
	_splash_mat.scale_min = 0.8
	_splash_mat.scale_max = 1.6
	_splash_mat.color_ramp = _ramp([[0.0, Color(0.9, 0.97, 1.0, 0.95)], [1.0, Color(0.7, 0.85, 1.0, 0.0)]])
	_splash.process_material = _splash_mat
	_splash.emitting = false
	add_child(_splash)


# ---------- 粒子のひな形 ----------
func _make_particles(preset: String) -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.visibility_rect = Rect2(-8000, -8000, 16000, 16000)
	p.emitting = false
	p.z_index = 2
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	match preset:
		"dust":
			p.amount = 420
			p.lifetime = 2.6
			p.texture = _tex["puff"]
			m.direction = Vector3(0.4, -1, 0)
			m.spread = 60.0
			m.initial_velocity_min = 8
			m.initial_velocity_max = 30
			m.gravity = Vector3(6, -6, 0)
			m.damping_min = 4
			m.damping_max = 8
			m.scale_min = 0.6
			m.scale_max = 1.4
			m.scale_curve = _curve([[0.0, 0.4], [1.0, 2.2]])
			m.angle_min = -180
			m.angle_max = 180
			m.color_ramp = _ramp([[0.0, Color(0.62, 0.52, 0.40, 0.0)], [0.12, Color(0.58, 0.49, 0.38, 0.55)], [1.0, Color(0.5, 0.46, 0.42, 0.0)]])
		"debris":
			p.amount = 260
			p.lifetime = 1.1
			p.texture = _tex["chunk"]
			m.direction = Vector3(1, -0.6, 0)
			m.spread = 35.0
			m.initial_velocity_min = 50
			m.initial_velocity_max = 140
			m.gravity = Vector3(0, 380, 0)
			m.scale_min = 0.6
			m.scale_max = 1.5
			m.angular_velocity_min = -400
			m.angular_velocity_max = 400
			m.color_ramp = _ramp([[0.0, Color(0.42, 0.32, 0.22, 1.0)], [0.8, Color(0.36, 0.28, 0.2, 1.0)], [1.0, Color(0.36, 0.28, 0.2, 0.0)]])
		_:
			p.amount = 100
			p.lifetime = 1.0
			p.texture = _tex["drop"]
	p.process_material = m
	return p


# area = [[x0, y0], [x1, y1]] のマスの地面の点（画面の位置）
func _area_points(a: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var m = sim.map
	for y in range(int(a[0][1]), int(a[1][1]) + 1):
		for x in range(int(a[0][0]), int(a[1][0]) + 1):
			if x < 0 or y < 0 or x >= m.width or y >= m.height:
				continue
			var p := Vector2(x + 0.5, y + 0.5)
			out.append(view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y)))
	return out


func _set_points(p: GPUParticles2D, pts: Array[Vector2]) -> void:
	if pts.is_empty():
		return
	var img := Image.create_empty(pts.size(), 1, false, Image.FORMAT_RGF)
	for i in pts.size():
		img.set_pixel(i, 0, Color(pts[i].x, pts[i].y, 0))
	var m: ParticleProcessMaterial = p.process_material
	m.emission_point_texture = ImageTexture.create_from_image(img)
	m.emission_point_count = pts.size()


# ---------- コマ送りの絵（転がる岩） ----------
# 指定したコマ順から再生位置の素材番号を求める。空の順番は素材順。
static func frame_at(tr: Dictionary, seconds: float, count: int) -> int:
	var order: Array = tr.get("frames", [])
	var length := maxi(1, count if order.is_empty() else order.size())
	var index := maxi(0, floori(seconds * float(tr.get("fps", 12)) + 0.000001))
	match tr.get("playback", "loop"):
		"once": index = mini(index, length - 1)
		"pingpong":
			var cycle := maxi(1, length * 2 - 2)
			index %= cycle
			index = mini(index, cycle - index)
		_: index %= length
	return clampi(int(order[index]) if not order.is_empty() else index, 0, maxi(0, count - 1))


func _move_sprite(sp: Dictionary, tl: float, tr: Dictionary) -> void:
	var path: Array = sp["path"]
	var s: Sprite2D = sp["node"]
	var sh: Sprite2D = sp["shadow"]
	var t0 := float(path[0][0])
	var t1 := float(path[path.size() - 1][0])
	var appearance: Dictionary = tr.get("appearance", {})
	var tail := maxf(0.0, float(appearance.get("fade", 0.4)))
	var on := tl >= t0 and tl <= t1 + tail
	s.visible = on
	sh.visible = on and bool(appearance.get("shadow", true))
	if not on:
		return
	var x := float(path[0][1])
	var y := float(path[0][2])
	for i in range(path.size() - 1):
		var a: Array = path[i]
		var b: Array = path[i + 1]
		if tl <= float(b[0]):
			var k := clampf((tl - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0.0, 1.0)
			if a.size() > 3: k = Keyframes.ease_t(String(a[3]), k)
			x = lerpf(float(a[1]), float(b[1]), k)
			y = lerpf(float(a[2]), float(b[2]), k)
			break
		x = float(b[1])
		y = float(b[2])
	var g: float = view.renderer.ground_at(x, y)
	var hop := absf(sin(tl * 9.0)) * float(appearance.get("bounce", 3.0)) * clampf(t1 - tl, 0.0, 1.0)
	var foot: Vector2 = view.world(x, y, g)
	sh.position = foot
	var lift := float(appearance.get("lift", 10 if not tr.has("appearance") else 0))
	s.position = foot + Vector2(0, -lift - hop * view.step)
	s.frame = frame_at(tr, tl - t0 if tr.has("playback") or tr.has("frames") else tl, s.hframes)
	var fade := clampf((t1 + tail - tl) / tail, 0.0, 1.0) if tail > 0 else 1.0
	s.modulate.a = fade
	sh.modulate.a = 0.55 * fade


# ---------- 雷 ----------
func _new_bolt() -> void:
	_bolt_seed += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = _bolt_seed * 7919
	var vs := get_viewport_rect().size
	var p := Vector2(rng.randf_range(vs.x * 0.15, vs.x * 0.85), -10)
	var pts := PackedVector2Array([p])
	var end_y := rng.randf_range(vs.y * 0.35, vs.y * 0.7)
	while p.y < end_y:
		p += Vector2(rng.randf_range(-38, 38), rng.randf_range(18, 46))
		pts.append(p)
	_bolt.pts = pts


func _play_later(sound: String, delay: float, vol: float) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "SE" if AudioServer.get_bus_index("SE") >= 0 else "Master"   # 効果音の音量の設定に従う
	p.stream = _load_sound(sound, false)
	p.volume_db = vol
	add_child(p)
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		if is_instance_valid(p) and p.is_inside_tree() and not p.is_queued_for_deletion():
			p.finished.connect(p.queue_free)
			p.play())


func _load_sound(id: String, loop: bool) -> AudioStream:
	var path: String = _sounds.get(id, "res://assets/sounds/%s.wav" % id)
	if path.ends_with(".ogg"):
		var o := AudioStreamOggVorbis.load_from_file(path)
		if o != null:
			o.loop = loop
		return o
	var s := AudioStreamWAV.load_from_file(path)
	if s != null and loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s


# ---------- 絵（仮の絵は、ここでその場で作る） ----------
func _make_textures() -> void:
	# 雨の線
	var r := Image.create_empty(2, 18, false, Image.FORMAT_RGBA8)
	for y in 18:
		var a := float(y) / 17.0
		r.set_pixel(0, y, Color(1, 1, 1, a))
		r.set_pixel(1, y, Color(1, 1, 1, a * 0.5))
	_tex["rain"] = ImageTexture.create_from_image(r)
	# 波紋（横長の輪）
	var rp := Image.create_empty(14, 7, false, Image.FORMAT_RGBA8)
	for y in 7:
		for x in 14:
			var d := Vector2((x + 0.5 - 7) / 7.0, (y + 0.5 - 3.5) / 3.5).length()
			rp.set_pixel(x, y, Color(1, 1, 1, 1.0 if absf(d - 0.8) < 0.22 else 0.0))
	_tex["ripple"] = ImageTexture.create_from_image(rp)
	# しぶきの粒
	var dr := Image.create_empty(3, 3, false, Image.FORMAT_RGBA8)
	dr.fill(Color(1, 1, 1, 1))
	dr.set_pixel(0, 0, Color(0, 0, 0, 0))
	dr.set_pixel(2, 0, Color(0, 0, 0, 0))
	dr.set_pixel(0, 2, Color(0, 0, 0, 0))
	dr.set_pixel(2, 2, Color(0, 0, 0, 0))
	_tex["drop"] = ImageTexture.create_from_image(dr)
	# 土煙（ドット絵風に段のついた丸）
	var pf := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var d := Vector2(x + 0.5 - 12, y + 0.5 - 12).length() / 12.0
			var a := 0.0
			if d < 0.55:
				a = 1.0
			elif d < 0.8:
				a = 0.6
			elif d < 1.0:
				a = 0.25 if (x + y) % 2 == 0 else 0.0
			pf.set_pixel(x, y, Color(1, 1, 1, a))
	_tex["puff"] = ImageTexture.create_from_image(pf)
	# 土砂のかけら
	var ch := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	ch.fill(Color(1, 1, 1, 1))
	ch.set_pixel(3, 0, Color(0, 0, 0, 0))
	ch.set_pixel(0, 3, Color(0, 0, 0, 0))
	_tex["chunk"] = ImageTexture.create_from_image(ch)
	# 足元の影
	var sd := Image.create_empty(22, 10, false, Image.FORMAT_RGBA8)
	for y in 10:
		for x in 22:
			var d := Vector2((x + 0.5 - 11) / 11.0, (y + 0.5 - 5) / 5.0).length()
			sd.set_pixel(x, y, Color(0, 0, 0, 1.0 if d < 1.0 else 0.0))
	_tex["shadow"] = ImageTexture.create_from_image(sd)
	_tex["boulder"] = ImageTexture.create_from_image(_boulder_sheet())


# 転がる岩のコマ送り（8コマ、1コマ 24×24）。岩の模様を少しずつ回して描く
func _boulder_sheet() -> Image:
	var n := 8
	var sz := 24
	var img := Image.create_empty(sz * n, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var base := Color("#7d6e60")
	for f in n:
		var ang := float(f) / float(n) * TAU
		for y in sz:
			for x in sz:
				var px := x + 0.5 - sz / 2.0
				var py := y + 0.5 - sz / 2.0
				var d := Vector2(px, py).length() / (sz / 2.0 - 1.0)
				# 少しでこぼこした輪郭
				var bump := 0.08 * sin(atan2(py, px) * 5.0 + 1.3)
				if d > 0.95 + bump:
					continue
				# 回転した座標で模様（ひび・まだら）を決める
				var rx := px * cos(ang) - py * sin(ang)
				var ry := px * sin(ang) + py * cos(ang)
				var spot := sin(rx * 0.9) * cos(ry * 0.7) + sin((rx + ry) * 0.5)
				var light := clampf(0.5 - (px + py) / (sz * 1.2), 0.0, 1.0)   # 左上から光
				var col := base.lightened(light * 0.35).darkened(0.25 if spot > 0.9 else 0.0)
				if d > 0.82 + bump:
					col = base.darkened(0.5)   # 輪郭
				img.set_pixel(f * sz + x, y, col)
	return img


func _curve(pts: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 4.0
	for p in pts:
		c.add_point(Vector2(p[0], p[1]))
	var t := CurveTexture.new()
	t.curve = c
	return t


func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for s in stops:
		g.add_point(float(s[0]), s[1])
	# Gradient は最初から2点（0 と 1）を持っているので、足した点だけを残す
	while g.get_point_count() > stops.size():
		g.remove_point(0)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
