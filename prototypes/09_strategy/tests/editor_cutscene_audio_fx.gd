# 演出エディターでエコー・残響・音の高さを付け、欄の表示・元に戻す・保存と再読込を調べる（#1389 B）。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")

const FIELDS := {"エコー": ["own_echo_01", "own_echo_02", "own_echo_03"],
	"残響": ["own_reverb_01", "own_reverb_02", "own_reverb_03"], "音の高さ": ["own_pitch_01"]}

var passed := 0
var failed := 0
var host: Board


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	host.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [
		{"id": "sound", "kind": "audio", "layer": 1, "start": 0.0, "end": 4.0, "source": "", "properties": {}}]})
	host.select_track(0)
	await _settle()
	await _attached()
	await _band()
	host.free()
	print("editor_cutscene_audio_fx: 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 音声の帯に効果を付ける。欄の名前・範囲・初めの値、キー無し、注意書き、元に戻す。
func _attached() -> void:
	for title: String in FIELDS:
		Attached.append(host, host._current(), title)
		await _settle()
	var effects: Array = host._current().get("attached_effects", [])
	_check(effects.map(func(item: Dictionary) -> String: return item.filter_name) == FIELDS.keys(), "三つの効果を順番どおり付ける")
	_check(Board.Cuts.validate(host.shot).is_empty(), "付けた後の場面を読み込める " + Board.Cuts.validate(host.shot))
	var expected := [[0.3, 35.0, 40.0], [50.0, 50.0, 30.0], [0.0]]
	for i in mini(effects.size(), 3):
		var keys: Array = FIELDS[effects[i].filter_name]
		_check(keys.map(func(key: String) -> float: return float(effects[i].properties[key])) == expected[i], "初めの値 " + effects[i].filter_name)
		for key: String in keys:
			var slider = host.find_child("StoryPropertyValue_%s_%s" % [Attached.group(i), key], true, false)
			_check(slider != null, "欄がある " + key)
	_check(host.find_children("StoryAudioEffectNote*", "Label", true, false).size() == 3, "効果ごとに注意書きを出す")
	var note: Label = host.find_child("StoryAudioEffectNote", true, false)
	_check(note != null and note.text.contains("この値は途中で変えられません") and note.text.contains("帯を長く"), "注意書きの文")
	var slider: SpinBox = host.find_child("StoryPropertyValue_attached_0_own_echo_01", true, false)
	if _check(slider != null, "エコーの間隔の欄"):
		_check(slider.min_value == 0.01 and slider.max_value == 2.0, "間隔の範囲")
		slider.value = 0.75
		await _settle()
		_check(host._current().attached_effects[0].properties.own_echo_01 == 0.75, "欄の値を帯へ書く")
		host.undo_edit()
		await _settle()
		_check(is_equal_approx(host._current().attached_effects[0].properties.own_echo_01, 0.3), "元に戻す1回で戻る")
		host.redo_edit()
		await _settle()

	# 保存→再読込→本番のキャンバスで同じ値。
	var path := OS.get_temp_dir().path_join("cutscene-fx-ui-%d.json" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(host.shot))
	file.close()
	var loaded: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	_check(Board.Cuts.validate(loaded).is_empty(), "再読込できる " + Board.Cuts.validate(loaded))
	var stage := Canvas.new()
	root.add_child(stage)
	stage.present(loaded)
	var sounds: Array = []
	stage._sample_frame(loaded, 0.1, [], sounds, true, true, false, true, {}, -1.0, true, [], {})
	var chain: Array = sounds[0].pose.get("audio_chain", []) if not sounds.is_empty() else []
	_check(chain.size() == 2 and chain[0].type == "echo" and chain[0].delay == 0.75 and chain[1].type == "reverb",
			"本番の道でも同じ値（0半音は通さない） %s" % [chain])
	stage.free()


# 段に置く効果の帯は、値の欄にキーのボタンを出さず、注意書きを出す。
func _band() -> void:
	for title: String in FIELDS:
		var track := {"id": "band", "kind": Board.Cuts.FilterObjects.AUDIO, "layer": 2, "start": 0.0, "end": 4.0}
		Board.Cuts.FilterObjects.initialize(track, title)
		host.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [track]})
		host.select_track(0)
		await _settle()
		_check(Board.Cuts.validate(host.shot).is_empty(), "音声フィルタオブジェクトとして読み込める " + title)
		for key: String in FIELDS[title]:
			var button: Control = host.find_child("StoryPropertyKey_" + key, true, false)
			_check(host.find_child("StoryPropertyValue_" + key, true, false) != null and button != null and not button.visible,
					"欄を出し、キーは打てない " + key)
		_check(host.find_child("StoryAudioEffectNote", true, false) != null, "帯の欄の注意書き " + title)


func _settle() -> void:
	for i in 4:
		await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("NG ", label)
	return ok
