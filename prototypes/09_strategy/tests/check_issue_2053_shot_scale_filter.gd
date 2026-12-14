# #2053 大きく広げた弾の絵の拡大のしかたの試験。
#   classic_shot_smooth_from 倍以上に広げた弾だけ、classic_shot_scale_filter のしかた（smooth・pixel）で描く。
# 使い方：godot --headless --path . --script res://tests/check_issue_2053_shot_scale_filter.gd
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(image)
	Looks.configure({})
	_check(Looks.scale_filter == "smooth" and is_equal_approx(Looks.smooth_from, 2.0), "書いていなければ滑らかに・2倍から")
	_check(Looks.scaled_texture(tex, 1.5) == tex, "2倍未満はもとの絵（ドットのまま）")
	var smooth := Looks.scaled_texture(tex, 40.0)
	_check(smooth is CanvasTexture and (smooth as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR
		and (smooth as CanvasTexture).diffuse_texture == tex, "大きく広げると滑らかに拡大する包み")
	_check(Looks.scaled_texture(tex, 3.0) == smooth, "同じ絵の包みは使い回す")
	Looks.configure({"classic_shot_scale_filter": "pixel"})
	var pixel := Looks.scaled_texture(tex, 40.0)
	_check(pixel is CanvasTexture and (pixel as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "pixel は補わない")
	Looks.configure({"classic_shot_scale_filter": "なにか", "classic_shot_smooth_from": -3})
	_check(Looks.scale_filter == "smooth" and is_equal_approx(Looks.smooth_from, 2.0), "知らない名前・おかしな数は既定に戻す")
	Looks.configure({"classic_shot_smooth_from": 10})
	_check(Looks.scaled_texture(tex, 5.0) == tex and Looks.scaled_texture(tex, 10.0) is CanvasTexture, "しきい値を変えられる")
	var rules: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	_check(rules is Dictionary and rules.get("classic_shot_scale_filter") == "smooth", "決まりのデータの既定は smooth")
	Looks.configure({})
	print("check_issue_2053_shot_scale_filter: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
