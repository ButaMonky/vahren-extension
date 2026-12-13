# #1383 成長⑤b：補助の技（ally_buff）のデータと戦闘を確かめる。
#   valid() の真偽、apply() の型、4種の対象（範囲内の全員・範囲内の1人・名指し・全体）で
#   かかる人・かからない人・待ち時間の後の再使用、かけたときの Lua、途中保存の後の名指し、名前の無い人材・区域。
# 使い方：godot --headless --path . --script res://tests/check_ally_buff_skill.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const OWNERS := ["captain", "a", "b", "c", "far", "enemy"]
# 使う人(0)、近い味方 a(1.5)・b(3.0)、円の外の c(7.0)、遠い味方 far、動かない敵。
const SPOTS := [Vector2(5.5, 5.5), Vector2(7.0, 5.5), Vector2(8.5, 5.5), Vector2(12.5, 5.5),
	Vector2(25.5, 20.5), Vector2(5.5, 8.5)]
const TEST_EFFECTS := {
	"t_morale": {"name": "士気", "color": "#ffcc66", "stack": "refresh", "max_stacks": 1, "duration_sec": 3, "atk_mul": 1.5},
	"t_song": {"name": "歌", "color": "#ff99cc", "stack": "refresh", "max_stacks": 1, "duration_sec": 10, "def_add": 1},
	"t_guard": {"name": "加護", "color": "#99ccff", "stack": "refresh", "max_stacks": 1, "duration_sec": 1, "def_add": 2},
	"t_mark": {"name": "印", "color": "#cccccc", "stack": "refresh", "max_stacks": 1, "duration_sec": 20, "def_add": 0.5},
}

