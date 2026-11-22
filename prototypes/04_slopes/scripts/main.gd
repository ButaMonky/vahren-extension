# 試作の入り口。データを読み、計算と表示をつなぎ、操作を受け付ける。
extends Node2D

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const BattleView := preload("res://scripts/battle_view.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const Minimap := preload("res://scripts/minimap.gd")

const ZOOMS := [1, 2, 3, 4]       # ドット絵がにじまないよう、整数倍だけ
const SPEEDS := [1, 2, 4]

var data := {}
var tileset: TilesetRes
var sim
var view
var camera := Camera2D.new()
var hud := Label.new()
var minimap := Minimap.new()
var seed_value := 12345
var zoom_i := 1
var speed_i := 0
var paused := false
var _acc := 0.0
var _dragging := false


func _ready() -> void:
	data = DataLoader.load_all()
	tileset = TilesetRes.new()
	tileset.setup(data["tileset"])
	view = BattleView.new()
	add_child(view)
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	hud.add_theme_font_override("font", font)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	hud.position = Vector2(12, 8)
	layer.add_child(hud)
	layer.add_child(minimap)
	_restart(seed_value)
	camera.position = view.map_center()
	_apply_zoom()


func _restart(p_seed: int) -> void:
	seed_value = p_seed
	var m := BattleMap.new()
	m.setup(data["map"], data["terrains"], data["rules"], data["objects"])
	sim = BattleSim.new()
	sim.setup(m, data["stage"], data["units"], data["rules"], seed_value)
	view.effect_defs = data["effects"]
	view.setup(sim, tileset)
	minimap.setup(view, camera, data["terrains"])
	_acc = 0.0


func _process(delta: float) -> void:
	if not paused:
		_acc += delta * SPEEDS[speed_i]
		var step_t: float = sim.dt
		var guard := 0
		while _acc >= step_t and guard < 64:
			_acc -= step_t
			sim.step()
			view.on_events(sim.events)
			guard += 1
	view.advance(delta)
	var pan := Vector2(
		Input.get_axis("ui_left", "ui_right") + float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		Input.get_axis("ui_up", "ui_down") + float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	camera.position += pan * 600.0 * delta / camera.zoom.x
	_update_hud()
	minimap.position = Vector2(get_viewport_rect().size.x - minimap.size.x - 12, 12)


func _update_hud() -> void:
	var state := ""
	match sim.winner:
		0: state = "青の勝ち"
		1: state = "赤の勝ち"
		2: state = "時間切れ"
		_: state = "一時停止中" if paused else "戦闘中"
	hud.text = "試作04 なだらかな斜面の地図　｜　%s　｜　経過 %.1f 秒　｜　乱数の種 %d　｜　速さ ×%d　｜　拡大 ×%d\n青 %d 体　対　赤 %d 体\n[Space] 一時停止　[1][2][3] 速さ　[R] 同じ種でやり直し　[N] 別の種で始める　[G] マス目　[Z] 影響範囲（確認用）\n[ホイール] 拡大縮小　[右ドラッグ / WASD / 矢印] 移動" % [
		state, sim.tick * sim.dt, seed_value, SPEEDS[speed_i], ZOOMS[zoom_i],
		sim.alive_count(0), sim.alive_count(1)]


func _apply_zoom() -> void:
	var z: int = ZOOMS[zoom_i]
	camera.zoom = Vector2(z, z)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: paused = not paused
			KEY_1: speed_i = 0
			KEY_2: speed_i = 1
			KEY_3: speed_i = 2
			KEY_R: _restart(seed_value)
			KEY_N: _restart(randi() % 100000)
			KEY_G: view.set_grid(not view.show_grid)
			KEY_Z: view.set_zones(not view.show_zones)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_i = mini(zoom_i + 1, ZOOMS.size() - 1)
			_apply_zoom()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_i = maxi(zoom_i - 1, 0)
			_apply_zoom()
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		camera.position -= event.relative / camera.zoom.x
