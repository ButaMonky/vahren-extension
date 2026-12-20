extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const View := preload("res://scripts/battle_view.gd")

class Display:
	var sim: Variant

func _initialize() -> void:
	var pass_n := 0
	for element: String in ["ligh", "fire", "wate", "eart", "wind", "thun"]:
		var raw := {"center": true, "homing": true, "func": "missile", "w": 48, "h": 48,
			"a": 150, "damage": -3, "image": "res://fixture/m_cloud_6.png"}
		if element == "ligh":
			raw["vt_draw"] = true
		var ref := "hk_f_kenja_%s__mute#f_kenja_%s_nt1" % [element, element]
		var owner := "hk_kenja_" + element
		var checks: Array = [[ref, {}, true], ["fixture#part", {}, false], [ref, {"center": "true"}, false],
			[ref, {"homing": false}, false], [ref, {"w": 128}, false], [ref, {"a": 125}, false],
			[ref, {"image": "copy.png"}, false], [ref, {"vt_draw": false}, false], [ref, {"damage": 0}, false],
			["fixture#copy", {"stone_cloud_owner": owner}, false]]
		for check: Array in checks:
			var input := raw.duplicate()
			input.merge(check[1], true)
			var fields := Sim._classic_stone_cloud_look_fields(check[0], input)
			var marked: bool = fields.get("stone_cloud_owner") == owner
			if marked == check[2] and not raw.has("stone_cloud_owner"):
				pass_n += 1
			else:
				print("STONE_MARK_FAILURE ", element, " ", check)
		var layer := View.ClassicShotLayer.new()
		layer.view = Display.new()
		var chip := {"image": "res://fixture/htn_%d.png", "w": 32, "h": 32, "foot_x": 16, "foot_y": 30}
		layer.view.sim = {"utype": PackedInt32Array([0]), "type_ids": [owner], "types": [{"chip": chip}]}
		pass_n += int(layer._stone_cloud_offset(0, owner) == Vector2(0, -5))
		pass_n += int(layer._stone_cloud_offset(0, "other") == Vector2.ZERO)
		pass_n += int(layer._stone_cloud_offset(-1, owner) == Vector2.ZERO)
		var different := chip.duplicate()
		different["draw_h"] = 80
		layer.view.sim.types[0].chip = different
		pass_n += int(layer._stone_cloud_offset(0, owner) == Vector2.ZERO)
		layer.free()
	print("STONE_SCOPE ", pass_n, "/84")
	quit(0 if pass_n == 84 else 2)

