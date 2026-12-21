# 物に付けた、絵の画素の並びを動かすフィルタ効果（AviUtl2）を、再生用と編集下見の Canvas の両方で実際の画素から確かめる。
# ローテーション・リサイズ・画像ループ・ミラー・ラスター・波紋・極座標変換・枠線・簡易変形。時刻は 0.5 秒。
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
	folder = "user://object-filters-warp-%s" % Time.get_ticks_usec()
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
	# ローテーション：1 で時計回り、-1 で反時計回り、2 で半回転。
	got = await _look(_effect("ローテーション", {"filter_43_01": 1.0}), [TL, TR, BR, BL])
	_check(_same(got[0], BLUE) and _same(got[1], RED) and _same(got[2], GREEN) and _same(got[3], WHITE),
		"%s ローテーション（時計回り） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("ローテーション", {"filter_43_01": -1.0}), [TL, BR])
	_check(_same(got[0], GREEN) and _same(got[1], BLUE), "%s ローテーション（反時計回り）" % label)
	got = await _look(_effect("ローテーション", {"filter_43_01": 2.0}), [TL])
	_check(_same(got[0], WHITE), "%s ローテーション（半回転）" % label)
	# リサイズ：中心のまま大きさを変える。
	got = await _look(_effect("リサイズ", {"effect_35_01": 200.0}), [Vector2(900, 520), Vector2(1040, 680), Vector2(1050, 500)])
	_check(_same(got[0], RED) and _same(got[1], WHITE) and _same(got[2], GREEN), "%s リサイズ（拡大率200）" % label)
	got = await _look(_effect("リサイズ", {"effect_35_02": 50.0}), [Vector2(920, 565), Vector2(940, 565), Vector2(980, 565)])
	_check(_empty(got[0]) and _same(got[1], RED) and _same(got[2], GREEN), "%s リサイズ（横50）" % label)
	got = await _look(_effect("リサイズ", {"effect_35_02": 200.0, "effect_35_03": 100.0}, {"ピクセル数でサイズ指定": true}),
		[Vector2(870, 565), Vector2(1050, 565), Vector2(870, 530)])
	_check(_same(got[0], RED) and _same(got[1], GREEN) and _empty(got[2]), "%s リサイズ（画素数で指定）" % label)
	# 画像ループ：横2回で中心のまま幅200に並ぶ。オフセットで中身がずれる。
	got = await _look(_effect("画像ループ", {"effect_50_01": 2.0}), [Vector2(870, 565), Vector2(920, 565), Vector2(1050, 565), Vector2(1065, 565)])
	_check(_same(got[0], RED) and _same(got[1], GREEN) and _same(got[2], GREEN) and _empty(got[3]), "%s 画像ループ（横2回）" % label)
	got = await _look(_effect("画像ループ", {"effect_50_01": 2.0, "effect_50_03": 50.0}), [Vector2(870, 565)])
	_check(_same(got[0], GREEN), "%s 画像ループのオフセット" % label)
	# ミラー：下側に上下を返した写しが付く。元はその場に残る。
	got = await _look(_effect("ミラー"), [TL, Vector2(935, 650), Vector2(935, 730), Vector2(935, 745)])
	_check(_same(got[0], RED) and _same(got[1], BLUE) and _same(got[2], RED) and _empty(got[3]), "%s ミラー（下側）" % label)
	got = await _look(_effect("ミラー", {}, {"ミラーの方向": "上側", "中心の位置を変更": true}), [Vector2(935, 600), Vector2(935, 500), Vector2(935, 680)])
	_check(_same(got[0], RED) and _same(got[1], BLUE) and _same(got[2], BLUE), "%s ミラー（上側・中心の位置を変更）" % label)
	got = await _look(_effect("ミラー", {"effect_56_03": -20.0}, {"ミラーの方向": "右側"}), [Vector2(1065, 565), Vector2(1075, 565), Vector2(1000, 565)])
	_check(_same(got[0], RED) and _empty(got[1]) and _same(got[2], GREEN), "%s ミラー（右側・境目を削る）" % label)
	# 境目調整20：元と写しの間は 2×20 開く。
	got = await _look(_effect("ミラー", {"effect_56_03": 20.0}), [Vector2(935, 645), Vector2(935, 675), Vector2(935, 685)])
	_check(_empty(got[0]) and _empty(got[1]) and _same(got[2], BLUE), "%s ミラー（境目を開ける）" % label)
	got = await _look(_effect("ミラー", {"effect_56_02": 100.0}), [Vector2(935, 645), Vector2(935, 735)])
	_check(_lit(got[0]) > _lit(BLUE) * 0.85 and _lit(got[1]) < _lit(background) + 0.15, "%s ミラーの減衰 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("ミラー", {"effect_56_01": 50.0}), [Vector2(935, 650)])
	_check(_near(got[0], BLUE * 0.5 + background * 0.5, 6), "%s ミラーの透明度 %s" % [label, got[0].to_html(false)])
	# ラスター：行ごとに横へ波打つ。周期0なら時刻によらない。
	var raster := {"filter_23_01": 20.0, "filter_23_02": 100.0, "filter_23_04": 0.0}
	got = await _look(_effect("ラスター", raster), [Vector2(915, 565), Vector2(1025, 565), Vector2(1025, 615), Vector2(895, 615)])
	_check(_empty(got[0]) and _same(got[1], GREEN) and _empty(got[2]) and _same(got[3], BLUE), "%s ラスター" % label)
	got = await _look(_effect("ラスター", {"filter_23_01": 20.0, "filter_23_02": 100.0, "filter_23_04": 1.0}), [Vector2(895, 565)])
	_check(_same(got[0], RED), "%s ラスターの周期（0.5秒で半周）" % label)
	got = await _look(_effect("ラスター", raster, {"縦ラスター": true}), [Vector2(935, 535), Vector2(985, 535)])
	_check(_empty(got[0]) != _empty(got[1]), "%s 縦ラスター" % label)
	# 波紋：外へ広がる輪の波で絵がずれる。速度があれば、波はまだ届いていない所には無い。
	got = await _look(_effect("波紋", {"filter_22_04": 10.0, "filter_22_05": 40.0, "filter_22_06": 0.0}), [Vector2(962, 525)])
	_check(_same(got[0], GREEN), "%s 波紋 %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("波紋", {"filter_22_04": 10.0, "filter_22_05": 40.0, "filter_22_06": 100.0}), [Vector2(962, 525)])
	_check(_empty(got[0]), "%s 波紋（まだ届かない）" % label)
	# 極座標変換：絵の横が角度（上から時計回り）、縦が半径（上が外側）になる。
	got = await _look(_effect("極座標変換"), [Vector2(967, 583), Vector2(953, 583), Vector2(962, 545), Vector2(1005, 545)])
	_check(_same(got[0], BLUE) and _same(got[1], WHITE) and _same(got[2], RED) and _empty(got[3]),
		"%s 極座標変換 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("極座標変換", {"effect_33_03": 90.0}), [Vector2(967, 583)])
	_check(_same(got[0], WHITE), "%s 極座標変換の回転" % label)
	# 枠線：物の範囲の内側に幅10の枠。X で外へ広がる。丸みがあれば角は絵のまま。
	got = await _look(_effect("枠線"), [Vector2(912, 565), TL])
	_check(_same(got[0], Color.WHITE) and _same(got[1], RED), "%s 枠線" % label)
	got = await _look(_effect("枠線", {"effect_24_01": 20.0}), [Vector2(895, 590), TL])
	_check(_same(got[0], Color.WHITE) and _same(got[1], RED), "%s 枠線（X で広げる）" % label)
	got = await _look(_effect("枠線", {"effect_24_04": 30.0}, {"枠色": "00ff00"}), [Vector2(912, 542), Vector2(912, 590)])
	_check(_same(got[0], RED) and _same(got[1], Color(0, 1, 0)), "%s 枠線の丸みと色" % label)
	# 範囲は次の効果へ渡る：画像ループで広げた後の左右反転は、広げた範囲の中で返す。
	got = await _look([_effect("画像ループ", {"effect_50_01": 2.0}), _effect("反転", {}, {"左右反転": true})], [Vector2(870, 565)])
	_check(_same(got[0], GREEN), "%s 画像ループの後の反転" % label)
	got = await _look([_effect("ローテーション", {"filter_43_01": 1.0}), _effect("ミラー")], [Vector2(935, 650)])
	_check(_same(got[0], WHITE), "%s ローテーションの後のミラー" % label)
	# 簡易変形：座標（物の中心から、左上・右上・右下・左下）へ四隅を動かす。座標が無ければ形は変わらない。
	got = await _look(_effect("簡易変形"), [TL, BR])
	_check(_same(got[0], RED) and _same(got[1], WHITE), "%s 簡易変形（座標なし）" % label)
	got = await _look(_effect("簡易変形", {}, {"座標": "50,-50,150,-50,150,50,50,50"}), [TL, TL + Vector2(100, 0), BR + Vector2(100, 0)])
	_check(_empty(got[0]) and _same(got[1], RED) and _same(got[2], WHITE), "%s 簡易変形（右へ動かす）%s" % [label, got])
	got = await _look(_effect("簡易変形", {}, {"座標": "{50,-50,-50,-50,-50,50,50,50}"}), [TL, BR])
	_check(_same(got[0], GREEN) and _same(got[1], BLUE), "%s 簡易変形（左右を入れ替える）%s" % [label, got])
	got = await _look(_effect("簡易変形", {}, {"座標": "-25,-50,25,-50,50,50,-50,50"}), [Vector2(930, 545), Vector2(950, 545), BR])
	_check(_empty(got[0]) and _same(got[1], RED) and _same(got[2], WHITE), "%s 簡易変形（上を狭める）%s" % [label, got])
	got = await _look(_effect("簡易変形", {"effect_38_01": 50.0},
		{"座標": "50,-50,150,-50,150,50,50,50,-50,-50,50,-50,50,50,-50,50"}), [TL, TL + Vector2(50, 0)])
	_check(_empty(got[0]) and _same(got[1], RED), "%s 簡易変形（時間経過で始めと終わりの間）%s" % [label, got])
	got = await _look([_effect("簡易変形", {}, {"座標": "50,-50,150,-50,150,50,50,50"}), _effect("反転", {}, {"左右反転": true})],
		[TL + Vector2(100, 0)])
	_check(_same(got[0], GREEN), "%s 簡易変形の後の範囲で反転 %s" % [label, got])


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
