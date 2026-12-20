# #2053 大きく広げた弾の絵の拡大のしかたの試験。
#   classic_shot_smooth_from 倍を超えて広げた弾だけ、classic_shot_scale_filter のしかた（smooth・pixel）で描く。
# 使い方：godot --headless --path . --script res://tests/check_issue_2053_shot_scale_filter.gd
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(image)
	Looks.configure({})
	_check(Looks.scale_filter == "smooth" and is_equal_approx(Looks.smooth_from, 1.0), "書いていなければ滑らかに・1倍を超えたら（#2522）")
	_check(Looks.scaled_texture(tex, 1.0) == tex and Looks.scaled_texture(tex, 0.5) == tex, "等倍・縮小はもとの絵（ドットのまま）")
	var smooth15 := Looks.scaled_texture(tex, 1.5)
	_check(smooth15 is CanvasTexture and (smooth15 as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "1.5倍は線形補間（#2522）")
	var smooth := Looks.scaled_texture(tex, 40.0)
	_check(smooth is CanvasTexture and (smooth as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR
		and (smooth as CanvasTexture).diffuse_texture == tex, "大きく広げると滑らかに拡大する包み")
	_check(Looks.scaled_texture(tex, 3.0) == smooth, "同じ絵の包みは使い回す")
	Looks.configure({"classic_shot_scale_filter": "pixel"})
	var pixel := Looks.scaled_texture(tex, 40.0)
	_check(pixel is CanvasTexture and (pixel as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "pixel は補わない")
	Looks.configure({"classic_shot_scale_filter": "なにか", "classic_shot_smooth_from": -3})
	_check(Looks.scale_filter == "smooth" and is_equal_approx(Looks.smooth_from, 1.0), "知らない名前・おかしな数は既定に戻す")
	Looks.configure({"classic_shot_smooth_from": 10})
	_check(Looks.scaled_texture(tex, 5.0) == tex and Looks.scaled_texture(tex, 10.0) == tex and Looks.scaled_texture(tex, 10.5) is CanvasTexture, "しきい値を変えられる")
	Looks.configure({"classic_shot_smooth_from": 2.0})
	_check(Looks.scaled_texture(tex, 1.5) == tex, "classic_shot_smooth_from=2.0 なら1.5倍は元の絵（従来どおり）")
	# 1コマの切り出し（#2522）：横3コマの絵を1.5倍で描くとき、1コマ分の線形の絵になる。
	Looks.configure({})
	var atlas := ImageTexture.create_from_image(Image.create(96, 32, false, Image.FORMAT_RGBA8))
	var cell := Looks.linear_frame_texture(atlas, Rect2(32, 0, 32, 32), 1.5)
	_check(cell != null and cell.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR and cell.get_size() == Vector2(32, 32), "コマの切り出しは1コマ分の大きさ・線形")
	_check(Looks.linear_frame_texture(atlas, Rect2(32, 0, 32, 32), 1.5) == cell, "切り出しは使い回す")
	_check(Looks.linear_frame_texture(atlas, Rect2(32, 0, 32, 32), 1.0) == null, "等倍は切り出さない")
	_check(Looks.linear_frame_texture(atlas, Rect2(0, 0, 96, 32), 1.5) == null, "1枚絵は切り出さない")
	Looks.configure({"classic_shot_scale_filter": "pixel"})
	_check(Looks.linear_frame_texture(atlas, Rect2(32, 0, 32, 32), 1.5) == null, "pixel は切り出さない")
	Looks.configure({})
	var rules: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	_check(rules is Dictionary and rules.get("classic_shot_scale_filter") == "smooth", "決まりのデータの既定は smooth")
	_check(rules is Dictionary and is_equal_approx(float(rules.get("classic_shot_smooth_from", 0.0)), 1.0), "決まりのデータの smooth_from は 1.0")
	Looks.configure({})
	print("check_issue_2053_shot_scale_filter: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
