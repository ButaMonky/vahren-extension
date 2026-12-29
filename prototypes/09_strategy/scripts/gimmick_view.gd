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

const CUTSCENE_LAYER := 5

const GroundParticles := preload("gimmick_ground_particles.gd")
const Keyframes := preload("res://scripts/keyframes.gd")
const Library := preload("res://scripts/library.gd")
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
signal dialogue_ended(track: Dictionary)

const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const ChoicePlay := preload("res://scripts/strategy/cutscene_choice_play.gd")
const CutsceneClock := preload("res://scripts/strategy/cutscene_clock.gd")
const CutsceneCanvas := preload("res://scripts/strategy/cutscene_canvas.gd")

var view
var sim
var runner
var camera: Camera2D
var timeline_preview := false # 作者の下見では効果音と揺れを選んだ再生位置から求める。
var show_map_sprites := true
var show_world_ground_particles := true
var cutscene_preview_space: Control
var apply_player_audio_settings := false
var cutscene_map_projections: Callable
var _cutscene: CutsceneCanvas
var _cutscene_item := -1
var _cutscene_layer: CanvasLayer
var _cutscene_hosts := {}
var _cutscene_cues: Array[Dictionary] = []
var _cutscene_overlays: Dictionary = {}
var battle_dialogue_enabled := false
var _dialogue_cues: Array[Dictionary] = []
var _dialogue_completed := {}
var _dialogue := {}
var _dialogue_clock: CutsceneClock.State
var _dialogue_stops := PackedFloat64Array()
var _dialogue_canvas: CutsceneCanvas
var _dialogue_continue: Button
var _dialogue_markers: Array = []
var _choice: ChoicePlay.Session
var _choice_track := {}
var _layer: CanvasLayer
var _modulate: CanvasModulate
var _flash: ColorRect
var _bolt: BoltDrawer
var _weather := {} # 雨と雪ごとの粒子、波紋、波紋の設定
var _splash: GPUParticles2D
var _splash_mat: ParticleProcessMaterial
var _splash_pts: Array[Vector2] = []
var _splash_hold := 0.0
var _ground_drawer: GroundDrawer
var _ground_tracks: Array[Dictionary] = []
var _ground_poses: Array[Dictionary] = []
var _ground_time := -INF
var _items: Array = []         # 台本の各トラック {"g": 始まりの秒, "tr": トラック, ...動かす物}
var _lightning: Array[Dictionary] = [] # 各台本の雷と対応する雷鳴
var _seen_gimmicks := 0
var _fired := {}
var _bolt_seed := 0
var _shake_rng := RandomNumberGenerator.new()
var _tex := {}
var _anims := {}
var _sprite_textures := {}
var _portable_sprite_images := {}
var _portable_sprite_textures := {}
var _sounds := {}


# 世界に置く描画面。下見の二画面とは論理上の粒だけを共有する。
class GroundDrawer extends Node2D:
	var draw_frame: Callable

	func _draw() -> void:
		draw_frame.call(self)


class BoltDrawer extends Control:
	var alpha := 0.0
	var pts := PackedVector2Array()
	func _draw() -> void:
		if alpha <= 0.0 or pts.size() < 2:
			return
		draw_polyline(pts, Color(0.75, 0.85, 1.0, alpha * 0.5), 7.0)
		draw_polyline(pts, Color(1, 1, 1, alpha), 2.5)


# 巻き戻しでは粒子と再生位置だけを作り直し、読み込んだ画像は使い回す。
func inherit_resources(previous) -> void:
	_tex = previous._tex
	_anims = previous._anims
	_sprite_textures = previous._sprite_textures
	_portable_sprite_images = previous._portable_sprite_images
	_portable_sprite_textures = previous._portable_sprite_textures
	_sounds = previous._sounds


# 同梱のシートを戦闘と二画面の下見で共用する。登録表と別のファイルは別の絵として扱う。
func portable_sprite(track: Dictionary) -> Dictionary:
	if not GimmickSprites.has_reference(track):
		return {}
	var art := GimmickSprites.read_sheet(track, _portable_sprite_images)
	if art.has("error"):
		var fallback: Texture2D = _tex.get(String(track.get("anim", "")), _tex.get("boulder"))
		if fallback == null:
			return {}
		var size := fallback.get_size() / Vector2(8, 1)
		return {"texture": fallback, "frames": 8, "foot": Vector2(size.x * 0.5, size.y - 2)}
	if not _portable_sprite_textures.has(art.path):
		_portable_sprite_textures[art.path] = ImageTexture.create_from_image(art.image)
	return {"texture": _portable_sprite_textures[art.path], "frames": art.frames, "foot": art.foot}


