extends SceneTree

const View := preload("res://scripts/battle_view.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

class Native:
	var visible_shot := false
	func get_classic_shots() -> PackedFloat32Array:
		return PackedFloat32Array([0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 0.0]) if visible_shot else PackedFloat32Array()

class State:
	var native := Native.new()
	var tick := 0
	var map_switches := 0
	var classic_hit_flashes: Array = []
	var support_icons: Array = []
	var classic_part_looks := [{"flash": 2, "flash_image": ""}]
	var classic_drop_landing_parts := {}
	var classic_devour_flash_parts := {}
	var pos := [Vector2(1,1)]
	var alive := [1]
	func rate() -> int: return 100

class RenderProjector:
	func ground_at(_x: float, _y: float) -> float: return 0.0

class ViewState:
	var sim := State.new()
	var renderer := RenderProjector.new()
	var cull_rect := Rect2(-100,-100,300,300)
	func world(_x: float, _y: float, _h: float) -> Vector2: return Vector2(64,73)

class Paint extends Node2D:
	var layer
	var draws: int
	func _draw() -> void:
		draws += 1
		layer._draw_flashes(self)

var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("This test requires a renderer; run without --headless.")
		quit(77)
		return
	print("DRIVER ", RenderingServer.get_video_adapter_name(), " / ", DisplayServer.get_name())
	Looks.original_fps=100.0
	var tex_path := "user://flash2229_erase_probe.png"
	var tex := Image.create_empty(4,4,false,Image.FORMAT_RGBA8)
	tex.fill(Color.WHITE)
	assert(tex.save_png(tex_path)==OK)
	for k in ["standalone","with_other_shot", "no_flash", "image_only"]:
		await _probe(k, tex_path)
	print("check_issue_2229_flash_erase: ", checks - failures, " passed, ", failures, " failed")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tex_path))
	quit(failures)

func _probe(kind: String, tex_path: String) -> void:
	var v := SubViewport.new()
	v.size=Vector2i(128,128)
	v.transparent_bg=true
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var t:=ViewState.new()
	var l:=View.ClassicShotLayer.new()
	if kind=="image_only": t.sim.classic_part_looks[0].flash_image=tex_path
	l.view=t
	var p:=Paint.new()
	p.layer=l
	l.passes.append(p)
	v.add_child(p)
	l.refresh()
	await RenderingServer.frame_post_draw
	var final_draws := -1
	for tick in ([1,3,6,8] if kind=="image_only" else [1,10,27,28]):
		t.sim.tick=tick
		if tick==1 and kind!="no_flash": t.sim.classic_hit_flashes=[[0,0]]
		if kind=="with_other_shot" and tick>=10: t.sim.native.visible_shot=true
		l.refresh()
		await RenderingServer.frame_post_draw
		var img:=v.get_texture().get_image()
		var a:=img.get_pixel(64,64).a
		var during: bool = tick <= (3 if kind == "image_only" else 10) and kind != "no_flash"
		_check((a > 0.05) == during, "%s at tick %s alpha %s" % [kind, tick, a])
		if not during and kind in ["standalone", "image_only", "no_flash"]:
			if final_draws < 0:
				final_draws = p.draws
			else:
				_check(final_draws == p.draws, kind + " should not request redundant redraws after expiry")
	l.free()
	v.queue_free()
