# 自作の連番PNGを素材画面から登録し、地図・作品を別の環境で点検する。
extends SceneTree

const Library := preload("res://scripts/library.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const MapCheck := preload("res://scripts/map_check.gd")
const SIZE := Vector2i(24, 24)
const COLOR := ["f622b2", "22e7f5"]
const TICKS := [1, 3]

var passed := 0
var failed := 0
var exchange := ""
var phase := ""
var expectation := "portable"
var asset_id := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	exchange = OS.get_environment("VAHREN_SPRITE_337_EXCHANGE")
	phase = OS.get_environment("VAHREN_SPRITE_337_PHASE")
	exchange = exchange.replace("\\", "/").simplify_path()
	if OS.has_environment("VAHREN_SPRITE_337_EXPECT"):
		expectation = OS.get_environment("VAHREN_SPRITE_337_EXPECT")
	var project := ProjectSettings.globalize_path("res://").replace("\\", "/").simplify_path()
	if not _check(exchange.is_absolute_path() and project.begins_with(exchange.get_base_dir() + "/")
			and phase in ["author", "clean", "with-library", "missing-image"]
			and expectation in ["portable", "legacy"],
			"隔離したプロジェクトと受け渡し先を指定"):
		_finish()
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	node_added.connect(_inner_dialog)
	if phase == "author":
		await _author()
	else:
		await _receive()
	_finish()


# プロジェクト内のFileDialogでファイル選択の通知を出す。Windowsのポインターは動かさない。
func _inner_dialog(node: Node) -> void:
	if node is FileDialog:
		node.use_native_dialog = false


func _author() -> void:
	var nonce := str(Time.get_ticks_usec())
	var world := "点検337_" + nonce
	asset_id = "audit337_" + nonce + "_sprite"
	var input := exchange.path_join("input")
	if not _check(DirAccess.make_dir_recursive_absolute(input) == OK, "自作の連番を置くフォルダーを作る"):
		return
	var original := PackedStringArray()
	for i in COLOR.size():
		var path := input.path_join("%s_%02d.png" % [asset_id, i + 1])
		var image := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.fill_rect(Rect2i(4, 3, 16, 16), Color("#" + COLOR[i]))
		image.fill_rect(Rect2i(14, 11 + i * 2, 4, 3), Color.WHITE)
		if not _check(image.save_png(path) == OK, "自作PNG %d枚目を保存" % [i + 1]):
			return
		original.append(path)
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await _render()
	editor.new_tab(32, 24)
	editor.set_mode("assets")
	var material = editor.tools[editor._tool_numbers.tool_assets]
	var world_name: LineEdit
	for field: LineEdit in material._box.find_children("*", "LineEdit", true, false):
		if field.placeholder_text == "新しい世界の名前":
			world_name = field
	if not _check(world_name != null, "素材画面の新しい世界の入力欄から登録する"):
		return
	world_name.text = world
	if not _check(_press(material._box, "作る") and _press(material._box, "コマ送り")
			and _press(material._box, "＋ 連番PNGを1つのアニメーションにする"), "素材画面から実際の連番読み込みを開く"):
		return
	var file_input := _file_dialog(editor._ui)
	if not _check(file_input != null, "連番を選ぶファイル画面を開く"):
		return
	var reversed := original.duplicate()
	reversed.reverse()
	file_input.hide()
	file_input.files_selected.emit(reversed)
	await _render()
	var world_path := "res://library".path_join(world)
	var library := Library.load_world(world)
	var info: Dictionary = library.get("anims", {}).get(asset_id, {})
	if not _check(info.get("frames") == 2 and Library.load_anim(asset_id).get("frames") == 2,
			"自作の固有IDに2コマが登録された"):
		return
	for path: String in original:
		DirAccess.rename_absolute(path, path + ".away")
	_check(not FileAccess.file_exists(original[0]) and not FileAccess.file_exists(original[1]),
		"取り込む前の連番PNGを元の名前から移した")

	editor.set_mode("gimmick")
	editor.new_gimmick_doc("点検用のコマ送り")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(editor.gimmick_docs.size() - 1)
	var add: PopupMenu = tool._add_track.get_popup()
	for i in add.item_count:
		if add.get_item_text(i).begins_with("コマ送りの絵"):
			add.id_pressed.emit(add.get_item_id(i))
			break
	var selected := false
	for picker: OptionButton in tool._props.find_children("*", "OptionButton", true, false):
		for i in picker.item_count:
			if picker.get_item_text(i).begins_with(asset_id + "（"):
				picker.select(i)
				picker.item_selected.emit(i)
				selected = true
				break
		if selected:
			break
	if not _check(selected and tool.tracks()[0].anim == asset_id,
			"ギミックの画面でコマ送りトラックを作り固有素材を割り当てる"):
		return
	var picture: Array[Dictionary] = []
	for tick: int in TICKS:
		tool.seek(float(tick) / 30.0)
		await _render()
		picture.append(_sprite(tool._gv))
	_check(_matches(picture), "素材がある地図の下見で、固有の色とコマが実際に描かれる")
	print("制作画面 ", picture)
	tool.stop()

	var single := exchange.path_join("single")
	DirAccess.make_dir_recursive_absolute(single)
	var map_path := single.path_join("sprite-map.json")
	if not _check(editor._export_map(map_path), "制作した地図を単体でゲーム用に書き出す"):
		return
	var doc := Document.new()
	if not _check(doc.open("res://data/strategy/city_workshop.json") == OK, "戦略作品を開く"):
		return
	doc.data.bases[0].map = map_path
	if not _check(doc.export_portable(exchange.path_join("strategy")) == OK, "その地図を参照する戦略作品を書き出す"):
		print(doc.problem)
		return

	var carrier := exchange.path_join("manual-library").path_join(world)
	DirAccess.make_dir_recursive_absolute(carrier.path_join("anims"))
	_check(DirAccess.copy_absolute(ProjectSettings.globalize_path(world_path.path_join("library.json")),
			carrier.path_join("library.json")) == OK
		and DirAccess.copy_absolute(ProjectSettings.globalize_path(world_path.path_join(info.image)),
			carrier.path_join(info.image)) == OK, "対応する世界の素材定義とシートを別に運べる形にする")
	var manifest := {"id": asset_id, "world": world, "image": info.image}
	var manifest_file := FileAccess.open(exchange.path_join("audit.json"), FileAccess.WRITE)
	manifest_file.store_string(JSON.stringify(manifest))
	manifest_file.close()
	editor.queue_free()
	await _render()
	var runtime := await _battle(map_path)
	_check(_matches(runtime.frames), "登録した世界がある通常戦闘でも、同じ2色とコマを描く")
	print("登録済みの通常戦闘 ", runtime.frames)


func _receive() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(exchange.path_join("audit.json")))
	asset_id = manifest.id
	var available := Library.load_anim(asset_id)
	var installed := phase == "with-library"
	var want := installed or expectation == "portable"
	_check(not available.is_empty() if installed else available.is_empty(),
		"このプロジェクトに期待した状態の素材がある")
	var map_path := exchange.path_join("single/sprite-map.json")
	var strategy := exchange.path_join("strategy").path_join(Assets.FILE_NAME)
	var doc := Document.new()
	if not _check(doc.open(strategy) == OK, "別の環境で出力済みの戦略作品を開く"):
		print(doc.problem)
		return
	var scope := JSON.stringify(doc.asset_issues())
	_check(not scope.contains(asset_id), "作品の素材検査にこの固有IDの欠落案内があるかを比較")
	print("作品検査：固有IDの案内 ", scope.contains(asset_id))
	for pair: Array in [["単体地図", map_path], ["戦略作品内の地図", String(doc.data.bases[0].map)]]:
		var result := await _battle(pair[1])
		_check(_matches(result.frames) if want else _fallback(result.frames),
			pair[0] + ("：固有色とコマを表示" if want else "：固有色の代わりに共通の岩を表示"))
		_check(not String(result.warnings).contains(asset_id), pair[0] + "：地図検査の固有IDの案内を比較")
		print(phase, " ", pair[0], " ", result.frames, " 地図検査：固有IDの案内 ", String(result.warnings).contains(asset_id))


