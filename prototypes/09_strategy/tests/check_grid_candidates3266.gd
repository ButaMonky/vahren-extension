# 定義共有と並べ替えを含む各更新で、物の実体と出現順を従来判定と照合する。
extends SceneTree


func matches(native: BattleNative, objects: Array) -> bool:
	var expected := [[], [], []]
	for ob: Dictionary in objects:
		var d: Dictionary = ob.def
		var after: Dictionary = d.broken if d.get("broken") is Dictionary else {}
		if d.has("gate"):
			expected[0].append(ob)
		if d.has("states") or d.has("blocks_shots") or d.has("cover") or after.has("blocks_shots") or after.has("cover"):
			expected[1].append(ob)
		if d.has("states") or d.has("under") or after.has("under"):
			expected[2].append(ob)
	var actual := native.object_grid_candidates(objects)
	if actual.size() != 3:
		return false
	for group in 3:
		if actual[group].size() != expected[group].size():
			return false
		for i in expected[group].size():
			if not is_same(actual[group][i], expected[group][i]):
				return false
	return true


func _initialize() -> void:
	var native := BattleNative.new()
	var defs := [{}, {"states":{}}, {"under":false}, {"gate":"own"}, {"blocks_shots":false},
			{"cover":{}}, {"broken":{"under":true}}, {"broken":{"cover":false}}, {"broken":null}]
	var objects := []
	for i in 4096:
		var d: Dictionary = defs[i % defs.size()]
		objects.append({"def":d if i % 5 else d.duplicate(true)})
	objects.append(objects[1])
	if not matches(native, objects):
		quit(1)
		return
	defs[0].gate = "closed"
	defs[1].erase("states")
	defs[6].broken = {"blocks_shots":true}
	objects[2].def = defs[3]
	objects.reverse()
	if not matches(native, objects) or not matches(native, []):
		quit(2)
		return
	print("候補の数・実体・順序、破壊定義、更新と空配列の照合に成功")
	quit()
