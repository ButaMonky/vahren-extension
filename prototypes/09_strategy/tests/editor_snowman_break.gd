# 実際の部隊に雪だるまを攻撃させ、壊れた知らせから同じ足元で連番が進むことを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const View := preload("res://scripts/battle_view.gd")
const Tiles := preload("res://scripts/tileset.gd")
const Clips := preload("res://scripts/map_anim_clip.gd")
var passed := 0
var failed := 0

# 失敗した条件を名前つきで返す。
func check(label: String, result: bool) -> void:
	if result: passed += 1
	else:
		failed += 1
		push_error(label)

# 描画係が選んでいる画像自体を元の連番PNGと比べる。
func matches_frame(view, ob: Dictionary, clip: Dictionary, frame: int) -> bool:
	var key: String = view.ob_key(ob)
	var img: Image = view._obj_img.get(key, ob.def.get("_img"))
	return img != null and view._obj_slot.has(key) and img.get_data() == clip.images[frame].get_data() and view.batcher_foot(key,ob.def) == clip.foot

func _initialize() -> void:
	await process_frame
	var data := Loader.load_all()
	var raw := Map.blank_dict(20,12)
	raw.objects = [{"id":"snowman_sample","x":7,"y":5,"team":1},{"id":"snowman_sample","x":17,"y":8,"team":1}]
	var map := Map.new()
	map.setup(raw,data.terrains,data.rules,data.objects)
	var sim := Sim.new()
	var stage := {"squads":[{"team":0,"leader":"archer","x":4,"y":5,"facing":[1,0],"troops":[]},
		{"team":1,"leader":"soldier","x":18,"y":1,"facing":[-1,0],"troops":[],"hold":true}]}
	sim.setup(map,stage,data.units,data.rules,12345)
	sim.order_attack(0,sim.structures.list[0].squad)
	var view := View.new()
	var tiles := Tiles.new()
	tiles.setup(data.tileset)
	root.add_child(view)
	view.setup(sim,tiles)
	var clip := Clips.get_clip("snowman_crush")
	var ob: Dictionary = map.objects[0]
	var broken := false
	for tick in 1200:
		sim.step()
		for event in sim.view_events:
			if event.type == "object_state":
				var changed: Dictionary = sim.structures.list[event.index].ob
				view.on_object_state(changed,event.state)
				if is_same(changed,ob) and event.state == "broken": broken = true
		sim.view_events.clear()
		if broken: break
	check("弓の攻撃が雪だるまを壊した",broken and sim.hp[sim.structures.list[0].unit] <= 0)
	check("二個目は立ったまま",map.objects[1].get("state","normal") == "normal")
	if broken and not clip.is_empty():
		for frame in clip.frames.size():
			check("破壊直後から順に第%dコマを表示" % (frame+1),matches_frame(view,ob,clip,frame))
			view.advance(1.0 / clip.fps)
		view.advance(3.0)
		check("最終コマが地図に残る",matches_frame(view,ob,clip,clip.frames.size()-1))
	else: check("雪だるまの連番素材がある",false)
	view.free()
	print("雪だるまの戦闘破壊：成功 %d、失敗 %d" % [passed,failed])
	quit(int(failed > 0))