# 実際の戦闘画面を、同じ戦場とコマまで進める。
func _battle(map_path: String) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": map_path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 30, "y": 21, "facing": [-1, 0], "troops": []}]}}
	var battle := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(battle)
	battle.camera.make_current()
	battle.set_process(false)
	battle.paused = true
	var frames: Array[Dictionary] = []
	for tick: int in TICKS:
		while battle.sim.tick < tick:
			battle.sim.step()
			battle.view.on_step()
		battle._process(0.0)
		await _render()
		frames.append(_sprite(battle.gimmick_view))
	var warnings := JSON.stringify(MapCheck.run(battle.sim.map))
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame
	return {"frames": frames, "warnings": warnings}


# 実際に使っている素材の色、コマ、描画された位置の画素を比べる。
func _sprite(view: Node) -> Dictionary:
	for entry: Dictionary in view._items:
		if entry.tr.get("anim") != asset_id or entry.get("sprites", []).is_empty():
			continue
		var sprite: Sprite2D = entry.sprites[0].node
		var image := sprite.texture.get_image()
		var dimensions := Vector2i(floori(float(image.get_width()) / sprite.hframes), image.get_height())
		var test_point := Vector2i(mini(8, dimensions.x - 1), mini(8, dimensions.y - 1))
		var seen := image.get_pixelv(Vector2i(sprite.frame * dimensions.x, 0) + test_point)
		var local := sprite.offset + Vector2(test_point) + Vector2(0.5, 0.5)
		var screen := Vector2i(sprite.get_global_transform_with_canvas() * local)
		var frame := root.get_texture().get_image()
		var visible_pixel := Color.TRANSPARENT
		if Rect2i(Vector2i.ZERO, frame.get_size()).has_point(screen):
			visible_pixel = frame.get_pixelv(screen)
		return {"frames": sprite.hframes, "frame": sprite.frame, "texture": seen.to_html(false),
			"pixel": visible_pixel.to_html(false), "visible": sprite.visible}
	return {}


