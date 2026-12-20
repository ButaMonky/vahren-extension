# 通常大戦場の直前窓だけを再利用し、画素と地形変更時の破棄を確かめる。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Renderer := preload("res://scripts/slope_renderer.gd")
const BattleView := preload("res://scripts/battle_view.gd")
var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print("521 %s %s" % ["OK" if ok else "NG", label])

func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _run() -> void:
	var bare = Renderer.new()
	_check(bare.has_method("set_previous_decoration_context"), "直前窓の専用入口")
	if _failed != 0:
		_finish()
		return
	_check(int(bare.previous_decoration_reuses) == 0 and bare.previous_decoration_retained_rows() == 0,
		"作者側を含む初期状態は保持なし")
	var author_view := BattleView.new()
	_check(not author_view.reuse_previous_decoration_window, "作者下見などの BattleView 既定は無効")
	author_view.free()
	var battle_main: Script = load("res://scripts/main.gd")
	_check(battle_main.previous_decoration_enabled_for(PackedStringArray())
		and not battle_main.previous_decoration_enabled_for(PackedStringArray(["editor_preview=fixture"])),
		"通常入口のみ有効、作者戦闘下見の実引数を拒否")
	if DisplayServer.get_name() != "headless":
		await _normal_gpu()
	else:
		print("521 headless: GPU試験は通常画面で別実行")
	_finish()

func _normal_gpu() -> void:
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var data := Map.blank_dict(512, 512)
	data.objects.append({"id":"town_row","x":100,"y":100})
	var path := "user://check-521-%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "試験マップを書ける")
		return
	file.store_string(Map.dict_to_text(data))
	file.close()
	var stage := {"map": ProjectSettings.globalize_path(path), "_seed": 521, "_attack_team": 0,
		"squads": [{"team": 0, "leader": "knight", "x": 95, "y": 93, "hold": true, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "knight", "x": 407, "y": 115, "hold": true, "facing": [-1, 0], "troops": []}]}
	root.get_node("Bridge").battle_request = {"stage": stage}
	var game = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	var view = game.view
	var renderer = view.renderer
	_check(bool(view.reuse_previous_decoration_window) and bool(view._terrain_windowed), "通常戦闘の大描画面だけ明示有効")
	await _frame()
	var a := Vector2(100, 100)
	var b := Vector2(410, 112)
	var start_state: String = game.sim.checksum()
	var variants := {"base": [], "reuse": []}
	for mode: String in ["base", "reuse", "reuse", "base", "base", "reuse"]:
		view.reuse_previous_decoration_window = mode == "reuse"
		renderer.set_previous_decoration_context([])
		await _focus(game, Vector2(450, 450), 0)
		await _focus(game, a, 0)
		await _focus(game, b, 0)
		var t0 := Time.get_ticks_usec()
		var old: int = renderer.previous_decoration_reuses
		await _focus(game, a, 0)
		var elapsed: float = (Time.get_ticks_usec() - t0) / 1000.0
		var hit: int = renderer.previous_decoration_reuses - old
		_check(hit == (1 if mode == "reuse" else 0), "同条件の往復 %s" % mode)
		variants[mode].append(elapsed)
	print("521 return_ms ", variants)
	game.set_process(false)
	game.gimmick_view.hide()
	for child in game.get_children():
		if child is CanvasLayer:
			child.hide()
	var old_scale := Engine.time_scale
	Engine.time_scale = 0.0
	for i in 4:
		await _frame()
	var cached := root.get_texture().get_image().get_data()
	await _frame()
	var idle := root.get_texture().get_image().get_data()
	var color: PackedByteArray = view._bg_vp.get_texture().get_image().get_data()
	var depth: PackedByteArray = view.depth_tex.get_image().get_data()
	var deco_area: Rect2i = renderer._decorated_cells
	var rows: Array = renderer.decos.map(func(row): return [row.id, row.pos])
	renderer.set_previous_decoration_context([])
	renderer._decorated_cells = Rect2i()
	renderer.decos = []
	renderer._move_decorated_area(deco_area)
	view._add_statics()
	for i in 3:
		await _frame()
	_check(cached == idle and idle == root.get_texture().get_image().get_data(), "同じ時刻で世界画面のRGBAが完全一致")
	_check(color == view._bg_vp.get_texture().get_image().get_data() and depth == view.depth_tex.get_image().get_data(),
		"色面・深度面が完全一致")
	_check(rows == renderer.decos.map(func(row): return [row.id, row.pos]) and start_state == game.sim.checksum(),
		"飾り順と戦闘状態が一致")
	game.set_process(true)
	Engine.time_scale = old_scale
	await _focus(game, b, 0)
	await _focus(game, a, 0)
	var observed: int = renderer.previous_decoration_retained_rows()
	var retained_rows: Array = renderer._decoration_previous_rows
	_check(observed > 0, "直前の一窓に実際に保持あり")
	var old_h: float = renderer.ground_at(b.x + 0.5, b.y + 0.5)
	var cell := Vector2i(b)
	var index: int = game.sim.map.idx(cell)
	game.sim.map.heights[index] += 20
	game.sim.map.terrain[index] = "dirt"
	view.terrain_changed([cell])
	view._apply_terrain_changes()
	_check(renderer.previous_decoration_retained_rows() == 0, "画面外の地形変更で旧窓を破棄")
	_check(retained_rows.size() == observed, "測定では追加保持の実際の参照を解放")
	var memory_before := OS.get_static_memory_usage()
	retained_rows = []
	var memory_after := OS.get_static_memory_usage()
	print("521 memory_upper_one_window rows=", observed, " release_bytes=", memory_before - memory_after)
	var old_hits: int = renderer.previous_decoration_reuses
	await _focus(game, b + Vector2(0.5, 0.5), 0)
	_check(renderer.previous_decoration_reuses == old_hits and renderer.ground_at(b.x + 0.5, b.y + 0.5) > old_h,
		"変更窓に戻る時は再生成し新しい高さを使う")
	for mode: String in ["view", "zoom", "weather", "reveal", "objects"]:
		await _focus(game, a, 0)
		await _focus(game, b, 0)
		var hits: int = renderer.previous_decoration_reuses
		match mode:
			"view":
				await _focus(game, a + Vector2(1, 0), 0)
			"zoom":
				await _focus(game, a, 1)
			"weather":
				game.sim.map.weather = "rain"
				await _focus(game, a, 0)
				game.sim.map.weather = ""
			"reveal":
				view.set_fade_all(0.4)
				await _focus(game, a, 0)
				view.set_fade_all(0.0)
			"objects":
				var ob: Dictionary = game.sim.map.objects[0]
				var state: Variant = ob.get("scale")
				ob["scale"] = 1.05
				await _focus(game, a, 0)
				if state == null:
					ob.erase("scale")
				else:
					ob["scale"] = state
		_check(renderer.previous_decoration_reuses == hits, "変更時に再利用しない %s" % mode)
	game.camera.enabled = false
	game.remove_child(game.camera)
	_check(view._previous_decoration_context(view._terrain_window).is_empty(), "現在のカメラがなければ再利用しない")
	_check(start_state == game.sim.checksum(), "戦闘は一切進めない")
	game.add_child(game.camera)
	game.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _focus(game, position: Vector2, zoom: int) -> void:
	var view = game.view
	game.camera.position = view.world(position.x, position.y, view.renderer.ground_at(position.x, position.y))
	game.zoom_i = zoom
	game._apply_zoom()
	await _frame()

func _finish() -> void:
	print("521 total=%d failures=%d" % [_checks, _failed])
	quit(int(_failed != 0))
