# #2302 #2296 同名の技、透過値、説明文が別の行と混ざらないことを合成画像で試す。
extends SceneTree

const Profile := preload("res://scripts/unit_profile.gd")
const ProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const SOURCE := "user://check_skill_icon_layers.png"
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _initialize() -> void:
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	_check(image.save_png(SOURCE) == OK, "試験画像を保存")
	var profile := {
		"skills": ["同名", "同名", "札だけ", "旧形式", "内部"],
		"skill_icons": [[SOURCE, {"path": "user://not_found_layer.png"}, {"path": SOURCE, "alpha": 128}],
			[{"path": SOURCE, "alpha": 1}, {"path": SOURCE, "alpha": 255}, {"path": SOURCE, "alpha": 256}],
			[], [SOURCE], [{"path": SOURCE, "alpha": 0}]],
		"skill_details": [{"id": "a", "func": "heal", "range": "50", "help": "$治す$味方", "hide_help": "on"},
			{"id": "b", "func": "missile", "mp": "10", "help": "二番", "hide_help": "ON"},
			{}, null, {"help": "未指定の説明"}]}
	var model := Profile.skill_list({"profile": profile})
	_check(Profile.skill_list({"profile": {"skills": [""], "skill_details": [{"id":"internal"}]}}).is_empty(),
		"無名で画像も説明もない内部の技は空のマスを作らない")
	var panel := ProfilePanel.new()
	var grid := panel._skill_icons(model)
	_check(grid.get_child_count() == 5, "同名でも行を残す")
	var a := grid.get_child(0) as Control
	var b := grid.get_child(1) as Control
	_check(a.get_child_count() == 2 and b.get_child_count() == 3, "欠落した中間画像だけを飛ばす")
	_check(a.get_child(0).texture == b.get_child(0).texture, "同じ画像を再利用")
	_check(a.get_child(0).self_modulate.a == 1.0 and a.get_child(1).self_modulate.a8 == 128, "旧形式と128")
	_check(b.get_child(0).self_modulate.a8 == 1 and b.get_child(1).self_modulate.a8 == 255, "1と255")
	_check(b.get_child(2).self_modulate.a8 == 0 and grid.get_child(4).get_child(0).self_modulate.a8 == 255, "256と0を区別")
	_check(a.tooltip_text == "同名\n治す\n味方", "短縮でも説明を残す")
	_check(b.tooltip_text == "同名\n消費MP 10\n二番", "大文字ONは短縮しない")
	_check(grid.get_child(2) is Label and grid.get_child(2).text == "札だけ", "画像なしの札")
	_check(grid.get_child(3).tooltip_text == "旧形式" and grid.get_child(4).tooltip_text == "内部", "技名のみ")
	_check(a.custom_minimum_size == Vector2(32,32), "プロフィールの表示寸法は維持")
	grid.free()
	panel.free()
	print("check_skill_icon_layers: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
