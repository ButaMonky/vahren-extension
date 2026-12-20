extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
var count := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(condition: bool, label: String) -> void:
	count += 1
	if not condition:
		failed += 1
		print("FAIL ", label)

func _run() -> void:
	var sim := Sim.new()
	var stat := 2
	var skill := preload("res://scripts/combat_skill.gd")
	var key: String = skill.Classic.HEAL_NAMES[stat]
	sim.pos = PackedVector2Array([Vector2(6, 7)])
	sim.support_images = {key: "up", key + "_down": "down"}
	var events := PackedFloat32Array([15, 0, -1, 0, stat, 15, 0, -1, 2, stat, 15, 0, -1, 3, stat,
		15, 4, -1, 3, stat, 15, 0, -1, 3, 99, 13, 0, -1, 3, stat])
	sim._collect_support_icons(events)
	expect(sim.support_icons.size() == 1 and sim.support_icons[0].image == "up", "legacy projectile only")
	sim._direct_support_icons = true
	sim.support_icons.clear()
	sim._collect_support_icons(events)
	var images: Array = sim.support_icons.map(func(icon): return icon.image)
	expect(images == ["up", "up", "down"], "ordered sign, invalid/event filters")
	expect(sim.support_icons.size() == 3 and sim.support_icons[2].pos == Vector2(6, 7), "target position")
	sim.support_icons.clear()
	sim.support_images.erase(key + "_down")
	sim._collect_support_icons(events)
	expect(sim.support_icons.size() == 2, "no substitute if down image is absent")
	print("signed support display: ", count - failed, "/", count)
	quit(0 if failed == 0 else 1)
