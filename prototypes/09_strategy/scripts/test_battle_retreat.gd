extends RefCounted
# テスト戦闘の両軍にだけ適用する。未選択なら舞台・兵種・共通ルールの設定に従う。
# 編成に戻って再設定できるよう、キャッシュと共有する vt は複製してから変更する。
static func apply(battle: Dictionary, setup: Dictionary) -> void:
	if setup.get("disable_army_retreat", false):
		var vt: Dictionary = battle.vt.duplicate() if battle.get("vt") is Dictionary else {}
		vt["army_retreat"] = false
		battle["vt"] = vt
	if setup.get("disable_unit_retreat", false):
		battle["_disable_unit_retreat"] = true
