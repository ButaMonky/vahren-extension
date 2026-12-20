extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

func _initialize() -> void:
	var failures := 0
	var samples := [
		["hk_tb_whip", "b_whip_pr1", {"image":"synthetic/whip_5.png", "func":"missile", "d360":true, "w":64, "h":0, "resize_h":100, "resize_h_max":400, "resize_interval":2, "anime":5, "anime_interval":2, "time":8, "a":220, "center":"end"}],
		["hk_uho_abesan", "uho_abesan_nt3_2", {"image":"synthetic/ibara0_1.png", "func":"missile", "d360":true, "w":32, "h":0, "resize_h":8, "resize_y_max":64, "time":20, "a":220, "center":true, "joint_skill":true}],
	]
	for sample: Array in samples:
		for variant: int in range(11):
			var ref: String = sample[0]
			var id: String = sample[1]
			var raw: Dictionary = sample[2].duplicate()
			match variant:
				1: ref += "_other"
				2: id += "_other"
				3: raw.image = "synthetic/new_art.png"
				4: raw.h = 1
				5: raw.resize_h = 1
				6: raw.a = "220"
				7: raw.d360 = "true"
				8: raw.resize_y = 1
				9: raw.vt_authored_zero_size = false
				10: raw.time = 1
			var input := {"entry":id, "parts":{id:raw}}
			var before := raw.duplicate(true)
			var resolved := Classic.resolve(input, ref, {ref:input})
			var selected := {} if resolved.is_empty() else Looks.style(resolved.parts[0])
			if Looks.hide_zero_size_body(selected, Vector2(32,0)) != (variant == 0):
				failures += 1
			if Looks.hide_zero_size_body(selected, Vector2(32,8)) or raw != before:
				failures += 1
	for marker: Variant in [true, false, 1, "true", null]:
		for image: String in ["synthetic", "@@"]:
			var style := Looks.style({"image":image, "vt_authored_zero_size":marker})
			for size: Vector2 in [Vector2(64,0), Vector2(0,93), Vector2.ZERO, Vector2(64,100), Vector2(80,60)]:
				var expected := is_same(marker,true) and image != "@@" and (size.x <= 0 or size.y <= 0)
				if Looks.hide_zero_size_body(style,size) != expected:
					failures += 1
	print("authored zero-sized bodies and exact refs: ",failures," failures")
	quit(int(failures>0))
