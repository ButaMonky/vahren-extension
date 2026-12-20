extends SceneTree
## #2253: opt-in type 1 is presentation-only. Uses an in-memory texture.
const Sim = preload("res://scripts/battle_sim.gd")
const Cutin = preload("res://scripts/battle_cutin.gd")
const SCREEN := Vector2(800, 600)
const PICTURE := "test2253"
const MARK := "vt_type1_hold_then_exit"

var failures := 0
var checks := 0
var texture: ImageTexture

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL #2253: ", label)

func _event(sim: Sim, mode: String, marker: Variant) -> Dictionary:
	var part := {"cutin": mode, "cutin_picture": PICTURE}
	if marker != null:
		part[MARK] = marker
	var id := sim._classic_cutin_number(part)
	_expect(id >= 0, "registration")
	if id < 0:
		return {}
	sim.view_events.clear()
	sim._queue_classic_sounds(PackedFloat32Array([Sim.EV_CLASSIC_CUTIN, 0, 0, 0, id]))
	return sim.view_events.pop_back()

func _view() -> Cutin:
	var view := Cutin.new()
	view._textures[PICTURE] = texture
	return view

func _sample(view: Cutin) -> Array:
	var item: Dictionary = view._items[0]
	var rect: TextureRect = item.rect
	return [roundi(rect.position.x), rect.modulate.a8, item.phantoms.size()]

func _trace(event: Dictionary, caster_left: bool) -> Array:
	var view := _view()
	view.show_cutin(event, caster_left, SCREEN)
	var rows: Array = []
	for frame in range(110):
		if view.showing() == 0:
			rows.append([frame, view.holds_battle()])
			break
		rows.append(_sample(view))
		view.advance(Cutin.FRAME_SEC)
	view.free()
	return rows

func _release(primary: Dictionary, other: Dictionary, reverse_order: bool) -> int:
	var view := _view()
	if reverse_order:
		view.show_cutin(other, false, SCREEN)
	view.show_cutin(primary, false, SCREEN)
	if not reverse_order:
		view.show_cutin(other, false, SCREEN)
	var frame := 0
	while view.holds_battle() and frame < 110:
		view.advance(Cutin.FRAME_SEC)
		frame += 1
	view.free()
	return frame

func _run() -> void:
	var image := Image.create_empty(140, 200, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	texture = ImageTexture.create_from_image(image)
	var sim := Sim.new()
	var mode := "type*1,wake_time*15,slide*180,trans*10,stop"
	var on := _event(sim, mode, true)
	var off := _event(sim, mode, false)
	var text := _event(sim, mode, "true")
	var absent := _event(sim, mode, null)
	_expect(is_same(on.get(MARK), true), "strict true propagates through event")
	_expect(not off.has(MARK) and not text.has(MARK) and not absent.has(MARK),
		"same picture/options with false, string true, or no marker do not share the enabled registration")
	for caster_left: bool in [false, true]:
		var before := _trace(off, caster_left)
		var after := _trace(on, caster_left)
		_expect(_trace(text, caster_left) == before and _trace(absent, caster_left) == before, "disabled trace")
		_expect(before.size() == 46 and after.size() == 46, "lifetime length")
		if before.size() == 46 and after.size() == 46:
			_expect(before[0] == [800 if caster_left else -140, 255, 0], "baseline enters from outside")
			_expect(after[0] == [660 if caster_left else 0, 0, 0], "fade starts on-screen")
			_expect(after[15] == [660 if caster_left else 0, 255, 0], "wake reaches full alpha on-screen")
			_expect(after[44] == [765 if caster_left else -105, 225, 0], "slide out")
			_expect(before[45] == [45, false] and after[45] == before[45], "same release")
	for ignored: String in ["type*0", "type*2", "type*3", "type*1,phantom*2", "type*1,nopic"]:
		var ignored_on := _event(sim, ignored + ",stop", true)
		var ignored_off := _event(sim, ignored + ",stop", false)
		_expect(not ignored_on.has(MARK) and _trace(ignored_on, false) == _trace(ignored_off, false), ignored)
	for first: Dictionary in [on, off, text, absent]:
		for reverse_order: bool in [false, true]:
			for second_stop: bool in [false, true]:
				var other := _event(sim, "type*0,trans*8,wake_time*20" + (",stop" if second_stop else ""), true)
				_expect(_release(first, other, reverse_order) == (84 if second_stop else 45), "stacked stop")
	print("#2253 TYPE1 OPT-IN: ", checks - failures, "/", checks)
	quit(0 if failures == 0 else 1)
