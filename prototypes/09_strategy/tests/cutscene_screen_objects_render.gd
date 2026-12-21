# 置いても何も描かれなかった6種（走査線・周辺ボケ光量・部分フィルタ・直前オブジェクト・オーディオバッファ・グループ制御(音声)）を確かめる。
# 採時（cutscene_sample.gd）の値と、再生用と編集下見の Canvas の両方の実際の画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScreenEffects := preload("res://scripts/strategy/cutscene_screen_effects.gd")
const ObjectControl := preload("res://scripts/strategy/cutscene_object_control.gd")

# 100×100 の4色の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640。
const RED := Color(0.8, 0.2, 0.2)
const GREEN := Color(0.2, 0.8, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const WHITE := Color(0.9, 0.9, 0.9)
const TL := Vector2(935, 565)
const TR := Vector2(985, 565)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://screen-objects-render-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 50), RED)
	image.fill_rect(Rect2i(50, 0, 50, 50), GREEN)
	image.fill_rect(Rect2i(0, 50, 50, 50), BLUE)
	image.fill_rect(Rect2i(50, 50, 50, 50), WHITE)
	image.save_png(folder.path_join("quarters.png"))
	var screen := Image.create_empty(1920, 1080, false, Image.FORMAT_RGBA8)
	screen.fill(Color.WHITE)
	screen.save_png(folder.path_join("white.png"))
	_samples()
	_sounds()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _picture(id := "picture", layer := 1, x := 960.0) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": 0.0, "end": 2.0,
		"source": folder.path_join("quarters.png"), "properties": {"x": x, "y": 590.0, "scale": 1.0}}


# 画面全体の白い絵（1920×1080。絵の中央を x=960, y=539 に置き、下の辺が画面の下の真ん中）。
func _white(layer := 1) -> Dictionary:
	return {"id": "white", "kind": "portrait", "layer": layer, "start": 0.0, "end": 2.0,
		"source": folder.path_join("white.png"), "properties": {"x": 960.0, "y": 539.0, "scale": 1.0}}


# 描画元の物（編集画面で置いたときと同じ形）。
func _source(type: String, layer: int, properties := {}, effects: Array = []) -> Dictionary:
	var track := {"id": type, "kind": Cuts.FRAME_CLIP, "layer": layer, "start": 0.0, "end": 2.0,
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "frame_source": {"type": type}}
	if ScreenEffects.PROPS.has(type):
		ScreenEffects.initialize(track)
	track.properties.merge(properties, true)
	if not effects.is_empty():
		track.attached_effects = effects
	return track


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(tracks: Array) -> Dictionary:
	var sorted := tracks.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return {"duration": 2.0, "layer_order": "free", "tracks": sorted}


func _sample(shot: Dictionary, at := 0.5) -> Dictionary:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	return Cuts.sample(shot, at, false)


func _names(items: Array) -> Array:
	var names := []
	for item: Dictionary in items:
		names.append(item.filter_name)
	return names


