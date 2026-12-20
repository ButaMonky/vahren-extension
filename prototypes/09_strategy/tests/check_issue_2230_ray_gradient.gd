extends SceneTree
## #2230: synthetic projectile data, no migrated assets or GPU required.
const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

var failures := 0
var checks := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _initialize() -> void:
	var base := {"func": "missile", "ray": "129,99,169,249", "force_ray": true}
	var selected := base.merged({"vt_ray_gradient": true}, true)
	var graph := {"kind": "classic", "entry": "probe", "parts": {"probe": selected}}
	check(Classic.shape_problem(graph).is_empty(), "opt-in is valid Classic metadata")
	var flat := Classic.resolve(graph, "synthetic", {"synthetic": graph})
	check(not flat.is_empty(), "opt-in survives normal graph registration")
	if not flat.is_empty():
		check(Looks.style(flat.parts[flat.entry]).get("vt_ray_gradient") == true, "resolved opt-in reaches renderer")
	check(Looks.style(base).get("vt_ray_gradient") == false, "unmarked ray keeps the ordinary EX stroke")
	check(Looks.style(base.merged({"vt_ray_gradient": false})).get("vt_ray_gradient") == false, "explicit false stays off")
	check(Looks.style(base.merged({"vt_ray_gradient": "true"})).get("vt_ray_gradient") == false, "text is not an opt-in")
	check(Looks.style(base.merged({"vt_ray_gradient": 1})).get("vt_ray_gradient") == false, "integer is not an opt-in")
	var out := Classic.native_part(selected, {})
	check(out == Classic.native_part(base, {}), "render flag cannot change native colour, geometry or visibility")
	check(out.get("force_ray", false), "native forced visibility is preserved")
	check(not Classic.native_part({"func": "missile", "ray": base.ray}, {}).has("force_ray"),
		"ordinary unforced visibility is preserved")
	var strip_for := Callable(Looks, &"ray_strip")
	check(strip_for.is_valid(), "ray strip is available")
	if not strip_for.is_valid():
		quit(failures)
		return
	var ice := base.merged({"vt_draw": true, "d360": true, "speed": 20})
	for id: String in ["hk_ice_gun", "hk_ice_gun__mute", "other"]:
		var resolved := _resolve_import(id, ice)
		check(resolved.get("vt_ray_gradient", false) == (id != "other"), "canonically imported ice only")
		check(Classic.native_part(resolved, {}) == Classic.native_part(ice, {}), "auto-mark does not change native")
	check(not ice.has("vt_ray_gradient"), "shared source dictionary stays unchanged")
	for changed: Dictionary in [{"vt_draw": false}, {"force_ray": false}, {"d360": false}, {"ray": "128,99,169,249"}, {"func": "heal"}, {"speed": 21}, {"vt_ray_gradient": false}]:
		check(not _resolve_import("hk_ice_gun", ice.merged(changed, true)).get("vt_ray_gradient", false), "modified or explicit off stays ordinary")
	var tint := Color8(99, 169, 249, 129)
	var start := Vector2(13, 17)
	check(strip_for.call(start, start, tint, 1.5).is_empty(), "a zero-length strip is not drawn")
	for width: float in [1.5, 1.0]:
		for end: Vector2 in [Vector2(130, 101), Vector2(-10, -53), Vector2(13, 80)]:
			var strip: Dictionary = strip_for.call(start, end, tint, width)
			var pt: PackedVector2Array = strip.points
			var rgb: PackedColorArray = strip.colors
			check(pt.size()==4 and rgb.size()==4, "independent four-vertex strip")
			check(((pt[0]+pt[1])*0.5).is_equal_approx(start), "ray origin stays fixed")
			check(((pt[2]+pt[3])*0.5).is_equal_approx(end), "ray destination stays fixed")
			check(is_equal_approx(pt[0].distance_to(pt[1]),width), "battle/preview thickness preserved")
			check(is_equal_approx(pt[2].distance_to(pt[3]),width), "no tapered endpoint")
			check(is_zero_approx((pt[0]-pt[1]).dot((end-start).normalized())), "stroke width is perpendicular")
			check(rgb[0].is_equal_approx(Color(tint,0.0)) and rgb[1].is_equal_approx(Color(tint,0.0)), "only the origin alpha is zero")
			check(rgb[2].is_equal_approx(tint) and rgb[3].is_equal_approx(tint), "tip retains DAT RGB and alpha")
	print("#2230 ray regression: ",checks," checks, ",failures," failed")
	quit(failures)


func _resolve_import(id: String, fields: Dictionary) -> Dictionary:
	var graph := {"kind": "classic", "entry": "ice_gun_nt1", "parts": {"ice_gun_nt1": fields}}
	var result := Classic.resolve(graph, id, {id: graph})
	return result.parts[0] if not result.is_empty() else {}
