extends SceneTree
const ProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const Model := preload("res://scripts/unit_profile.gd")
const Pixels := "res://tests/fixture_2302_pixels.tres"
func _initialize() -> void:
	call_deferred("_run")

func _pixels(t: TextureRect) -> Array[String]:
	var a: Array[String] = []
	for xy in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i.ONE]:
		a.append(t.texture.get_image().get_pixelv(xy).to_html())
	return a

func _run() -> void:
	var panel := ProfilePanel.new()
	root.add_child(panel)
	var abs_path := ProjectSettings.globalize_path("user://check_2302_pixels_%d_%d.png" % [OS.get_process_id(), Time.get_ticks_usec()])
	var image: Image = load(Pixels).get_image()
	assert(image.save_png(abs_path) == OK)
	var rows: Array = [
		{"name":"原作", "icon":[Pixels,{"path":Pixels,"alpha":0,"original_black_key":true}]},
		{"name":"独自", "icon":[Pixels]},
		{"name":"半透明", "icon":[{"path":Pixels,"alpha":128,"original_black_key":true}]},
		{"name":"低8bitが0", "icon":[{"path":Pixels,"alpha":256,"original_black_key":true}]},
		{"name":"原作再利用", "icon":[{"path":Pixels,"original_black_key":true}]},
		{"name":"実ファイル", "icon":[abs_path,{"path":abs_path,"original_black_key":true}]},
		{"name":"欠落", "icon":[{"path":"res://tests/does_not_exist_2302.tres","original_black_key":true}]},
		{"name":"小数", "icon":[{"path":Pixels,"alpha":0.5,"original_black_key":true}]},
		{"name":"整数フラグ", "icon":[{"path":Pixels,"alpha":0,"original_black_key":1}]},
	]
	var grid := panel._skill_icons(rows)
	var back: TextureRect = grid.get_child(0).get_child(0)
	var top: TextureRect = grid.get_child(0).get_child(1)
	var custom: TextureRect = grid.get_child(1).get_child(0)
	var half: TextureRect = grid.get_child(2).get_child(0)
	var low: TextureRect = grid.get_child(3).get_child(0)
	var again: TextureRect = grid.get_child(4).get_child(0)
	var abs_normal: TextureRect = grid.get_child(5).get_child(0)
	var abs_keyed: TextureRect = grid.get_child(5).get_child(1)
	var src := ["000000ff","010203ff","ff0000ff","00000000"]
	var cut := ["00000000","010203ff","ff0000ff","00000000"]
	var results := {
		"resの黒だけ抜く": _pixels(top) == cut,
		"同じ絵でも原画を変更しない": _pixels(custom) == src and _pixels(back) == src,
		"キャッシュ分離": top.texture != custom.texture and top.texture == again.texture and back.texture == custom.texture,
		"alpha128と元絵は不変": half.self_modulate.a8 == 128 and half.texture == custom.texture and _pixels(half) == src,
		"入力256を整数0と混同しない": low.self_modulate.a8 == 0 and low.texture == custom.texture and _pixels(low) == src,
		"最前面と層の数は不変": grid.get_child(0).get_child_count() == 2 and top.get_index() == 1,
		"表示寸法は32": grid.get_child(0).custom_minimum_size == Vector2(32,32),
		"絶対パス素材も黒だけ抜きキャッシュを分離": _pixels(abs_normal) == src and _pixels(abs_keyed) == cut and abs_normal.texture != abs_keyed.texture,
		"欠落素材は名前札": grid.get_child(6) is Label,
		"非ゼロ小数は黒抜きしない": _pixels(grid.get_child(7).get_child(0)) == src,
		"真偽値以外は黒抜きしない": _pixels(grid.get_child(8).get_child(0)) == src,
		"プロファイルから印を維持": Model.skill_list({"profile":{"skills":["技"],"skill_icons":[rows[0].icon]}})[0].icon[1].original_black_key == true,
	}
	var passed := 0
	for k: String in results:
		print("2302 ", k, ": ",results[k])
		passed += int(results[k])
	print("2302 checks=",passed,"/",results.size())
	DirAccess.remove_absolute(abs_path)
	grid.free()
	panel.queue_free()
	quit(0 if passed==results.size() else 1)