# p_runner：台本を動かしている係（省略すると戦闘の計算のもの）。エディターの再生では別の係を渡す
func setup(p_view, p_camera: Camera2D, p_runner = null) -> void:
	view = p_view
	sim = view.sim
	camera = p_camera
	runner = p_runner if p_runner != null else sim.gimmicks
	if is_instance_valid(_dialogue_canvas):
		_pause_cutscene(_dialogue_canvas)
	if _cutscene != null:
		_pause_cutscene(_cutscene)
	for canvas: CutsceneCanvas in _cutscene_overlays.values():
		_pause_cutscene(canvas)
	for ch in get_children():
		ch.queue_free()
	_cutscene = null
	_cutscene_item = -1
	_cutscene_layer = null
	_cutscene_hosts.clear()
	_cutscene_cues.clear()
	_cutscene_overlays.clear()
	_choice = null
	_choice_track = {}
	_dialogue_markers.clear()
	_dialogue_cues.clear()
	_dialogue_completed.clear()
	_dialogue = {}
	_dialogue_clock = null
	_dialogue_canvas = null
	_dialogue_continue = null
	_items.clear()
	_ground_tracks.clear()
	_ground_poses = []
	_ground_time = -INF
	_lightning.clear()
	_fired.clear()
	_seen_gimmicks = 0
	_weather.clear()
	_splash = null
	_splash_mat = null
	_splash_pts.clear()
	_splash_hold = 0.0
	if _tex.is_empty():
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
	_ground_drawer = GroundDrawer.new()
	_ground_drawer.z_index = 2
	_ground_drawer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ground_drawer.draw_frame = _draw_world_ground_particles
	add_child(_ground_drawer)
	_append_active_gimmicks()


# 初期天候の標準台本だけを識別する。技で天候が変わっても開始時の判定を使う。
static func native_precipitation(data: Dictionary, initial: String) -> bool:
	if initial not in ["rain","snow","storm"]: return false
	var path := "res://data/gimmicks/weather_%s.json" % initial
	if not FileAccess.file_exists(path): return false
	return data == JSON.parse_string(FileAccess.get_file_as_string(path))


# 戦闘開始後に条件を満たした台本も、再生中の台本を残したまま表示に加える。
func _append_active_gimmicks() -> void:
	while _seen_gimmicks < runner.gimmicks.size():
		var g: Dictionary = runner.gimmicks[_seen_gimmicks]
		_seen_gimmicks += 1
		var thunder := {}
		for track in g.data.get("tracks", []):
			if track.type == "sound_each_lightning":
				thunder = track
		var start: float = float(g["start"]) / float(runner.rate)
		var tracks: Array = g["data"].get("tracks", [])
		for index: int in tracks.size():
			var tr: Dictionary = tracks[index]
			if tr["type"] == "hazard":
				continue  # 当たり判定の囲いはエディターの下見だけに描く。
			var it := {"g": start, "tr": tr}
			match String(tr["type"]):
				"rain":
					# 音、雷、独自台本、編集用の下見は従来どおり。
					if not timeline_preview and view != null and view.get("_weather_art") != null:
						if native_precipitation(g.data, str(sim._weather_start.get("kind",""))): continue
					var kind := "snow" if tr.get("kind", "rain") == "snow" else "rain"
					it["weather"] = kind
					if not _weather.has(kind): _weather[kind] = _make_rain(kind)
				"lightning":
					var thunder_stream: AudioStream
					if timeline_preview and not thunder.is_empty():
						thunder_stream = _load_sound(String(thunder.sound), false)
					for a in tr["at"]:
						_lightning.append({"time": start + float(a), "thunder": thunder, "stream": thunder_stream})
				"sound":
					var p := AudioStreamPlayer.new()
					p.bus = "SE" if AudioServer.get_bus_index("SE") >= 0 else "Master"   # 効果音の音量の設定に従う
					p.stream = _load_sound(String(tr["sound"]), bool(tr.get("loop", false)))
					add_child(p)
					it["player"] = p
				"particles":
					if GroundParticles.supports(String(tr.get("preset", ""))):
						# 台本を単独で開いても、戦闘に重ねても同じ帯から同じ種を得る。
						var seed := hash([g.data.get("name", ""), index])
						var map_size := Vector2i(sim.map.width, sim.map.height)
						it["ground_state"] = GroundParticles.prepare(tr, map_size, seed)
						_ground_tracks.append(it)
						_ground_time = -INF
					else:
						var pp := _make_fallback_particles()
						add_child(pp)
						it["node"] = pp
						it["ready"] = false
				"sprite":
					var list: Array = []
					var anim := String(tr["anim"])
					var portable := portable_sprite(tr)
					var lib_anim: Dictionary = {} if GimmickSprites.has_reference(tr) else _anims.get(anim, {})
					for path in tr["paths"]:
						if path.is_empty():
							continue
						var s := Sprite2D.new()
						if not portable.is_empty():
							s.texture = portable.texture
							s.hframes = portable.frames
						elif not lib_anim.is_empty() and lib_anim.get("_img") != null:
							if not _sprite_textures.has(anim):
								_sprite_textures[anim] = ImageTexture.create_from_image(lib_anim["_img"])
							s.texture = _sprite_textures[anim]
							s.hframes = maxi(1, int(lib_anim.get("frames", 1)))
						else:
							s.texture = _tex.get(anim, _tex["boulder"])
							s.hframes = 8
						if tr.has("appearance"):
							var size := s.texture.get_size() / Vector2(s.hframes, 1)
							var foot: Array = [portable.foot.x, portable.foot.y] if not portable.is_empty() else lib_anim.get("foot", [size.x * 0.5, size.y - 2])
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
				"cutscene":
					if BattleCutscene.playable(tr.get("shot")):
						var person := String(tr.get("cast_person", ""))
						if not timeline_preview and not person.is_empty():
							tr = tr.duplicate()
							tr.shot = BattleCutscene.cast_shot(tr.shot, String(tr.get("cast_portrait", "")),
								sim.battle_person_motion(person))
							it.tr = tr
						var at := maxf(0.0, float(tr.get("at", 0.0)))
						if battle_dialogue_enabled and tr.get("pause_battle", false) == true:
							_dialogue_cues.append({"id": "%d/%d" % [_seen_gimmicks - 1, index],
								"tick": BattleCutscene.start_tick(tr, g.start, runner.rate), "track": tr})
						else:
							var order: Variant = BattleCutscene.layer_order(tr)
							if order == null and BattleCutscene.placement(tr) != "top":
								order = 0
							_cutscene_cues.append({"index": _items.size(), "start": start + at,
								"length": float(tr.shot.duration), "order": order})
				"flood":
					if bool(tr.get("splash", true)) and _splash == null:
						_make_splash()
			_items.append(it)


