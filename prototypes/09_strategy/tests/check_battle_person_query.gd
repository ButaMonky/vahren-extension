# 戦闘の技の Lua から人材を探す・読む関数（#1721、LUA-QUERY-FUNCTIONS.md §5・段階 Q4）を確かめる。
#   find_persons・person_get（state）・person_units・unit_distance_to・battle_time_left・配列の小関数の乱数、
#   写しの保存→再開・壊れた写し・写しの無い戦闘、合図の Lua での組み合わせ、1000 人の写しの大きさ。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Fight := preload("res://scripts/strategy/strategy_battle.gd")
const Save := preload("res://scripts/strategy/active_battle_save.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const StrategyLua := preload("res://scripts/strategy/strategy_lua.gd")
const PersonQuery := preload("res://scripts/person_query.gd")

# 値を文字にして取り出す（exp_earned_by の2つ目を試験の読み取り係が受け取る）。
const PRELUDE := """
local function S(v)
    if type(v) ~= "table" then return tostring(v) end
    local out = "{"
    for i = 1, #v do
        if i > 1 then out = out .. "," end
        out = out .. S(v[i])
    end
    return out .. "}"
end
local function OUT(v) exp_earned_by(0, "OUT:" .. S(v)) end
"""

var passed := 0
var failed := 0
var _runner := HitLua.new()
var _count := 0
var _out: Array = []
var _old_library := false


func _initialize() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	doc["growth"] = {}
	for side: Dictionary in doc.factions:
		side.player = side.id == "ferrymen"
	var core = Strategy.make_core(doc)
	core.new_game(937)
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var stage := Fight.build_stage(core, attack, "attack")
	_check_snapshot(core, stage)
	var sim := _sim(stage)
	_check_same_as_strategy(core, sim)
	_check_battle_fields(core, sim)
	_check_units_and_time(sim)
	_check_random(stage)
	_check_restore(core, attack, stage)
	_check_broken(stage)
	_check_hook(sim)
	_measure(core)
	print("戦闘の人材の問い合わせ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 1. 写しの順と欄。
func _check_snapshot(core, stage: Dictionary) -> void:
	var rows: Variant = stage.get("_person_snapshot")
	_check(rows is Array, "戦略の戦闘は stage._person_snapshot を持つ")
	if not rows is Array:
		return
	var ids: Array = rows.map(func(row: Dictionary) -> String: return row.id)
	_check(ids == Array(core.person_order), "写しは person_order の順の全人材：%s" % [ids])
	var keys_ok := true
	for row: Dictionary in rows:
		var keys: Array = row.keys()
		keys.sort()
		var want: Array = PersonQuery.SNAPSHOT_KEYS.duplicate()
		want.sort()
		keys_ok = keys_ok and keys == want
	_check(keys_ok, "写しの欄は §5.1 の15欄")
	_check(PersonQuery.check_snapshot(rows) is Array, "戦略の写しは検査を通る")


# 1. 戦略の find_persons と同じ結果（in_battle・戦闘中のレベルを除く）。
func _check_same_as_strategy(core, sim: Sim) -> void:
	var host := StrategyLua.new()
	for spec: String in ['{alive = "any"}', '{faction = "coast"}', '{sort = "name"}', '{sort = "-level", alive = "any"}',
			'{level_min = 2}', '{unit_type = {"knight", "soldier"}, sort = "id"}', '{employed = true, limit = 2}',
			'{where = function(id) return person_get(id, "troop") == "knight" end}',
			'{sort = function(id) return person_get(id, "name") end}']:
		var strategy: Variant = host.run(core, "return find_persons" + spec, "test", "")
		var battle := _lua(sim, "OUT(find_persons" + spec + ")")
		_check(strategy is Array and battle == [_text(strategy)], "find_persons%s が戦略と同じ：%s／%s" % [spec, battle, strategy])
	for key: String in ["name", "faction", "base", "leader", "troop", "battle_skill", "cost", "alive", "employed"]:
		var strategy: Variant = host.run(core, 'return person_get("toki", "%s")' % key, "test", "")
		var battle := _lua(sim, 'OUT(person_get("toki", "%s"))' % key)
		_check(battle == [_text(strategy)], "person_get の %s が戦略と同じ：%s／%s" % [key, battle, strategy])
	_check(_lua(sim, 'OUT(person_get("いない人", "name"))') == ["nil"], "無い人材 ID は nil")
	var bad := _lua(sim, 'OUT(person_get("toki", "背の高さ"))')
	_check(bad.size() == 1 and String(bad[0]).contains("知らない欄"), "知らない欄は誤り：%s" % [bad])
	bad = _lua(sim, 'OUT(find_persons{color = "red"})')
	_check(bad.size() == 1 and String(bad[0]).contains("知らない欄"), "find_persons の知らない欄は誤り：%s" % [bad])


# 2. in_battle・戦闘中のレベル・state。
func _check_battle_fields(core, sim: Sim) -> void:
	_check(_lua(sim, "OUT(find_persons{in_battle = true})") == ["{mio,suzu}"], "in_battle は出撃枠の人材")
	_check(_lua(sim, "OUT(find_persons{in_battle = false})") == ["{toki}"], "出撃していない人は in_battle = false")
	_check(_lua(sim, 'OUT(person_get("suzu", "in_battle"))') == ["true"], "person_get の in_battle")
	var unit: int = sim._person_unit("mio")
	var start := int(core.persons["mio"].level)
	sim.growth.script_level_up(unit, 2, [])
	_check(_lua(sim, 'OUT(person_get("mio", "level"))') == [str(start + 2)], "戦闘中に上がったレベルを読む")
	_check(_lua(sim, 'OUT(find_persons{level_min = %d, ids = {"mio"}})' % (start + 2)) == ["{mio}"], "find_persons のレベルも戦闘中の値")
	_check(_lua(sim, 'OUT(find_persons{sort = "-level", in_battle = true})') == ["{suzu,mio}" if int(core.persons["suzu"].level) >= start + 2 else "{mio,suzu}"],
		"sort もレベルの戦闘中の値")
	_check(int(core.persons["mio"].level) == start, "戦略の人材のレベルは変わらない")
	var states := _lua(sim, 'OUT({person_get("mio", "state"), person_get("suzu", "state"), person_get("toki", "state")})')
	_check(states == ["{alive,alive,absent}"], "state：出撃中は alive、出撃していない人は absent：%s" % [states])


# 3・4. person_units と unit_person の行き来、unit_distance_to、battle_time_left。
func _check_units_and_time(sim: Sim) -> void:
	var mio: int = sim._person_unit("mio")
	var suzu: int = sim._person_unit("suzu")
	_check(_lua(sim, 'OUT(person_units("mio"))') == ["{%d}" % mio], "person_units は本人の隊長の番号")
	_check(_lua(sim, 'OUT(unit_person(person_units("suzu")[1]))') == ["suzu"], "person_units → unit_person で元の人材に戻る")
	_check(_lua(sim, 'OUT(person_units("toki"))') == ["{}"], "出撃していない人は空")
	var p: Vector2 = sim.pos[mio]
	var got := _lua(sim, "OUT(unit_distance_to(%d, %f, %f))" % [mio, p.x + 3.0, p.y + 4.0])
	_check(got.size() == 1 and absf(float(got[0]) - 5.0) < 0.001, "unit_distance_to はユニットの中心と地点の距離：%s" % [got])
	got = _lua(sim, "OUT(unit_distance_to(%d, %f, %f) == unit_distance(%d, %d))" % [mio, sim.pos[suzu].x, sim.pos[suzu].y, mio, suzu])
	_check(got == ["true"], "unit_distance と同じ測り方")
	_bad_check(sim, "unit_distance_to(%d, 1)" % mio, "y")
	_check(_lua(sim, "OUT(battle_time_left())") == [str(sim.remaining_seconds())], "battle_time_left は残り秒")
	sim.native.adjust_unit_hp(suzu, -999999.0)
	sim._pull()
	_check(sim.alive[suzu] == 0, "鈴を倒した")
	_check(_lua(sim, 'OUT(person_units("suzu"))') == ["{}"], "倒れた人は person_units に入らない")
	_check(_lua(sim, 'OUT(person_get("suzu", "state"))') == ["defeated"], "倒れた人の state は defeated")
	_check(_lua(sim, 'OUT(find_persons{in_battle = true})') == ["{mio,suzu}"], "in_battle は生死を問わない")
	_check(_lua(sim, "OUT(unit_distance_to(%d, 1, 1))" % suzu) == ["nil"], "倒れた人の unit_distance_to は nil")


func _bad_check(sim: Sim, call: String, word: String) -> void:
	var got := _lua(sim, "OUT(%s)" % call)
	_check(got.size() == 1 and String(got[0]).contains("ERR") and String(got[0]).contains(word), "%s は誤り：%s" % [call, got])


# 5. 乱数：同じ種で同じ結果。使うと戦闘の乱数が進む。古いライブラリでは誤り。
func _check_random(stage: Dictionary) -> void:
	var source := 'OUT({random_int(1, 1000), random_int(1, 1000)})\nOUT(pick_random(find_persons{alive = "any"}, 2))'
	var a := _sim(stage)
	var b := _sim(stage)
	var first := _lua(a, source)
	_check(first.size() == 2 and not String(first[0]).contains("ERR"), "pick_random・random_int が動く：%s" % [first])
	_check(_lua(b, source) == first, "同じ種なら同じ結果")
	var c := _sim(stage)
	_lua(c, "OUT(count(find_persons{}))")
	_check(int(a.native.rng_index(1 << 20)) != int(c.native.rng_index(1 << 20)) or int(a.native.rng_index(1 << 20)) != int(c.native.rng_index(1 << 20)),
		"乱数を使った戦闘だけ乱数が進む")
	var d := _sim(stage)
	var e := _sim(stage)
	_lua(d, 'OUT(count(find_persons{alive = "any"}))\nOUT(take(filter(find_persons{}, function(id) return true end), 1))')
	_check(int(d.native.rng_index(1 << 20)) == int(e.native.rng_index(1 << 20)), "乱数を使わない呼び方では乱数が進まない")
	_old_library = true
	var old := _lua(a, "OUT(random_int(1, 6))")
	_old_library = false
	_check(old.size() == 1 and String(old[0]).contains("戦闘ライブラリが古いため乱数を使えません"), "古いライブラリでは誤りの文：%s" % [old])
	_check(_lua(a, "OUT(pick_random({1, 2}, 2))") == ["{1,2}"], "全部を選ぶときは乱数を使わない")


# 6. 保存→再開で写しが残る。
func _check_restore(core, attack: Dictionary, stage: Dictionary) -> void:
	var seed_value := int(stage._seed) & 0x7fffffff
	var sim := Save.make_sim(Loader.load_all(stage.duplicate(true)), seed_value)
	_check(sim.prepare_checkpoint(), "途中保存を準備する")
	for i in 3:
		sim.step()
	var saved := {"version": Save.VERSION, "id": "0123456789abcdef0123456789abcdef",
		"attack": attack, "seed": seed_value, "tick": sim.tick, "awakening_keeps_bonuses": sim.awakening_keeps_bonuses,
		"checkpoint": Marshalls.raw_to_base64(sim.capture_checkpoint())}
	if sim.has_battle_chapter_values():
		saved[Save.CHAPTER_VALUES] = true
	var restored := Save.restore(core, saved)
	_check(restored.problem.is_empty(), "戦闘中セーブから再開する " + restored.problem)
	if not restored.problem.is_empty():
		return
	var again: Sim = restored.sim
	var spec := 'OUT(find_persons{alive = "any", sort = "name"})\nOUT(person_get("toki", "base"))'
	_check(_lua(again, 'OUT(find_persons{alive = "any"})') == [_text(Array(core.person_order))], "再開後も全人材の写しがある")
	_check(_lua(again, spec) == _lua(sim, spec), "再開前と同じ結果")
	var rewound := Save.make_sim(Loader.load_all(stage.duplicate(true)), seed_value)
	_check(rewound.prepare_checkpoint() and rewound.restore_checkpoint(sim.capture_checkpoint()), "同じ戦場へ途中保存を戻す " + rewound.checkpoint_problem)
	_check(_lua(rewound, spec) == _lua(sim, spec), "戻したあとも写しが残る")


# 6. 壊れた写し・写しの無い戦闘は出撃枠だけ。
func _check_broken(stage: Dictionary) -> void:
	for broken: Variant in ["人材", [{"id": "mio"}, {"id": "mio"}], [{"id": "mio", "level": "高い"}], [{"name": "名無し"}], [3]]:
		var bad := stage.duplicate(true)
		bad["_person_snapshot"] = broken
		var sim := _sim(bad)
		_check(_lua(sim, 'OUT(find_persons{alive = "any"})') == ["{mio,suzu}"], "壊れた写し %s は出撃枠だけ" % [broken])
		_lua(sim, 'OUT(find_persons{alive = "any"})')
		_check(sim.person_query_warnings.size() == 1, "警告は1戦闘1回：%s" % [sim.person_query_warnings])
	var none := stage.duplicate(true)
	none.erase("_person_snapshot")
	var plain := _sim(none)
	_check(_lua(plain, 'OUT(find_persons{alive = "any"})') == ["{mio,suzu}"], "写しの無い戦闘は出撃枠の人材だけ")
	_check(plain.person_query_warnings.is_empty(), "写しが無いだけなら警告しない")
	_check(_lua(plain, 'OUT({person_get("suzu", "leader"), person_get("suzu", "faction"), person_get("toki", "name")})')
		== ["{knight,}"], "出撃枠の行は部隊から分かる欄だけ（出撃していない人は nil）")
	var extra := stage.duplicate(true)
	for row: Dictionary in extra._person_snapshot:
		row["未来の欄"] = 1
	var tolerant := _sim(extra)
	_check(_lua(tolerant, 'OUT(count(find_persons{alive = "any"}))') == ["3"] and tolerant.person_query_warnings.is_empty(),
		"知らない欄のある写しはそのまま読む")


# 7. 合図の Lua で select_units・filter・find_persons と watch を組み合わせる。
func _check_hook(sim: Sim) -> void:
	var mio: int = sim._person_unit("mio")
	_count += 1
	var id := "hook%d" % _count
	var source := 'local mine = person_units(find_persons{in_battle = true, faction = "ferrymen"}[1])[1]\n' \
		+ 'watch(filter(select_units{shape = "all", side = "both", include_self = true}, function(u) return u == mine end), "attacked", "見張り")'
	_check(_runner.compile(id, source).is_empty(), "合図の Lua を組み立てる")
	var result := _runner.evaluate(id, 0.0, sim.tick, [], mio, mio, _lookup(sim),
		{"place": "hook", "now": sim.native_tick, "rate": sim.rate(), "hook_names": ["見張り"], "hook_skill": "test"})
	var rows: Array = result.get("watches", [])
	_check(String(result.get("problem", "")).is_empty() and rows.size() == 1 and int(rows[0][1]) == mio,
		"watch(filter(select_units{...}), ...) で人材の隊長を見張る：%s %s" % [result.get("problem", ""), rows])


# 8. 人材 1000 人の写しの大きさ。
func _measure(core) -> void:
	var base: Dictionary = core.persons["toki"]
	for i in 1000 - core.person_order.size():
		var id := "extra_%04d" % i
		var copy := base.duplicate(true)
		copy["id"] = id
		copy["name"] = "人材%d" % i
		core.persons[id] = copy
		core.person_order.append(id)
	var rows := PersonQuery.snapshot(core)
	var size := JSON.stringify(rows).to_utf8_buffer().size()
	var bytes := var_to_bytes(rows).size()
	print("計測：人材 %d 人の写し JSON %.1f KB、Variant %.1f KB" % [rows.size(), size / 1024.0, bytes / 1024.0])
	_check(rows.size() == 1000, "1000 人の写しを作れる")


func _sim(stage: Dictionary) -> Sim:
	var sim := Save.make_sim(Loader.load_all(stage.duplicate(true)), int(stage._seed) & 0x7fffffff)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _lookup(sim: Sim) -> Callable:
	return func(what: Variant, unit: Variant, extra: Variant) -> Variant:
		if what == "exp_earned" and extra is String and String(extra).begins_with("OUT:"):
			_out.append(String(extra).substr(4))
			return 0.0
		if _old_library and what == "rand_index":
			return null
		return sim._hit_lua_read(what, unit, extra)


# 本文を命中時の Lua として動かし、OUT の値（誤りは "ERR:文"）を返す。
func _lua(sim: Sim, body: String) -> Array:
	_count += 1
	var id := "q%d" % _count
	var problem := _runner.compile(id, PRELUDE + body)
	if not problem.is_empty():
		return ["ERR:" + problem]
	_out = []
	var mio: int = sim._person_unit("mio")
	var result := _runner.evaluate(id, 0.0, sim.tick, [], mio, mio, _lookup(sim))
	var out := _out.duplicate()
	if not String(result.get("problem", "")).is_empty():
		out.append("ERR:" + String(result.problem))
	return out


# 戦略の Lua の結果を OUT と同じ文字にする。
func _text(value: Variant) -> String:
	if value is Array:
		var parts: Array = []
		for v: Variant in value:
			parts.append(_text(v))
		return "{" + ",".join(parts) + "}"
	if value == null:
		return "nil"
	if value is bool:
		return "true" if value else "false"
	return str(value)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
