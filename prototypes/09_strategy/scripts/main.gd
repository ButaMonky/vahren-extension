# 試作の入り口。データを読み、計算と表示をつなぎ、操作を受け付ける。
#
# 操作（青の陣営）
#  - 左クリック：ユニットをクリックすると、その部隊を選ぶ（Shift を押しながらで追加）。何もない所なら選ぶのをやめる
#  - 左ドラッグ：四角で囲んだ部隊をまとめて選ぶ
#  - 右クリック：選んだ部隊に命令。敵のユニットの上なら「その部隊を攻撃」、地面なら「そこへ移動」
#  - 命令していない部隊は CPU が動かす（[C] で青の CPU を切る）
extends Node2D

const DataLoader := preload("res://scripts/data_loader.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const TerrainLua := preload("res://scripts/terrain_lua.gd")
const BattleView := preload("res://scripts/battle_view.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const Minimap := preload("res://scripts/minimap.gd")
const GimmickView := preload("res://scripts/gimmick_view.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const BattleTime := preload("res://scripts/battle_time.gd")

const ZOOMS := [1, 2, 3, 4]       # ドット絵がにじまないよう、整数倍だけ
# 速さの段階。保存は段階の番号なので、新しい段階は後ろに足す（前の番号の意味を変えない）。
const SPEEDS := [1, 2, 4, 8, 16]
const PLAYER_TEAM := 0


const MoveLine := preload("res://scripts/battle_move_line.gd")


# 左ドラッグ中の四角を画面に描く
class BoxOverlay extends Control:
	var start := Vector2.ZERO
	var now := Vector2.ZERO
	var active := false
	func _draw() -> void:
		if not active:
			return
		var r := Rect2(start, now - start).abs()
		draw_rect(r, Color(1, 1, 0.5, 0.12))
		draw_rect(r, Color(1, 1, 0.5, 0.9), false, 1.0)


# 右クリック長押しドラッグで引いている線
class MoveLineOverlay extends Control:
	var start := Vector2.ZERO
	var now := Vector2.ZERO
	var active := false
	func _draw() -> void:
		if not active:
			return
		var col := Color(1, 0.67, 0, 0.95)
		var v := now - start
		if v.length() < 1.0:
			return
		var dir := v.normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_line(start, now, col, 2.0)
		draw_line(now, now - dir * 14.0 + side * 7.0, col, 2.0)
		draw_line(now, now - dir * 14.0 - side * 7.0, col, 2.0)
		draw_line(start - side * 60.0, start + side * 60.0, col, 2.0)
		draw_circle(start, 4.0, col)


# マップ切り替えの演出：画面が白く光り、光の筋が広がる（神々しい光）
class HolyFlash extends Control:
	var amount := 0.0          # 0〜1（白さ）
	var spin := 0.0
	func _process(d: float) -> void:
		spin += d * 0.4
		queue_redraw()
	func _draw() -> void:
		if amount <= 0.001:
			return
		var c := size / 2.0
		var r := size.length()
		# 光の筋
		for i in 12:
			var a := spin + TAU * i / 12.0
			var w := 0.07 + 0.03 * sin(spin * 3.0 + i)
			var p1 := c + Vector2(cos(a - w), sin(a - w)) * r
			var p2 := c + Vector2(cos(a + w), sin(a + w)) * r
			draw_colored_polygon(PackedVector2Array([c, p1, p2]), Color(1.0, 0.97, 0.85, 0.35 * minf(1.0, amount * 2.0)))
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.99, 0.95, clampf(amount, 0.0, 1.0)))


var data := {}
var tileset: TilesetRes
var _tile_model: Dictionary = {}
var sim
var view
var camera := Camera2D.new()
# 地図の遠景（#1793）。地形の奥に画面固定で描く。遠景の無い地図では何も出さない。
var backdrop := preload("res://scripts/map_backdrop_layer.gd").new()
var hud := Label.new()
var end_label := Label.new()     # 戦略から来た戦闘が終わったときの案内
var minimap := Minimap.new()
var box := BoxOverlay.new()
var gimmick_view := GimmickView.new()
var holy := HolyFlash.new()
var _flash_in := 0.0          # 白くなるまでの残り時間（秒）
var _flash_len := 1.0
var _flash_out := 0.0         # 白さが引くまでの残り時間（秒）
const FLASH_OUT := 1.6
var seed_value := 12345
var zoom_i := 1
var speed_i := 0
# この戦闘で終了したカットシーンの結果。途中保存にも含める。
var dialogue_choice_results := {}
var paused := false
var _acc := 0.0
var _panning := false
var _left_down := false
var _right_down := false
var _right_start := Vector2.ZERO
var _right_start_world := Vector2.ZERO
var move_line := MoveLineOverlay.new()
var _left_start := Vector2.ZERO
var _left_start_world := Vector2.ZERO   # 左ボタンを押した点の戦場の位置（押した時のカメラで直す。右クリックと同じ）
var _fps_t := 0.0
var _fps_frames := 0
var _fps := 0.0
var _step_ms := 0.0
const HitLog := preload("res://scripts/battle_hit_log.gd")
const RewindEffect := preload("res://scripts/battle_rewind_effect.gd")
const BattleCutin := preload("res://scripts/battle_cutin.gd")
const BattleUnitInfo := preload("res://scripts/battle_unit_info.gd")
const UnitProfilePanel := preload("res://scripts/unit_profile_panel.gd")
var _hit_log: HitLog
var _save_status: Label
var _save_prepare_ms := 0.0
var _can_retreat := true
var _personal_defense := false
# 戦闘のイベントの入口（#1603 段階 H4）。合図の Lua の battle_event("名前") で戦闘が止まる間の受け手。
#   差し込めば（外のイベント側が）その要求 {"seq", "name", "unit", ...} を受け取り、終えたら sim.finish_battle_event(seq) を呼ぶまで
#   戦闘は止まったまま。差し込まなければ仮の受け手が1フレーム後に終える（イベント側が無いので警告つき）。
var battle_event_handler := Callable()
var _battle_event_dispatched := -1             # 受け手へ渡した最後の要求の通し番号
var _battle_event_warned := {}                 # 仮の受け手の警告を出したイベント名
var _battle_event_warn_log: Array[String] = [] # 警告を出したイベント名（出した順。試験で数える）


func _ready() -> void:
	# 戦略画面から来たときは、渡された戦闘の設定を使う（種も戦略が決める）
	var req: Dictionary = Bridge.battle_request
	var resumed: Dictionary = Bridge.restored_battle
	Bridge.restored_battle = {}
	# 編成画面（Bridge.test_battle）から来たときは、その編成で始める。
	var picked: Dictionary = Bridge.test_battle.get("stage", {}) if req.is_empty() else {}
	data = DataLoader.load_all(req.get("stage", picked)) if resumed.is_empty() else resumed.data
	if data.is_empty():
		push_error("試験戦闘の地図を読み込めませんでした")
		get_tree().quit(1)
		set_process(false)
		return
	if not req.is_empty():
		seed_value = int(req["stage"]["_seed"]) & 0x7fffffff
		if Bridge.core != null and int(req.stage.get("_attack_team", PLAYER_TEAM)) != PLAYER_TEAM:
			var attack: Dictionary = req.attack
			_personal_defense = not String(req.stage.get("_player_person", "")).is_empty() and attack.defenders.size() > 1
			_can_retreat = not _personal_defense and not Bridge.core.retreat_destinations(attack.to, attack.defender).is_empty()
	elif not picked.is_empty() and resumed.is_empty():
		# 編成画面のテスト戦闘は始めるたびに乱数の種を変える（原作も戦闘ごとに乱数が違う。#2243）。
		# 種を書いた編成はその種を使う。R のやり直しは同じ種のまま（不具合の再現用）。
		seed_value = (int(picked["_seed"]) if picked.has("_seed") else randi()) & 0x7fffffff
	tileset = TilesetRes.new()
	tileset.setup(data["tileset"])
	_tile_model = {"world": String(data.map.get("world", ""))}
	for key: String in [DataLoader.TerrainAssets.FIELD, DataLoader.TerrainAssets.ORIGIN]:
		if data.map.has(key):
			_tile_model[key] = data.map[key]
	view = BattleView.new()
	view.windowed_terrain = true
	view.restrict_object_atlas = true
	add_child(backdrop)
	add_child(view)
	add_child(camera)
	add_child(gimmick_view)
	gimmick_view.dialogue_ended.connect(_finish_battle_dialogue)
	var fl := CanvasLayer.new()
	fl.layer = 1
	add_child(fl)
	holy.set_anchors_preset(Control.PRESET_FULL_RECT)
	holy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.add_child(holy)
	var layer := CanvasLayer.new()
	layer.layer = 2   # 雨や雷の光（layer 1）より上に、文字とミニマップを出す
	add_child(layer)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	hud.add_theme_font_override("font", font)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	hud.position = Vector2(12, 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(box)
	move_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	move_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(move_line)
	level_up_overlay.main_node = self
	level_up_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	level_up_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(level_up_overlay)
	layer.add_child(rewind_effect)
	layer.add_child(cutin_view)
	layer.add_child(hud)
	unit_info.set_font(font)
	layer.add_child(unit_info)
	profile_panel.set_font(font)
	profile_panel.face_colorkey = data.stage.get("face_colorkey")
	profile_panel.position = Vector2(12, 120)
	layer.add_child(profile_panel)
	layer.add_child(minimap)
	end_label.add_theme_font_override("font", font)
	end_label.add_theme_font_size_override("font_size", 40)
	end_label.add_theme_color_override("font_outline_color", Color.BLACK)
	end_label.add_theme_constant_override("outline_size", 10)
	end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	end_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_label.visible = false
	layer.add_child(end_label)
	if not req.is_empty() and Bridge.core != null:
		_build_battle_save_bar()
	if resumed.is_empty():
		_restart(seed_value)
		camera.position = view.map_center()
	else:
		sim = resumed.sim
		_setup_battle_view()
		_restore_battle_view(resumed.view)
		paused = not gimmick_view.dialogue_active()
		_save_status.text = "保存した戦闘を再開しました。Spaceで続けます。" if paused else ""
	# 戦闘の曲：城の地図（城門などの持ち主つきの物がある）なら城の曲、ボスがいればボスの曲
	var boss := false
	for s in data["stage"]["squads"]:
		if String(s["leader"]) == "boss":
			boss = true
	var castle := String(data["stage"]["map"]).contains("castle")
	var cue := "battle_boss" if boss and Audio.cues.has("battle_boss") else ("battle_castle" if castle else "battle_field")
	var map_bgm := String(data["map"].get("bgm", ""))
	if map_bgm != "" and Audio.cues.has(map_bgm):   # 地図で曲を決めていれば、それを使う
		cue = map_bgm
	Audio.cue(cue, {"sync": "now", "fade": 1.0})
	_apply_zoom()


func _restart(p_seed: int) -> void:
	seed_value = p_seed
	# やり直したら前の「勝利／敗北」の表示を消す（残ると、戦闘中に敗北と出続ける）
	end_label.visible = false
	var battle_input: Dictionary = Bridge.battle_request.get("stage", data.stage)
	sim = ActiveBattle.make_sim(data, seed_value, battle_input)
	if is_instance_valid(_save_status):
		var t0 := Time.get_ticks_usec()
		sim.prepare_checkpoint()
		_save_prepare_ms = (Time.get_ticks_usec() - t0) / 1000.0
		_save_status.text = ""
	_setup_battle_view()


# 復元後は保存された地形と戦闘の計算から画面を組み立てる。
func _setup_battle_view() -> void:
	dialogue_choice_results.clear()
	# 画面のある戦闘は戦闘のイベントを待つ（途中保存で待っていた要求は知らせ直す）。
	sim.auto_finish_battle_events = false
	sim.play_classic_sounds = true   # 原作式の技の効果音（#1776）
	if not sim.battle_event_requested.is_connected(_on_battle_event_requested):
		sim.battle_event_requested.connect(_on_battle_event_requested)
	_battle_event_dispatched = -1
	sim.battle_event_reannounce()
	# 技の付け替え・Lua の変身・巻き戻しで姿が替わった人の絵を替える（段階 S5、覚醒と同じ入口）。
	if not sim.unit_form_changed.is_connected(_on_unit_form_changed):
		sim.unit_form_changed.connect(_on_unit_form_changed)
	if is_instance_valid(_hit_log) and _hit_log.visible:
		_start_hit_log()
	var m = sim.map
	view.effect_defs = data["effects"]
	_sync_tiles_for(m)
	view.setup(sim, tileset)
	# 物を作るの試しの戦場は、当たりと描く順の点を最初から出す（B キーで消せる）
	if bool(data.map.get("_object_trial", false)): view.set_collision(true)
	backdrop.sync(m, true)
	view.selected = {}
	minimap.setup(view, camera, m.terrain_defs)
	view.minimap = minimap
	gimmick_view.battle_dialogue_enabled = true
	gimmick_view.apply_player_audio_settings = not Bridge.battle_request.is_empty()
	gimmick_view.setup(view, camera)
	_acc = 0.0


# 戦略から始めた戦闘は、全面演出中も中断できるよう演出より上に保存操作を置く。
func _build_battle_save_bar() -> void:
	var save_layer := CanvasLayer.new()
	save_layer.name = "BattleSaveLayer"
	save_layer.layer = GimmickView.CUTSCENE_LAYER + 1
	add_child(save_layer)
	var bar := HBoxContainer.new()
	bar.name = "BattleSaveBar"
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	bar.offset_left = 12
	bar.offset_top = -54
	bar.offset_bottom = -12
	save_layer.add_child(bar)
	var save := Button.new()
	save.text = "戦闘を保存（F5）"
	save.pressed.connect(_save_battle.bind(false))
	bar.add_child(save)
	var suspend := Button.new()
	suspend.text = "保存してタイトルへ"
	suspend.pressed.connect(_save_battle.bind(true))
	bar.add_child(suspend)
	_save_status = Label.new()
	_save_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_save_status.add_theme_constant_override("outline_size", 5)
	bar.add_child(_save_status)


# 入力が届く時点は処理済みの刻み。保存成功後だけ中断できる。
func _save_battle(suspend: bool) -> void:
	if not is_instance_valid(_save_status):
		return
	# 保存ボタンに残ったフォーカスで、会話の Enter が保存操作にならないようにする。
	if gimmick_view.dialogue_active():
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and focused.get_parent() == _save_status.get_parent():
			focused.release_focus()
	if not Bridge.save_active_battle(sim, seed_value, _battle_view_state(), data.get(TerrainLua.SAVED_EFFECTS, [])):
		_save_status.text = Bridge.save_problem
		return
	_save_status.text = "戦闘をすばやく 0 に保存しました。"
	if suspend:
		Bridge.core = null
		Bridge.battle_request.clear()
		Bridge.battle_result.clear()
		Bridge.battle_save_id = ""
		get_tree().change_scene_to_file("res://scenes/strategy.tscn")


func _battle_view_state() -> Dictionary:
	var at: Vector2 = view.screen_to_map(camera.position)
	return {"x": at.x, "y": at.y, "zoom": zoom_i, "speed": speed_i,
		"choice_results": dialogue_choice_results.duplicate(), "dialogue": gimmick_view.dialogue_state()}


# 保存した位置を現在の高さで表示し、燃焼中の物にだけ今の火を出す。
func _restore_battle_view(saved: Variant) -> void:
	camera.position = view.map_center()
	if saved is Dictionary:
		if saved.get("choice_results") is Dictionary:
			dialogue_choice_results = saved.choice_results.duplicate()
		gimmick_view.restore_dialogue_state(saved.get("dialogue"), sim.tick)
		var x: Variant = saved.get("x")
		var y: Variant = saved.get("y")
		if (x is float or x is int) and (y is float or y is int) and is_finite(float(x)) and is_finite(float(y)):
			var at := Vector2(clampf(x, 0.0, sim.map.width - 0.01), clampf(y, 0.0, sim.map.height - 0.01))
			camera.position = view.world(at.x, at.y, view.renderer.ground_at(at.x, at.y))
		var zoom: Variant = saved.get("zoom", zoom_i)
		var speed: Variant = saved.get("speed", speed_i)
		if (zoom is float or zoom is int) and is_finite(float(zoom)):
			zoom_i = int(clampf(zoom, 0, ZOOMS.size() - 1))
		if (speed is float or speed is int) and is_finite(float(speed)):
			speed_i = int(clampf(speed, 0, SPEEDS.size() - 1))
	for item: Dictionary in sim.structures.list:
		if item.state == "burning":
			view.on_object_state(item.ob, "burning")
	for item: Dictionary in sim.scenery.list:
		var ob: Dictionary = item.ob
		var state: String = item.get("life_state", "")
		if (ob.get("state", "") if state.is_empty() else state) == "burning":
			view.on_object_state(ob, "burning")


# 戦闘中のレベルアップの表示：ユニットの頭の上に「Lv UP」を少しのあいだ浮かべる（転職できるなら印も）。
class LevelUpOverlay extends Control:
	const SHOW_SEC := 1.6
	var popups: Array = []   # [ユニット番号, レベル, 転職できるか, 残り秒]
	var main_node: Node
	func add(unit: int, level: int, can_change: bool) -> void:
		for row: Array in popups:
			if row[0] == unit:
				row[1] = level
				row[2] = row[2] or can_change
				row[3] = SHOW_SEC
				return
		popups.append([unit, level, can_change, SHOW_SEC])
	func _process(d: float) -> void:
		if popups.is_empty():
			return
		for row: Array in popups:
			row[3] -= d
		popups = popups.filter(func(row: Array) -> bool: return row[3] > 0.0)
		queue_redraw()
	func _draw() -> void:
		if main_node == null or main_node.sim == null or main_node.view == null:
			return
		var font := get_theme_default_font()
		var xf: Transform2D = main_node.get_viewport().get_canvas_transform()
		for row: Array in popups:
			var unit: int = row[0]
			if unit >= main_node.sim.n or main_node.sim.alive[unit] == 0:
				continue
			var rise := (SHOW_SEC - float(row[3])) * 18.0
			var at: Vector2 = xf * main_node.view.foot_of(unit) + Vector2(0, -44.0 - rise)
			var alpha := clampf(float(row[3]) / 0.5, 0.0, 1.0)
			var text := "Lv UP %d" % int(row[1])
			if row[2]:
				text += "  転職できる"
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string_outline(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, alpha))
			draw_string(font, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.9, 0.3, alpha))


