# 作品内の効果と技の参照を、保存前と読み込み時に検査する。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var source: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var baseline := source.duplicate(true)
	_check(Document.validate(source).is_empty(), "従来の作品を開ける")
	source["effect_defs"] = {"cold_dust": {"name": "冷たい粉", "duration_sec": 3.5, "resist": "dust"}}
	var legacy := Skill.homing_shot("旧来の毒")
	legacy.on_hit_effect = "poison"
	_check(Skill.valid(legacy, {"poison": {"duration_sec": 0}}) and Skill.valid(legacy, {}),
		"旧来の毒を指定した技は、効果の時間が未指定でも開ける")
	var candidate := Skill.homing_shot("冷たい粉を飛ばす")
	candidate["on_hit_effect"] = "cold_dust"
	source["battle_skills"] = {"powder_shot": candidate}
	_check(Document.validate(source).is_empty(), "この作品で作った効果を技から選べる")
	source.effect_defs.cold_dust.duration_sec = 0
	_check(Document.validate(source).contains("続く秒"), "持続しない効果は命中で選べない")
	source.effect_defs.cold_dust.duration_sec = 3.5
	source.erase("battle_skills")
	source.effect_defs.cold_dust.period_sec = "壊れた値"
	_check(not Document.validate(source).is_empty(), "壊れた効果の数値を読む前に検査できる")
	source.effect_defs.cold_dust.erase("period_sec")
	source.effect_defs["poison"] = {"name": "上書き"}
	_check(not Document.validate(source).is_empty(), "本体と同じIDの定義は作れない")
	source.effect_defs.erase("poison")
	source.effect_defs.cold_dust.color = "無効な色"
	_check(not Document.validate(source).is_empty(), "無効な色を拒否する")
	source.effect_defs.cold_dust.erase("color")
	source.effect_defs.cold_dust.fly_immune = 1
	_check(not Document.validate(source).is_empty(), "真偽欄には真偽値だけ指定できる")
	source.effect_defs.cold_dust.erase("fly_immune")
	source.effect_defs.cold_dust.max_stacks = 1.5
	_check(not Document.validate(source).is_empty(), "重なりの上限に小数を使えない")
	source.effect_defs.erase("cold_dust")
	source["battle_skills"] = {"powder_shot": candidate}
	_check(Document.validate(source).contains("cold_dust"), "存在しない効果を名指しで報告する")
	_check(Inspector.inspect(source).any(func(issue: Dictionary): return issue.route == "skill_definition" and issue.id == "powder_shot"),
		"作品の検査から効果が見つからない技へ移動できる")
	source.erase("battle_skills")
	source.effect_defs["format"] = {"name": "見分け用", "duration_sec": 2}
	_check(Document.validate(source).is_empty() and Loader.effects_for(source).format.name == "見分け用",
		"ファイルの形式に使う単語でも通常の効果IDとして扱える")
	_check(Document.validate(baseline).is_empty() and not baseline.has("effect_defs"),
		"別作品を読むときは効果を混ぜない")
	print("作品内の効果と技の参照　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
