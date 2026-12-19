# スクリプト制御の obj.effect（フィルタ効果を掛ける）と obj.draw（物の写しを描く）を確かめる（#2443 の続き）。
# どの種類の物も同じ物の出力を通るので、画像でないメッセージ窓・テキストにも効くことを、実際の画素と出力の作りで見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")

const TOLERANCE := 3
# メッセージ窓：x 600〜1000、y 300〜500 の不透明な四角（中心 800, 400）。
const WINDOW := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_items()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


# obj.effect の1回分を帯のフィルタ効果に直す決まり（画面なし）。
func _items() -> void:
	var item := ScriptControl.effect_item(["ぼかし", "範囲", 30, "光の強さ", 20])
	_check(item.get("filter_name") == "ぼかし" and float(item.properties.filter_11_01) == 30.0
		and float(item.properties.filter_11_03) == 20.0, "obj.effect の項目名で値を入れる")
	item = ScriptControl.effect_item(["ぼかし", "範囲", 99999, "サイズ固定", 1])
	_check(float(item.properties.filter_11_01) == 1000.0 and item.filter_options["サイズ固定"] == true,
		"範囲の外は端に収め、チェックの項目は 1 で入る")
	item = ScriptControl.effect_item(["ぼかし", "知らない項目", 5])
	_check(float(item.properties.filter_11_01) == 5.0, "知らない項目は無視して既定値のまま")
	_check(ScriptControl.effect_item(["無い効果", "範囲", 5]).is_empty(), "無い効果の名前は使わない")
	_check(ScriptControl.effect_item([]).is_empty(), "名前を省いた obj.effect() は何もしない")
	# 採時：文の効果が物のフィルタ効果の並び（pose.object_effects）に入る。テキストでも同じ。
	var shot := {"duration": 2.0, "tracks": [_track("t", "text", {"text": "あ"}, "obj.effect('ぼかし', '範囲', 12)")]}
	var effects: Array = Cuts.sample(shot, 0.5, false).texts[0].pose.get("object_effects", [])
	_check(effects.any(func(e: Dictionary) -> bool: return e.get("filter_name") == "ぼかし" and float(e.properties.filter_11_01) == 12.0),
		"テキストのスクリプト制御が効果の並びに入る")


func _track(id: String, kind: String, properties: Dictionary, source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": id, "kind": kind, "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": [script]}


func _cases(label: String) -> void:
	# obj.effect：窓をぼかすと四角の外へ広がる。
	_show([_track("w", "message_window", WINDOW, "obj.effect('ぼかし', '範囲', 30)")])
	var got: Array = await _read([Vector2(800, 400), Vector2(1010, 400), Vector2(1060, 400)])
	_check(not _empty(got[0]) and not _empty(got[1]) and _empty(got[2]),
		"%s obj.effect で窓がぼける %s %s" % [label, got[1].to_html(false), got[2].to_html(false)])
	_check(canvas._portrait_outputs.get("w", {}).has("filters"), "%s obj.effect で窓が効果の並びを通る" % label)
	# obj.draw：元の位置には描かず、左右へずらした写しだけを描く。右の写しは不透明度 0.5。
	_show([_track("w", "message_window", WINDOW, "obj.draw(-300, 0)\nobj.draw(300, 0, 0, 1, 0.5)")])
	got = await _read([Vector2(800, 400), Vector2(500, 400), Vector2(1100, 400), Vector2(1250, 400)])
	var solid := Color("#e69933")
	_check(_empty(got[0]), "%s obj.draw を使うと元の位置には描かない %s" % [label, got[0].to_html(false)])
	_check(_near(got[1], solid), "%s obj.draw の左の写し %s" % [label, got[1].to_html(false)])
	_check(absf(got[2].r - (solid.r + background.r) * 0.5) < 0.04 and absf(got[3].r - got[2].r) < 0.02,
		"%s obj.draw の右の写しは半分の濃さ %s" % [label, got[2].to_html(false)])
	# obj.draw の拡大：zoom 0.5 の写しは横幅が半分（中心から 100 の所までしか届かない）。
	_show([_track("w", "message_window", WINDOW, "obj.draw(0, 0, 0, 0.5)")])
	got = await _read([Vector2(800, 400), Vector2(880, 400), Vector2(930, 400)])
	_check(_near(got[0], solid) and _near(got[1], solid) and _empty(got[2]), "%s obj.draw の拡大" % label)
	# テキストにも obj.effect が効く（出力が効果の並びを通る）。
	_show([_track("t", "text", {"text": "■", "x": 960.0, "y": 800.0, "text_size": 120.0}, "obj.effect('ぼかし', '範囲', 20)")])
	await _read([Vector2(10, 10)])
	var entry: Dictionary = canvas._portrait_outputs.get("t", {})
	_check(entry.get("surface") != null and entry.has("filters"), "%s テキストの obj.effect" % label)


func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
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


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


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
