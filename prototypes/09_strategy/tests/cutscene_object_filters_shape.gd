# 物に付けた形や画素の並びを変えるフィルタ効果（AviUtl2）を、再生用と編集下見の Canvas の両方で実際の画素から確かめる。
# 反転・クリッピング・斜めクリッピング・扇クリッピング・モザイク・シャープ・ノイズ除去・エッジ抽出・色ずれ・凸エッジ・縁取り。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

# 100×100 の4色の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640、中心 (960, 590)。
const RED := Color(0.8, 0.2, 0.2)
const GREEN := Color(0.2, 0.8, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const WHITE := Color(0.9, 0.9, 0.9)
const TL := Vector2(935, 565)
const TR := Vector2(985, 565)
const BL := Vector2(935, 615)
const BR := Vector2(985, 615)
const FAR := Vector2(1300, 900)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK
var picture := "quarters.png"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://object-filters-shape-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 50), RED)
	image.fill_rect(Rect2i(50, 0, 50, 50), GREEN)
	image.fill_rect(Rect2i(0, 50, 50, 50), BLUE)
	image.fill_rect(Rect2i(50, 50, 50, 50), WHITE)
	image.save_png(folder.path_join("quarters.png"))
	# ほとんど同じ灰色の縦縞（ノイズ除去用）。
	var fine := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	for x in 100:
		fine.fill_rect(Rect2i(x, 0, 1, 100), Color(0.5, 0.5, 0.5) if x % 2 == 0 else Color(0.56, 0.56, 0.56))
	fine.save_png(folder.path_join("fine.png"))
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
		"source": folder.path_join(picture), "properties": props}
	if not effects.is_empty():
		track.attached_effects = effects
	return {"duration": 2.0, "tracks": [track]}


func _look(effect: Variant, points: Array, properties := {}) -> Array:
	_show(_shot(effect if effect is Array else [effect], properties))
	return await _read(points)


func _lit(c: Color) -> float:
	return c.r + c.g + c.b


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _same(a: Color, b: Color) -> bool:
	return _near(a, b)


func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


