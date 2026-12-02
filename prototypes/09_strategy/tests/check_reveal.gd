# 木・飾りの後ろのユニットを網点で抜いて見せる仕組みの試験（画面あり：xvfb-run で動かす）
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
var ok := 0
var ng := 0

func check(label: String, cond: bool) -> void:
	if cond: ok += 1
	else:
		ng += 1
		print("NG ", label)

# 真ん中のあたりで、違う画素の数（4 画素おき）
func _diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(240, 840, 2):
		for x in range(560, 1360, 2):
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)): n += 1
	return n

func _shot(main) -> Image:
	for k in 6:
		main.view.advance(0.0)
		await process_frame
	return root.get_viewport().get_texture().get_image()

func _initialize() -> void:
	var c = StrategyData.make_core()
	c.new_game(5)
	var ids: Array = c.persons_in("b01", c.bases["b01"]["owner"]).map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, "b15")
	root.get_node("Bridge").battle_request = {"attack": at, "stage": StrategyBattle.build_stage(c, at, "attack")}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var sim = main.sim
	var view = main.view
	for k in 200:
		sim.step(); view.on_step()
	var map = sim.map
	check("既定では止めてある（reveal.json の enabled）", not view.reveal_enabled)
	# 抜く・抜かないの決まり
	var mk := func(id: String) -> Dictionary: return {"id": id, "def": map.object_defs[id], "h": -1, "dir": 0, "state": "", "x": 0, "y": 0}
	check("木は抜く", not view.keeps_shape(mk.call("tree_round")))
	check("城壁は抜かない", view.keeps_shape(mk.call("wall_stone")))
	check("門は抜かない", view.keeps_shape(mk.call("gate_wood")))
	check("家は抜かない", view.keeps_shape(mk.call("town_house_red")))
	var steam: Dictionary = map.object_defs["tree_round"].duplicate()
	steam["reveal"] = false
	map.object_defs["test_steam"] = steam
	check("定義の reveal:false は抜かない", view.keeps_shape(mk.call("test_steam")))
	check("C++ に抜かない種類を教える関数がある", view.batcher.has_method("set_no_reveal_kinds"))
	# 部隊の手前に木を並べる
	var sum := Vector2.ZERO
	var n := 0
	for i in sim.pos.size():
		if sim.alive[i] == 1 and sim.team[i] == 0: sum += sim.pos[i]; n += 1
	var mid := Vector2i((sum / maxf(1, n)).floor())
	var plant := func(id: String) -> void:
		for o in range(map.objects.size() - 1, -1, -1):
			if map.objects[o].id in ["tree_round", "test_steam"] and map.objects[o].has("_test"): map.objects.remove_at(o)
		for dx in range(-2, 4):
			for dy in range(1, 4):
				var cc := mid + Vector2i(dx, dy)
				if map.in_bounds(cc) and (dx + dy) % 2 == 0:
					map.objects.append({"id": id, "x": cc.x, "y": cc.y, "dx": 0.0, "dy": 0.0, "dir": 0, "h": -1, "def": map.object_defs[id], "base": 0, "scale": 1.6, "_test": true})
		map.rebuild_objects()
		view.rebuild_batch()
	plant.call("tree_round")
	main.camera.position = view.world(mid.x + 1, mid.y + 1, view.renderer.ground_at(mid.x, mid.y))
	main.camera.zoom = Vector2(4, 4)
	view.set_reveal_enabled(false)
	var off: Image = await _shot(main)
	view.set_reveal_enabled(true)
	var on: Image = await _shot(main)
	check("後ろに部隊がいる木は、網点で抜ける", _diff(off, on) > 2000)
	# 霧・夜戦用：部隊を選んで抜く（だれも抜かない）
	view.reveal_teams = []
	var none: Image = await _shot(main)
	check("reveal_teams で抜く陣営を絞れる", _diff(none, off) < 300)
	view.reveal_teams = [0, 1]
	# 湯気のような「抜かない物」
	plant.call("test_steam")
	view.set_reveal_enabled(false)
	var s_off: Image = await _shot(main)
	view.set_reveal_enabled(true)
	var s_on: Image = await _shot(main)
	check("reveal:false の物は抜けない", _diff(s_off, s_on) < 300)
	# Tab のための、すべて薄くする
	view.set_fade_all(0.7)
	var fade: Image = await _shot(main)
	check("すべて薄くできる（抜かない物はそのまま）", _diff(fade, s_on) < 300)
	plant.call("tree_round")
	view.set_reveal_enabled(false)
	var t_fade: Image = await _shot(main)
	check("すべて薄くすると木が抜ける", _diff(t_fade, off) > 2000)
	view.set_fade_all(0.0)
	# 切り抜き（既定）：穴の中の木は半透明で残る
	view.set_reveal_enabled(true)
	view.set_reveal_config({"mode": "cutout", "opacity": 0.3})
	var soft: Image = await _shot(main)
	check("切り抜きでも木が薄くなる", _diff(soft, off) > 2000)
	# ユニットは穴の中に全部収まる（濃さ 0 で、木が無いときと同じに見える）：木が無いときの青い画素（ユニットの服）が、木を置いて抜いたときも同じ色で見える
	view.set_reveal_enabled(true)
	view.set_reveal_config({"opacity": 0.0})
	var with_trees: Image = await _shot(main)
	for o in range(map.objects.size() - 1, -1, -1):
		if map.objects[o].has("_test"): map.objects.remove_at(o)
	map.rebuild_objects(); view.rebuild_batch()
	var bare: Image = await _shot(main)
	var blue := 0
	var same := 0
	for y in range(240, 840, 2):
		for x in range(560, 1360, 2):
			var px: Color = bare.get_pixel(x, y)
			if px.b > px.r + 0.15 and px.b > px.g + 0.1:
				blue += 1
				if with_trees.get_pixel(x, y).is_equal_approx(px): same += 1
	print("ユニットの青 %d 画素のうち、木を抜いても同じ %d" % [blue, same])
	check("ユニットは穴の中にほぼ全部収まる（98%以上）", blue > 100 and same >= blue * 0.98)
	print("差：抜く %d・絞る %d・湯気 %d・湯気薄く %d・木薄く %d" % [_diff(off, on), _diff(none, off), _diff(s_off, s_on), _diff(fade, s_on), _diff(t_fade, off)])
	print("網点で見せる試験：成功 %d、失敗 %d" % [ok, ng])
	quit()
