# 工房の槍兵に移動・反転・攻撃を指示し、通常戦闘の描画と当たり判定を比べる。
# 移動の姿勢だけ足元の骨を12pxずらし、発射点から混合具合を測れるようにする。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tileset := preload("res://scripts/tileset.gd")
const View := preload("res://scripts/battle_view.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const MUZZLE := {"bone": "root", "offset_x": 0.0, "offset_y": 0.0}

var passed := 0
var failed := 0


# オートロードとルートの準備を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 同じ地図・種で、旧形式の動きと時間を設定した動きを最後の一撃まで比べる。
func _run() -> void:
	var instant := _battle(false)
	var blend := _battle(true)
	_check(instant.trace == blend.trace and instant.first_hit == blend.first_hit
			and blend.first_strike > 0 and blend.first_hit > blend.first_strike,
		"槍を振る全刻みの固定位置・経過秒数と、最初に命中する刻みが一致する")
	_check(instant.result == blend.result and instant.winner == blend.winner and blend.winner != -1,
		"決着までの照合値と勝敗が一致する")
	if DisplayServer.get_name() != "headless":
		_check(_parts_shifted(instant.start_pixels, blend.start_pixels, blend.start_shift, blend.part_count),
			"歩き始めに実際に描く全パーツが混合した足元の位置に並ぶ")
		_check(_parts_shifted(instant.stop_pixels, blend.stop_pixels, blend.stop_shift, blend.part_count),
			"反転後の停止でも実際に描く全パーツが待機に戻る途中の位置に並ぶ")
		_check(not blend.strike_pixels.is_empty() and instant.strike_pixels == blend.strike_pixels,
			"槍を構えたフレームの描画位置は待機への切り替え時間に影響されない")
	print("槍の開始 %d、初命中 %d、%s" % [blend.first_strike, blend.first_hit, blend.result])
	print("実戦の歩行切り替え　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 通常の兵種登録・戦闘計算・SpriteBatcherへの提出までを通す。
func _battle(blend: bool) -> Dictionary:
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage.squads[1].x = 16.5
	stage.squads[1].hold = true
	var data := Data.load_all(stage)
	var spearman: Dictionary = data.units.workshop_spearman.duplicate(true)
	var motion := Rig.load_file(spearman.motion)
	motion.clips.idle.tracks = {}
	motion.clips.walk.tracks = {"root": {"x": [[0.0, 12.0]]}}
	if blend:
		motion.clips.walk.blend_seconds = 1.0
		motion.clips.idle.blend_seconds = 0.5
	spearman._motion_preview = motion
	data.units.workshop_spearman = spearman
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, data.stage, data.units, data.rules, 415, data.gimmicks, data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var ts := Tileset.new()
	ts.setup(data.tileset)
	var view := View.new()
	root.add_child(view)
	view.setup(sim, ts)
	var empty_capacity: int = view.batcher.capacity()
	view.advance(0.0)
	_check(view.batcher.capacity() > empty_capacity and is_zero_approx(_offset(view)),
		"開始時は実戦のバッチに待機姿勢を送る")
	var trace := []
	var first_strike := -1
	var first_hit := -1
	var initial_hp: float = sim.hp[1]
	var previous_x: float = sim.pos[0].x
	var before: float = 0.0
	var first_stop := false
	var start_pixels := PackedFloat32Array()
	var stop_pixels := PackedFloat32Array()
	var stop_shift := 0.0
	var strike_pixels := PackedFloat32Array()
	for tick in 600:
		match tick:
			0: sim.order_move(0, Vector2(9.5, 13.5))
			14: sim.order_move(0, Vector2(6.5, 13.5))
			120: sim.order_attack(0, 1)
		sim.step()
		view.on_step()
		view.advance(sim.dt)
		var offset := _offset(view)
		if tick == 0:
			var expected := 12.0 * sim.dt if blend else 12.0
			_check(is_equal_approx(offset, expected), "歩き始めは設定秒数で進み、未設定なら即座に歩く")
			start_pixels = _batch_x(view)
		if tick == 14:
			var expected := -(absf(before) + 12.0 * sim.dt) if blend else -12.0
			_check(sim.facing[0].x < 0 and is_equal_approx(offset, expected),
				"途中で反転しても歩き具合を引き継ぎ、発射点が新しい向きに映る")
		if not first_stop and tick > 14 and is_equal_approx(sim.pos[0].x, previous_x):
			first_stop = true
			var expected := maxf(0.0, absf(before) - 12.0 * sim.dt / 0.5) if blend else 0.0
			_check(is_equal_approx(absf(offset), expected), "途中で立ち止まると現在の姿勢から待機の速度で戻る")
			stop_pixels = _batch_x(view)
			stop_shift = 12.0 * maxf(0.0, minf(tick * sim.dt, 1.0) - sim.dt / 0.5)
		if tick == 110:
			_check(first_stop and is_zero_approx(offset), "停止後は待機姿勢に落ち着く")
		previous_x = sim.pos[0].x
		before = offset
		var strike: Array = view._rig_view._strikes.get(0, [])
		if not strike.is_empty():
			trace.append([sim.tick, strike[0], strike[1]])
			if first_strike < 0:
				first_strike = sim.tick
				strike_pixels = _batch_x(view)
		if first_hit < 0 and sim.hp[1] < initial_hp:
			first_hit = sim.tick
		if sim.winner != -1:
			break
	view.free()
	return {"trace": trace, "result": sim.checksum(), "winner": sim.winner,
		"first_strike": first_strike, "first_hit": first_hit, "start_pixels": start_pixels,
		"start_shift": 12.0 * (1.0 - sim.dt), "stop_pixels": stop_pixels, "stop_shift": stop_shift,
		"strike_pixels": strike_pixels, "part_count": motion.parts.size()}


# 同じ地物と敵はそのままで、槍兵の全パーツだけが決めた距離動いたかを比べる。
func _parts_shifted(plain: PackedFloat32Array, mixed: PackedFloat32Array, distance: float, count: int) -> bool:
	if plain.size() != mixed.size() or is_zero_approx(distance):
		return false
	var shifted := 0
	for i in plain.size():
		var delta_x := plain[i] - mixed[i]
		if is_equal_approx(delta_x, distance):
			shifted += 1
		elif not is_zero_approx(delta_x):
			return false
	return shifted == count


# C++ が描画用MultiMeshに書き込んだ各パーツ・地物の画面上のX位置を読む。
func _batch_x(view: Node) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	if DisplayServer.get_name() == "headless":
		return result
	var mesh: MultiMesh = view._sprite_mm
	var buffer := mesh.buffer
	# SpriteBatcherの1件は2D行列8個、色4個、アトラス情報4個の実数。
	for i in range(0, RenderingServer.multimesh_get_visible_instances(mesh.get_rid())):
		result.append(buffer[i * 16 + 3])
	return result


# 戦闘の発射光と同じ経路で、現在の姿勢の足元からのずれを測る。
func _offset(view: Node) -> float:
	var point: Vector2 = view._rig_view.muzzle_offset(view.sim, 0, view.sim.facing[0], MUZZLE)
	return point.x


# 成否を既存の試験集計に渡す。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: ", label)
