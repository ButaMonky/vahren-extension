# #1845：兵種が多い戦闘で、絵をまとめた画像（アトラス）が GPU の上限を超えないことを確かめる。
# 1. 同じ絵の兵種はアトラスの1か所を使い回す。
# 2. 高さが上限を超えるときは横幅を広げ、絵どうしが重ならず、板からはみ出さない。
extends SceneTree

const BattleView := preload("res://scripts/battle_view.gd")
var ok := 0
var ng := 0


func _initialize() -> void:
	_check_pack()
	await _check_shared_chips()
	print("アトラスの大きさ　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 詰め方だけを確かめる（絵は空の画像で足りる）。
func _check_pack() -> void:
	var few := _images(10, Vector2i(32, 32))
	var small: Dictionary = BattleView.pack_atlas(few)
	_check(small.width == BattleView.ATLAS_MIN_WIDTH, "絵が少なければ横幅は 1024 のまま")
	_check_layout(small, few, "絵が少ないとき")
	# 32×32 を 2 万枚：横幅 1024 では高さが 2 万 px を超える
	var many := _images(20000, Vector2i(32, 32))
	var big: Dictionary = BattleView.pack_atlas(many)
	_check(big.width > BattleView.ATLAS_MIN_WIDTH, "高さが上限を超えるなら横幅を広げる（横 %d）" % big.width)
	_check(big.height <= BattleView.ATLAS_MAX_SIDE and big.width <= BattleView.ATLAS_MAX_SIDE,
		"板が上限 %d px に収まる（%d×%d）" % [BattleView.ATLAS_MAX_SIDE, big.width, big.height])
	_check_layout(big, many, "絵が多いとき")
	# 1024 より幅の広い絵が1枚ある
	var wide := _images(3, Vector2i(48, 48))
	wide.append([Image.create_empty(1500, 40, false, Image.FORMAT_RGBA8), Vector2.ZERO])
	var w: Dictionary = BattleView.pack_atlas(wide)
	_check(w.width >= 1502, "幅の広い絵が入る横幅にする（横 %d）" % w.width)
	_check_layout(w, wide, "幅の広い絵があるとき")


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
	_check(after.y <= BattleView.ATLAS_MAX_SIDE, "板が上限に収まる")
	var kinds: PackedInt32Array = view.batcher.get_unit_kinds() if view.batcher.has_method("get_unit_kinds") else PackedInt32Array()
	if not kinds.is_empty():
		_check(kinds[start * 2] == kinds[base_index * 2] and kinds[start * 2 + 1] == kinds[base_index * 2 + 1],
			"足した型は元の型と同じ絵の場所を指す")
	main.queue_free()
	await process_frame


func _images(count: int, size: Vector2i) -> Array:
	var out := []
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for k in count:
		out.append([img, Vector2.ZERO])
	return out


# 絵が板の中にあり、隣どうしが重ならないことを確かめる。
func _check_layout(packed: Dictionary, images: Array, caption: String) -> void:
	var inside := true
	var overlap := false
	var rects: Array[Rect2i] = []
	for k in images.size():
		var r := Rect2i(packed.places[k], (images[k][0] as Image).get_size())
		if r.position.x < 0 or r.position.y < 0 or r.end.x > packed.width or r.end.y > packed.height:
			inside = false
		rects.append(r)
	# 同じ段の並びと、段どうしの重なりだけを見る（全組は重い）
	for k in range(1, rects.size()):
		if rects[k].intersects(rects[k - 1]):
			overlap = true
	_check(inside, caption + "：絵が板からはみ出さない")
	_check(not overlap, caption + "：隣の絵と重ならない")


func _check(value: bool, caption: String) -> bool:
	if value:
		ok += 1
	else:
		ng += 1
		print("NG " + caption)
	return value
