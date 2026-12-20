# #2233: asset-free scoped spin, source dictionary and native DTO unchanged.
extends SceneTree
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const TARGET := "hk_b_bentou#b_bentou"
var checked := 0
var failed := 0

func _test(ok: bool, message: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		printerr(message)

func _initialize() -> void:
	var source := {"d360":true, "rotate":-60, "movetype":"throw", "func":"missile"}
	for fps: float in [25.0,100.0]:
		Looks.original_fps = fps
		for r: float in [-60.0,0.0,60.0]:
			var p: Dictionary = source.merged({"rotate":r}, true)
			for h: Vector2 in [Vector2.RIGHT,Vector2.UP]:
				for f in range(4):
					for selected: bool in [false,true]:
						var data := Sim._classic_spin_look_fields(TARGET if selected else "other#b_bentou",p)
						var look := Looks.style(data)
						var a := Looks.angle(look,h,float(f)/fps)
						var want := h.angle()+PI/2+deg_to_rad(float(f)*r*(-1.0 if selected and r==-60 else 1.0))
						_test(absf(a-want)<.0001, "wrong visual spin, phase or source scope")
	var native0 := Classic.native_part(source, {})
	var expected := source.duplicate()
	var changed := Sim._classic_spin_look_fields(TARGET, source)
	_test(not is_same(source, changed) and changed.rotate==60.0, "marked look only")
	_test(source==expected and Classic.native_part(source,{})==native0 and native0.rotate==-60, "native and source unchanged")
	for extra: Dictionary in [{"d360":false},{"movetype":"drop"},{"func":"heal"},{"follow":true},{"homing":true},{"homing2":10},{"wave":"on*300"},{"wave_rotate":true},{"start_degree":45},{"start_degree_type":6},{"send_image_degree":true},{"d360_adj":30},{"vt_d360_hitbox":true}]:
		var p := source.merged(extra,true)
		_test(is_same(Sim._classic_spin_look_fields(TARGET,p),p), "different raw specification bypasses")
	_test(is_same(Sim._classic_spin_look_fields("hk_b_bentou__mute#b_bentou",source),source), "no other graph")
	_test(Looks.angle(Looks.style(source),Vector2.RIGHT,0)==Looks.angle(Looks.style(changed),Vector2.RIGHT,0), "zero-age angle is unchanged, not a parity assertion")
	print("check_issue_2233_bento_spin: %d passed, %d failed" % [checked-failed,failed])
	quit(failed)