var passed := 0
var failed := 0
var data := {}
var effects := {}
var caster_hits := 0   # 0番の部隊の隊長（技を使う人）が当てた回数


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_type_ally_buff") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに補助の技と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects.merge(TEST_EFFECTS.duplicate(true), true)
		_validity()
		_applied_type()
		_sample()
		_circle_all()
		_song()
		_named()
		_whole()
		_area()
		_missing_names()
		_checkpoint()
	print("補助の技　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _examples() -> Dictionary:
	return {
		"morale": {"name": "士気向上", "kind": "ally_buff", "reach": 6, "cooldown": 20, "status": "t_morale", "stacks": 1,
			"target": {"shape": "circle"}, "on_hit_lua": "exp_rate_set(hit_target(), \"士気\", 1.5, 30)"},
		"song": {"name": "歌唱", "kind": "ally_buff", "reach": 6, "cooldown": 6, "status": "t_song",
			"target": {"shape": "circle", "skip_affected": true, "pick": "nearest", "count": 1}},
		"king_guard": {"name": "王を守る加護", "kind": "ally_buff", "reach": 1, "cooldown": 30, "status": "t_guard",
			"target": {"shape": "all", "persons": ["king"]}},
		"drum": {"name": "全軍の鼓舞", "kind": "ally_buff", "reach": 1, "cooldown": 60, "status": "t_morale",
			"target": {"shape": "all"}},
	}


func _validity() -> void:
	var examples := _examples()
	var all_ok := true
	for id: String in examples:
		all_ok = all_ok and Skill.valid(examples[id], effects)
	_check(all_ok, "仕様の4種の例が正しい")
	var base: Dictionary = examples.song
	var bad := {
		"状態も Lua も無い": _with(base, {}, ["status"]),
		"作品に無い状態": _with(base, {"status": "nothing"}),
		"0秒の状態ではない（続く時間が無い）": _with(base, {"status": "zzz_zero"}),
		"待ち時間が無い": _with(base, {}, ["cooldown"]),
		"待ち時間 0": _with(base, {"cooldown": 0}),
		"待ち時間 601": _with(base, {"cooldown": 601}),
		"重ね数 17": _with(base, {"stacks": 17}),
		"重ね数 1.5": _with(base, {"stacks": 1.5}),
		"最初の待ち 601": _with(base, {"first_delay": 601}),
		"cast_when の誤り": _with(base, {"cast_when": "always"}),
		"友軍誤射": _with(base, {"friendly_fire": 0}),
		"命中時の状態": _with(base, {"on_hit_effect": "t_mark"}),
		"経験値の奪取": _with(base, {"exp_steal": 1}),
		"基準 target は予約": _with(base, {"target": {"base": "target"}}),
		"基準 impact は予約": _with(base, {"target": {"base": "impact"}}),
		"基準 person に人材が無い": _with(base, {"target": {"base": "person"}}),
		"半径 100": _with(base, {"target": {"radius": 100}}),
		"半径 0": _with(base, {"target": {"radius": 0}}),
		"角度 0": _with(base, {"target": {"shape": "fan", "angle": 0}}),
		"直線に幅が無い": _with(base, {"target": {"shape": "line", "length": 3}}),
		"区域の形に区域名が無い": _with(base, {"target": {"shape": "area"}}),
		"知らない形": _with(base, {"target": {"shape": "square"}}),
		"知らない欄": _with(base, {"target": {"shape": "circle", "radious": 3}}),
		"人数 65": _with(base, {"target": {"pick": "nearest", "count": 65}}),
		"人数 0": _with(base, {"target": {"pick": "nearest", "count": 0}}),
		"体力の割合 101": _with(base, {"target": {"hp_below": 101}}),
		"役割が空": _with(base, {"target": {"roles": []}}),
		"知らない役割": _with(base, {"target": {"roles": ["king"]}}),
		"作品に無い with_status": _with(base, {"target": {"with_status": "nothing"}}),
		"lua の本文が無い": _with(base, {"target": {"pick": "lua"}}),
		"lua でないのに本文": _with(base, {"target": {"pick": "all", "pick_lua": "return {}"}}),
		"人材が名前の配列でない": _with(base, {"target": {"shape": "all", "persons": "king"}}),
		"target が表でない": _with(base, {"target": "circle"}),
	}
	effects["zzz_zero"] = effects.t_mark.merged({"duration_sec": 0}, true)
	var wrong: Array[String] = []
	for caption: String in bad:
		if Skill.valid(bad[caption], effects):
			wrong.append(caption)
	effects.erase("zzz_zero")
	_check(wrong.is_empty(), "範囲外・欠け・禁止の欄は偽 %s" % [wrong])
	var good := [_with(base, {"cast_when": "any", "first_delay": 2, "stacks": 3}),
		_with(base, {}, ["status"]).merged({"on_hit_lua": "apply_status(\"t_mark\")"}),
		_with(base, {"target": {"base": "person", "base_person": "x", "shape": "fan", "radius": 3, "angle": 90}}),
		_with(base, {"target": {"base": "mark", "base_mark": "gate", "shape": "line", "length": 4, "width": 1}}),
		_with(base, {"target": {"shape": "area", "area": "camp", "side": "both", "roles": ["leader", "building"],
			"include_self": false, "unit_types": ["soldier"], "in_area": "camp", "with_status": "t_mark",
			"without_status": "t_song", "hp_below": 50, "pick": "hurt", "count": 64}}),
		_with(base, {"target": {"pick": "lua", "pick_lua": "return {}", "count": 2}}),
		_with(base, {"target": {"pick": "random", "count": 2}})]
	var all_good := true
	for skill: Dictionary in good:
		all_good = all_good and Skill.valid(skill, effects)
	_check(all_good, "全部の欄を範囲内で書いた補助の技は正しい")
	var attack := {"name": "矢", "kind": "homing_shot", "reach": 6, "speed": 10, "distance": 10}
	var heal := {"name": "手当て", "kind": "ally_heal", "reach": 6, "amount": 10}
	# #1792 から回復の技（と範囲の技）は target を書ける。ほかの攻撃の技は今までどおり偽。
	_check(Skill.valid(attack, effects) and Skill.valid(heal, effects)
		and not Skill.valid(_with(attack, {"target": {"shape": "circle"}}), effects)
		and Skill.valid(_with(heal, {"target": {"shape": "circle"}}), effects),
		"弾の技に target を付けると偽、回復の技は真（付けなければ今と同じ真）")
	_check(Skill.target_problem({"base": "target"}, base, effects).contains("予約")
		and Skill.target_problem({"shape": "all"}, base, effects).is_empty(), "target_problem が理由の文を返す")
	# 既存の見本の技はすべて今と同じく正しい（補助の技は見本にも足した）。
	var samples_ok := true
	var count := 0
	for path: String in ["res://data/strategy/b04_skill_sample/scenario.json", "res://data/strategy/north_ferry_hold/scenario.json"]:
		var scenario: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not scenario is Dictionary:
			samples_ok = false
			continue
		var catalog := Loader.effects_for(scenario)
		var skills: Dictionary = scenario.get("battle_skills", {})
		for id: String in skills:
			count += 1
			if not Skill.valid(skills[id], catalog):
				samples_ok = false
				print("  正しくない見本の技：", id)
	_check(samples_ok and count >= 6, "見本の作品の技（%d 個）がすべて正しい" % count)
	_check(Skill.native_method("ally_buff") == &"set_unit_type_ally_buff" and Skill.supports_hit_lua("ally_buff")
		and not Skill.supports_friendly_fire("ally_buff") and not Skill.accepts_on_hit("ally_buff"),
		"補助の技は Lua を持てるが、誤射・命中時の状態は持てない")
	var fresh := Skill.ally_buff("新しい補助")
	_check(fresh.kind == "ally_buff" and fresh.target == {"shape": "circle"} and not fresh.has("status")
		and not Skill.valid(fresh, effects) and Skill.valid(fresh.merged({"status": "t_song"}), effects),
		"初期値は状態を選べば正しい")


func _applied_type() -> void:
	var unit := {"name": "兵", "hp": 100, "range": 1.0, "cooldown": 1.5, "ranged": false,
		"homing_shot": {"speed": 3, "distance": 4}, "on_hit_lua": "x()", "friendly_fire": 2}
	var song: Dictionary = _examples().song
	var buffed := Skill.apply(unit, song)
	_check(buffed.ally_buff == {"skill": "歌唱", "status": "t_song", "stacks": 1, "cast_when_missing": true, "first_delay": 0.0}
		and buffed.target == song.target and buffed.target != null and not is_same(buffed.target, song.target)
		and is_equal_approx(float(buffed.cooldown), 6.0) and buffed.ranged == true and float(buffed.range) == 6.0
		and not buffed.has("homing_shot") and not buffed.has("on_hit_lua") and not buffed.has("friendly_fire"),
		"apply() は補助の型を作り、兵種の攻撃・Lua・誤射を消す")
	var lua_only: Dictionary = _with(song, {"cast_when": "any", "first_delay": 1.5}, ["status"])
	lua_only["on_hit_lua"] = "apply_status(\"t_mark\")"
	var scripted := Skill.apply(unit, lua_only)
	_check(scripted.ally_buff.status == "" and scripted.ally_buff.cast_when_missing == false
		and is_equal_approx(scripted.ally_buff.first_delay, 1.5) and scripted.on_hit_lua == lua_only.on_hit_lua,
		"Lua だけの補助は cast_when any、かけたときの Lua を型に載せる")
	var heal := Skill.apply(buffed, {"name": "手当て", "kind": "ally_heal", "reach": 5, "amount": 10})
	_check(not heal.has("ally_buff") and not heal.has("target") and heal.ally_heal.amount == 10.0,
		"他の種類の技で上書きすると補助と target は残らない")
	var no_status := Skill.apply(unit, _with(song, {}, ["status"]).merged({"on_hit_lua": "x()"}))
	_check(no_status.ally_buff.cast_when_missing == false, "状態が無い補助の既定は any")


func _sample() -> void:
	var doc := Document.new()
	var opened := doc.open(SAMPLE)
	_check(opened == OK and doc.asset_issues().is_empty(), "見本の作品を作者用に読み込める (%s)" % doc.problem)
	if opened != OK:
		return
	var catalog := Loader.effects_for(doc.data)
	_check(Skill.valid(doc.data.battle_skills.b04_song, catalog) and Skill.valid(doc.data.battle_skills.b04_cheer, catalog),
		"見本に足した補助の技（渡し唄・掛け声）が正しい")


# ---------- 戦闘 ----------
func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["buff_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000, "atk": 0}, true)
	return units


# 6部隊（隊長だけ）を置き、0番の隊長に技を持たせる。自動の作戦は止める。
func _fixture(skill: Dictionary, growth_on := false, areas := {}, owners := OWNERS) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	for area_name: String in areas:
		map.areas[area_name] = areas[area_name]
	var squads: Array = []
	for i in SPOTS.size():
		var enemy := i == SPOTS.size() - 1
		var squad := {"team": int(enemy), "leader": "buff_dummy", "x": SPOTS[i].x, "y": SPOTS[i].y,
			"facing": [1, 0], "hold": true, "troops": []}
		if i == 0:
			squad["leader_skill"] = skill
		squads.append(squad)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	if growth_on:
		stage["_growth_on"] = true
	var sim := Sim.new()
	sim.setup(map, stage, _units(), data.rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _unit(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 刻みを進め、[刻み, 使った人, かかった人] を集める。
func _run(sim: Sim, ticks: int, rows: Array = []) -> Array:
	for i in ticks:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_buff_events()
		var hits: PackedFloat32Array = sim.native.get_events()
		for row in range(0, hits.size(), 5):
			if int(hits[row]) == 0 and int(hits[row + 1]) == _unit(sim, 0):
				caster_hits += 1
		for row in range(0, raw.size(), 4):
			rows.append([sim.tick, int(raw[row]), int(raw[row + 1])])
	return rows


func _targets(rows: Array, at_tick := -1) -> Array:
	var result := []
	for row: Array in rows:
		if at_tick < 0 or row[0] == at_tick:
			result.append(row[2])
	return result


func _cast_ticks(rows: Array) -> Array:
	var result := []
	for row: Array in rows:
		if result.is_empty() or result[-1] != row[0]:
			result.append(row[0])
	return result


func _has(sim: Sim, unit: int, status: String) -> bool:
	var effect: int = sim.effect_ids.find(status)
	var list: PackedInt32Array = sim.native.get_unit_effects(unit)
	for row in range(0, list.size(), 3):
		if list[row] == effect:
			return true
	return false


func _slots(sim: Sim, slots: Array) -> Array:
	var result := []
	for slot: int in slots:
		result.append(_unit(sim, slot))
	return result


# 範囲内の味方全員（士気向上）：円の中の味方だけ、待ち時間の後に再使用、かけたときの Lua が1人ずつ。
func _circle_all() -> void:
	var skill := {"name": "士気向上", "kind": "ally_buff", "reach": 4, "cooldown": 2, "status": "t_morale",
		"target": {"shape": "circle"},
		"on_hit_lua": "exp_rate_set(hit_target(), \"士気\", 1.5, 30)\napply_status(\"t_mark\")"}
	var sim := _fixture(skill, true)
	var caster := _unit(sim, 0)
	caster_hits = 0
	var rows := _run(sim, 200)
	var casts := _cast_ticks(rows)
	var inside := _slots(sim, [0, 1, 2])
	print("CIRCLE ", rows)
	_check(casts.size() >= 2 and _targets(rows, casts[0]) == inside,
		"円の中の味方（自分を含む）に番号順でかかり、円の外・遠い味方・敵にはかからない")
	var every_caster: bool = rows.all(func(row: Array) -> bool: return row[1] == caster)
	_check(every_caster and casts.size() >= 2 and casts[1] - casts[0] >= 90 and casts[1] - casts[0] <= 100,
		"全員にかかっている間は使わず、3秒で切れた後に再使用する（間 %s）" % [casts])
	var marked := true
	var rated := true
	for slot in SPOTS.size():
		var unit := _unit(sim, slot)
		var expected := slot <= 2
		marked = marked and _has(sim, unit, "t_mark") == expected
		rated = rated and (sim.growth.units.has(unit) and sim.growth.units[unit].rates.has("士気")) == expected
	_check(marked and rated, "かけたときの Lua がかかった人ごとに動き、apply_status と exp_rate_set が効く")
	_check(caster_hits == 0, "補助の隊長は攻撃しない（敵が射程内にいても）")


# 範囲内の味方1人（歌唱）：まだかかっていない人を近い順に1人ずつ。全員かかったら使わない。
func _song() -> void:
	var skill := {"name": "歌唱", "kind": "ally_buff", "reach": 4, "cooldown": 1, "status": "t_song",
		"target": {"shape": "circle", "skip_affected": true, "pick": "nearest", "count": 1}}
	var sim := _fixture(skill)
	var rows := _run(sim, 240)
	var casts := _cast_ticks(rows)
	var spaced: bool = casts.size() == 3 and casts[1] - casts[0] >= 30 and casts[2] - casts[1] >= 30
	print("SONG ", rows)
	_check(_targets(rows) == _slots(sim, [0, 1, 2]) and spaced,
		"自分→近い a→b の順に1人ずつ、待ち時間を置いてかけ、円の中が全員かかったら使わない")


# 人材の名指し（王を守る加護）：範囲に関係なくその人だけ。倒れたら使わない。
func _named() -> void:
	var skill := {"name": "王を守る加護", "kind": "ally_buff", "reach": 1, "cooldown": 2, "status": "t_guard",
		"target": {"shape": "all", "persons": ["far"]}}
	var sim := _fixture(skill)
	var rows := _run(sim, 100)
	var far := _unit(sim, 4)
	var casts := _cast_ticks(rows)
	_check(_targets(rows).size() >= 2 and _targets(rows).all(func(id: int) -> bool: return id == far)
		and casts[1] - casts[0] >= 60, "遠くにいる名指しの人材だけに、待ち時間ごとにかける")
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[far], "radius": 0.1,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 3000000.0})
	var after := _run(sim, 120)
	_check(sim.alive[far] == 0 and after.is_empty(), "名指しの人材が倒れたら使わない")


# 範囲に関係なく味方全員（全軍の鼓舞）。
func _whole() -> void:
	var skill := {"name": "全軍の鼓舞", "kind": "ally_buff", "reach": 1, "cooldown": 60, "status": "t_morale",
		"target": {"shape": "all"}}
	var sim := _fixture(skill)
	var rows := _run(sim, 60)
	var casts := _cast_ticks(rows)
	_check(casts.size() == 1 and _targets(rows) == _slots(sim, [0, 1, 2, 3, 4]),
		"地図の端の味方まで全員に1回かけ、敵にはかけない")


# 地図の区域（形 area）：区域の中のマスにいる味方だけ。
func _area() -> void:
	var skill := {"name": "陣の加護", "kind": "ally_buff", "reach": 1, "cooldown": 60, "status": "t_morale",
		"target": {"shape": "area", "area": "camp"}}
	var sim := _fixture(skill, false, {"camp": Rect2i(Vector2i(4, 4), Vector2i(4, 3)), "zz_other": Rect2i(0, 0, 2, 2)})
	var rows := _run(sim, 30)
	_check(_targets(rows) == _slots(sim, [0, 1]) and sim.target_warnings.is_empty(),
		"区域の中（両端のマスを含む）の味方だけにかける")


# 名前が無い人材・区域・兵種：落ちずに誰にもかけず、警告は戦闘ごとに1回。
func _missing_names() -> void:
	var cases := {
		"人材": {"shape": "all", "persons": ["nobody"]},
		"区域": {"shape": "area", "area": "nowhere"},
		"基準の人材": {"base": "person", "base_person": "nobody", "shape": "circle", "radius": 30},
		"兵種": {"shape": "all", "unit_types": ["no_such_unit"]},
	}
	for caption: String in cases:
		var skill := {"name": "迷子の加護", "kind": "ally_buff", "reach": 1, "cooldown": 1, "status": "t_guard",
			"target": cases[caption]}
		var sim := _fixture(skill)
		var rows := _run(sim, 90)
		_check(rows.is_empty() and sim.target_warnings.size() == 1, "名前の無い%sでは誰にもかけず、警告は1回 %s"
			% [caption, sim.target_warnings])


# 途中保存 → 復元の後も名指しが効く（人材の番号が残る）。
func _checkpoint() -> void:
	var skill := {"name": "王を守る加護", "kind": "ally_buff", "reach": 1, "cooldown": 2, "status": "t_guard",
		"target": {"shape": "all", "persons": ["b"]}}
	var saving := _fixture(skill)
	var restored := _fixture(skill)
	if not _check(saving.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	_run(saving, 20)
	var bytes := saving.capture_checkpoint()
	var expected := _run(saving, 150)
	_run(restored, 5)
	_check(restored.restore_checkpoint(bytes) and restored.tick == 20, "補助の技のある戦闘を途中保存から戻せる")
	var replay := _run(restored, 150)
	var b := _unit(restored, 2)
	_check(not replay.is_empty() and replay == expected and _targets(replay).all(func(id: int) -> bool: return id == b),
		"復元の後も名指しの人材だけに、保存元と同じ刻みでかける")


func _with(source: Dictionary, changes: Dictionary, remove: Array = []) -> Dictionary:
	var copy := source.duplicate(true)
	for key: String in remove:
		copy.erase(key)
	for key: String in changes:
		copy[key] = changes[key]
	return copy


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
	return ok
