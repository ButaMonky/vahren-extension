# #1314 技の「味方への当たり方」（friendly_fire 0/1/2）の保存検査と戦闘への受け渡しを確かめる。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var area := Skill.area_burst("爆発")
	_check(Skill.valid(area), "既定の円範囲の技は有効")
	for mode in [0, 1, 2]:
		var skill := area.duplicate()
		skill["friendly_fire"] = mode
		_check(Skill.valid(skill), "friendly_fire=%d は有効" % mode)
		var applied := Skill.apply({"name": "兵", "hp": 10}, skill)
		_check(int(applied.get("friendly_fire", 0)) == mode, "friendly_fire=%d が戦闘の定義に渡る" % mode)
	for bad in [-1, 3, 1.5, "1", true]:
		var skill := area.duplicate()
		skill["friendly_fire"] = bad
		_check(not Skill.valid(skill), "範囲外・不正な値 %s は無効" % str(bad))
	var plain := Skill.apply({"name": "兵", "hp": 10, "friendly_fire": 2}, area)
	_check(not plain.has("friendly_fire"), "設定のない技は、兵種側の古い値を引き継がない")
	var strike := Skill.ricochet_shot("跳ねる")
	strike["friendly_fire"] = 1
	_check(not Skill.valid(strike), "跳ね返りの技には味方への当たり方を持たせない")
	for kind in ["homing_shot", "piercing_shot", "instant_beam", "area_burst", "ground_field"]:
		_check(Skill.supports_friendly_fire(kind), "%s は対応" % kind)
	for kind in ["fixed_strike", "ricochet_shot", "chain_shot", "summon_wave", "ally_heal"]:
		_check(not Skill.supports_friendly_fire(kind), "%s は対象外" % kind)
	print("味方への当たり方の試験　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
