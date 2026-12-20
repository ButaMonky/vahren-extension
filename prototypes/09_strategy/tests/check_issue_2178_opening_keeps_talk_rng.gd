# #2178 A5: 開幕対象外の兵だけを入れ替えて、その後の台詞と乱数を保持する。
extends SceneTree
const Talk := preload("res://scripts/battle_talk.gd")
const MODES := ["hold", "advance", "even", "push", "back"]

class Army extends RefCounted:
	var n := 2
	var alive := PackedByteArray([1, 1])
	var utype := PackedInt32Array([0, 1])
	var types: Array = []

# 原作素材は使わず、区分と声キーだけを持つ。
func sample_type(name: String, eligible: Variant = null) -> Dictionary:
	var talk := {}
	for mood: String in MODES:
		var rows := ["台詞@" + name, "台詞その二@" + name + "_second"]
		if name == "troop":
			rows.append("長い組@" + name + "_third")
			rows.append("もう一行@" + name + "_fourth")
		talk[mood] = [rows]
	var result := {"talk": talk}
	if eligible != null:
		result.original_opening_eligible = eligible
	return result

func setup_pair(seed: int, flag: Variant, captain: bool = true) -> Array:
	var army := Army.new()
	army.types = [sample_type("troop", flag), sample_type("captain", captain)]
	var talk := Talk.new()
	talk.setup(army.types, {}, seed)
	var line := talk._opening(army)
	var upcoming := []
	for i: int in 3:
		upcoming.append(talk._pick(army, i % 2, "advance"))
	return [line, upcoming, talk._rng.state]

func _initialize() -> void:
	var changed := 0
	var unchanged := 0
	var parity := 0
	var controls := 0
	for seed: int in 24:
		var stock := setup_pair(seed, null)
		var candidate := setup_pair(seed, false)
		var invalid := setup_pair(seed, "false")
		var none := setup_pair(seed, false, false)
		if stock[0][0] == 0 and candidate[0][0] == 1:
			changed += 1
		if stock[0][0] == 1 and stock[0] == candidate[0]:
			unchanged += 1
		parity += int(stock.slice(1) == candidate.slice(1))
		controls += int(invalid == stock and none[0].is_empty() and none.slice(1) == stock.slice(1))
	var ok: bool = changed > 0 and unchanged > 0 and changed + unchanged == 24 and parity == 24 and controls == 24
	print("A5 disabled openings replaced ",changed," unchanged eligible ",unchanged," later parity ",parity,"/24 controls ",controls,"/24")
	quit(int(not ok))
