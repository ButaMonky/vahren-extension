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


# 戦闘の設定を作る。base は読み込んだ戦場（中身は変えない）。部隊だけ編成の物に入れ替え、
#   兵種と技の一覧は、その戦闘で使う物だけに減らす（trim_to_used。全部の兵種を入れると戦闘の準備がとても重い）。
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
	return trim_to_used(out)


# テスト用の兵種（かかしなど、#2074）を戦場の兵種の一覧に足した写しを返す。戦場に同じ名前の兵種があれば戦場の物を使う。
static func with_test_units(stage: Dictionary, test_units: Dictionary) -> Dictionary:
	if test_units.is_empty():
		return stage
	var out := stage.duplicate()
	var defs: Dictionary = (stage.get("unit_defs") as Dictionary).duplicate() if stage.get("unit_defs") is Dictionary else {}
	for id: String in test_units:
		if not defs.has(id) and test_units[id] is Dictionary:
			defs[id] = test_units[id]
	out["unit_defs"] = defs
	return out


# 減らす一覧（戦場の欄の名前）。兵種の一覧と、作品の技の一覧。
const TRIM_TABLES := ["unit_defs", "_battle_transform_skills"]


# 戦場の兵種・技の一覧を、使う物だけにする（#2071）。使う物：一覧の外（部隊・ほかの欄）に名前が出てくる物と、
#   使う物の中に名前が出てくる物（技の部品の add で出す兵種、兵種の classic_skills の技など）をたどった全部。
#   名前は文字の値がそのまま一覧の名前と同じ物（「,」で区切った文字は区切って見る）。
static func trim_to_used(stage: Dictionary) -> Dictionary:
	var tables := {}
	for name: String in TRIM_TABLES:
		if stage.get(name) is Dictionary:
			tables[name] = stage[name]
	if tables.is_empty():
		return stage
	var used := {}   # 一覧の名前 → {使う名前: true}
	var todo := []
	for name: String in tables:
		used[name] = {}
	var mark := func(text: String) -> void:
		for piece in text.split(",", false):
			var id := piece.strip_edges()
			for name: String in tables:
				if (tables[name] as Dictionary).has(id) and not (used[name] as Dictionary).has(id):
					used[name][id] = true
					todo.append(tables[name][id])
	for key: String in stage:
		if not tables.has(key):
			_each_text(stage[key], mark)
	while not todo.is_empty():
		_each_text(todo.pop_back(), mark)
	var out := stage.duplicate()
	for name: String in tables:
		var kept := {}
		for id: String in tables[name]:
			if (used[name] as Dictionary).has(id):
				kept[id] = tables[name][id]
		out[name] = kept
	return out


# 値の中の文字を全部 f に渡す（辞書は値だけでなく名前も）。
static func _each_text(value: Variant, f: Callable) -> void:
	var stack := [value]
	while not stack.is_empty():
		var v: Variant = stack.pop_back()
		if v is String or v is StringName:
			f.call(String(v))
		elif v is Dictionary:
			for k: Variant in v:
				if k is String:
					f.call(k)
				stack.append(v[k])
		elif v is Array:
			stack.append_array(v)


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
		if String(t.type) == type and not t.has("test_edit"):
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
			if row.get("test_edit") is Dictionary:
				squad["test_edit"] = row.test_edit.duplicate(true)
			for t: Variant in row.get("troops", []):
				if t is Dictionary and units.has(String(t.get("type", ""))) and int(t.get("count", 0)) > 0:
					var troop := {"type": String(t.type), "count": int(t.count)}
					if t.get("test_edit") is Dictionary:
						troop["test_edit"] = t.test_edit.duplicate(true)
					squad.troops.append(troop)
			(out[team] as Array).append(squad)
	return out
