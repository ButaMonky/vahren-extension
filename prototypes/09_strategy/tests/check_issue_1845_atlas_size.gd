# #1845：同じ絵の兵種はアトラス（絵をまとめた画像）の1か所を使い回し、型が増えても板が大きくならない。
# 横幅の選び方は #1849 の check_issue_1849_atlas_width.gd で確かめる。
extends SceneTree

const BattleView := preload("res://scripts/battle_view.gd")
var ok := 0
var ng := 0


func _initialize() -> void:
	await _check_shared_chips()
	print("アトラスの大きさ　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 実際の戦闘で、同じ絵の兵種を大量に足してもアトラスがほとんど大きくならない。
func _check_shared_chips() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var sim = main.sim
	var view = main.view
	var before: Vector2 = view._atlas.get_size()
	var base_index := -1
	for ti in sim.types.size():
		if sim.types[ti].get("chip", {}).has("image"):
			base_index = ti
			break
	if not _check(base_index >= 0, "絵のある兵種がある"):
		return
	var start: int = sim.types.size()
	for k in 3000:
		var t: Dictionary = sim.types[base_index].duplicate(true)
		t["name"] = "同じ絵の型%d" % k
		sim.types.append(t)
	view.rebuild_batch()
	var after: Vector2 = view._atlas.get_size()
	_check(after.y <= before.y + 1.0 and after.x == before.x,
		"同じ絵の兵種を 3000 足しても板が大きくならない（前 %s、後 %s）" % [before, after])
	_check(after.y <= BattleView.ATLAS_MAX, "板が上限に収まる")
	var kinds: PackedInt32Array = view.batcher.get_unit_kinds() if view.batcher.has_method("get_unit_kinds") else PackedInt32Array()
	if not kinds.is_empty():
		_check(kinds[start * 2] == kinds[base_index * 2] and kinds[start * 2 + 1] == kinds[base_index * 2 + 1],
			"足した型は元の型と同じ絵の場所を指す")
	main.queue_free()
	await process_frame


func _check(value: bool, caption: String) -> bool:
	if value:
		ok += 1
	else:
		ng += 1
		print("NG " + caption)
	return value
