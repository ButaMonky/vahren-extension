extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
func _initialize() -> void:
	var ref := "hk_sp_omochi#sp_omochi"
	var part := {"func":"missile","image":"buble_4.png","vt_draw":true,"next":["sp_omochi_joi"],
		"w":64,"h":64,"resize_w":64,"resize_h":64,"resize_interval":3,"time":10,"damage":-2}
	var checks := [
		[ref, {}, true],
		["unrelated#sp_omochi", {}, false],
		[ref, {"vt_omochi_draw_size": false}, false],
		[ref, {"vt_omochi_draw_size": "yes"}, false],
		[ref, {"vt_draw": "true"}, false],
		[ref, {"next": ["other"]}, false],
		[ref, {"resize_interval": 4}, false],
		[ref, {"resize_w_start": 2}, false]]
	var pass_count := 0
	var total := 0
	for item: Array in checks:
		var data := part.merged(item[1],true)
		var after := Classic._imported_omochi_dimensions(item[0],data)
		pass_count += int(Looks.style(after).omochi_draw_size == item[2] and Classic.native_part(data,{}) == Classic.native_part(after,{}))
		total += 1
	for age in range(10):
		var old := 64.0 if age == 0 else 128.0+64.0*((age-1)/3)
		var wanted := 64.0+64.0*(age/3)
		pass_count += int(Looks.omochi_dimensions(Vector2(old,old),age)==Vector2(wanted,wanted))
		total += 1
	pass_count += int(Looks.omochi_dimensions(Vector2(123,128),1)==Vector2(123,128))
	total += 1
	print("OMOCHI_SCOPE ",pass_count,"/",total)
	quit(0 if pass_count==total else 2)