# 画面の下見と通常戦闘で、同じ表示先に描く順で演出を並べる。
func _update_cutscene_layers(at: float, play_audio: bool, suppress_covering: bool) -> void:
	var active := BattleCutscene.active_layers(_cutscene_cues, at)
	var legacy := -1
	var legacy_time := 0.0
	var wanted := {}
	for cue: Dictionary in active:
		if cue.order == null:
			legacy = cue.index
			legacy_time = at - cue.start
		else:
			wanted[cue.index] = true
	if legacy != -1 or _cutscene_item != -1:
		_update_cutscene(legacy, legacy_time, play_audio, suppress_covering)
	for index: int in _cutscene_overlays.keys():
		if not wanted.has(index):
			var canvas: CutsceneCanvas = _cutscene_overlays[index]
			_pause_cutscene(canvas)
			canvas.get_parent().remove_child(canvas)
			canvas.queue_free()
			_cutscene_overlays.erase(index)
	var positions := {}
	for cue: Dictionary in active:
		if cue.order == null:
			continue
		var index: int = cue.index
		var tr: Dictionary = _items[index].tr
		var canvas: CutsceneCanvas = _cutscene_overlays.get(index)
		if canvas == null:
			canvas = _add_cutscene_canvas(true, BattleCutscene.placement(tr))
			_present_cutscene(canvas, tr.shot)
			_cutscene_overlays[index] = canvas
		var host := canvas.get_parent()
		var position: int = positions.get(host, 1 if host == _cutscene_layer and _cutscene != null else 0)
		if canvas.get_index() != position:
			host.move_child(canvas, position)
		positions[host] = position + 1
		canvas.visible = _place_cutscene(canvas, tr)
		canvas.seek(at - cue.start, play_audio and canvas.visible)


# HUDの下は天気と同じ層へ置き、天気の描画のあとに重ねる。
func _cutscene_host(placement: String) -> Node:
	if placement == "top":
		if _cutscene_layer == null:
			_cutscene_layer = CanvasLayer.new()
			_cutscene_layer.layer = CUTSCENE_LAYER
			add_child(_cutscene_layer)
		return _cutscene_layer
	var host: Node2D = _cutscene_hosts.get(placement)
	if host == null:
		host = Node2D.new()
		var parent: Node = _layer if placement == "under_hud" or is_instance_valid(cutscene_preview_space) else self
		parent.add_child(host)
		_cutscene_hosts[placement] = host
	return host


# 透過する演出では、入れ子の演出と同じ描き方で下の絵を見せる。
func _add_cutscene_canvas(transparent: bool, placement := "top") -> CutsceneCanvas:
	var canvas := CutsceneCanvas.new()
	canvas.apply_player_audio_settings = apply_player_audio_settings
	canvas._inside_composition = transparent or placement != "top"
	canvas.z_index = 5 if placement == "world" else (1 if placement == "under_hud" else 0)
	_cutscene_host(placement).add_child(canvas)
	if placement == "top" and not is_instance_valid(cutscene_preview_space):
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return canvas

func covers_battle_view() -> bool:
	if is_instance_valid(cutscene_preview_space):
		return false
	if is_instance_valid(_dialogue_canvas) and _dialogue_canvas.draws_opaque_backdrop():
		return true
	return is_instance_valid(_cutscene) and _cutscene.is_visible_in_tree() and _cutscene.draws_opaque_backdrop()


# 下見だけは地図編集の区画に収める。通常戦闘は画面全体を使う。
func _place_cutscene(canvas: CutsceneCanvas, track := {}) -> bool:
	var placement := BattleCutscene.placement(track)
	if placement == "world":
		var target: Variant = BattleCutscene.world_cell(track, sim.map)
		if target == null:
			return false
		var extent := BattleCutscene.world_size(track)
		var center: Vector2
		if is_instance_valid(cutscene_preview_space):
			var projections: Array[Dictionary] = cutscene_map_projections.call(target) if cutscene_map_projections.is_valid() else []
			if projections.is_empty():
				return false
			var projection := projections.back() as Dictionary
			center = projection.at
			extent *= float(projection.zoom)
		else:
			center = to_local(view.to_global(_particle_ground(target.x, target.y)))
		canvas.size = extent
		canvas.position = center - extent * 0.5
	elif is_instance_valid(cutscene_preview_space):
		var bounds := cutscene_preview_space.get_global_rect()
		canvas.position = bounds.position
		canvas.size = bounds.size
	elif placement == "under_hud":
		canvas.size = get_viewport().get_visible_rect().size
	return true

