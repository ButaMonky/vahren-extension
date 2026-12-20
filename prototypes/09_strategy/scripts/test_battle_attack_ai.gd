extends RefCounted

# 表示名や選択欄の番号ではなく、戦闘側と共有する名前を味方・敵の順で保存する。
const MODES := ["auto", "cautious"]
const LABELS := ["自動", "慎重（HP半分未満）"]


# 未設定・旧保存・不正な配列は両軍とも自動。個別の未知値はその陣営だけ自動に戻す。
static func modes(setup: Dictionary) -> Array[String]:
	var result: Array[String] = ["auto", "auto"]
	var saved: Variant = setup.get("attack_ai")
	if saved is Array and saved.size() == 2:
		for team in 2:
			if saved[team] is String and saved[team] in MODES:
				result[team] = saved[team]
	return result


# 元の戦場のキャッシュや編成保存と配列を共有せず、他の戦闘条件を残す。
static func apply(battle: Dictionary, setup: Dictionary) -> void:
	var vt: Dictionary = battle.vt.duplicate() if battle.get("vt") is Dictionary else {}
	vt["attack_ai"] = modes(setup)
	battle["vt"] = vt
