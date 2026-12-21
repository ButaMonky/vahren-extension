# 物に付けたぼかし・光のフィルタ効果（AviUtl2）を、再生用と編集下見の Canvas の両方で実際の画素から確かめる。
# ぼかし・境界ぼかし・方向ブラー・放射ブラー・レンズブラー・拡散光・発光・グロー・閃光・ライト。
# ぼかし方の細かい重みは推定なので、広がる・広がらない・明るくなるといった向きを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

# 100×100 の橙の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640、中心 (960, 590)。
const BASE := Color(0.8, 0.4, 0.2)
const CENTER := Vector2(960, 590)
const FAR := Vector2(1300, 900)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://object-filters-blur-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(BASE)
	image.save_png(folder.path_join("base.png"))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show(_shot([]))
		background = (await _read([FAR]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(effects: Array, properties := {}) -> Dictionary:
	var props := {"x": 960.0, "y": 590.0, "scale": 1.0}
	props.merge(properties, true)
	var track := {"id": "picture", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": folder.path_join("base.png"), "properties": props}
	if not effects.is_empty():
		track.attached_effects = effects
	return {"duration": 2.0, "tracks": [track]}


func _look(effect: Dictionary, points: Array, properties := {}) -> Array:
	_show(_shot([effect], properties))
	return await _read(points)


func _lit(c: Color) -> float:
	return c.r + c.g + c.b


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _cases(label: String) -> void:
	var got: Array
	# ぼかし：中は変わらず、外へ広がる。サイズ固定なら外へ出ない。縦横比100で縦には広がらない。
	got = await _look(_effect("ぼかし", {"filter_11_01": 20.0}), [CENTER, Vector2(1009, 590), Vector2(1015, 590), Vector2(1040, 590)])
	_check(_near(got[0], BASE) and not _empty(got[2]) and _empty(got[3]) and _lit(got[1]) < _lit(BASE) - 0.2,
		"%s ぼかしが広がる %s %s %s" % [label, got[1].to_html(false), got[2].to_html(false), got[3].to_html(false)])
	got = await _look(_effect("ぼかし", {"filter_11_01": 20.0}, {"サイズ固定": true}), [CENTER, Vector2(1015, 590), Vector2(1009, 590)])
	# 本体はサイズ固定のとき外を読まず端の画素を使うので、縁の内側も薄くならない。
	_check(_near(got[0], BASE) and _empty(got[1]) and _near(got[2], BASE, 4), "%s ぼかしのサイズ固定 %s" % [label, got[2].to_html(false)])
	got = await _look(_effect("ぼかし", {"filter_11_01": 20.0, "filter_11_02": 100.0}), [Vector2(960, 644), Vector2(1015, 590)])
	_check(_empty(got[0]) and not _empty(got[1]), "%s ぼかしの縦横比 %s" % [label, got[0].to_html(false)])
	var plain: Array = await _look(_effect("ぼかし", {"filter_11_01": 20.0}), [Vector2(1012, 590)])
	got = await _look(_effect("ぼかし", {"filter_11_01": 20.0, "filter_11_03": 60.0}), [Vector2(1012, 590)])
	_check(_lit(got[0]) > _lit(plain[0]) + 0.03, "%s ぼかしの光の強さ %s→%s" % [label, plain[0].to_html(false), got[0].to_html(false)])
	got = await _look(_effect("ぼかし", {"filter_11_01": 10.0}), [Vector2(1075, 540)], {"scale": 2.0, "y": 540.0})
	_check(not _empty(got[0]), "%s ぼかしは物の拡大に合わせて広がる" % label)
	# 境界ぼかし：外枠から内側へ薄くなる。透明度の境界でも縁が薄くなる。どちらも外へは広がらない。
	got = await _look(_effect("境界ぼかし", {"effect_16_01": 20.0}), [CENTER, Vector2(912, 590), Vector2(920, 590), Vector2(905, 590)])
	_check(_near(got[0], BASE) and _lit(got[1]) < _lit(BASE) * 0.3 and absf(_lit(got[2]) - _lit(BASE) * 0.5) < 0.2 and _empty(got[3]),
		"%s 境界ぼかし（外枠） %s %s" % [label, got[1].to_html(false), got[2].to_html(false)])
	got = await _look(_effect("境界ぼかし", {"effect_16_01": 20.0}, {"透明度の境界をぼかす": true}), [CENTER, Vector2(911, 590), Vector2(905, 590)])
	_check(_near(got[0], BASE) and _lit(got[1]) < _lit(BASE) * 0.5 and _empty(got[2]),
		"%s 境界ぼかし（透明度） %s" % [label, got[1].to_html(false)])
	# 方向ブラー：角度90で横に広がり、縦には広がらない。片方向のみなら片側だけ。境界色なら外も物の色。
	got = await _look(_effect("方向ブラー", {"filter_14_01": 20.0, "filter_14_02": 90.0}), [Vector2(1015, 590), Vector2(905, 590), Vector2(960, 535)])
	_check(not _empty(got[0]) and not _empty(got[1]) and _empty(got[2]), "%s 方向ブラー" % label)
	got = await _look(_effect("方向ブラー", {"filter_14_01": 20.0, "filter_14_02": 90.0}, {"片方向のみ": true}), [Vector2(1015, 590), Vector2(905, 590)])
	# 本体と同じく、片方向のみは角度の向き（90 なら右）へだけ伸びる。
	_check(not _empty(got[0]) and _empty(got[1]), "%s 方向ブラーの片方向のみ" % label)
	# 境界色はサイズ固定のときに働く（本体と同じ）。
	got = await _look(_effect("方向ブラー", {"filter_14_01": 20.0, "filter_14_02": 90.0}, {"画像の領域外を境界色とする": true, "サイズ固定": true}),
		[Vector2(1008, 590)])
	_check(_near(got[0], BASE), "%s 方向ブラーの境界色 %s" % [label, got[0].to_html(false)])
	# 放射ブラー：中心へ向かって伸びる。中心は変わらない。
	got = await _look(_effect("放射ブラー", {"filter_13_01": 50.0}), [CENTER, Vector2(1030, 590)])
	_check(_near(got[0], BASE) and not _empty(got[1]), "%s 放射ブラー" % label)
	# レンズブラー：範囲の内だけ広がる。
	got = await _look(_effect("レンズブラー", {"filter_12_01": 20.0}), [CENTER, Vector2(1015, 590), Vector2(1040, 590)])
	_check(_near(got[0], BASE) and not _empty(got[1]) and _empty(got[2]), "%s レンズブラー" % label)
	# 形状「背景」は円を外から囲む正方形なので、斜めの外まで届く（円では届かない）。
	var corner := [Vector2(1022, 528)]
	var round_blur: Array = await _look(_effect("レンズブラー", {"filter_12_01": 20.0}), corner)
	got = await _look(_effect("レンズブラー", {"filter_12_01": 20.0}, {"形状": "背景"}), corner)
	_check(_lit(got[0]) > _lit(round_blur[0]) + 0.02, "%s レンズブラーの形状「背景」 %s→%s" % [label, round_blur[0].to_html(false), got[0].to_html(false)])
	# 拡散光：中が明るくなり、外へ少し広がる。
	got = await _look(_effect("拡散光", {"filter_19_01": 50.0}), [CENTER, Vector2(1015, 590)])
	_check(_lit(got[0]) > _lit(BASE) + 0.1 and not _empty(got[1]), "%s 拡散光 %s" % [label, got[0].to_html(false)])
	# 発光：しきい値を超えた所が光る。しきい値100なら何も起きない。
	got = await _look(_effect("発光", {"filter_17_02": 50.0, "filter_17_03": 0.0}), [CENTER, Vector2(1030, 590)])
	_check(_lit(got[0]) > _lit(BASE) + 0.1 and not _empty(got[1]), "%s 発光" % label)
	got = await _look(_effect("発光", {"filter_17_02": 50.0, "filter_17_03": 100.0}), [CENTER, Vector2(1030, 590)])
	_check(_near(got[0], BASE) and _empty(got[1]), "%s 発光のしきい値" % label)
	# 拡散速度を上げると、外側の光が遠くまで伸びる。
	var near_glow: Array = await _look(_effect("発光", {"filter_17_02": 30.0, "filter_17_03": 0.0}), [Vector2(1060, 590)])
	got = await _look(_effect("発光", {"filter_17_02": 30.0, "filter_17_03": 0.0, "filter_17_04": 40.0}), [Vector2(1060, 590)])
	_check(_lit(got[0]) > _lit(near_glow[0]) + 0.02, "%s 発光の拡散速度 %s→%s" % [label, near_glow[0].to_html(false), got[0].to_html(false)])
	got = await _look(_effect("発光", {"filter_17_02": 50.0, "filter_17_03": 0.0}, {"光色": "0000ff"}), [Vector2(1030, 590)])
	_check(got[0].b > got[0].r, "%s 発光の光色 %s" % [label, got[0].to_html(false)])
	# グロー：ラインを角度90で横に伸ばすと、横には届くが縦には届かない。
	got = await _look(_effect("グロー", {"filter_16_02": 100.0, "filter_16_03": 90.0, "filter_16_04": 0.0}, {"形状": "ライン"}),
		[Vector2(1040, 590), Vector2(960, 670), CENTER])
	_check(not _empty(got[0]) and _empty(got[1]) and _lit(got[2]) > _lit(BASE), "%s グロー %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("グロー", {"filter_16_02": 100.0, "filter_16_03": 90.0, "filter_16_04": 0.0}, {"形状": "ライン", "光成分のみ": true}),
		[Vector2(1040, 590)])
	_check(not _empty(got[0]), "%s グローの光成分のみ" % label)
	# 閃光：中心から外へ光が伸びる。後方に合成なら物の色は変わらない。
	got = await _look(_effect("閃光"), [Vector2(1060, 590), CENTER])
	_check(not _empty(got[0]) and _lit(got[1]) > _lit(BASE), "%s 閃光 %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("閃光", {}, {"合成モード": "後方に合成"}), [Vector2(1060, 590), CENTER])
	_check(not _empty(got[0]) and _near(got[1], BASE), "%s 閃光の後方に合成" % label)
	# ライト：逆光でなければ中ほど明るく、逆光なら縁ほど明るい。
	got = await _look(_effect("ライト"), [CENTER, Vector2(911, 590)])
	_check(_lit(got[0]) > _lit(BASE) + 0.1 and _lit(got[0]) > _lit(got[1]), "%s ライト %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("ライト", {}, {"逆光": true}), [CENTER, Vector2(911, 590)])
	_check(_lit(got[1]) > _lit(got[0]) + 0.1, "%s ライトの逆光 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])


func _show(shot: Dictionary) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