# 世界の位置がある演出だけ、表示ごとのカメラへ座標を問い合わせる。
func _present_cutscene(canvas: CutsceneCanvas, shot: Dictionary) -> void:
	var has_anchors := not BattleCutscene.particle_anchors(shot).is_empty()
	canvas.set_particle_map_projector(_project_cutscene_particle if has_anchors else Callable())
	canvas.present(shot)


func _project_cutscene_particle(anchor: Dictionary) -> Array[Dictionary]:
	var target: Variant = BattleCutscene.particle_anchor_cell(anchor, sim.map)
	if target == null:
		return []
	if cutscene_map_projections.is_valid():
		return cutscene_map_projections.call(target)
	var at: Vector2 = view.get_global_transform_with_canvas() * _particle_ground(target.x, target.y)
	return [{"at": at, "clip": get_viewport().get_visible_rect(), "zoom": camera.zoom.x}]


# 中断や終了では絵を隠す前に音を止める。
func _pause_cutscene(canvas: CutsceneCanvas) -> void:
	canvas.seek(canvas.seconds, false)
	canvas.hide()


# 従来の演出は同じ表示部品を使い回す。重ねる演出より下に置く。
func _update_cutscene(index: int, local_time: float, play_audio: bool, suppress_covering: bool) -> void:
	if index == -1:
		_pause_cutscene(_cutscene)
		_cutscene_item = -1
		return
	if _cutscene == null:
		_cutscene = _add_cutscene_canvas(false)
		_cutscene_layer.move_child(_cutscene, 0)
	_place_cutscene(_cutscene)
	if _cutscene_item != index:
		_cutscene_item = index
		_present_cutscene(_cutscene, _items[index].tr.shot)
	# 通常戦闘の決着後は、結果を隠す従来の全面演出だけ音ごと止める。
	if suppress_covering and _cutscene.draws_opaque_backdrop():
		if _cutscene.visible:
			_pause_cutscene(_cutscene)
		return
	_cutscene.show()
	_cutscene.seek(local_time, play_audio)


func dialogue_active() -> bool:
	return not _dialogue.is_empty()


# 描画の秒ではなく完了した戦闘の刻みで開始する。早送りでも次の刻みに行く前に止まる。
func begin_due_dialogue(tick: int) -> bool:
	if dialogue_active():
		return true
	if not battle_dialogue_enabled or runner != sim.gimmicks:
		return false
	_append_active_gimmicks()
	var due := {}
	for cue in _dialogue_cues:
		if cue.tick <= tick and not _dialogue_completed.has(cue.id) and (due.is_empty() or cue.tick < due.tick):
			due = cue
	if due.is_empty():
		return false
	_begin_dialogue(due)
	return true


func _begin_dialogue(cue: Dictionary) -> void:
	_dialogue = cue
	_dialogue_clock = CutsceneClock.State.new()
	_dialogue_markers = CutsceneClock.effective_stops(cue.track.shot)
	_dialogue_stops = PackedFloat64Array()
	for marker: Dictionary in _dialogue_markers:
		_dialogue_stops.append(marker.time)
	_dialogue_canvas = _add_cutscene_canvas(BattleCutscene.layer_order(cue.track) != null,
		BattleCutscene.placement(cue.track))
	_dialogue_canvas.z_index += 1
	_present_cutscene(_dialogue_canvas, cue.track.shot)
	_dialogue_continue = Button.new()
	_dialogue_continue.name = "BattleDialogueContinue"
	_dialogue_continue.text = "次へ　[Enter]"
	_dialogue_continue.focus_mode = Control.FOCUS_NONE
	_dialogue_continue.pressed.connect(continue_dialogue)
	_dialogue_canvas.add_child(_dialogue_continue)
	_dialogue_continue.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dialogue_continue.offset_left = -152
	_dialogue_continue.offset_top = -54
	_dialogue_continue.offset_right = -16
	_dialogue_continue.offset_bottom = -16
	advance_dialogue(0.0)


func dialogue_choice_active() -> bool:
	return _choice != null


func dialogue_choice_input(event: InputEvent) -> void:
	if _choice != null:
		ChoicePlay.handle_input(_choice, _choice_track, _dialogue_canvas, event, _draw_choice, _decide_choice)


func _draw_choice() -> void:
	_dialogue_canvas.set_choice_state({"track": _choice.band, "cursor": _choice.cursor, "selected": _choice.selected})


func _open_choice() -> void:
	if _choice != null or not _dialogue_clock.waiting:
		return
	var marker: Dictionary = _dialogue_markers[_dialogue_clock.next_stop]
	if not marker.has("choice"):
		return
	for track: Dictionary in _dialogue.track.shot.tracks:
		if track.id == marker.choice and track.kind == "choice" and not track.items.is_empty():
			_choice_track = track
			_choice = ChoicePlay.open(track)
			_draw_choice()
			return


