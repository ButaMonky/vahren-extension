# テスト戦闘の編成（test_battle_picker.gd）から、戦闘の設定（stage）を作る計算の部品。画面には触らない。
#   編成：teams[陣営 0 か 1] = [{"leader": 兵種, "troops": [{"type": 兵種, "count": 人数}]}]
#   数の上限は付けない。隊長と部下の組み合わせの決まりも見ない（テスト用）。
extends RefCounted

# 部隊を並べる間隔（マス）。戦場のファイルの部隊が置かれていた範囲の中に、陣営ごとに列で並べる。
const SPACING := 2.5
# 戦場のファイルに部隊が無いときの並べる範囲（マス）。
const DEFAULT_AREA := Rect2(8, 4, 80, 50)
# ひな形から写さない部隊の欄（位置・陣営・部下は編成で決める）。
const OWN_KEYS := ["team", "x", "y", "facing", "troops", "leader"]


# 戦闘の設定を作る。base は読み込んだ戦場（中身は変えない）。部隊だけ編成の物に入れ替える。
static func battle_stage(base: Dictionary, teams: Array) -> Dictionary:
	var out := base.duplicate()
	var templates := leader_templates(base.get("squads", []))
	var area := squad_area(base.get("squads", []))
	var squads := []
	for team in 2:
		var list: Array = teams[team] if team < teams.size() and teams[team] is Array else []
		var rows := maxi(1, int(area.size.y / SPACING) + 1)
		for i in list.size():
			var squad := make_squad(list[i], team, templates)
			var col := i / rows
			var row := i % rows
			squad["x"] = area.position.x + col * SPACING if team == 0 else area.end.x - col * SPACING
			squad["y"] = area.position.y + row * SPACING
			squad["facing"] = [1, 0] if team == 0 else [-1, 0]
			squads.append(squad)
	out["squads"] = squads
	return out


# 1部隊。隊長の技などは、同じ隊長のひな形があれば写す。
static func make_squad(row: Dictionary, team: int, templates: Dictionary) -> Dictionary:
	var leader := String(row.get("leader", ""))
	var squad := {}
	var template: Variant = templates.get(leader)
	if template is Dictionary:
		for key: String in template:
			if key not in OWN_KEYS:
				squad[key] = template[key]
	squad["team"] = team
	squad["leader"] = leader
	var troops := []
	for t: Variant in row.get("troops", []):
		if t is Dictionary and int(t.get("count", 0)) > 0:
			troops.append({"type": String(t.type), "count": int(t.count)})
	squad["troops"] = troops
	return squad


# 隊長の兵種 → 最初に出てくる、その隊長の部隊。
static func leader_templates(squads: Variant) -> Dictionary:
	var out := {}
	if not squads is Array:
		return out
	for squad: Variant in squads:
		if squad is Dictionary and squad.get("leader") is String and not out.has(squad.leader):
			out[squad.leader] = squad
	return out


# 戦場のファイルの部隊が置かれていた範囲（並べる場所）。狭すぎれば既定の範囲。
static func squad_area(squads: Variant) -> Rect2:
	var found := false
	var area := Rect2()
	if squads is Array:
		for squad: Variant in squads:
			if not squad is Dictionary or not (squad.get("x") is int or squad.get("x") is float) or not (squad.get("y") is int or squad.get("y") is float):
				continue
			var at := Vector2(float(squad.x), float(squad.y))
			area = area.expand(at) if found else Rect2(at, Vector2.ZERO)
			found = true
	if not found or area.size.x < SPACING * 2 or area.size.y < SPACING:
		return DEFAULT_AREA
	return area


# 部下を足す。同じ兵種がもうあれば人数を足す。
static func add_troop(squad: Dictionary, type: String, count: int) -> void:
	if count <= 0:
		return
	if not squad.get("troops") is Array:
		squad["troops"] = []
	for t: Dictionary in squad.troops:
		if String(t.type) == type:
			t["count"] = int(t.count) + count
			return
	(squad.troops as Array).append({"type": type, "count": count})


# 覚えていた編成から、今の戦場に無い兵種を外す。
static func clean_teams(saved: Array, units: Dictionary) -> Array:
	var out: Array = [[], []]
	for team in mini(2, saved.size()):
		if not saved[team] is Array:
			continue
		for row: Variant in saved[team]:
			if not row is Dictionary or not units.has(String(row.get("leader", ""))):
				continue
			var squad := {"leader": String(row.leader), "troops": []}
			for t: Variant in row.get("troops", []):
				if t is Dictionary and units.has(String(t.get("type", ""))) and int(t.get("count", 0)) > 0:
					squad.troops.append({"type": String(t.type), "count": int(t.count)})
			(out[team] as Array).append(squad)
	return out
