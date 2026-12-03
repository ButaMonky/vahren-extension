# 口のキー・表情・持ち運びを戦略イベントと戦闘中の実際の画素で確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const ANCHOR := Vector2(980, 320)
const SCALE := 5.0
const EYES := Vector2(16, 16)
const MOUTH := Vector2(16, 48)
const MOOD_COLOR := Color("#348cfa")
const MOOD_MOUTH := Color("#f09024")
const CUE_COLOR := Color("#18e2a7")

var _received: Dictionary = {}


# 最初に口の欄があることを調べ、戦闘演出の従来の持ち運び方を通す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	if _check(Cuts.CHANNELS.portrait.has("mouth"), "立ち絵のキーに口の欄がある"):
		await super._run()
	else:
		print("口パク　成功 %d、失敗 %d" % [_passes, _fails])
		quit(1)


# 二つの部品の表情のうち、口の部品だけを別の画像にできる立ち絵を保存する。
func _make_source(folder: String) -> bool:
	if not super._make_source(folder):
		return false
	for art: Array in [["eyes.png", Color.WHITE], ["eyes-mood.png", MOOD_COLOR],
			["closed.png", Color.LIGHT_GRAY], ["mouth-mood.png", MOOD_MOUTH], ["mouth-open.png", CUE_COLOR]]:
		var png := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
		png.fill(art[1])
		if not _check(png.save_png(folder.path_join(art[0])) == OK, "試験用PNGを保存する"):
			return false
	var face := {"format":Rig.FORMAT, "version":Rig.VERSION, "name":"口を開く立ち絵",
		"bones":[{"id":"root"}],
		"parts":[{"id":"eyes", "bone":"root", "image":"eyes.png", "x":4, "y":4},
			{"id":"mouth", "bone":"root", "image":"closed.png", "x":4, "y":36}],
		"expressions":{"mood":{"eyes":"eyes-mood.png", "mouth":"mouth-mood.png"}},
		"mouths":{"opened":{"mouth":"mouth-open.png"}}, "clips":{}}
	var invalid := face.duplicate(true)
	invalid.mouths.opened["missing_part"] = "mouth-open.png"
	_check(not Rig.validate(invalid).is_empty(), "存在しない部品に口の画像を指定できない")
	if not _check(Rig.save_file(folder.path_join("actor.json"), face) == OK, "表情と口の形を持つ動きを保存する"):
		return false
	var scenario := Editor.Document.new()
	var path := folder.path_join(SOURCE)
	if not _check(scenario.open(path) == OK, "元の章を開く"):
		return false
	var shot: Dictionary = scenario.data.events[0].nodes[0].shot
	for item: Dictionary in shot.tracks:
		item.properties = item.get("properties", {})
		item.keys = item.get("keys", {})
	var track: Dictionary = shot.tracks[1]
	track.properties = {"x":ANCHOR.x, "y":ANCHOR.y, "scale":SCALE, "expression":"mood"}
	track.keys = {"mouth":[[0.25, "opened"], [0.75, ""], [1.25, "unknown"]]}
	_check(Cuts.sample(shot, 0.24).portraits[0].pose.mouth == ""
		and Cuts.sample(shot, 0.25).portraits[0].pose.mouth == "opened"
		and Cuts.sample(shot, 0.74).portraits[0].pose.mouth == "opened"
		and Cuts.sample(shot, 0.75).portraits[0].pose.mouth == "", "口の形はキーの時刻で切り替わる")
	return _check(scenario.save(path) == OK, "口のキーを章の演出に保存する")


# 元の素材を読めなくしてから、両方の場所に口の画像が同梱されたことを調べる。
func _package(folder: String, source: String, map_path: String) -> String:
	var author := Editor.Document.new()
	if not _check(author.open(source.path_join(SOURCE)) == OK, "口のキーを含む戦略作品を開く"):
		return ""
	for track: Dictionary in author.data.events[0].nodes[0].shot.tracks:
		if track.has("source") and not String(track.source).is_absolute_path():
			track.source = source.path_join(track.source)
	author.get_base("workshop_city").maps.default = map_path
	var exported := folder.path_join("exported")
	if not _check(author.export_portable(exported) == OK, "戦略と戦闘の両方の演出を持ち運べる作品にする：" + author.problem):
		return ""
	var received := folder.path_join("received")
	if not _check(DirAccess.rename_absolute(exported, received) == OK
			and DirAccess.rename_absolute(source, folder.path_join("offline")) == OK
			and DirAccess.rename_absolute(map_path, folder.path_join("old-map.json")) == OK,
			"作品を移し、元の口の画像と地図を読めなくする"):
		return ""
	var story_path := received.path_join(SCENARIO)
	var receiver := Editor.Document.new()
	if not _check(receiver.open(story_path) == OK, "移した戦略作品に口のキーも残る：" + receiver.problem):
		return ""
	_received = receiver.data
	var mapped: String = receiver.get_base("workshop_city").maps.default
	var rig_path: String = _received.events[0].nodes[0].shot.tracks[1].source
	var rig := Rig.load_file(rig_path)
	var from_map: Dictionary = Loader.load_json(mapped).gimmick_scripts.values()[0].tracks[0].shot.tracks[1]
	var battle_rig_path := mapped.get_base_dir().path_join(String(from_map.source).trim_prefix("./"))
	var battle_rig := Rig.load_file(battle_rig_path)
	if not _check(not rig.is_empty() and not battle_rig.is_empty()
			and rig.get("mouths", {}).has("opened") and battle_rig.get("mouths", {}).has("opened"),
			"移した戦略作品と戦闘地図の両方に口の形を同梱する"):
		return ""
	var mouth_path := Rig.image_path(rig_path, rig.mouths.opened.mouth)
	_check(FileAccess.file_exists(mouth_path)
		and FileAccess.file_exists(Rig.image_path(battle_rig_path, battle_rig.mouths.opened.mouth)), "同梱の口のPNGを読める")
	var hidden := mouth_path + ".offline"
	if _check(DirAccess.rename_absolute(mouth_path, hidden) == OK, "同梱した口のPNGだけを一時的に隠す"):
		_check(receiver.open(story_path) != OK and receiver.problem.contains("部品が見つかりません"),
			"口のPNGが欠けた作品を開く前に原因を示す")
		DirAccess.rename_absolute(hidden, mouth_path)
	return mapped