func _decide_choice(index: int) -> void:
	_choice.cursor = index
	_choice.selected = index
	_choice.wait = ChoicePlay.selected_seconds(_choice_track, index)
	_dialogue_clock.choices[ChoicePlay.result_name(_choice_track)] = String(_choice_track.items[index].value)
	_draw_choice()


func _advance_choice(delta: float) -> void:
	if _choice == null or not _choice.is_decided():
		return
	_choice.timer += delta
	if _choice.timer < _choice.wait:
		return
	var label := String(_choice_track.items[_choice.selected].get("goto", ""))
	var target := CutsceneClock.label_time(_dialogue.track.shot, label) if not label.is_empty() else -1.0
	_clear_choice()
	if target >= 0.0:
		CutsceneClock.jump(_dialogue_clock, _dialogue_stops, target)
	else:
		CutsceneClock.release(_dialogue_clock)


func _clear_choice() -> void:
	_choice = null
	_choice_track = {}
	_dialogue_canvas.set_choice_state({})


func advance_dialogue(delta: float) -> void:
	if not dialogue_active():
		return
	CutsceneClock.advance(_dialogue_clock, _dialogue_stops, float(_dialogue.track.shot.duration), delta)
	_advance_choice(delta)
	var clock := {"e": _dialogue_clock.e, "stops": _dialogue_stops, "waits": _dialogue_clock.waits,
		"play_loops": _dialogue_clock.waiting and not _dialogue_clock.finished}
	_dialogue_canvas.visible = _place_cutscene(_dialogue_canvas, _dialogue.track)
	_dialogue_canvas.seek(_dialogue_clock.t, _dialogue_canvas.visible and not _dialogue_clock.waiting and not _dialogue_clock.finished, clock)
	if _dialogue_clock.finished:
		var track: Dictionary = _dialogue.track
		if not _dialogue_clock.choices.is_empty():
			track = track.duplicate()
			track["choice_results"] = _dialogue_clock.choices.duplicate()
		_dialogue_completed[_dialogue.id] = true
		_dialogue = {}
		_pause_cutscene(_dialogue_canvas)
		_dialogue_canvas.queue_free()
		_dialogue_canvas = null
		_dialogue_continue = null
		_dialogue_clock = null
		dialogue_ended.emit(track)
	else:
		_open_choice()
		_dialogue_continue.visible = _dialogue_clock.waiting and _choice == null


func continue_dialogue() -> void:
	if dialogue_active() and _dialogue_clock.waiting and _choice == null:
		CutsceneClock.release(_dialogue_clock)
		advance_dialogue(0.0)


# 戦闘の記録には描画側の状態として保存し、ループの経過時間とクリック待ちも戻す。
func dialogue_state() -> Dictionary:
	var result := {"completed": _dialogue_completed.keys()}
	if dialogue_active():
		result["id"] = _dialogue.id
		result["clock"] = _dialogue_clock.to_dict()
		# 目印で同じ帯へ戻る場合、前回の結果と今回の決定状態を区別する。
		if _choice != null:
			result["choice"] = {"band": _choice.band, "cursor": _choice.cursor,
				"selected": _choice.selected, "timer": _choice.timer}
	return result


func restore_dialogue_state(state: Variant, tick: int) -> void:
	if not state is Dictionary:
		return
	var completed: Variant = state.get("completed", [])
	for cue in _dialogue_cues:
		if cue.tick > tick:
			continue
		if completed is Array and cue.id in completed:
			_dialogue_completed[cue.id] = true
		elif cue.id == state.get("id") and not dialogue_active():
			_begin_dialogue(cue)
			if not dialogue_active():
				continue
			var seconds := float(cue.track.shot.duration)
			var clock: Variant = state.get("clock")
			if _valid_dialogue_clock(clock, seconds):
				_clear_choice()
				_dialogue_clock = CutsceneClock.State.from_dict(clock, seconds)
				advance_dialogue(0.0)
				_restore_choice(state.get("choice"))


func _restore_choice(saved: Variant) -> void:
	if _choice == null or not saved is Dictionary or saved.get("band") != _choice.band:
		return
	var last: int = _choice_track.items.size() - 1
	if _clock_number(saved.get("cursor"), last):
		_choice.cursor = int(saved.cursor)
	if _clock_number(saved.get("selected"), last):
		_decide_choice(int(saved.selected))
		if _clock_number(saved.get("timer"), _choice.wait):
			_choice.timer = float(saved.timer)
	else:
		_draw_choice()


func _valid_dialogue_clock(clock: Variant, duration: float) -> bool:
	if not clock is Dictionary or not _clock_number(clock.get("t"), duration) \
			or not _clock_number(clock.get("e"), INF) or not clock.get("waiting") is bool \
			or clock.get("finished") != false:
		return false
	var waits: Variant = clock.get("waits")
	var next: Variant = clock.get("next_stop")
	if not waits is Array or waits.size() != _dialogue_stops.size() \
			or not waits.all(func(value: Variant) -> bool: return _clock_number(value, INF)) \
			or not _clock_number(next, _dialogue_stops.size()) or next != floorf(next):
		return false
	if clock.get("waiting") == true:
		return int(next) < _dialogue_stops.size() and is_equal_approx(float(clock.t), _dialogue_stops[int(next)])
	return not clock.get("finished", false)