var level_up_overlay := LevelUpOverlay.new()
var rewind_effect := RewindEffect.new()   # 巻き戻しの青い膜と「◀◀ n秒もどった」（#1427 ③）
var unit_info := BattleUnitInfo.new()     # 一時停止中にマウスを重ねたユニットの情報（簡易）
var profile_panel := UnitProfilePanel.new()   # 一時停止中にクリックしたユニットの情報パネル（詳しい）
var cutin_view := BattleCutin.new()       # 原作式の技のカットイン（#1923）。stop の間は戦闘を止める
var _tab_fade := false   # Tab を押している間、木などを薄くしている

# 要求が出た知らせ。受け手へ渡すのは _process の _battle_event_pump（ギミックの会話が先）。
func _on_battle_event_requested(_request: Dictionary) -> void:
	pass


# 待っている先頭の要求を受け手へ渡す。待っている間は true（戦闘を進めない）。ギミックの会話の間は渡さない（会話が先）。
func _battle_event_pump() -> bool:
	var head: Dictionary = sim.battle_event_waiting()
	if head.is_empty():
		return false
	if gimmick_view.dialogue_active():
		return true
	var seq := int(head.seq)
	if seq != _battle_event_dispatched:
		_battle_event_dispatched = seq
		if battle_event_handler.is_valid():
			battle_event_handler.call(head)
		else:
			_battle_event_provisional(head)
	return not sim.battle_event_waiting().is_empty()


