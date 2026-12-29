# きらめきの表示対象、明部の抽出、停止と再登録を検査。
extends SceneTree

const Effect = preload("res://scripts/glint_effect.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var fx := Effect.new()
	root.add_child(fx)
	var checks := [
		Effect.style_for("raw44_spire_2", {}) == 1,
		Effect.style_for("prism44_crown_0", {"break_anim":"break"}) == 1,
		Effect.style_for("am44_geode_0", {}) == 1,
		Effect.style_for("dream45_slipper_0", {}) == 2,
		Effect.style_for("sug45_swan_0", {"anim":"idle"}) == 0,
		Effect.style_for("raw44_spire_2_ruin", {}) == 0,
		Effect.style_for("palace71_b13_1", {}) == 0,
		Effect.style_for("frost71_s01_0", {}) == 0,
		Effect.style_for("glass71_g01_0", {}) == 0,
		Effect.style_for("x44_land_0_0", {}) == 0,
	]
	var art := Image.create_empty(72, 24, false, Image.FORMAT_RGBA8)
	art.fill(Color(0.12, 0.08, 0.19))
	art.set_pixel(10, 7, Color(1, 1, 1, 0.4))
	checks.append(Effect._highlights(art).is_empty())
	art.set_pixel(11, 8, Color.WHITE)
	art.set_pixel(64, 8, Color.WHITE)
	var pts := Effect._highlights(art)
	checks.append(pts.size() == 2 and Vector2(11, 8) in pts and Vector2(64, 8) in pts)
	fx.begin_batch()
	for i in 12:
		fx.register_item(Vector2(50 + 80*i, 60), art, 1 + i%2)
	fx.end_batch()
	checks.append(fx._items.size() == 12 and fx._cache.size() == 1 and fx._sheets.size() == 2)
	var phases := {}
	for item in fx._items:
		phases[item.phase] = true
	checks.append(phases.size() > 1)
	fx.advance(0.25)
	fx.advance(0.0)
	checks.append(fx._tick == 6)
	await process_frame
	fx.position.x += 640.0
	await process_frame
	await process_frame
	checks.append(fx._screen == fx.get_global_transform_with_canvas() and fx._tick == 6)
	fx.position.x -= 640.0
	await process_frame
	await process_frame
	checks.append(fx._screen == fx.get_global_transform_with_canvas() and fx._tick == 6)
	fx.begin_batch()
	fx.end_batch()
	checks.append(fx._items.is_empty())
	await process_frame
	fx.free()
	if false in checks:
		push_error("glint check failed: " + str(checks))
		quit(1)
	else:
		print("glint checks passed: ",checks.size())
		quit(0)