func _clock_number(value: Variant, upper: float) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0.0 and value <= upper


# ---------- 毎フレーム ----------
# t = 戦闘が始まってからの秒（計算の刻み＋端数）
func update(t: float, delta: float, play_cutscene_audio := true, playback_speed := 1.0, suppress_covering := false) -> void:
	_append_active_gimmicks()
	_refresh_ground_particles(t)
	var weather_strength := {}
	var darken := 0.0
	var tint := Color.WHITE
	var shake := 0.0
	for it in _items:
		var tr: Dictionary = it["tr"]
		var tl: float = t - float(it["g"])
		if tl < 0.0:
			continue
		match String(tr["type"]):
			"rain":
				var r: float = Keyframes.sample(tr["keys"], tl)
				weather_strength[it.weather] = maxf(float(weather_strength.get(it.weather, 0.0)), r)
			"screen":
				if tr.has("darken"):
					darken = Keyframes.sample(tr["darken"], tl)
				if tr.has("tint"):
					tint = Keyframes.sample(tr["tint"], tl)
			"sound":
				var p: AudioStreamPlayer = it["player"]
				if timeline_preview:
					p.pitch_scale = playback_speed
					_preview_sound(p, tl - float(tr.at), bool(tr.get("loop", false)), play_cutscene_audio)
				elif tl >= float(tr["at"]) and not p.playing and not it.get("started", false):
					p.play()
					it["started"] = true
				if tr.has("volume"):
					p.volume_db = Keyframes.sample(tr["volume"], tl)
			"shake":
				shake = maxf(shake, Keyframes.sample(tr["keys"], tl))
			"particles":
				if it.has("ground_state"):
					continue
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
	if not _cutscene_cues.is_empty():
		_update_cutscene_layers(t, play_cutscene_audio, suppress_covering)
	# 雷
	var flash := 0.0
	var latest_bolt := -1
	for i in _lightning.size():
		var lightning := _lightning[i]
		var d: float = t - lightning.time
		if timeline_preview and lightning.stream != null:
			_preview_thunder(lightning, d - float(lightning.thunder.get("delay", 0.5)), play_cutscene_audio, playback_speed)
		if d < 0.0 or d > 0.7:
			continue
		# 2回ちらつく光
		var f := maxf(0.0, 1.0 - d / 0.12) + maxf(0.0, 0.7 - absf(d - 0.22) / 0.08) * 0.8
		flash = maxf(flash, f * maxf(0.0, 1.0 - d / 0.7))
		if timeline_preview:
			if latest_bolt < 0 or lightning.time >= _lightning[latest_bolt].time:
				latest_bolt = i
		elif not _fired.has(i):
			_fired[i] = true
			_bolt_seed += 1
			_new_bolt(_bolt_seed)
			var thunder: Dictionary = lightning.thunder
			if not thunder.is_empty():
				_play_later(String(thunder["sound"]), float(thunder.get("delay", 0.5)), float(thunder.get("volume", 0)))
	if latest_bolt >= 0 and _bolt_seed != latest_bolt + 1:
		_bolt_seed = latest_bolt + 1
		_new_bolt(_bolt_seed)
	_flash.color.a = flash * 0.55
	_bolt.alpha = clampf(flash * 1.5, 0.0, 1.0)
	_bolt.queue_redraw()
	var c := tint.lerp(Color.BLACK, darken)
	view.darkness = darken
	_modulate.color = c.lerp(Color(1.3, 1.3, 1.4), clampf(flash * 0.8, 0.0, 1.0))
	if shake <= 0.05:
		camera.offset = Vector2.ZERO
	elif timeline_preview:
		var tick := floori(t * float(runner.rate) + 1e-7)
		_shake_rng.seed = hash(tick)
		camera.offset = Vector2(_shake_rng.randf_range(-1, 1), _shake_rng.randf_range(-1, 1)) * shake
	else:
		camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
	# 雨の波紋は、カメラが映している範囲に出す
	for kind: String in _weather:
		var effect: Dictionary = _weather[kind]
		var r := clampf(float(weather_strength.get(kind, 0.0)), 0.0, 1.0)
		effect.rain.emitting = r > 0.01
		effect.rain.amount_ratio = r
		effect.ripples.emitting = r > 0.05 and kind != "snow"
		effect.ripples.amount_ratio = r
		var vs := get_viewport_rect().size / camera.zoom
		effect.ripples.position = camera.position
		effect.material.emission_box_extents = Vector3(vs.x / 2 + 32, vs.y / 2 + 32, 0)
	# 氾濫のしぶき：新しく水につかったマスから出す
	if _splash != null:
		var fresh: Array[Vector2i] = runner.flooded_recent
		if not fresh.is_empty():
			for i in range(maxi(0, fresh.size() - 96), fresh.size()):
				var cc := fresh[i]
				var p := Vector2(cc) + Vector2(0.5, 0.5)
				_splash_pts.append(view.world(p.x, p.y, view.renderer.ground_at(p.x, p.y)))
			fresh.clear()
			while _splash_pts.size() > 96:
				_splash_pts.pop_front()
			_set_points(_splash, _splash_pts)
			_splash_hold = 0.8
		if timeline_preview:
			var last_tick: int = runner.last_preview_flood_tick
			_splash.emitting = last_tick >= 0 and t < float(last_tick) / runner.rate + 0.8
		else:
			_splash_hold -= delta
			_splash.emitting = _splash_hold > 0.0


