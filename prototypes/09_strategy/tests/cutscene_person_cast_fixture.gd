extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const INK := Color("#302539")
const CLOTH := [Color("#147e82"), Color("#795395")]
const LIGHT := [Color("#9be3d7"), Color("#f2ce75")]
const SKIN := [Color("#c88664"), Color("#f1c5a8")]


# 生成先を分け、同じ台本にどちらを割り当てても相手の画像を上書きしない。
static func make_rig(folder: String, variant: int) -> String:
	if folder.is_empty() or variant not in [0, 1]:
		return ""
	var location := folder.path_join("river_scout" if variant == 0 else "lamp_keeper")
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(location)) != OK:
		return ""
	var expressions := {}
	for face: String in ["head", "ouch", "dizzy", "blush"]:
		var file := face + ".png"
		if _save_sprite(_head(variant, face), location.path_join(file)) != OK:
			return ""
		if face != "head":
			expressions[face] = {"head": file}
	if _save_sprite(_body(variant), location.path_join("body.png")) != OK:
		return ""
	var angle := -8 if variant == 0 else 8
	var data := {
		"format": Rig.FORMAT, "version": Rig.VERSION,
		"name": "渡し場の見習い" if variant == 0 else "灯台守",
		"bones": [{"id": "body"}, {"id": "head", "parent": "body", "y": -36}],
		"parts": [
			{"id": "body", "bone": "body", "image": "body.png", "pivot": [36, 48]},
			{"id": "head", "bone": "head", "image": "head.png", "pivot": [36, 57], "order_near": 1, "order_far": 1},
		],
		"clips": {
			"idle": {"duration": 1.0, "loop": true, "tracks": {"body": {"y": [[0, 0], [0.5, -1], [1, 0]]}}},
			"slam": {"duration": 0.35, "tracks": {"head": {"rotation": [[0, -angle, "in"], [0.35, angle]]}}},
			"stuck": {"duration": 1.6, "tracks": {"head": {"rotation": [[0, angle, "out"], [0.3, 0]]}}},
			"slide": {"duration": 1.2, "tracks": {"body": {"y": [[0, 0, "in"], [1.2, 5]]}}},
		},
		"expressions": expressions,
	}
	var path := location.path_join("motion.json")
	return path if Rig.save_file(path, data) == OK else ""


static func _save_sprite(sprite: Image, path: String) -> Error:
	sprite.resize(sprite.get_width() * 3, sprite.get_height() * 3, Image.INTERPOLATE_NEAREST)
	return sprite.save_png(ProjectSettings.globalize_path(path))


# 下絵は24ドット幅。青緑の帽子には折り返し、紫の長髪には金の髪留めを描く。
static func _head(variant: int, face: String) -> Image:
	var image := Image.create_empty(24, 20, false, Image.FORMAT_RGBA8)
	var hair: Color = CLOTH[variant]
	var skin: Color = SKIN[variant]
	image.fill_rect(Rect2i(5, 2, 14, 14), INK)
	image.fill_rect(Rect2i(4, 5, 16, 9), INK)
	image.fill_rect(Rect2i(6, 6, 12, 10), skin)
	image.fill_rect(Rect2i(8, 15, 8, 3), skin)
	image.fill_rect(Rect2i(9, 18, 6, 1), INK)
	if variant == 0:
		image.fill_rect(Rect2i(8, 0, 6, 3), hair)
		image.fill_rect(Rect2i(5, 2, 13, 5), hair)
		image.fill_rect(Rect2i(3, 6, 17, 2), LIGHT[variant])
		image.fill_rect(Rect2i(14, 6, 2, 2), hair)
	else:
		image.fill_rect(Rect2i(6, 1, 11, 5), hair)
		image.fill_rect(Rect2i(4, 4, 15, 3), hair)
		image.fill_rect(Rect2i(3, 7, 3, 12), hair)
		image.fill_rect(Rect2i(17, 6, 3, 12), hair)
		image.fill_rect(Rect2i(15, 5, 4, 2), LIGHT[variant])
	match face:
		"ouch":
			for eye: int in [8, 14]:
				image.fill_rect(Rect2i(eye, 10, 3, 1), INK)
				image.set_pixel(eye + 1, 9, INK)
			image.fill_rect(Rect2i(11, 14, 2, 2), INK)
		"dizzy":
			for eye: int in [8, 14]:
				image.fill_rect(Rect2i(eye, 9, 3, 3), INK)
				image.set_pixel(eye + 1, 10, skin)
			image.fill_rect(Rect2i(10, 14, 3, 1), INK)
			image.set_pixel(13, 15, INK)
		_:
			for eye: int in [9, 14]:
				image.fill_rect(Rect2i(eye, 9, 1, 3), INK)
			image.fill_rect(Rect2i(11, 14, 3, 1), INK)
			if face == "blush":
				image.fill_rect(Rect2i(7, 12, 3, 2), Color("#e35f6f"))
				image.fill_rect(Rect2i(14, 12, 3, 2), Color("#e35f6f"))
	return image


static func _body(variant: int) -> Image:
	var image := Image.create_empty(24, 16, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(9, 0, 6, 5), SKIN[variant])
	image.fill_rect(Rect2i(5, 4, 14, 7), INK)
	image.fill_rect(Rect2i(3, 7, 18, 9), INK)
	image.fill_rect(Rect2i(6, 5, 12, 10), CLOTH[variant])
	image.fill_rect(Rect2i(4, 8, 16, 7), CLOTH[variant])
	if variant == 0:
		for i in 7:
			image.fill_rect(Rect2i(7 + i, 5 + i, 3, 2), LIGHT[variant])
	else:
		image.fill_rect(Rect2i(7, 4, 10, 3), LIGHT[variant])
		image.fill_rect(Rect2i(14, 6, 3, 6), LIGHT[variant])
	return image
