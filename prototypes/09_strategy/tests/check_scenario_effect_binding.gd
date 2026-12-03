# 作品の効果は戦闘ごとに読み込まれ、命中で付いてもほかの作品には残らない。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")

var _passed := 0
var _failed := 0


# 定義の重なり・省略と、技が実際に当たった後の新しい状態を確かめる。
func _initialize() -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 657
	var definitions := {"ash_trace": {"name":"灰の印", "duration_sec":3.0, "period_sec":0.5,
		"hp_per_period":-7.0, "speed_mul":0.65, "color":"#a38775"},
		"poison": {"name":"不正な上書き", "duration_sec":33.0}}
	stage.effect_defs = definitions
	var skill := Skill.homing_shot("灰の矢")
	skill.on_hit_effect = "ash_trace"
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var data := Loader.load_all(stage)
	if _check(data.effects.has("ash_trace"), "戦闘が作品の効果の定義を読み込む"):
		_effects(stage, data)
	_finish()


# 公式の同名効果を守り、古い技と明示した作品の技を区別する。
func _effects(stage: Dictionary, data: Dictionary) -> void:
	var policy: Variant = Skill
	var catalog: Dictionary = data.effects
	var original: Dictionary = Loader.load_all({ "map":stage.map }).effects
	_check(catalog.poison == original.poison, "作品の定義で本体の毒を上書きできない")
	_check(not original.has("ash_trace") and stage.effect_defs.ash_trace.get("stack") == null
		and catalog.ash_trace.stack == "refresh", "既定値を補うときも本体と保存元を変えない")
	var ids: Array = policy.on_hit_effect_ids(catalog)
	var sorted := ids.duplicate()
	sorted.sort()
	_check(ids == sorted and ids.has("ash_trace") and ids.has("burn") and not ids.has("guard")
		and not ids.has(""), "正の時間の効果だけをID順に選べる")
	var skill: Dictionary = stage.squads[0].leader_skill
	_check(not Skill.valid(skill) and policy.valid(skill, catalog) and not policy.valid(skill, original),
		"新しい効果は作品の一覧があるときだけ受け付ける")
	var from_ground := skill.duplicate()
	from_ground.on_hit_effect = "guard"
	var heal := Skill.ally_heal("回復")
	heal.on_hit_effect = "ash_trace"
	_check(not policy.valid(from_ground, catalog) and not policy.valid(heal, catalog),
		"地面向けの0秒の効果や、命中の無い技を拒む")
	_check(not policy.valid(skill, {"ash_trace":{"duration_sec":INF}})
		and not policy.valid(skill, {"ash_trace":{"duration_sec":"3"}}), "無限や文字列の時間は受け付けない")

	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	var wrapped := {"format":"vahren-effects", "version":2, "effects":catalog}
	sim.setup(map, data.stage, data.units, data.rules, stage._seed, data.gimmicks, wrapped, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.want_events = true
	var caster: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	var index: int = sim.effect_ids.find("ash_trace")
	if not _check(index >= 0 and sim.type_of(caster).get("on_hit_effect") == "ash_trace",
			"保存された技の効果を戦闘の隊長だけに登録する"):
		return
	var hit := false
	var applied := PackedInt32Array()
	for _step in 240:
		sim.step()
		for event: Dictionary in sim.events:
			hit = hit or (event.type == "hit" and event.from == caster and event.to == target)
		applied = sim.native.get_unit_effects(target)
		if not applied.is_empty():
			break
	_check(hit and applied.size() == 3 and applied[0] == index and applied[1] == 1 and applied[2] > 0,
		"実際に当たった敵にだけ、作品の効果が1重付く")
	var separate := Loader.load_all({ "map":stage.map })
	_check(not separate.effects.has("ash_trace") and separate.effects.poison == original.poison,
		"別の戦闘に作品の効果を持ち越さない")


# 不一致の項目を試験の出力に載せる。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


# 試験の成功数を共通の形式で返す。
func _finish() -> void:
	print("作品の効果と技の登録　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