# ---------- 雨 ----------
func _make_rain(kind: String) -> Dictionary:
	var vs := get_viewport_rect().size
	var rain := GPUParticles2D.new()
	# 再開時に未来の台本を読み直しても、時刻を評価するまでは降らせない。
	rain.emitting = false
	rain.amount = 1400
	rain.lifetime = 0.9
	rain.preprocess = 1.0
	rain.texture = _tex["rain"]
	rain.position = Vector2(vs.x / 2 + 120, -40)
	rain.visibility_rect = Rect2(-vs.x, -100, vs.x * 2, vs.y + 300)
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
	if kind == "snow":
		# 雪：ゆっくり、ふらふら落ちる白い粒
		var dot := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
		dot.fill(Color(1, 1, 1, 1))
		rain.texture = ImageTexture.create_from_image(dot)
		rain.amount = 900
		rain.lifetime = 7.0
		rain.preprocess = 7.0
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
		rain.visibility_rect = Rect2(-vs.x, -100, vs.x * 2, vs.y * 2)
	rain.process_material = m
	rain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layer.add_child(rain)
	_layer.move_child(rain, 0)
	# 地面の波紋（戦場の中の粒子。カメラについて動く）
	var ripples := GPUParticles2D.new()
	ripples.amount = 500
	ripples.lifetime = 0.45
	ripples.texture = _tex["ripple"]
	ripples.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ripples.visibility_rect = Rect2(-4000, -4000, 8000, 8000)
	ripples.z_index = 2
	var material := ParticleProcessMaterial.new()
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	material.emission_box_extents = Vector3(800, 500, 0)
	material.gravity = Vector3.ZERO
	material.initial_velocity_min = 0
	material.initial_velocity_max = 0
	material.scale_curve = _curve([[0.0, 0.3], [1.0, 1.3]])
	material.color_ramp = _ramp([[0.0, Color(0.85, 0.92, 1.0, 0.0)], [0.15, Color(0.85, 0.92, 1.0, 0.5)], [1.0, Color(0.85, 0.92, 1.0, 0.0)]])
	ripples.process_material = material
	ripples.emitting = false
	add_child(ripples)

	return {"rain": rain, "ripples": ripples, "material": material}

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


# ---------- 土煙・土砂 ----------

# 時刻が進んだ場合だけ論理上の粒を作り直す。停止中の実時間は使わない。
func _refresh_ground_particles(seconds: float) -> void:
	_ground_drawer.visible = show_world_ground_particles
	var frame := snappedf(seconds, 0.000001)
	if frame == _ground_time:
		return
	_ground_time = frame
	var had_particles := not _ground_poses.is_empty()
	_ground_poses = []
	for entry: Dictionary in _ground_tracks:
		_ground_poses.append_array(GroundParticles.sample_prepared(entry.ground_state, frame - float(entry.g)))
	if had_particles or not _ground_poses.is_empty():
		_ground_drawer.queue_redraw()


# 真上・斜め・戦闘の描画が共用する、地面のマスと時間から決まる粒の状態。
func ground_particle_poses() -> Array[Dictionary]:
	return _ground_poses


# 表示先の地面の投影だけを受け取り、見た目は共通の絵と軌跡を描く。
func draw_ground_particles(node: Node2D, project: Callable, zoom := 1.0) -> void:
	if _ground_poses.is_empty():
		return
	var puff: Texture2D = _tex["puff"]
	var chunk: Texture2D = _tex["chunk"]
	var puff_origin := -puff.get_size() * 0.5
	var chunk_origin := -chunk.get_size() * 0.5
	var feet := {}
	for pose: Dictionary in _ground_poses:
		if pose.color.a <= 0.0:
			continue
		var cell: Vector2 = pose.cell
		if not feet.has(cell):
			feet[cell] = project.call(cell.x, cell.y)
		var size: float = pose.scale * zoom
		var at: Vector2 = feet[cell] + pose.offset * zoom
		node.draw_set_transform(at, pose.rotation, Vector2(size, size))
		var dust: bool = pose.preset == "dust"
		node.draw_texture(puff if dust else chunk, puff_origin if dust else chunk_origin, pose.color)
	node.draw_set_transform(Vector2.ZERO)


func _draw_world_ground_particles(node: Node2D) -> void:
	draw_ground_particles(node, _particle_ground)


# 戦場と単独の斜め表示では、その時刻の実際の地面を使って足元を投影する。
func _particle_ground(x: float, y: float) -> Vector2:
	return view.world(x, y, view.renderer.ground_at(x, y))


# 手書き台本で未知のプリセットだったときの、従来の小さい粒。
func _make_fallback_particles() -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.visibility_rect = Rect2(-8000, -8000, 16000, 16000)
	p.emitting = false
	p.z_index = 2
	p.amount = 100
	p.lifetime = 1.0
	p.texture = _tex["drop"]
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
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