func _samples() -> void:
	# 部分フィルタ：上の段をまとめた子画面に、付けた効果と範囲の段を掛ける。下の段の物には掛からない。
	var partial := _source(ScreenEffects.PARTIAL, 2, {}, [_effect("単色化")])
	var result := _sample(_shot([_picture(), partial, _picture("lower", 3, 600.0)]))
	_check(result.compositions.size() == 1 and result.compositions[0].id == ScreenEffects.PARTIAL, "部分フィルタで上の段をまとめる")
	var entry: Dictionary = result.compositions[0] if not result.compositions.is_empty() else {}
	_check(_names(entry.get("filters", [])) == ["単色化", Cuts.FilterChain.PARTIAL_TITLE], "部分フィルタの段：%s" % [_names(entry.get("filters", []))])
	_check(result.portraits.size() == 1 and result.portraits[0].id == "lower", "下の段の物は外で描く")
	# 付けた効果が無ければ何もしない（子画面に効果なし）。
	result = _sample(_shot([_picture(), _source(ScreenEffects.PARTIAL, 2)]))
	_check(not result.compositions.is_empty() and result.compositions[0].get("filters", [1]).is_empty(), "効果の無い部分フィルタは絵を変えない")
	# 周辺ボケ光量：ぼかし・色調補正・丸く抜いて重ねる段。
	result = _sample(_shot([_picture(), _source(ScreenEffects.EDGE, 2)]))
	entry = result.compositions[0] if not result.compositions.is_empty() else {}
	_check(_names(entry.get("filters", [])) == ["ぼかし", "色調補正", Cuts.FilterChain.PARTIAL_TITLE], "周辺ボケ光量の段：%s" % [_names(entry.get("filters", []))])
	var last: Dictionary = entry.get("filters", [{}]).back() if not entry.get("filters", []).is_empty() else {}
	var part: Dictionary = last.get("partial", {})
	_check(part.get("invert") == true and part.get("over") == true and is_equal_approx(float(part.get("size", 0.0)), 1500.0),
		"周辺ボケ光量は中央を丸く抜いて重ねる：%s" % [part])
	# 色ずれ量があれば色ずれを先に掛ける。光量 100 なら明るさを変えない。
	result = _sample(_shot([_picture(), _source(ScreenEffects.EDGE, 2, {"edge_shift": 50.0, "edge_light": 100.0})]))
	entry = result.compositions[0] if not result.compositions.is_empty() else {}
	_check(_names(entry.get("filters", [])) == ["色ずれ", "ぼかし", Cuts.FilterChain.PARTIAL_TITLE], "色ずれ量と光量100：%s" % [_names(entry.get("filters", []))])
	# 走査線：画面の大きさの横線の絵を物として置く。X・Y の 0 は画面の中央。
	result = _sample(_shot([_picture(), _source(ScreenEffects.SCAN, 2)]))
	var scan: Dictionary = {}
	for frame: Dictionary in result.portraits:
		if frame.id == ScreenEffects.SCAN:
			scan = frame
	_check(scan.get("figure", {}).has("stripes"), "走査線は横線の絵を描く")
	_check(is_equal_approx(float(scan.get("pose", {}).get("x", 0.0)), 960.0) and is_equal_approx(float(scan.get("pose", {}).get("y", 0.0)), 540.0),
		"走査線の位置は画面の中央")
	# 直前オブジェクト：すぐ上の段の物だけを子画面にして、自分の位置で置く。元の物も残る。
	result = _sample(_shot([_picture(), _source(Cuts.PREVIOUS_OBJECT, 2, {"x": 560.0})]))
	_check(result.portraits.size() == 1 and result.portraits[0].id == "picture", "元の物はそのまま描く")
	entry = {}
	for item: Dictionary in result.compositions:
		if item.id == Cuts.PREVIOUS_OBJECT:
			entry = item
	var inner_ids := []
	for track: Dictionary in entry.get("shot", {"tracks": []}).tracks:
		inner_ids.append(track.id)
	_check(inner_ids == ["picture"], "直前オブジェクトの子画面は直前の物だけ：%s" % [inner_ids])
	_check(entry.get("placement", Transform2D.IDENTITY).origin.is_equal_approx(Vector2(-400.0, 0.0)), "直前オブジェクトは自分の位置で置く")
	_check(entry.get("silent", false), "直前オブジェクトは元の物の音を重ねない")
	# 直前の物が無ければ何も描かない。
	result = _sample(_shot([_source(Cuts.PREVIOUS_OBJECT, 2)]))
	_check(result.compositions.is_empty(), "直前の物が無ければ描かない")


func _audio(id: String, layer: int, volume := 1.0, pan := 0.0) -> Dictionary:
	return {"id": id, "kind": "audio", "layer": layer, "start": 0.0, "end": 2.0, "source": "res://missing.ogg",
		"properties": {"volume": volume, "pan": pan}}


func _heard(result: Dictionary) -> Dictionary:
	var found := {}
	for sound: Dictionary in result.audio:
		found[sound.id] = [float(sound.pose.volume), float(sound.pose.pan)]
	return found


