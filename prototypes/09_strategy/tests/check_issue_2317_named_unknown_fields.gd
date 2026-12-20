# 実戦DLLと既存のhit Luaの入口で、未知欄の警告だけを比べる。
extends "res://tests/check_classic_lua.gd"

const PART := {"func":"missile", "str":{"type":"attack","pct":100}, "speed":10,
	"range":320, "w":8, "h":8, "d360_adj":17.0, "colligion":9, "360adj":45}
const CLEAN := 'shot{func="missile",str={type="attack",pct=100},speed=10,range=320,w=8,h=8,d360_adj=17}'
const INLINE := 'shot{func="missile",str={type="attack",pct=100},speed=10,range=320,w=8,h=8,d360_adj=17,colligion=9,["360adj"]=45}'
const KEYS := ["360adj", "colligion"]

func _initialize() -> void:
	_run_parity.call_deferred()


func _run_parity() -> void:
	data = Loader.load_all()
	var results := {}
	for mode: String in ["inline", "named", "linked", "linked_clean", "named_clean", "clean", "fixed"]:
		results[mode] = _exercise(mode)
	if results.values().any(func(result: Dictionary): return result.is_empty()):
		quit(1)
		return
	for mode: String in ["inline", "named", "linked"]:
		var result: Dictionary = results[mode]
		_check(result.unknown == KEYS, mode + ": 未知欄だけを一度ずつ返す")
		_check(result.warning_count == 1 and result.first_warnings == result.latest_warnings,
			mode + ": 1件だけ警告し、同じ送信元からの繰返し発火で増やさない")
		_check(result.latest_warnings[0].contains("360adj, colligion") if result.warning_count == 1 else false,
			mode + ": 同じ既存警告を使う")
	for mode: String in ["clean", "linked_clean", "named_clean", "fixed"]:
		_check(results[mode].unknown.is_empty() and results[mode].warning_count == 0,
			mode + ": 正規欄と既登録部品は警告しない")
	_check(results.fixed.fixed >= 0, "既登録の番号を返す短い経路を保つ")
	for mode: String in ["inline", "named", "linked"]:
		var out: Dictionary = results[mode]
		var normal: Dictionary = results[{"linked": "linked_clean", "named": "named_clean"}.get(mode, "clean")]
		_check(out.parts == normal.parts and out.links == normal.links and out.shots == normal.shots and out.hp == normal.hp,
			mode + ": 発射部品・つなぎ・表示行数・HPを警告だけで変更しない")
	_check(results.inline.hp[-1] < results.inline.hp[0],
		"HPの確認は空振りでなく、直接部品の攻撃で実際に減る")
	print("LUA2317_RESULT ", passed, " ", failed)
	quit(int(failed > 0))


func _exercise(mode: String) -> Dictionary:
	var sim := _make_sim()
	var shooter: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var spec: Dictionary = Sample.slash_kit().duplicate(true)
	var fields := PART.duplicate(true)
	if mode in ["linked_clean", "named_clean"]:
		fields.erase("colligion")
		fields.erase("360adj")
	spec.parts = {"cut": fields}
	spec.entry = "cut"
	sim._classic_skills["diagnostic_2317"] = spec
	var source := "fire(" + INLINE + ")"
	match mode:
		"named", "named_clean":
			source = 'fire(skill_part("diagnostic_2317#cut"))'
		"linked", "linked_clean":
			source = "local start=" + CLEAN + '; start:next{skill_part("diagnostic_2317#cut")}; fire(start)'
		"clean":
			source = "fire(" + CLEAN + ")"
		"fixed":
			source = 'fire(skill_part("cm_arrow#shot"))'
	var compiled := _run(source, shooter, foe, sim._lua_context("hit"))
	if not _check(String(compiled.problem).is_empty() and compiled.get("fires", []).size() == 1,
		mode + ": 正規hit Luaは発射要求を一つ返す"):
		return {}
	var made := Classic.fire_graph(compiled.fires[0][1], sim._classic_skills, sim._classic_ref_index, sim._vt_attr_index)
	if not _check(not made.has("problem"), mode + ": 戦闘DLLへ渡す発射組が作られる"):
		return {}
	var once := _lua(sim, source, shooter, foe)
	var warnings: Array = sim._skill_hit_problems.keys()
	var first_shots: int = sim.native.get_classic_shots().size()
	var twice := _lua(sim, source, shooter, foe)
	var twice_shots: int = sim.native.get_classic_shots().size()
	var final_warning: Array = sim._skill_hit_problems.keys()
	_check(once.is_empty() and twice.is_empty() and first_shots > 0 and twice_shots == first_shots * 2,
		mode + ": 警告で発射が中止されない")
	var hp: Array[float] = [float(sim.native.get_hp()[foe])]
	for step in 70:
		sim.step()
		hp.append(float(sim.native.get_hp()[foe]))
	print("LUA2317 ", mode, " unknown=", made.get("unknown", []), " warning=", final_warning.size(),
		" rows=", [first_shots, twice_shots], " hp=", [hp[0], hp[-1]])
	return {"unknown": made.get("unknown", []), "parts": made.get("parts", []), "links": made.get("links", []),
		"fixed": made.get("fixed", -1), "shots": [first_shots, twice_shots], "hp": hp,
		"warning_count": final_warning.size(), "first_warnings": warnings, "latest_warnings": final_warning}