# 試験戦闘と二画面で、同じ場所・高さ・コマを計算する。
static func sample_sprite(path: Array, tl: float, tr: Dictionary, step: float) -> Dictionary:
	if path.is_empty():
		return {}
	var t0 := float(path[0][0])
	var t1 := float(path[path.size() - 1][0])
	var appearance: Dictionary = tr.get("appearance", {})
	var tail := maxf(0.0, float(appearance.get("fade", 0.4)))
	if tl < t0 or tl > t1 + tail:
		return {}
	var point := Vector2(float(path[0][1]), float(path[0][2]))
	for i in range(path.size() - 1):
		var a: Array = path[i]
		var b: Array = path[i + 1]
		var next := Vector2(float(b[1]), float(b[2]))
		if tl <= float(b[0]):
			var k := clampf((tl - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0.0, 1.0)
			if a.size() > 3:
				k = Keyframes.ease_t(String(a[3]), k, a[4] if a.size() > 4 else null)
			point = Vector2(float(a[1]), float(a[2])).lerp(next, k)
			break
		point = next
	var hop := absf(sin(tl * 9.0)) * float(appearance.get("bounce", 3.0)) * clampf(t1 - tl, 0.0, 1.0)
	var lift := float(appearance.get("lift", 10 if not tr.has("appearance") else 0))
	var fade := clampf((t1 + tail - tl) / tail, 0.0, 1.0) if tail > 0 else 1.0
	return {"point": point, "lift": lift + hop * step, "fade": fade,
		"frame_time": tl - t0 if tr.has("playback") or tr.has("frames") else tl}


func _move_sprite(sp: Dictionary, tl: float, tr: Dictionary) -> void:
	var s: Sprite2D = sp["node"]
	var sh: Sprite2D = sp["shadow"]
	var pose := sample_sprite(sp["path"], tl, tr, view.step) if show_map_sprites else {}
	var appearance: Dictionary = tr.get("appearance", {})
	s.visible = not pose.is_empty()
	sh.visible = s.visible and bool(appearance.get("shadow", true))
	if not s.visible:
		return
	var p: Vector2 = pose.point
	var g: float = view.renderer.ground_at(p.x, p.y)
	var foot: Vector2 = view.world(p.x, p.y, g)
	sh.position = foot
	s.position = foot + Vector2(0, -pose.lift)
	s.frame = frame_at(tr, pose.frame_time, s.hframes)
	s.modulate.a = pose.fade
	sh.modulate.a = 0.55 * pose.fade


# ---------- 雷 ----------
func _new_bolt(bolt_number: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = bolt_number * 7919
	var vs := get_viewport_rect().size
	var p := Vector2(rng.randf_range(vs.x * 0.15, vs.x * 0.85), -10)
	var pts := PackedVector2Array([p])
	var end_y := rng.randf_range(vs.y * 0.35, vs.y * 0.7)
	while p.y < end_y:
		p += Vector2(rng.randf_range(-38, 38), rng.randf_range(18, 46))
		pts.append(p)
	_bolt.pts = pts


# 下見は壁時計のタイマーを使わず、音が届く時刻と長さを台本の時刻で判定する。
func _preview_thunder(lightning: Dictionary, age: float, audible: bool, playback_speed: float) -> void:
	var player: AudioStreamPlayer = lightning.get("player")
	if not audible or age < 0.0 or age >= lightning.stream.get_length():
		if player != null:
			player.stop()
			player.queue_free()
			lightning.erase("player")
		return
	if player == null:
		player = AudioStreamPlayer.new()
		player.bus = "SE" if AudioServer.get_bus_index("SE") >= 0 else "Master"
		player.stream = lightning.stream
		player.volume_db = float(lightning.thunder.get("volume", 0))
		add_child(player)
		lightning.player = player
		player.pitch_scale = playback_speed
		player.play(age)
	else:
		player.pitch_scale = playback_speed


# 下見中は再開位置から聞き、停止・時間外では過去の音を鳴らさない。
func _preview_sound(player: AudioStreamPlayer, age: float, looped: bool, audible: bool) -> void:
	var length := player.stream.get_length() if player.stream != null else 0.0
	if not audible or age < 0.0 or length <= 0.0 or (not looped and age >= length):
		if player.playing:
			player.stop()
	elif not player.playing:
		player.play(fmod(age, length) if looped else age)


func _play_later(sound: String, delay: float, vol: float) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "SE" if AudioServer.get_bus_index("SE") >= 0 else "Master"   # 効果音の音量の設定に従う
	p.stream = _load_sound(sound, false)
	p.volume_db = vol
	add_child(p)
	# 戦場が消えても、タイマーに破棄したノードを捕捉させない。
	get_tree().create_timer(delay).timeout.connect(_start_delayed_sound.bind(p.get_instance_id()))


# 同じ表示で台本を替えたときも、古い音の番号から別の音を再生しない。
func _start_delayed_sound(player_id: int) -> void:
	var player := instance_from_id(player_id) as AudioStreamPlayer
	if player != null and player.is_inside_tree() and not player.is_queued_for_deletion():
		player.finished.connect(player.queue_free)
		player.play()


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
