extends SceneTree

const View := preload("res://scripts/strategy/classic_skill_playback_view.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

class Sample extends RefCounted:
	var board := Vector2i(20, 20)
	var problem := ""
	var caster := Vector2(3, 5)
	var target := Vector2(13, 5)
	var frames := [PackedFloat32Array([0, 8, 7, 1, 0, 16, 16, 0, 1, 8, 8, 1, 0, 16, 16, 0, 2, 8, 9, 1, 0, 16, 16, 0])]
	var looks := [PackedFloat32Array([0, 255, 0, 0, 0, 255, 0, 0, 0, 255, 0, 0])]
	var hits := PackedInt32Array([0])
	var ages := []
	var rays := []
	var headings := []
	var styles := {}

	func style_of(i: int) -> Dictionary:
		return styles[i]

	func part_label(_i: int) -> String:
		return "fixture"

	func flashes_at(_i: int) -> Array:
		return []

# 原作素材なし。刻みを進めず、術者指定・解除で通常描画以外の子も更新されることを確認する。
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var owner := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	owner.fill(Color.RED)
	Looks._textures["fixture://owner"] = ImageTexture.create_from_image(owner)
	var s := Sample.new()
	for part: int in 3:
		var style := Looks.style({"vt_draw": true, "image": "@@"})
		style.bright = part == 1
		style.texture_add = part == 2
		s.styles[part] = style
	var v := View.new()
	v.rebuild = func() -> RefCounted: return s
	v.size = Vector2(320, 220)
	root.add_child(v)
	assert(v.ensure())
	v.show_frame(0)
	await process_frame
	await process_frame
	var paints := {}
	for pass_name: String in ["ClassicBright", "ClassicTextureAdd"]:
		v.get_node(pass_name).draw.connect(func(): paints[pass_name] = true)
	var n := 0
	for path: String in ["fixture://owner", ""]:
		paints.clear()
		if v.has_method("set_preview_caster_chip"):
			v.call("set_preview_caster_chip", path)
		else:
			v.queue_redraw()
		await process_frame
		await process_frame
		var visited := paints.has("ClassicBright") and paints.has("ClassicTextureAdd")
		print("paused frame=", v.frame, " path=", path, " child repaint=", visited, " passes=", paints.keys())
		if visited and v.frame == 0 and v.current().hits == PackedInt32Array([0]):
			n += 1
	print("pass ", n, "/2")
	quit(0 if n == 2 else 1)
