extends RefCounted

# テスト戦闘の全軍撤退は、味方と敵それぞれの退却先の有無で決める。
# 新しい編成は舞台の既定を使い、旧保存で全軍撤退を禁止していた場合は両軍とも退却先なし。
static func destinations(stage: Dictionary, setup: Dictionary) -> Array[bool]:
	var saved: Variant = setup.get("retreat_destinations")
	if saved is Array and saved.size() == 2 and saved[0] is bool and saved[1] is bool:
		return [saved[0], saved[1]]
	if setup.get("disable_army_retreat", false) == true:
		return [false, false]
	var vt: Dictionary = stage.vt if stage.get("vt") is Dictionary else {}
	var enabled: bool = vt.get("army_retreat", false) == true
	return [enabled, enabled]


# どちらかが退却できるときだけ全軍撤退の判定を有効にし、陣営別の条件も戦場に渡す。
# キャッシュと共有する vt は複製し、元の舞台と編成の保存値には書き込まない。
static func apply(battle: Dictionary, setup: Dictionary) -> void:
	var flags := destinations(battle, setup)
	var vt: Dictionary = battle.vt.duplicate() if battle.get("vt") is Dictionary else {}
	vt["army_retreat"] = flags[0] or flags[1]
	vt["retreat_destinations"] = flags
	battle["vt"] = vt
	if setup.get("disable_unit_retreat", false) == true:
		battle["_disable_unit_retreat"] = true
	else:
		battle.erase("_disable_unit_retreat")