# 受け取った章の選択欄と実際のゲーム表示を通し、その後同じ地図で戦闘を始める。
func _battle(path: String) -> void:
	var event: Dictionary = _received.events[0]
	var work := Workbench.new()
	root.add_child(work)
	work.edit_shot(event.nodes[0].shot.duplicate(true))
	work.select_track(1)
	work.channel = "mouth"
	work._rebuild()
	var missing := work.find_child("PortraitMouthBaseValue", true, false) as OptionButton
	if _check(missing != null and missing.item_count == 2, "口の選択欄に基本と素材の口の形が出る"):
		_check(missing.get_item_text(0) == "基本／解除", "基本に戻す項目が分かる")
		missing.item_selected.emit(1)
		_check(work._current().properties.mouth == "opened", "選択欄から口の形を設定できる")
	work._current().properties.mouth = "unknown"
	work._rebuild()
	missing = work.find_child("PortraitMouthBaseValue", true, false) as OptionButton
	_check(missing != null and missing.get_item_text(missing.selected).contains("素材にありません"),
		"消えた口の指定もそのまま見つけられる")
	work.free()

	var overlay := CanvasLayer.new()
	overlay.layer = 100
	root.add_child(overlay)
	var player := Player.new()
	overlay.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _check(player.begin(event, {}), "移した作品の戦略イベントを開始する"):
		player.set_process(false)
		var portrait: Control = player._canvas
		portrait.seek(0.1)
		_check(_near(await _pixel(portrait, MOUTH), MOOD_MOUTH), "キーより前は表情を出す")
		portrait.seek(0.5)
		_check(_near(await _pixel(portrait, MOUTH), CUE_COLOR)
			and _near(await _pixel(portrait, EYES), MOOD_COLOR), "口だけを変えて目の表情を保つ")
		portrait.seek(0.85)
		_check(_near(await _pixel(portrait, MOUTH), MOOD_MOUTH), "解除の後は表情の口が戻る")
		portrait.seek(1.5)
		_check(_near(await _pixel(portrait, MOUTH), MOOD_MOUTH), "知らない口のIDは表情へ戻る")
		portrait.seek(0.5)
		_check(_near(await _pixel(portrait, MOUTH), CUE_COLOR), "巻き戻すと同じ口が見える")
	overlay.free()
	await _battle_pixels(path)


# 普通の戦闘画面から発動し、台本の半秒で両部品を直接画素で比べる。
func _battle_pixels(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map":path, "_attack_team":0, "_seed":711,
		"sides":{"0":{"role":"attack", "dir":"west"}, "1":{"role":"defend"}},
		"squads":[{"team":0, "leader":"soldier", "x":2, "y":4, "facing":[1, 0], "troops":[]},
			{"team":1, "leader":"soldier", "x":20, "y":14, "facing":[-1, 0], "troops":[]}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	_tick_to(battle, 1.7)
	battle.paused = false
	battle._process(0.0)
	var portrait: Control = battle.gimmick_view._cutscene
	if _check(portrait != null and portrait.visible and absf(portrait.seconds - 0.5) < 0.01, "戦闘で台本の0.5秒を開く"):
		_check(_near(await _pixel(portrait, MOUTH), CUE_COLOR)
			and _near(await _pixel(portrait, EYES), MOOD_COLOR), "戦闘の口と目の画素が戦略イベントと一致する")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


# ゲームの描画が完了してから、指定した位置の色を読む。
func _pixel(canvas: Control, point: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var view: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return root.get_texture().get_image().get_pixelv(Vector2i(view * (ANCHOR + SCALE * point)))


# 描画時の色の丸めを許す。
func _near(actual: Color, expected: Color) -> bool:
	return absf(actual.r - expected.r) < 0.04 and absf(actual.g - expected.g) < 0.04 and absf(actual.b - expected.b) < 0.04