# イベント側がつながるまでの仮の受け手：名前ごとに1回警告して、1フレーム後に終える。
func _battle_event_provisional(request: Dictionary) -> void:
	var event_name := String(request.name)
	if not _battle_event_warned.has(event_name):
		_battle_event_warned[event_name] = true
		_battle_event_warn_log.append(event_name)
		push_warning("イベント「%s」はまだイベント側につながっていません。戦闘を続けます。" % event_name)
	get_tree().process_frame.connect(_battle_event_finish_later.bind(sim, int(request.seq)), CONNECT_ONE_SHOT)


func _battle_event_finish_later(target: Object, seq: int) -> void:
	if target == sim:
		sim.finish_battle_event(seq)


func _process(delta: float) -> void:
	var in_dialogue := gimmick_view.dialogue_active()
	# Ctrl を押している間は、クリック待ちの会話をどんどん進める（スキップ）
	if in_dialogue and Input.is_key_pressed(KEY_CTRL):
		gimmick_view.continue_dialogue()
	if not in_dialogue and not paused and sim.winner == -1:
		in_dialogue = gimmick_view.begin_due_dialogue(sim.tick)
	# 戦闘のイベントを待っている間は、会話の時と同じく刻みを進めない（ギミックの会話が先）。
	var event_wait := _battle_event_pump()
	# カットイン（#1923）の stop が出ている間も刻みを進めない。
	if not paused and not in_dialogue and not event_wait and not cutin_view.holds_battle():
		_acc += delta * SPEEDS[speed_i]
		var step_t: float = sim.dt
		var guard := 0
		# 1コマで進める刻みの上限。速いときほど多く進める（×16 で 60 コマ/秒なら 1コマ 8 刻み。余裕を見て2倍まで）。
		var guard_max := maxi(8, int(SPEEDS[speed_i]) * 2)
		while _acc >= step_t and guard < guard_max:
			_acc -= step_t
			var t0 := Time.get_ticks_usec()
			sim.step()
			if is_instance_valid(_hit_log) and _hit_log.visible:
				_hit_log.record(sim)
			_step_ms = _step_ms * 0.9 + (Time.get_ticks_usec() - t0) / 1000.0 * 0.1
			view.on_step()
			guard += 1
			if gimmick_view.runner != sim.gimmicks or (sim.winner == -1 and gimmick_view.begin_due_dialogue(sim.tick)):
				in_dialogue = gimmick_view.dialogue_active()
				break
			if not sim.battle_event_waiting().is_empty():
				event_wait = true
				break
			if _stop_cutin_queued():
				_acc = 0.0   # 止まる前の遅れは捨てる（再開したときにまとめて進めない）
				break
		if in_dialogue or event_wait or guard >= guard_max:
			_acc = 0.0   # 計算が追いつかないときは、遅れを捨てる（ゆっくり進む）
	# 計算側からの知らせ（マップの切り替え）
	for ev in sim.view_events:
		match String(ev["type"]):
			"switch_begin":
				_flash_len = maxf(0.05, float(ev["ticks"]) * sim.dt / float(SPEEDS[speed_i]))
				_flash_in = _flash_len
			"switch_done":
				_rebuild_after_switch()
			"level_up":
				level_up_overlay.add(int(ev["id"]), int(ev["level"]), bool(ev.get("can_change", false)))
			"rewind":
				rewind_effect.show_rewind(int(ev["seconds"]))
			"object_state", "scenery_state":
				if ev.get("map", sim.map) != sim.map: continue
				var ob: Dictionary = ev["ob"] if ev.has("ob") else sim.structures.list[int(ev["index"])]["ob"]
				var previous_def: Dictionary = ev.get("previous_def", {})
				view.on_object_state(ob, String(ev["state"]), previous_def)
				match String(ev["state"]):
					"broken":
						var broken_def: Dictionary = ob.def if previous_def.is_empty() else previous_def
						# 物の定義の壊れる音（break_sound）があればそれ、無ければ大きさで決めた音
						var own := String(broken_def.get("break_sound", ""))
						Audio.se(own if own != "" else ("collapse" if int(broken_def.get("hp", 0)) >= 500 else "break"))
					"burning": Audio.se("fire")
			"object_flags":
				# イベント・Lua で物を止めた・子を出す出さないを変えた（#3120）
				if ev.get("map", sim.map) == sim.map: view.on_object_flags(ev["ob"])
			"sound":
				Audio.se_classic(String(ev["name"]))
			"object_sound":
				Audio.se(String(ev["name"]))   # 物に当たった音（定義の hit_sound）
			"object_hit":
				# 当たると光る・揺れる（定義の hit_flash・hit_shake）
				if ev.get("map", sim.map) == sim.map: view.on_object_hit(sim.structures.list[int(ev["index"])]["ob"])
			"object_blast":
				view.blast(ev["center"], float(ev["radius"]))   # 物の爆発（定義の break_blast）
				Audio.se(String(ev["sound"]) if String(ev.get("sound", "")) != "" else "collapse")
			"cutin":
				# カットイン（#1923）：使った人と反対の側に一枚絵を出す。
				var unit := int(ev.get("unit", -1))
				var caster_left := true
				if unit >= 0 and unit < sim.n:
					caster_left = (view.get_global_transform_with_canvas() * Vector2(view.foot_of(unit))).x < get_viewport().get_visible_rect().size.x * 0.5
				cutin_view.show_cutin(ev, caster_left)
			"line":
				# 台詞（#1805・#1818）：画面の下に顔の絵つきの窓を出し、声があれば鳴らす。
				view.show_line(int(ev["unit"]), String(ev["text"]), String(ev.get("face", "")), int(ev.get("frames", 50)), ev.get("face_key"))
				if not String(ev["voice"]).is_empty():
					Audio.se(String(ev["voice"]), {"priority": true})   # 台詞の声は効果音より先に鳴らす（#1852）。重ねて鳴らす（作者の判断、#1866）
	sim.view_events.clear()
	if _flash_in > 0.0:
		_flash_in = maxf(0.0, _flash_in - delta)
		var k := 1.0 - _flash_in / _flash_len
		holy.amount = k * k
	elif _flash_out > 0.0:
		_flash_out = maxf(0.0, _flash_out - delta)
		holy.amount = pow(_flash_out / FLASH_OUT, 1.5)
	else:
		holy.amount = 0.0
	# 壊れた物で変わったマス
	if not sim.object_cells_changed.is_empty():
		view.terrain_changed(sim.object_cells_changed)
		sim.object_cells_changed.clear()
	# マップギミックで変わった地形を、表示に知らせる（描き直しは1フレームに1回まとめて）
	if not sim.gimmicks.changed.is_empty():
		view.terrain_changed(sim.gimmicks.changed)
		sim.gimmicks.changed.clear()
	if in_dialogue:
		_acc = 0.0
		_left_down = false
		_panning = false
		_cancel_move_line()
		if box.active:
			box.active = false
			box.queue_redraw()
		gimmick_view.advance_dialogue(delta)
	var battle_delta := 0.0 if in_dialogue or event_wait else delta
	gimmick_view.update(sim.tick * sim.dt + (0.0 if paused or in_dialogue or event_wait else _acc), battle_delta,
		not paused and not in_dialogue and not event_wait, 1.0, sim.winner != -1 and not Bridge.battle_request.is_empty())
	# 全面演出が隠す描画だけ省く。戦闘と戦場の更新はそのまま続ける。
	var show_battle := not gimmick_view.covers_battle_view()
	view.visible = show_battle
	(hud.get_parent() as CanvasLayer).visible = show_battle and not in_dialogue
	# Tab を押している間は、木・飾りをまとめて網点で薄くする（部隊を見失ったとき）
	var typing := is_instance_valid(_hit_log) and _hit_log.editing_filter()
	var tab := not typing and Input.is_key_pressed(KEY_TAB)
	if tab != _tab_fade:
		_tab_fade = tab
		view.set_fade_all(0.7 if tab else 0.0)
	var pan := Vector2(
		Input.get_axis("ui_left", "ui_right") + float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		Input.get_axis("ui_up", "ui_down") + float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if not typing and not in_dialogue:
		camera.position += pan * 600.0 * delta / camera.zoom.x
	# 画面に映っている範囲（少し広めに）。この外のユニットや木は描かない
	var vs := get_viewport_rect().size / camera.zoom
	view.cull_rect = Rect2(camera.position - vs / 2 - Vector2(64, 64), vs + Vector2(128, 200))
	# 倒れた部隊は選択から外す
	for sid in view.selected.keys():
		if sim.squad_alive[sid] == 0:
			view.selected.erase(sid)
	view.advance(battle_delta)
	# 一時停止中は、マウスを重ねたユニットの情報を出す（簡易）。
	if paused and show_battle and not in_dialogue:
		var to_screen: Transform2D = view.get_global_transform_with_canvas()
		unit_info.update_hover(sim, get_viewport().get_mouse_position(),
			func(i: int) -> Vector2: return to_screen * _info_point(i))
	elif unit_info.visible:
		unit_info.hide_info()
	if not paused and profile_panel.visible:
		profile_panel.hide()
	_fps_t += delta
	_fps_frames += 1
	if _fps_t >= 0.5:
		_fps = _fps_frames / _fps_t
		_fps_t = 0.0
		_fps_frames = 0
	_update_hud()
	if not Bridge.battle_request.is_empty() and sim.winner != -1:
		var att := int(Bridge.battle_request["stage"]["_attack_team"])
		var won: bool = (sim.winner == att) == (att == PLAYER_TEAM)
		var result := end_result_text(sim.winner, won, _mutual_destruction())
		end_label.text = result + "\n[Enter] 戦略画面へ戻る"
		if not end_label.visible:
			if won:
				Audio.cue("victory", {"sync": "bar", "fade": 1.0})
			else:
				Audio.stop_music({"fade": 3.0})
		end_label.visible = true
	minimap.position = Vector2(get_viewport_rect().size.x - minimap.size.x - 12, 12)


# 地図が切り替わったら（画面が真っ白な間に）表示を作り直す。カメラは同じ地図の位置を映し続ける
func _rebuild_after_switch() -> void:
	var at: Vector2 = view.screen_to_map(camera.position)
	_sync_tiles_for(sim.map)
	view.setup(sim, tileset)
	backdrop.sync(sim.map, true)
	view.selected = {}
	minimap.setup(view, camera, sim.map.terrain_defs)
	view.minimap = minimap
	gimmick_view.setup(view, camera)
	at = Vector2(clampf(at.x, 0.0, sim.map.width - 0.01), clampf(at.y, 0.0, sim.map.height - 0.01))
	camera.position = view.world(at.x, at.y, view.renderer.ground_at(at.x, at.y))
	holy.amount = 1.0
	_flash_in = 0.0
	_flash_out = FLASH_OUT


# 地図に付いたタイルは、世界名が同じでも同梱内容または参照元が変われば読み直す。
func _sync_tiles_for(battle_map) -> void:
	var model: Dictionary = battle_map.terrain_asset_model()
	if _tile_model == model:
		return
	_tile_model = model
	var assets := DataLoader.TerrainAssets
	tileset = TilesetRes.new()
	tileset.setup(assets.tileset(model, DataLoader.load_json(assets.TILESET), battle_map.terrain_library_root))


# 戦略画面へ戻る。手動で退却した場合は相手の勝ちとする。
func _back_to_strategy() -> void:
	var withdrawing: bool = sim.winner == -1
	if withdrawing and not _can_retreat:
		if is_instance_valid(_save_status):
			_save_status.text = "本人の命令では味方全体を退却させられません。" if _personal_defense else "つながる自領がないため退却できません。"
		return
	var stage: Dictionary = Bridge.battle_request["stage"]
	var res := StrategyBattle.collect(sim, stage)
	if withdrawing:
		res["winner"] = "defend" if int(stage._attack_team) == PLAYER_TEAM else "attack"
		res["retreat"] = true
	if not dialogue_choice_results.is_empty():
		res["choice_results"] = dialogue_choice_results.duplicate()
	Bridge.battle_result = res
	get_tree().change_scene_to_file("res://scenes/strategy.tscn")


# 両軍が同じ刻みに全滅した（相打ち）か。戦闘の計算（C++）は相打ちも時間切れと同じ値（2）で返し、
#   守り側の勝ちとする。勝敗は変えず、両陣営の生き残りが 0 かどうかを読むだけで見分ける（表示の文言用）。
func _mutual_destruction() -> bool:
	if sim.winner != BattleTime.TIMEOUT_WINNER:
		return false   # 決着前・青赤の勝ちでは数えない（毎フレーム呼ぶので軽くする）
	return is_mutual_destruction(sim.winner, sim.alive_count(0), sim.alive_count(1))


# 勝敗の値と青・赤の生き残りの数から、相打ちかを決める（画面なしの試験からも呼べるよう static）。
#   決まりそのものは BattleTime に1か所だけ置き、戦略へ返す戦闘結果（strategy_battle.gd）と共有する（#1791）。
static func is_mutual_destruction(winner: int, alive_blue: int, alive_red: int) -> bool:
	return BattleTime.is_mutual_destruction(winner, alive_blue, alive_red)


# 戦略から来た戦闘の決着の文言（[Enter] の案内は呼ぶ側で足す）。
static func end_result_text(winner: int, won: bool, mutual: bool) -> String:
	if winner == BattleTime.TIMEOUT_WINNER:
		if mutual:
			return "相打ち　両軍が同時に全滅\n守り側の勝ち（攻め側は拠点を取れない）"
		return "時間切れ　守り側の勝ち\n攻め側は出撃元へ引き上げ"
	return "勝利！" if won else "敗北……"


# 上の帯に出す戦いの様子。
static func hud_state_text(winner: int, mutual: bool, is_paused: bool) -> String:
	match winner:
		0: return "青の勝ち"
		1: return "赤の勝ち"
		BattleTime.TIMEOUT_WINNER: return "相打ち（守り側の勝ち）" if mutual else "時間切れ（守り側の勝ち）"
	return "一時停止中" if is_paused else "戦闘中"


func _update_hud() -> void:
	var state := hud_state_text(sim.winner, _mutual_destruction(), paused)
	var seconds: int = sim.remaining_seconds()
	var back := ""
	if not Bridge.battle_request.is_empty():
		if sim.winner != -1:
			back = "[Enter] 戦略画面へ戻る　"
		elif _can_retreat:
			back = "[Enter] 退却して戦略画面へ　"
		elif _personal_defense:
			back = "味方全体の退却は指示できません　"
		else:
			back = "退却不可（退却先なし）　"
	elif not Bridge.test_battle.is_empty():
		back = "[Backspace] 編成に戻る　"
	hud.text = ("試作09 %s　｜　%s　｜　残り %d:%02d　｜　経過 %.1f 秒　｜　速さ ×%d　｜　拡大 ×%d　｜　%.0f FPS・計算 %.1f ms・描く準備 %.1f ms・地形の描き直し %.1f ms（%d 回）\n" +
		"青 %d 体　対　赤 %d 体　｜　選んだ部隊 %d　｜　青の CPU：%s　｜　[F8] 命中ログ\n" +
		"[左クリック/ドラッグ] 部隊を選ぶ　[右クリック] 移動・攻撃　[Ctrl+A] 全部選ぶ　[Esc] やめる　[C] 青の CPU 切替\n" +
		back + "[Space] 一時停止　[1]〜[5] 速さ（×1〜×16）　[ と ] で速さ上下　[Q][E] 前後の部隊　[Ctrl 押している間] 会話を飛ばす　[R] やり直し　[N] 別の種　[ホイール] 拡大縮小　[中ドラッグ / WASD] 移動　[G] マス目　[Z] 影響範囲　[Tab 押している間] 木を薄く") % [
		sim.map.name, state, floori(seconds / 60.0), seconds % 60, sim.tick * sim.dt, SPEEDS[speed_i], ZOOMS[zoom_i], _fps, _step_ms, view.sprite_ms, view.patch_ms, view.patch_count,
		sim.alive_count(0), sim.alive_count(1), view.selected.size(), "入" if sim.auto_teams[PLAYER_TEAM] else "切"]
	var locked := 0
	var selected_locked := 0
	for squad: int in sim.player_locked_squads:
		if sim.squad_alive[squad] == 1 and sim.squad_team[squad] == PLAYER_TEAM:
			locked += 1
			if view.selected.has(squad):
				selected_locked += 1
	if _personal_defense:
		hud.text = hud.text.replace("　[C] 青の CPU 切替", "")
	if locked > 0:
		var label := "指揮対象外" if _personal_defense else "台本が操作中"
		hud.text += "\n%s %d 部隊（選択中 %d）" % [label, locked, selected_locked]
	hud.text += _objective_progress_text()
	var waiting_event: Dictionary = sim.battle_event_waiting()
	if not waiting_event.is_empty():
		hud.text += "\nイベント：%s" % String(waiting_event.name)


# 占領・確保の進みがある条件を1行ずつ。秒は切り捨て。すぐ決まる条件（0秒）は出さない。
func _objective_progress_text() -> String:
	var text := ""
	var rate: int = maxi(1, sim.rate())
	for row: Dictionary in sim.objective_progress_rows():
		if int(row.need_ticks) <= 1:
			continue
		var verb := "占領中" if row.kind == "hold" else "確保中"
		var side := "攻め側" if row.winner == "attack" else "守り側"
		text += "\n「%s」%s %d/%d秒（%s）" % [row.name, verb, int(row.ticks) / rate, int(row.need_ticks) / rate, side]
	return text


func _apply_zoom() -> void:
	var z: int = ZOOMS[zoom_i]
	camera.zoom = Vector2(z, z)


func _start_hit_log() -> void:
	if not is_instance_valid(_hit_log):
		_hit_log = HitLog.new()
		hud.get_parent().add_child(_hit_log)
	_hit_log.start(sim, data.stage, Bridge.core)


func _finish_battle_dialogue(track: Dictionary) -> void:
	if track.get("choice_results") is Dictionary:
		dialogue_choice_results.merge(track.choice_results, true)
	var form := DataLoader.BattleCutscene.awakening(track)
	if form.is_empty():
		return
	var unit: int = sim.awaken_person(form)
	if unit < 0:
		push_warning("人材「%s」を兵種「%s」に変身できませんでした。" % [form.person, form.unit])
		return
	view.on_unit_awakening(unit)


func _on_unit_form_changed(unit: int) -> void:
	if is_instance_valid(view):
		view.on_unit_awakening(unit)


# 情報の窓（#1938）で拾う点：体の真ん中。絵の高さ（chip の h）が無い兵種は足元から 14px 上（#1951）。
func _info_point(i: int) -> Vector2:
	var chip: Variant = sim.types[sim.utype[i]].get("chip")
	if chip is Dictionary and chip.has("h"):
		return view.body_center(i)
	return view.foot_of(i) - Vector2(0, 14)


func _unhandled_input(event: InputEvent) -> void:
	if gimmick_view.dialogue_active():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
			_save_battle(false)
		elif gimmick_view.dialogue_choice_active():
			gimmick_view.dialogue_choice_input(event)
		elif (event.is_action_pressed("ui_accept") and not event.is_echo()) or (
				event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
			gimmick_view.continue_dialogue()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			if is_instance_valid(_hit_log) and _hit_log.visible:
				_hit_log.hide()
			else:
				_start_hit_log()
			return
		if is_instance_valid(_hit_log) and _hit_log.editing_filter():
			return
		if event.keycode == KEY_F5 and is_instance_valid(_save_status):
			_save_battle(false)
			return
		if not Bridge.battle_request.is_empty() and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
			_back_to_strategy()
			return
		if Bridge.battle_request.is_empty() and not Bridge.test_battle.is_empty() and event.keycode == KEY_BACKSPACE:
			get_tree().change_scene_to_file(String(Bridge.test_battle.get("picker", "res://scenes/test_battle_picker.tscn")))
			return
		match event.keycode:
			KEY_SPACE:
				paused = not paused
				if is_instance_valid(_save_status):
					_save_status.text = ""
			KEY_1: speed_i = 0
			KEY_2: speed_i = 1
			KEY_3: speed_i = 2
			KEY_4: speed_i = 3
			KEY_5: speed_i = 4
			KEY_BRACKETLEFT:
				if not event.ctrl_pressed:
					speed_i = maxi(speed_i - 1, 0)
			KEY_BRACKETRIGHT:
				if not event.ctrl_pressed:
					speed_i = mini(speed_i + 1, SPEEDS.size() - 1)
			KEY_Q:
				if not event.ctrl_pressed:
					_select_next_squad(-1)
			KEY_E:
				if not event.ctrl_pressed:
					_select_next_squad(1)
			KEY_R: _restart(seed_value)
			KEY_N: _restart(randi() % 100000)
			KEY_G: view.set_grid(not view.show_grid)
			KEY_B:
				if not event.ctrl_pressed: view.set_collision(not view.show_collision)
			KEY_Z: view.set_zones(not view.show_zones)
			KEY_C:
				if not _personal_defense:
					sim.set_auto(PLAYER_TEAM, not sim.auto_teams[PLAYER_TEAM])
			KEY_ESCAPE: view.selected = {}
			KEY_A:
				if event.ctrl_pressed:
					_select_all()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_i = mini(zoom_i + 1, ZOOMS.size() - 1)
			_apply_zoom()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_i = maxi(zoom_i - 1, 0)
			_apply_zoom()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_down = true
				_left_start = mb.position
				_left_start_world = _world_of(mb.position)
				box.start = mb.position
				box.now = mb.position
			elif _left_down:
				_left_down = false
				box.active = false
				box.queue_redraw()
				# 選択も右クリックと同じく、イベントの位置を _world_of で戦場の位置に直す
				#   （マウスの今の位置には頼らない。拡大・スクロール中でもずれない）。
				if mb.position.distance_to(_left_start) < 6.0:
					_click_select(_world_of(mb.position), mb.shift_pressed)
					_open_profile_of_hovered()
				else:
					_box_select(_left_start_world, _world_of(mb.position), mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_right_down = true
				_right_start = mb.position
				_right_start_world = _world_of(mb.position)
				move_line.start = mb.position
				move_line.now = mb.position
			elif _right_down:
				_right_down = false
				move_line.active = false
				move_line.queue_redraw()
				if mb.position.distance_to(_right_start) < MoveLine.MIN_DRAG_PX:
					_command(_right_start_world)
				else:
					_command_line(_right_start_world, _world_of(mb.position))
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			camera.position -= mm.relative / camera.zoom.x
		if _right_down and mm.position.distance_to(_right_start) >= MoveLine.MIN_DRAG_PX:
			move_line.active = true
			move_line.now = mm.position
			move_line.queue_redraw()
		if _left_down and mm.position.distance_to(_left_start) >= 6.0:
			box.active = true
			box.now = mm.position
			box.queue_redraw()


# マウスの下のユニット（一番手前のもの）の番号。tm を指定すればその陣営だけ。いなければ -1
func _unit_at(wp: Vector2, tm: int) -> int:
	var best := -1
	var best_depth := -1.0
	for i in sim.n:
		if sim.alive[i] == 0 or (tm >= 0 and sim.team[i] != tm):
			continue
		var chip: Dictionary = sim.types[sim.utype[i]]["chip"]
		# 城門などはユニットとして計算されるが、兵のチップは持たない。
		if chip.is_empty():
			continue
		var foot: Vector2 = view.foot_of(i)
		var r := Rect2(foot - Vector2(float(chip["foot_x"]), float(chip["foot_y"])), Vector2(float(chip["w"]), float(chip["h"]))).grow(2)
		if r.has_point(wp):
			var p: Vector2 = sim.pos[i]
			if p.x + p.y > best_depth:
				best_depth = p.x + p.y
				best = i
	return best


# 人材プレイでは、台本が操作権を変更しても本人の部隊に限定する。
func _player_owns_squad(squad: int) -> bool:
	# 敵・中立の召喚物（cpu_always）はプレイヤーの陣営に出ても指示できない。new_player の召喚物は、
	#   呼び手が自分の人材の部隊なら人材プレイでも指示できる（BATTLE-SUMMON-SKILLS §1.2 ②・§1.3）。
	if sim.summons.cpu_squad(squad):
		return false
	if _personal_squad_is_owned(data.stage, sim.stage_squad_ids, squad):
		return true
	var source: int = sim.summons.player_source(squad)
	return source >= 0 and source < sim.squad_of.size() \
		and _personal_squad_is_owned(data.stage, sim.stage_squad_ids, sim.squad_of[source])


static func _personal_squad_is_owned(stage: Dictionary, squad_ids: PackedInt32Array, squad: int) -> bool:
	var person: String = stage.get("_player_person", "")
	if person.is_empty():
		return true
	var slot: int = stage.get("_owners", []).find(person)
	return squad >= 0 and slot >= 0 and slot < squad_ids.size() and squad_ids[slot] == squad


# 一時停止中にクリックしたら、マウスを重ねて出ていたユニットの情報パネルを開く（敵も見られる）。
func _open_profile_of_hovered() -> void:
	if not paused or unit_info.unit < 0 or unit_info.unit >= sim.pos.size():
		return
	var i := unit_info.unit
	var team: int = sim.team[i]
	var live := {"stats": profile_live_stats(sim, data.units, i),
		"team": BattleUnitInfo.TEAM_NAMES[team] if team >= 0 and team < BattleUnitInfo.TEAM_NAMES.size() else str(team),
		"team_index": team,   # 情報パネルの小さいユニット絵の色（#2116）
		"given": sim.given_skill_lines(i),   # 部隊の中で付いた技（#2126）
		"learned": sim.learned_skills(i),   # レベルで覚えた技と、置き換えた技（#2786）
		"replaced": sim.replaced_skills(i)}
	var attributes: Variant = data.stage.get("_attributes")
	profile_panel.show_unit(sim.types[sim.utype[i]], attributes if attributes is Dictionary else DataLoader.UnitStats.load_attributes(), data.rules, live)


# 情報パネルの「今」の数（#2064）。HP・MP は [今, 最大]。ほかの能力は、作品の元の数（profile.stats）に
#   対する倍率で戻すのは旧データだけ。原作単位を持つ兵種は現在の戦闘値から直接戻す。
const PROFILE_LIVE_KEYS := {"attack": "atk", "defense": "def", "magic": "magic", "magdef": "magdef",
	"speed": "action_speed", "dext": "dext", "hprec": "hprec", "mprec": "mprec", "move": "speed"}


static func profile_live_stats(battle: Object, units: Dictionary, i: int) -> Dictionary:
	var out := {"hp": [battle.hp[i], battle.max_hp[i]]}
	var mp := BattleUnitInfo.visible_mp(battle, i)
	if not mp.is_empty():
		out["mp"] = mp
	var now: Dictionary = battle.types[battle.utype[i]]
	var base: Variant = units.get(battle.type_ids[battle.utype[i]]) if battle.utype[i] < battle.type_ids.size() else null
	var raw: Variant = (now.get("profile", {}) as Dictionary).get("stats") if now.get("profile") is Dictionary else null
	# 部隊共有用の型は元の兵種表に無い。元値0に隊長の固定値を足した場合も、
	# 比では表せない。戦闘中の一時強化を含む値を使い、歩行だけマス/秒から戻す。
	if raw is Dictionary and now.has("classic_move_scale") and battle.native.has_method("get_unit_stats"):
		var names: Array = DataLoader.UnitStats.STAT_NAMES
		var values: PackedFloat32Array = battle.native.get_unit_stats()
		var offset := i * names.size()
		if offset + names.size() <= values.size():
			for key: String in PROFILE_LIVE_KEYS:
				var scale := float(now.classic_move_scale) if key == "move" else 1.0
				if scale > 0.0 and raw.has(key):
					out[key] = values[offset + names.find(key)] / scale
			return out
	if not base is Dictionary or not raw is Dictionary:
		return out
	for key: String in PROFILE_LIVE_KEYS:
		var k: String = PROFILE_LIVE_KEYS[key]
		var a: Variant = now.get(k)
		var b: Variant = base.get(k)
		var r: Variant = raw.get(key)
		if (a is int or a is float) and (b is int or b is float) and (r is int or r is float) and float(b) != 0.0:
			out[key] = float(r) * float(a) / float(b)
	return out


func _click_select(wp: Vector2, add: bool) -> void:
	var u := _unit_at(wp, PLAYER_TEAM)
	if not add:
		view.selected = {}
	if u >= 0 and _player_owns_squad(sim.squad_of[u]):
		view.selected[sim.squad_of[u]] = true


# a・b は戦場の位置（_world_of で直したもの）。2点を角にした四角に足元が入る部隊を選ぶ。
func _box_select(a: Vector2, b: Vector2, add: bool) -> void:
	if not add:
		view.selected = {}
	var r := Rect2(a, Vector2.ZERO).expand(b)
	for s in sim.squad_n:
		if sim.squad_alive[s] == 0 or sim.squad_team[s] != PLAYER_TEAM or not _player_owns_squad(s):
			continue
		for id in sim.squad_members[s]:
			if sim.alive[id] == 1 and r.has_point(view.foot_of(id)):
				view.selected[s] = true
				break


# 次（dir=1）／前（dir=-1）の自分の部隊を1つだけ選ぶ。今の選択のつづきから順に回る。
func _select_next_squad(dir: int) -> void:
	var mine: Array = []
	for s in sim.squad_n:
		if sim.squad_alive[s] == 1 and sim.squad_team[s] == PLAYER_TEAM and _player_owns_squad(s):
			mine.append(s)
	if mine.is_empty():
		return
	var cur := -1
	for s: int in view.selected:
		cur = maxi(cur, s) if dir > 0 else (s if cur == -1 else mini(cur, s))
	var at := mine.find(cur)
	var next_i: int
	if at == -1:
		next_i = 0 if dir > 0 else mine.size() - 1
	else:
		next_i = posmod(at + dir, mine.size())
	view.selected = {mine[next_i]: true}


func _select_all() -> void:
	view.selected = {}
	for s in sim.squad_n:
		if sim.squad_alive[s] == 1 and sim.squad_team[s] == PLAYER_TEAM and _player_owns_squad(s):
			view.selected[s] = true


# この刻みで stop のカットインの知らせが積まれたか（#1923）。積まれたら刻みを進めるのをやめる。
func _stop_cutin_queued() -> bool:
	for ev in sim.view_events:
		if String(ev.get("type", "")) == "cutin" and bool(ev.get("stop", false)):
			return true
	return false


# 画面の位置（イベントの位置）→ 世界の位置。マウスの現在位置に頼らない。
func _world_of(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


# 右ボタンの長押しを取り消す（会話の開始・ウィンドウの操作外れで離しが届かないとき）
func _cancel_move_line() -> void:
	_right_down = false
	if move_line.active:
		move_line.active = false
		move_line.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_cancel_move_line()


# 選択中の自分の部隊のうち、命令できるものの番号（小さい順）。
func _commandable_selected() -> Array:
	var ids: Array = []
	for squad: int in view.selected:
		if squad >= 0 and squad < sim.squad_n and sim.squad_alive[squad] == 1 \
				and sim.squad_team[squad] == PLAYER_TEAM and _player_owns_squad(squad) and not sim.player_locked_squads.has(squad):
			ids.append(squad)
	ids.sort()
	return ids


# 右クリック長押しドラッグ：押した点が前線の中心、ドラッグの向きが部隊の向き。
# 選んだ部隊は向きに垂直な前線に横一列に並び、着いたらその向きを向く。
func _command_line(wp_a: Vector2, wp_b: Vector2) -> void:
	var ids := _commandable_selected()
	if ids.is_empty():
		return
	var a: Vector2 = view.command_ground_at(wp_a)
	var b: Vector2 = view.command_ground_at(wp_b)
	var direction := b - a
	if direction.length() < 0.001:
		return
	direction = direction.normalized()
	var ends := MoveLine.front_ends(a, direction, ids.size())
	var positions: Array = []
	for sid in ids:
		positions.append(sim.pos[sim.squad_leader[sid]])
	var dests := MoveLine.assign(ends[0], ends[1], positions)
	for i in ids.size():
		var g: Vector2 = dests[i]
		g = Vector2(clampf(g.x, 0.5, sim.map.width - 0.5), clampf(g.y, 0.5, sim.map.height - 0.5))
		sim.order_move_facing(ids[i], g, direction)


# 右クリック：敵の上なら攻撃、地面なら移動（いくつか選んでいれば横に並べて行き先をずらす）
func _command(wp: Vector2) -> void:
	if view.selected.is_empty():
		return
	var ids := _commandable_selected()
	if ids.is_empty():
		return
	var enemy := _unit_at(wp, 1 - PLAYER_TEAM)
	# 狙われない相手（段階 S4）の上では、攻撃の代わりに地面への移動にする。
	if enemy >= 0 and sim.unit_untargetable(sim.squad_leader[sim.squad_of[enemy]], PLAYER_TEAM):
		enemy = -1
	if enemy >= 0:
		for sid in ids:
			sim.order_attack(sid, sim.squad_of[enemy])
		return
	var p: Vector2 = view.command_ground_at(wp)
	p = Vector2(clampf(p.x, 0.5, sim.map.width - 0.5), clampf(p.y, 0.5, sim.map.height - 0.5))
	# 選んだ部隊の重心から見た向きに対して、横に並べる
	var center := Vector2.ZERO
	for sid in ids:
		center += sim.pos[sim.squad_leader[sid]]
	center /= ids.size()
	var dir := (p - center).normalized() if p.distance_to(center) > 0.1 else Vector2.RIGHT
	var side := Vector2(-dir.y, dir.x)
	for i in ids.size():
		var off_i := (i - (ids.size() - 1) * 0.5) * 5.0
		var g: Vector2 = p + side * off_i
		g = Vector2(clampf(g.x, 0.5, sim.map.width - 0.5), clampf(g.y, 0.5, sim.map.height - 0.5))
		sim.order_move(ids[i], g)