func _sounds() -> void:
	# グループ制御(音声)：下の段の対象レイヤー数の音に、音量（%）と左右を重ねる。範囲の外には掛からない。
	var group := {"id": "group", "kind": ObjectControl.AUDIO_GROUP, "layer": 1, "start": 0.0, "end": 2.0,
		"properties": {"volume": 50.0, "pan": 20.0, "layers": 1.0}}
	var heard := _heard(_sample(_shot([group, _audio("near", 2, 0.8, 10.0), _audio("far", 3)])))
	_check(heard.get("near") == [0.4, 30.0], "グループ制御(音声)が範囲の音に掛かる：%s" % [heard.get("near")])
	_check(heard.get("far") == [1.0, 0.0], "範囲の外の音には掛からない：%s" % [heard.get("far")])
	# 付けた音声フィルタ効果（音量調整）も掛かる。
	group.attached_effects = [_audio_effect("音量調整", {"filter_47_01": 50.0})]
	group.properties.layers = 0.0
	heard = _heard(_sample(_shot([group, _audio("near", 2), _audio("far", 3)])))
	_check(heard.get("near") == [0.25, 20.0] and heard.get("far") == [0.25, 20.0], "付けた音声フィルタ効果も掛かる：%s" % [heard])
	# オーディオバッファ（クリア）：上の段の音に自分の音量を掛ける。下の段の音には掛からない。
	var buffer := {"id": "buffer", "kind": "audio", "layer": 2, "start": 0.0, "end": 2.0, "source": "",
		"clear_audio_buffer": true, "properties": {"volume": 0.5, "pan": -10.0}}
	heard = _heard(_sample(_shot([_audio("upper", 1), buffer, _audio("lower", 3)])))
	_check(heard.size() == 2 and heard.get("upper") == [0.5, -10.0] and heard.get("lower") == [1.0, 0.0],
		"クリアするオーディオバッファは上の段の音を替える：%s" % [heard])
	# クリアしない：上の段の音はそのまま、読んだ音を重ねる。
	buffer.clear_audio_buffer = false
	heard = _heard(_sample(_shot([_audio("upper", 1), buffer, _audio("lower", 3)])))
	_check(heard.size() == 3 and heard.get("upper") == [1.0, 0.0] and heard.get("buffer>upper") == [0.5, -10.0],
		"クリアしないオーディオバッファは読んだ音を重ねる：%s" % [heard])


func _audio_effect(title: String, properties := {}) -> Dictionary:
	var item := {"kind": Filters.AUDIO_EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	return item


func _pixels(label: String) -> void:
	# 走査線：濃さ 100・ライン幅 4・黒。中央から下へ 2〜6 画素目、上へ -6〜-2 画素目が線。
	_show(_shot([_white(), _source(ScreenEffects.SCAN, 2, {"scan_density": 100.0, "scan_width": 4.0})]))
	var got: Array = await _read([Vector2(960, 543), Vector2(960, 548), Vector2(960, 535), Vector2(960, 540)])
	_check(_near(got[0], Color.BLACK) and _near(got[2], Color.BLACK), "%s：走査線の線は黒 %s %s" % [label, got[0], got[2]])
	_check(_near(got[1], Color.WHITE) and _near(got[3], Color.WHITE), "%s：線の間は元の絵 %s %s" % [label, got[1], got[3]])
	# 周辺ボケ光量：光量 0 なら、端は暗く、真ん中は元のまま。
	_show(_shot([_white(), _source(ScreenEffects.EDGE, 2, {"edge_light": 0.0})]))
	got = await _read([Vector2(20, 20), Vector2(960, 540)])
	_check(got[0].v < 0.25, "%s：周辺ボケ光量で端が暗い %s" % [label, got[0]])
	_check(_near(got[1], Color.WHITE), "%s：周辺ボケ光量の真ん中は元のまま %s" % [label, got[1]])
	# 部分フィルタ：左上の四分の一だけに四角のマスクで単色化（青）を掛ける。右上は元の色。
	var blue := _effect("単色化", {"filter_03_01": 100.0}, {"色": "0000ff", "輝度を保持する": false})
	var partial := _source(ScreenEffects.PARTIAL, 2, {"partial_x": -25.0, "partial_y": 25.0, "partial_size": 40.0}, [blue])
	partial.frame_source.mask = "四角形"
	_show(_shot([_picture(), partial]))
	got = await _read([TL, TR])
	_check(_near(got[0], Color(0, 0, 1)), "%s：部分フィルタのマスクの所に効果 %s" % [label, got[0]])
	_check(_near(got[1], GREEN), "%s：マスクの外は元の色 %s" % [label, got[1]])
	# 反転すると逆になる。
	partial.frame_source.invert = true
	_show(_shot([_picture(), partial]))
	got = await _read([TL, TR])
	_check(_near(got[0], RED) and _near(got[1], Color(0, 0, 1)), "%s：マスクの反転 %s %s" % [label, got[0], got[1]])
	# 直前オブジェクト：400 左に写しを描く。元の物も残る。
	_show(_shot([_picture(), _source(Cuts.PREVIOUS_OBJECT, 2, {"x": 560.0})]))
	got = await _read([TL, TL - Vector2(400, 0), TR - Vector2(400, 0)])
	_check(_near(got[0], RED), "%s：元の物は残る %s" % [label, got[0]])
	_check(_near(got[1], RED) and _near(got[2], GREEN), "%s：直前オブジェクトの写し %s %s" % [label, got[1], got[2]])


func _show(shot: Dictionary, at := 0.5) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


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