func _cases(label: String) -> void:
	var got: Array
	picture = "quarters.png"
	got = await _look(_effect("反転", {}, {"左右反転": true}), [TL, BR])
	_check(_same(got[0], GREEN) and _same(got[1], BLUE), "%s 左右反転 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("反転", {}, {"上下反転": true}), [TL, BR])
	_check(_same(got[0], BLUE) and _same(got[1], GREEN), "%s 上下反転" % label)
	got = await _look(_effect("反転", {}, {"輝度反転": true}), [TL])
	_check(absf(_luma(got[0]) - (1.0 - _luma(RED))) < 0.03 and got[0].r > got[0].g, "%s 輝度反転 %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("反転", {}, {"色相反転": true}), [TL])
	_check(got[0].g > got[0].r and got[0].b > got[0].r and absf(_luma(got[0]) - _luma(RED)) < 0.03,
		"%s 色相反転 %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("反転", {}, {"透明度反転": true}), [TL, FAR])
	_check(_empty(got[0]), "%s 透明度反転" % label)
	# クリッピング：上を30削る。中心の位置を変更しなければ残りはその場に、すれば上へ15動く。
	got = await _look(_effect("クリッピング", {"filter_07_01": 30.0}), [Vector2(935, 555), Vector2(935, 580), Vector2(985, 635)])
	_check(_empty(got[0]) and _same(got[1], RED) and _same(got[2], WHITE), "%s クリッピング（上）" % label)
	got = await _look(_effect("クリッピング", {"filter_07_01": 30.0}, {"中心の位置を変更": true}),
		[Vector2(935, 560), Vector2(985, 630), Vector2(985, 620)])
	_check(_same(got[0], RED) and _empty(got[1]) and _same(got[2], WHITE), "%s クリッピングの中心の位置を変更" % label)
	got = await _look(_effect("クリッピング", {"filter_07_03": 50.0, "filter_07_04": 10.0}), [TL, TR, Vector2(1005, 565)])
	_check(_empty(got[0]) and _same(got[1], GREEN) and _empty(got[2]), "%s クリッピング（左右）" % label)
	# 斜めクリッピング：角度0は線の下側、角度90は左側を消す（AviUtl2 の 雲・水面・扇型 の台本と同じ向き）。幅が正なら帯を消す。
	got = await _look(_effect("斜めクリッピング", {"filter_08_05": 0.0}), [TL, BL])
	_check(_same(got[0], RED) and _empty(got[1]), "%s 斜めクリッピング（角度0）" % label)
	got = await _look(_effect("斜めクリッピング", {"filter_08_04": 90.0, "filter_08_05": 0.0}), [TL, TR])
	_check(_empty(got[0]) and _same(got[1], GREEN), "%s 斜めクリッピング（角度90）" % label)
	got = await _look(_effect("斜めクリッピング", {"filter_08_05": 0.0, "filter_08_06": 20.0}), [Vector2(935, 585), TL, BL])
	_check(_empty(got[0]) and _same(got[1], RED) and _same(got[2], BLUE), "%s 斜めクリッピングの幅" % label)
	# 扇クリッピング：基準角0から範囲角90（右上）を消す。
	got = await _look(_effect("扇クリッピング", {"filter_09_06": 0.0}), [TR, TL, BR])
	_check(_empty(got[0]) and _same(got[1], RED) and _same(got[2], WHITE), "%s 扇クリッピング" % label)
	got = await _look(_effect("扇クリッピング", {"filter_09_06": 0.0}, {"基準角を中央にする": true}), [Vector2(960, 550), Vector2(915, 580)])
	_check(_empty(got[0]) and _same(got[1], RED), "%s 扇クリッピングの基準角を中央" % label)
	# モザイク：升目50なら4色はそのまま、升目100なら全体が平均の1色。
	got = await _look(_effect("モザイク", {"filter_31_01": 50.0}), [TL, BR])
	_check(_same(got[0], RED) and _same(got[1], WHITE), "%s モザイク（升目50）" % label)
	got = await _look(_effect("モザイク", {"filter_31_01": 100.0}), [TL, BR])
	var mean := (RED + GREEN + BLUE + WHITE) / 4.0
	_check(_near(got[0], mean, 6) and _near(got[1], mean, 6), "%s モザイク（升目100） %s" % [label, got[0].to_html(false)])
	# シャープ：赤と緑の境目の近くで、赤側の緑が元より減る。
	got = await _look(_effect("シャープ", {"filter_27_01": 100.0, "filter_27_02": 5.0}), [Vector2(957, 565), TL])
	_check(got[0].g < RED.g - 0.05 and _same(got[1], RED), "%s シャープ %s" % [label, got[0].to_html(false)])
	# エッジ抽出：平らな所は透明、色の境目だけが色で残る。
	got = await _look(_effect("エッジ抽出"), [TL, Vector2(960, 565)])
	_check(_empty(got[0]) and not _empty(got[1]), "%s エッジ抽出 %s" % [label, got[1].to_html(false)])
	# 色ずれ（赤緑A）：角度90で20ずらすと、赤は右へ、緑は左へ20動く。白の右端では緑が抜けて赤紫になり、
	# 物の右の外には赤だけがはみ出る。
	got = await _look(_effect("色ずれ", {"filter_20_01": 20.0, "filter_20_02": 90.0}), [Vector2(1005, 615), Vector2(1015, 615)])
	_check(got[0].g < 0.05 and got[0].r > 0.3 and got[0].b > 0.3 and got[1].r > got[1].g + 0.2 and got[1].r > got[1].b + 0.2,
		"%s 色ずれ %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 色ずれ（スペクトル）：赤い光ほど右へ、紫ほど左へ動く。物の右の外は赤、左の外は青寄りになる。
	got = await _look(_effect("色ずれ", {"filter_20_01": 20.0, "filter_20_02": 90.0}, {"色ずれの種類": "スペクトル"}),
		[Vector2(1015, 615), Vector2(905, 615)])
	_check(got[0].r > got[0].b + 0.1 and got[1].b > got[1].r + 0.05,
		"%s 色ずれ スペクトル %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 凸エッジ：光の来る上の縁は明るく、下の縁は暗い。
	got = await _look(_effect("凸エッジ", {"effect_26_01": 10.0, "effect_26_02": 1.0, "effect_26_03": 0.0}), [Vector2(935, 542), Vector2(935, 638), TL])
	_check(_luma(got[0]) > _luma(RED) + 0.1 and _luma(got[1]) < _luma(BLUE) - 0.05 and _same(got[2], RED),
		"%s 凸エッジ %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	# 縁取り：外側10の範囲が縁色になる。
	got = await _look(_effect("縁取り", {"effect_23_01": 10.0, "effect_23_02": 0.0}, {"縁色": "00ff00"}), [Vector2(1015, 590), Vector2(1025, 590), TL])
	_check(_near(got[0], Color.GREEN) and _empty(got[1]) and _same(got[2], RED), "%s 縁取り %s" % [label, got[0].to_html(false)])
	# 前の効果で変わった範囲に合わせる：左を50削ってから左右反転すると、残った右半分の中で入れ替わる。
	got = await _look([_effect("クリッピング", {"filter_07_03": 50.0}), _effect("反転", {}, {"左右反転": true})], [Vector2(965, 565), TL])
	_check(_same(got[0], GREEN) and _empty(got[1]), "%s クリッピングの後の反転" % label)
	# 縁取りで広がった範囲の中で反転する。
	got = await _look([_effect("縁取り", {"effect_23_01": 10.0, "effect_23_02": 0.0}, {"縁色": "00ff00"}),
		_effect("反転", {}, {"左右反転": true})], [Vector2(1015, 590), Vector2(905, 590)])
	_check(_near(got[0], Color.GREEN) and _near(got[1], Color.GREEN), "%s 縁取りの後の反転" % label)
	# ノイズ除去：差の小さい縦縞がならされる。
	picture = "fine.png"
	got = await _look(_effect("ノイズ除去", {"filter_28_01": 100.0, "filter_28_02": 2.0, "filter_28_03": 30.0}), [Vector2(960, 590), Vector2(961, 590)])
	_check(absf(got[0].r - got[1].r) < 0.02, "%s ノイズ除去 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("ノイズ除去", {"filter_28_01": 100.0, "filter_28_02": 2.0, "filter_28_03": 5.0}), [Vector2(960, 590), Vector2(961, 590)])
	_check(absf(got[0].r - got[1].r) > 0.04, "%s ノイズ除去のしきい値" % label)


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
