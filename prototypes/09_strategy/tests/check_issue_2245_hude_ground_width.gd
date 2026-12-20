extends SceneTree
const Sim = preload("res://scripts/battle_sim.gd")
const Looks = preload("res://scripts/classic_shot_looks.gd")
const Classic = preload("res://scripts/classic_skill.gd")
const REF := "hk_b_hude_a#b_hude_a_nt4"

func _initialize() -> void:
	var p := {"ground": true, "vt_draw": true, "func": "none", "image": "sakura_1.png", "w": 68, "h": 84,
		"resize_w": -12, "resize_h": -4, "resize_a": -18, "a": 210, "time": 10,
		"damage": -2, "offset": "ar,mar", "next": ["test_other"]}
	var style_in := Sim._classic_hude_ground_look_fields(REF, p)
	assert(not p.has("hude_ground_width"))
	assert(Looks.style(style_in).hude_ground_width)
	assert(Classic.native_part(p,{}) == Classic.native_part(style_in,{}))
	for ref in ["hk_b_hude_a#b_hude_a_nt3", "other#b_hude_a_nt4", "hk_b_hude_a__mute#b_hude_a_nt4"]:
		assert(not Sim._classic_hude_ground_look_fields(ref,p).has("hude_ground_width"))
	for changes: Dictionary in [{"vt_draw": "on"}, {"vt_draw": 1}, {"ground": false}, {"ground":"on*0"},
			{"image":"renamed.png"}, {"resize_w_min":0}, {"resize_w_min":8}, {"resize_w_max":1000},
			{"w":69}, {"resize_h":0}, {"time":11}, {"resize_interval":2}, {"resize_reverse":6},
			{"resize_x_min":1}, {"resize_x_max":2}, {"resize_x_start":4}, {"resize_y":0},
			{"resize_a_start":2}, {"resize_h_min":8}, {"resize_x_min":0}]:
		var probe:=p.duplicate()
		probe.merge(changes,true)
		probe.hude_ground_width=true
		if Sim._classic_hude_ground_look_fields(REF,probe).has("hude_ground_width"):
			push_error("false positive: "+str(changes))
			quit(1)
			return
	var aliases:=p.duplicate()
	aliases.resize_x_min=1
	aliases.resize_x_max=2
	aliases.resize_x_start=4
	var native_aliases:=Classic.native_part(aliases,{})
	assert(native_aliases.get("resize_w_min")==1 and native_aliases.get("resize_w_max")==2 and native_aliases.get("resize_w_start")==4)
	var aliases_zero := p.duplicate()
	aliases_zero.resize_w_min=8
	aliases_zero.resize_x_min=0
	assert(Classic.native_part(aliases_zero,{}).get("resize_w_min")==8)
	var p2:=p.duplicate()
	p2.hude_ground_width="true"
	assert(not Looks.style(p2).hude_ground_width)
	print("HUDE_GROUND_WIDTH 29/29")
	quit()
