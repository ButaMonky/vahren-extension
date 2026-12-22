# 新しく置く立ち絵は AviUtl2 の画像ファイルと同じく画面（シーンの枠）の中央に出る（#1563）。
# 一枚絵は絵の中央が基準点なので、X・Y を舞台の中央にすれば絵の真ん中が画面の真ん中に来る。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://new-portrait-center-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var png := folder.path_join("立ち絵.png")
	var image := Image.create(40, 80, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(png)
	var editor := Editor.new()
	editor.initial_data = Data.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	editor._open_events()
	var events = editor.get_child(editor.get_child_count() - 1)
	events.add_event()
	events.add_node("shot")
	for i in events._event().nodes.size():
		if events._event().nodes[i].kind == "shot":
			events.select_node(i)
	await process_frame
	var cut = events._shot
	var center := Cuts.STAGE_SIZE * 0.5

	# メニューから足した立ち絵
	cut.add_track("portrait")
	var added: Dictionary = cut.shot.tracks.back()
	_check(added.kind == "portrait" and _at(added, center), "メニューから足した立ち絵は X・Y が画面の中央 %s" % [added.properties])

	# 時間軸の空いた所へ右クリックで足した立ち絵
	cut._add_at_layer("portrait", 5, 0.0)
	var placed: Dictionary = cut.shot.tracks.filter(func(track: Dictionary) -> bool: return int(track.get("layer", 0)) == 5)[0]
	_check(placed.kind == "portrait" and _at(placed, center), "空いた段に足した立ち絵も画面の中央")

	# 画像ファイルを落として作った立ち絵
	var count: int = cut.shot.tracks.size()
	cut._import_dropped_media(PackedStringArray([png]))
	await process_frame
	var dropped: Dictionary = cut.shot.tracks.back() if cut.shot.tracks.size() > count else {}
	_check(dropped.get("kind", "") == "portrait" and _at(dropped, center), "画像ファイルを落として作った立ち絵も画面の中央")

	# 絵の中央が基準点なので、描く範囲の中央が画面の中央に重なる
	var canvas: Control = cut._canvas
	if _check(canvas != null, "下見の描画部品を見つける"):
		var frame := {"source": dropped.get("source", ""), "pose": {}}
		var rect: Rect2 = canvas._object_rect(frame)
		_check(rect.get_center().is_zero_approx() and rect.size == Vector2(40, 80),
			"一枚絵の描く範囲は基準点（X・Y）を中心にする %s" % rect)

	# 今までに作った立ち絵（X・Y を持たない帯）の初期値は変えない
	_check(is_equal_approx(float(Cuts.CHANNELS.portrait.y), 900.0), "X・Y を持たない古い立ち絵の初期値は変えない")

	print("新しく置く立ち絵の位置　成功 %d、失敗 %d" % [_passed, _failed])
	editor.queue_free()
	await process_frame
	quit(1 if _failed > 0 else 0)


func _at(track: Dictionary, point: Vector2) -> bool:
	var properties: Dictionary = track.get("properties", {})
	return properties.has("x") and properties.has("y") \
		and Vector2(float(properties.x), float(properties.y)).is_equal_approx(point)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(label)
	return ok
