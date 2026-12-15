extends SceneTree
# 回復の部品が足し引きするもの（原作 0x551490）：attr・add2 の並び・add_all を番号にする（classic_skill.gd の heal_stat_of）。

const Skill := preload("res://scripts/classic_skill.gd")

var _pass := 0
var _fail := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("NG ", label)


func _init() -> void:
	_check(Skill.heal_stat_of({"func": "heal"}) == Skill.HEAL_STAT_HP, "何も書かなければ体力")
	_check(Skill.heal_stat_of({"func": "heal", "attr": "hp"}) == 0, "hp は 0")
	_check(Skill.heal_stat_of({"func": "heal", "attr": "dext"}) == 7, "能力は表の番号")
	_check(Skill.heal_stat_of({"func": "heal", "attr": "para"}) == 12, "状態異常は 11〜17")
	_check(Skill.heal_stat_of({"func": "heal", "attr": "all"}) == 18, "all は 18")
	_check(Skill.heal_stat_of({"func": "heal", "attr": "ch"}) == Skill.HEAL_STAT_NOTHING, "表に無い名前は何もしない")
	_check(Skill.heal_stat_of({"func": "heal", "attr": "x", "add2": "hp,all", "add_all": true})
		== Skill.HEAL_STAT_LIST | 1 | (1 << 18), "add2 があれば attr より並び（add_all は全部）")
	_check(Skill.heal_stat_of({"func": "heal", "add2": "defense , dext"})
		== Skill.HEAL_STAT_LIST | Skill.HEAL_STAT_PICK_ONE | (1 << 3) | (1 << 7), "add_all でなければ1つを選ぶ印")
	var native := Skill.native_part({"func": "heal", "attr": "all"}, {})
	_check(int(native.get("stat", -1)) == 18, "C++ へ渡す形に stat が入る")
	print("check_classic_heal_stat: %d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
