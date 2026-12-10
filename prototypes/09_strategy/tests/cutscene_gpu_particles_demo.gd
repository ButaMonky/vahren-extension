# GPU の粒の見本（火花・雪・魔法・爆発）をコマ送りで書き出す。試験ではなく見本作り。
# xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_gpu_particles_demo.gd
extends SceneTree

const Particles := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const OUT := "user://cutscene_gpu_particles"
const PANEL := Vector2i(480, 270)

const PRESETS := [
	["火花（床で跳ねる）", Vector2(240, 40), {"rate": 260, "duration": 3, "direction": "directional", "angle": 160, "spread": 50,
		"velocity": 420, "velocity_random": 50, "gravity": 900, "floor": {"mode": "bounce", "y": 190, "bounce": 45, "bounce_random": 30, "friction": 20},
		"life": 1.4, "life_random": 30, "shape": "glow", "size": 3, "glow_size": 150, "stretch": 0.6,
		"color_mode": "over_life", "gradient": [[0, "#ffffff"], [0.3, "#ffd060"], [1, "#ff3000"]], "blend": 100,
		"opacity_over_life": [[0, 1], [0.7, 1], [1, 0]], "seed": 11}],
	["雪（空気の乱れ）", Vector2(240, -10), {"rate": 90, "duration": 3, "emitter": {"kind": "box", "width": 560, "height": 10},
		"direction": "directional", "angle": 180, "spread": 10, "velocity": 50, "velocity_random": 30,
		"turbulence": {"position": 70, "scale": 0.6, "evolution_speed": 0.5}, "wind": 15, "wind_angle": 90,
		"life": 5, "shape": "sphere", "feather": 60, "size": 6, "size_random": 60, "color": "#f4f8ffff",
		"opacity_over_life": [[0, 0], [0.1, 1], [0.85, 1], [1, 0]], "seed": 4}],
	["魔法の輪（星・回転）", Vector2(240, 200), {"rate": 120, "duration": 3, "emitter": {"kind": "ellipse", "width": 260, "height": 60, "fill": false},
		"direction": "directional", "angle": 0, "spread": 10, "velocity": 70, "velocity_random": 40, "air_resistance": 0.3,
		"life": 1.6, "life_random": 30, "shape": "star", "size": 18, "size_random": 50, "size_over_life": [[0, 0.2], [0.3, 1], [1, 0]],
		"spin": 180, "spin_random": 100, "color_mode": "random_gradient", "random_gradient": [[0, "#a0e8ff"], [0.5, "#e0a8ff"], [1, "#fff0a0"]],
		"blend": 100, "seed": 21}],
	["爆発（いっせいに）", Vector2(240, 135), {"behavior": "explode", "count": 2500, "start": 0.3, "velocity": 380, "velocity_random": 100,
		"velocity_distribution": -40, "air_resistance": 2.2, "gravity": 60, "turbulence": {"position": 40, "scale": 0.8},
		"life": 2.0, "life_random": 50, "shape": "glow", "size": 4, "glow_size": 120,
		"color_mode": "over_life", "gradient": [[0, "#ffffe0"], [0.2, "#ffc040"], [0.6, "#ff4010"], [1, "#401010"]],
		"opacity_over_life": [[0, 1], [0.5, 0.8], [1, 0]], "blend": 100, "seed": 5}],
	["花火（消える時に子の粒）", Vector2(240, 270), {"rate": 2.5, "duration": 2.4, "direction": "directional", "angle": 0, "spread": 50,
		"velocity": 330, "velocity_random": 15, "gravity": 160, "life": 1.0, "shape": "glow", "size": 3, "color": "#fff0c0ff", "blend": 100,
		"children": {"mode": "end", "count": 160, "direction": "sphere", "velocity": 150, "velocity_random": 20, "life": 1.3, "life_random": 30, "shape": "glow",
			"size": 3, "air_resistance": 1.2, "color_mode": "random_gradient", "random_gradient": [[0, "#ff5050"], [0.5, "#ffd040"], [1, "#60c0ff"]],
			"opacity_over_life": [[0, 1], [0.6, 1], [1, 0]], "blend": 100}, "seed": 9}],
	["彗星（尾の子の粒）", Vector2(-40, 220), {"behavior": "explode", "count": 3, "direction": "directional", "angle": 70, "spread": 12,
		"velocity": 260, "velocity_random": 20, "turbulence": {"position": 40, "scale": 0.5}, "life": 3.0, "shape": "glow", "size": 6, "color": "#e0f0ffff", "blend": 100,
		"children": {"mode": "trail", "rate": 90, "velocity": 20, "life": 0.9, "shape": "sphere", "size": 5, "size_over_life": [[0, 1], [1, 0.2]],
			"color_mode": "over_life", "gradient": [[0, "#a0d0ff"], [1, "#4020a0"]], "opacity_over_life": [[0, 0.8], [1, 0]], "blend": 100}, "seed": 2}],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var vp := SubViewport.new()
	vp.size = Vector2i(PANEL.x * 3, PANEL.y * 2)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var systems := []
	for i in PRESETS.size():
		var panel := Control.new()
		panel.position = Vector2((i % 3) * PANEL.x, (i / 3) * PANEL.y)
		panel.size = Vector2(PANEL)
		panel.clip_contents = true
		vp.add_child(panel)
		var bg := ColorRect.new()
		bg.color = [Color("#141820"), Color("#28344a"), Color("#1a1030"), Color("#100c0c"), Color("#06081a"), Color("#0a0a18")][i]
		bg.size = Vector2(PANEL)
		panel.add_child(bg)
		var p := Particles.new()
		p.position = PRESETS[i][1]
		panel.add_child(p)
		p.setup(PRESETS[i][2])
		systems.append(p)
		var label := Label.new()
		label.text = PRESETS[i][0]
		label.position = Vector2(8, 4)
		label.add_theme_font_size_override("font_size", 18)
		panel.add_child(label)
	for f in 30:
		for p in systems:
			p.set_time(f / 10.0)
		for k in 3:
			await process_frame
		vp.get_texture().get_image().save_png(OUT.path_join("demo_%02d.png" % f))
	print("見本を書き出した")
	quit()
