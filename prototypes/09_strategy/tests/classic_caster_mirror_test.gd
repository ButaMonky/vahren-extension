extends SceneTree
## Asset-free regression for the ordinary battle @@ caster image.
const View = preload("res://scripts/battle_view.gd")
const Looks = preload("res://scripts/classic_shot_looks.gd")

class Casters:
	var utype := PackedInt32Array([0, 0, 0, 1])
	var team := PackedInt32Array([0, 0, 1, 1])
	var types := [{"chip": {"image": "test-a%d"}}, {"chip": {"image": "test-b%d"}}]

var failures := 0


func expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var view := View.new()
	view.sim = Casters.new()
	var layer := View.ClassicShotLayer.new()
	layer.view = view
	var same := ImageTexture.create_from_image(Image.create_empty(30, 10, false, Image.FORMAT_RGBA8))
	var rival := ImageTexture.create_from_image(Image.create_empty(36, 12, false, Image.FORMAT_RGBA8))
	var other := ImageTexture.create_from_image(Image.create_empty(42, 14, false, Image.FORMAT_RGBA8))
	layer._caster_textures = {"test-a0": same, "test-a1": rival, "test-b1": other}
	for unit: int in [3, 0, 2, 1, 0]:
		var expected: Texture2D = [same, same, rival, other][unit]
		expect(layer._caster_texture(unit) == expected, "caster/faction selects the correct cached texture")
	expect(layer._caster_texture(-1) == null and layer._caster_texture(4) == null, "invalid owner is not substituted")
	for marker: Variant in [true, false, 1, "true", null]:
		var part := {"image": "@@", "vt_caster_mirror_uv": marker}
		expect(Looks.style(part).get("caster_mirror_uv", false) == is_same(marker, true), "marker is strict boolean")
	expect(not Looks.style({"image": "@@"}).get("caster_mirror_uv", false), "unmarked caster image stays unchanged")
	expect(not Looks.style({"image": "else", "vt_caster_mirror_uv": true}).get("caster_mirror_uv", false), "non-caster texture stays unchanged")
	expect(not Looks.style({"image": "@@", "d360": "on", "vt_caster_mirror_uv": true}).get("caster_mirror_uv", false), "directional texture stays unchanged")
	for heading: Vector2 in [Vector2.UP, Vector2(1,-1), Vector2.RIGHT, Vector2(1,1), Vector2.DOWN,
			Vector2(-1,1), Vector2.LEFT, Vector2(-1,-1), Vector2.ZERO]:
		expect(Looks.caster_mirror_for_heading(heading) == (heading.x > 0 or heading == Vector2.DOWN), "ordinary heading sector")
	var crop := Rect2(10, 0, 10, 10)
	var uv: PackedVector2Array = Looks.image_uvs(crop, same.get_size(), false)
	var mirrored: PackedVector2Array = Looks.image_uvs(crop, same.get_size(), true)
	expect(mirrored == PackedVector2Array([uv[1], uv[0], uv[3], uv[2]]), "frame corners reflect within the selected frame only")
	var pivot := Vector2(20, 30)
	for angle: float in [0.0, PI * 0.25]:
		var normal := Transform2D(angle, Looks.image_scale(false), 0.0, pivot)
		var mirror := Transform2D(angle, Looks.image_scale(true), 0.0, pivot)
		expect(mirror * Vector2.ZERO == pivot, "centred reflection preserves the world pivot")
		expect((mirror * Vector2(-5, -3)).is_equal_approx(normal * Vector2(5, -3)), "reflection swaps local x, not y or world x")
	expect(layer._caster_textures.size() == 3, "mirror does not create texture copies")
	layer.free()
	view.free()
	print("ordinary caster UV: ", failures, " failures")
	quit(int(failures > 0))
