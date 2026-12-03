# 装備の定義・割り当て、能力と耐性の合算、空欄の互換性を確かめる。
extends SceneTree

const MODEL := "res://scripts/strategy/scenario_equipment.gd"

var _passes := 0
var _fails := 0


# 装備の画面と戦闘で共通に使うモデルを検査する。
func _initialize() -> void:
	if _check(ResourceLoader.exists(MODEL), "装備のモデルを読み込める"):
		var model: Variant = load(MODEL)
		_validate(model)
		_resolve(model)
		_apply(model)
	print("装備の定義と計算　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 装備の記録には決まった枠・能力・有限の値だけを使う。
func _validate(model: Variant) -> void:
	_check(model.valid_id("field_boots_02") and not model.valid_id("") and not model.valid_id("Boots")
		and not model.valid_id("2boots") and not model.valid_id("草の靴"), "装備IDを小文字の英数字と下線に限る")
	var base: Dictionary = model.defaults("木の盾", "armor")
	_check(base == {"name":"木の盾", "slot":"armor", "bonuses":{}, "resist":{}}
		and model.definition_problem("shield", base) == "", "補正をまだ入れていない防具を作れる")
	_check(model.definition_problem("shield", {"name":"木の盾", "slot":"armor"}) == "",
		"補正と耐性の省略は空の設定として開く")
	_check(model.definition_problem("shield", {"name":" ", "slot":"armor"}) != ""
		and model.definition_problem("shield", {"name":"木の盾", "slot":"unknown"}) != ""
		and model.definition_problem("shield", null) != "", "空の名前、不明な枠、空の定義を拒む")
	for bonuses: Variant in [null, {"radius":1}, {"atk":NAN}, {"speed":INF}, {"hp":"3"}, {"cooldown":60.01}, {"range":-30.01}]:
		var amended := base.duplicate()
		amended.bonuses = bonuses
		_check(model.definition_problem("shield", amended) != "", "不正な能力補正を拒む")
	for resist: Variant in [null, {" ":0.1}, {"cold":-1.01}, {"fire":1.01}, {"poison":NAN}]:
		var amended := base.duplicate()
		amended.resist = resist
		_check(model.definition_problem("shield", amended) != "", "不正な耐性補正を拒む")


# 同じ枠の装備だけを、武器・防具・装飾品の順で取り出す。
func _resolve(model: Variant) -> void:
	var gear := _gear()
	var fitting := {"trinket":"seal", "armor":"shield", "weapon":"club"}
	_check(model.loadout_problem({}, gear) == "" and model.loadout_problem(fitting, gear) == "",
		"空の装備欄と、3枠すべてを選んだ装備欄の両方を使える")
	_check(model.resolve(fitting, gear) == [gear.club, gear.shield, gear.seal], "記録の並びに関係なく3枠を順に読む")
	_check(model.loadout_problem({"armor":"club"}, gear) != "" and model.loadout_problem({"foo":"seal"}, gear) != ""
		and model.loadout_problem({"weapon":""}, gear) != "" and model.loadout_problem({"weapon":"missing"}, gear) != "",
		"装備の枠違い・未知の枠・未指定のIDを保存の前に見つける")
	gear.broken = {"name":"無効な防具", "slot":"armor", "bonuses":{"hp":INF}}
	_check(model.resolve({"weapon":"missing", "armor":"broken", "trinket":"club"}, gear).is_empty()
		and model.resolve(null, gear).is_empty(), "別経路から渡された不正な装備は戦闘へ渡さない")
	_check(model.resolve({"weapon":"missing", "armor":"shield", "trinket":"club"}, gear) == [gear.shield],
		"一部に問題があっても使える装備は取り出す")


# 補正を一度合算してから限界に丸め、元の兵種の情報はそのまま使う。
func _apply(model: Variant) -> void:
	var gear := _gear()
	var unit := {"hp":9000, "atk":20, "def":5, "speed":19, "cooldown":0.1, "radius":0.6,
		"resist":{"fire":0.8, "ice":-0.8, "poison":0.2, "old_special":1.4}, "extra":{"data":[7]}}
	var old := unit.duplicate(true)
	_check(is_same(model.apply(unit, []), unit), "装備なしの兵種は元の定義をそのまま使う")
	var selected: Array = model.resolve({"trinket":"seal", "weapon":"club", "armor":"shield"}, gear)
	var current: Dictionary = model.apply(unit, selected)
	_check(current.hp == 9500.0 and current.atk == 120.0, "途中で制限せず、全部の増減を足した能力を使う")
	_check(current.def == 9999.0 and current.speed == 20.0 and is_equal_approx(current.cooldown, 0.05),
		"最終能力を兵種の上限と下限にそろえる")
	_check(is_equal_approx(current.range, 1.0) and current.radius == 0.6, "省略した射程には戦闘の既定値を使い、無関係な能力は保つ")
	_check(is_equal_approx(current.resist.fire, 0.7) and current.resist.ice == -1.0
		and current.resist.poison == 1.0 and current.resist.old_special == 1.4,
		"耐性を一度足して±1に収め、装備で触れない耐性は保つ")
	_check(model.apply(unit, selected) == current and unit == old and not is_same(unit, current),
		"同じ装備は毎回同じ結果を返し、元の兵種を書き換えない")
	current.extra.data.append(9)
	_check(unit == old and gear.club.bonuses.hp == 4000, "装備中の兵種を編集しても原本や装備の設定に漏れない")
	var opposite := [{"name":"足す", "slot":"weapon", "bonuses":{"range":10}},
		{"name":"引く", "slot":"armor", "bonuses":{"range":-10}}]
	var unchanged: Dictionary = model.apply({"range":50.0}, opposite)
	_check(unchanged == {"range":50.0}, "打ち消し合う補正で旧兵種を丸め直さない")
	var bad := [null, "shield", {}, {"name":"空の補正", "slot":"weapon", "bonuses":null},
		{"name":"不明な値", "slot":"weapon", "bonuses":{"hp":10, "radius":1}},
		{"name":"過剰な耐性", "slot":"armor", "bonuses":{"hp":12}, "resist":{"fire":2.0}}]
	var mixed := bad.duplicate()
	mixed.append(gear.club)
	_check(model.apply(unit, mixed) == model.apply(unit, [gear.club]), "直接渡された配列でも正常な装備だけを使う")
	_check(is_same(model.apply(unit, bad), unit), "直接指定の装備がすべて不正なら元の定義を使う")


# 正負の補正が打ち消し合う例と上下限に届く例を用意する。
func _gear() -> Dictionary:
	return {"club":{"name":"棍棒", "slot":"weapon", "bonuses":{"hp":4000, "atk":-200, "speed":5},
			"resist":{"fire":0.8, "ice":-0.7}},
		"shield":{"name":"盾", "slot":"armor", "bonuses":{"hp":-3000, "atk":300, "speed":-2},
			"resist":{"fire":-0.5}},
		"seal":{"name":"お守り", "slot":"trinket", "bonuses":{"hp":-500, "def":9999, "cooldown":-3, "range":0.7},
			"resist":{"fire":-0.4, "poison":1}}}


# 不一致の箇所だけをログに出す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passes += 1
	else:
		_fails += 1
		print("NG: " + label)
	return ok