func _matches(frames: Array) -> bool:
	if frames.size() != COLOR.size():
		return false
	for i in frames.size():
		var sample: Dictionary = frames[i]
		if (not sample.get("visible", false) or sample.get("frames") != 2
				or sample.get("frame") != i or sample.get("texture") != COLOR[i]):
			return false
		var expected := Color("#" + COLOR[i])
		var actual := Color("#" + sample.pixel)
		if Vector3(actual.r - expected.r, actual.g - expected.g, actual.b - expected.b).length() > 0.12:
			return false
	return true


func _fallback(frames: Array) -> bool:
	return frames.size() == 2 and frames.all(func(sample: Dictionary) -> bool:
		return (sample.get("visible", false) and sample.get("frames") == 8
			and sample.get("texture") not in COLOR and sample.get("pixel") not in COLOR))


func _press(parent: Node, label: String) -> bool:
	for child: Button in parent.find_children("*", "Button", true, false):
		if child.text == label and not child.disabled:
			child.pressed.emit()
			return true
	return false


func _file_dialog(parent: Node) -> FileDialog:
	for child: FileDialog in parent.find_children("*", "FileDialog", true, false):
		if child.title == "取り込むファイルを選ぶ":
			return child
	return null


func _render() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _check(condition: bool, title: String) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG: ", title)
	return condition


func _finish() -> void:
	print("ギミックの自作連番 ", phase, " (", expectation, ")　成功 ", passed, "、失敗 ", failed)
	quit(int(failed > 0))
