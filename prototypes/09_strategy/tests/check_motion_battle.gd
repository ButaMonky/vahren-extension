extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tileset := preload("res://scripts/tileset.gd")
const View := preload("res://scripts/battle_view.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	var data := Data.load_all(stage)
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, data.stage, data.units, data.rules, 415, data.gimmicks, data.effects, data.move_types)
	var ts := Tileset.new()
	ts.setup(data.tileset)
	var view := View.new()
	root.add_child(view)
	view.setup(sim, ts)
	var unit_type: int = sim.utype[0]
	_check(sim.type_ids[unit_type] == "workshop_spearman" and sim.motion_rigs.has(unit_type),
		"authored unit and rig are loaded through the battle data loader")
	var empty_capacity: int = view.batcher.capacity()
	view.advance(0.0)
	_check(view._rig_view.atlas_kinds.size() == 13, "both directions use all thirteen registered PNGs")
	_check(view.batcher.capacity() > empty_capacity, "rig parts are submitted to the battle sprite batch")
	var origin: Vector2 = sim.pos[0]
	var walked := false
	var sparked := false
	var hurt := false
	var last_hp: float = sim.hp[1]
	for i in range(240):
		sim.step()
		view.on_step()
		view.advance(sim.dt)
		walked = walked or origin.distance_to(sim.pos[0]) > 0.6
		sparked = sparked or view._rig_view._strikes.has(0)
		hurt = hurt or sim.hp[1] < last_hp
		last_hp = sim.hp[1]
		if hurt:
			break
	_check(walked, "the authored unit moves in the normal battle")
	_check(sparked, "the battle view receives the authored strike time and fixed point")
	_check(hurt, "a stationary-enough enemy gets hurt by the authored strike")
	view.free()
	print("戦闘モーション　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
