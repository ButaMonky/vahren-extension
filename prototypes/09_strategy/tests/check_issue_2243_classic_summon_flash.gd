# #2243 原作式の召喚の光（原作 SummonFlash、研究 REF_UNIT_EXP_SUMMON §14.2）。
#   ・直接の召喚（入口が func summon）も、技の音を鳴らし、召喚の光（技の絵）を出す。
#   ・光は呼び手から着く所へ 20×20 で飛び、着いたら部品の w・h に変わる。ユニットは着いてから time のコマで出る。
#   ・光は time + anime × anime_interval のコマで消える。光を待つ注文は途中保存から読み戻しても出る。
#   自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2243_classic_summon_flash.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	_native_frames()
	_flash()
	_resume()
	_chain()
	_chain_twice()
	print("check_issue_2243_classic_summon_flash: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func call_skill() -> Dictionary:
	return {"name": "光の呼び出し", "kind": "classic", "entry": "call",
		"parts": {"call": {"func": "summon", "add": "sf_wisp", "sound": "se_call", "w": 64, "h": 96, "a": 160,
			"anime": 7, "anime_interval": 2, "time": 12, "range": 100, "check": 9999}}}


func _native_frames() -> void:
	var index := {"sf_wisp": 3}
	var part := Classic.native_part(call_skill().parts.call, {}, index)
	_check(int(part.get("summon_anime_frames", 0)) == 14, "着いた後に絵を回すコマは anime × anime_interval（%s）" % part.get("summon_anime_frames"))
	var plain := Classic.native_part({"func": "summon", "add": "sf_wisp", "anime": 3}, {}, index)
	_check(int(plain.get("summon_anime_frames", 0)) == 12, "anime_interval を書かなければ 4 コマずつ")
	_check(not Classic.native_part({"func": "summon", "add": "sf_wisp"}, {}, index).has("summon_anime_frames"),
		"anime が無ければ足さない")


func _make(skill: Dictionary = call_skill()) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["sf_caller"] = data.units.archer.merged({"name": "呼び手", "hp": 1000, "atk": 0, "speed": 0.0, "summon_max": 1}, true)
	units["sf_wisp"] = data.units.soldier.merged({"name": "呼ばれた灯", "speed": 0.0}, true)
	units["sf_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "sf_caller", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "sf_call", {"sf_call": skill})},
		{"team": 1, "leader": "sf_foe", "x": 14, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["sf_a", "sf_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 29, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _children(sim: Sim) -> int:
	var count := 0
	for unit in sim.n:
		if unit < sim.summon_sources.size() and sim.summon_sources[unit] == 0:
			count += 1
	return count


# 今出ている原作式の弾の [w, h] の一覧。
func _shot_sizes(sim: Sim) -> Array:
	var raw: PackedFloat32Array = sim.native.get_classic_shots()
	var out := []
	for k in range(0, raw.size(), 8):
		out.append(Vector2(raw[k + 5], raw[k + 6]))
	return out


func _flash() -> void:
	var result := _watch(_make(), "se_call")
	_check(result.sound >= 0, "直接の召喚でも技の音（sound）を鳴らす")
	_check(result.small, "召喚の光は飛ぶ間 20×20")
	_check(result.large, "着いた光は部品の w×h（64×96）になる")
	_check(result.spawn > result.sound and result.sound >= 0, "ユニットは光が出た後に遅れて出る（音 %d 刻み、出現 %d 刻み）" % [result.sound, result.spawn])
	_check(result.gone > result.spawn and result.spawn >= 0, "光はユニットが出た後に消える（time + anime × interval、消えた %d 刻み）" % result.gone)
	_check(result.spawn_at.distance_to(result.flash_at) <= 0.5, "光の着く所と子の出た所が同じ（光 %s、子 %s）" % [result.flash_at, result.spawn_at])
	_check(result.children == 1, "summon_max 1 なら直接の召喚は1回（%d 体）" % result.children)


# 弾から出た召喚（正規兵の形）：入口の静止弾の next3 から召喚の部品を出す。光は range 先へ飛ぶ。
func _chain() -> void:
	var parent := {"func": "missile", "check": 9999, "range": 0, "speed": 0, "time": 0, "damage": -3,
		"next_last": true, "next3": ["child"], "sound": "se_start"}
	var child := {"func": "summon", "add": "sf_wisp", "sound": "se_chain", "w": 64, "h": 64, "a": 160,
		"anime": 5, "anime_interval": 2, "time": 8, "range": 64}
	var skill := {"name": "動員の試し", "kind": "classic", "entry": "start", "parts": {"start": parent, "child": child}}
	var result := _watch(_make(skill), "se_chain", Vector2(64, 64))
	_check(result.sound >= 0, "弾から出た召喚も部品の音を鳴らす")
	_check(result.small and result.large, "弾から出た召喚も 20×20 の光が飛んで、着いたら 64×64 になる")
	_check(result.spawn > result.sound and result.sound >= 0, "弾から出た召喚も光の後に遅れて出る（音 %d、出現 %d）" % [result.sound, result.spawn])
	_check(result.spawn_at.distance_to(result.flash_at) <= 0.5, "弾から出た召喚も光の着く所と子の出た所が同じ（光 %s、子 %s）" % [result.flash_at, result.spawn_at])
	_check(result.children >= 2, "弾から出た召喚は summon_max 1 に数えない（%d 体）" % result.children)


# 同じ刻みに弾から2体呼ぶ：2体の場所が重ならず、それぞれの光の着く所と子の出た所が一致する。
func _chain_twice() -> void:
	var parent := {"func": "missile", "check": 9999, "range": 0, "speed": 0, "time": 0, "damage": -3,
		"next_last": true, "next3": ["child", "child"], "sound": "se_start"}
	var child := {"func": "summon", "add": "sf_wisp", "w": 64, "h": 64, "a": 160,
		"anime": 5, "anime_interval": 2, "time": 8, "range": 64}
	var skill := {"name": "二重動員", "kind": "classic", "entry": "start", "parts": {"start": parent, "child": child}}
	var sim := _make(skill)
	var fires := {}
	for i in 300:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			if raw[j * 8 + 5] == 64 and raw[j * 8 + 6] == 64 and not fires.has(ids[j]):
				fires[ids[j]] = Vector2(raw[j * 8 + 1], raw[j * 8 + 2])
	var kids: Array[Vector2] = []
	for unit in sim.n:
		if unit < sim.summon_sources.size() and sim.summon_sources[unit] == 0:
			kids.append(sim.pos[unit])
	if not _check(kids.size() >= 2 and fires.size() >= 2, "同じ刻みの2体の召喚が出る（子 %d、光 %d）" % [kids.size(), fires.size()]):
		return
	_check(kids[0].distance_to(kids[1]) > 0.3, "2体の出た所が重ならない（%s、%s）" % [kids[0], kids[1]])
	var matched := true
	for p: Vector2 in fires.values():
		var best := 1e9
		for q in kids:
			best = minf(best, p.distance_to(q))
		matched = matched and best <= 0.5
	_check(matched, "それぞれの光の着く所と子の出た所が一致する（光 %s、子 %s）" % [fires.values(), kids])


# 音・光の大きさ・出現・光の消えた刻みを見る。
func _watch(sim: Sim, sound_name: String, size := Vector2(64, 96)) -> Dictionary:
	var sound_tick := -1
	var spawn_tick := -1
	var small := false
	var large := false
	var gone_tick := -1
	var flash_at := Vector2(-1, -1)
	var spawn_at := Vector2(-1, -1)
	for i in 600:
		sim.view_events.clear()
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "sound" and ev.get("name") == sound_name and sound_tick < 0:
				sound_tick = sim.tick
		var sizes := _shot_sizes(sim)
		if sound_tick >= 0 and spawn_tick < 0:
			small = small or sizes.has(Vector2(20, 20))
			large = large or sizes.has(size)
			var raw: PackedFloat32Array = sim.native.get_classic_shots()
			for k in range(0, raw.size(), 8):
				if Vector2(raw[k + 5], raw[k + 6]) == size:
					flash_at = Vector2(raw[k + 1], raw[k + 2])
		if spawn_tick < 0 and _children(sim) > 0:
			spawn_tick = sim.tick
			for unit in sim.n:
				if unit < sim.summon_sources.size() and sim.summon_sources[unit] == 0:
					spawn_at = sim.pos[unit]
					break
		if spawn_tick >= 0 and gone_tick < 0 and sizes.is_empty():
			gone_tick = sim.tick
	return {"sound": sound_tick, "small": small, "large": large, "spawn": spawn_tick, "gone": gone_tick, "children": _children(sim), "flash_at": flash_at, "spawn_at": spawn_at}


func _resume() -> void:
	var sim := _make()
	if not _check(sim.prepare_checkpoint(), "途中保存の準備ができる（%s）" % sim.checkpoint_problem):
		return
	var saved := PackedByteArray()
	for i in 600:
		sim.view_events.clear()
		sim.step()
		var heard := sim.view_events.any(func(ev: Dictionary) -> bool: return ev.get("type") == "sound" and ev.get("name") == "se_call")
		if heard:
			saved = sim.capture_checkpoint()
			break
	if not _check(not saved.is_empty() and _children(sim) == 0, "光が飛んでいる間はまだユニットがいない"):
		return
	var again := _make()
	again.prepare_checkpoint()
	if not _check(again.restore_checkpoint(saved), "光を待つ注文を含む途中保存を読み戻せる（%s）" % again.checkpoint_problem):
		return
	for i in 300:
		again.step()
		if _children(again) > 0:
			break
	_check(_children(again) == 1, "読み戻した後、光が着いてユニットが出る（%d 体）" % _children(again))
