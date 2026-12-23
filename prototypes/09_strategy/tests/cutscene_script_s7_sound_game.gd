# スクリプト制御の sound（#2673 段階7e-1）：ゲームの演出画面で、鳴る時・一時停止・場面の移り変わりを記録で確かめる。
extends SceneTree

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

const TITLE := "スクリプト制御"
const STATE_KEYS := ["event", "node", "context", "shot_clock", "shot_stop_id", "shot_stop_time"]

var passed := 0
var failed := 0
var folder := ""
var _latest := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	folder = ProjectSettings.globalize_path("user://script-sound-game-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(folder.path_join("red.png"))
	await _click_wait()
	await _scene_change()
	await _player_volume()
	# 止めた音を音声スレッドが手放すまで待つ（待たずに終わると leaked になる）。
	await create_timer(0.5).timeout
	print("ゲームの演出画面の効果音　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _doc(source: String) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	var picture := {"id": "red", "kind": "portrait", "layer": 1, "start": 0.0, "end": 60.0, "source": folder.path_join("red.png"),
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0}, "attached_effects": [item]}
	var shot := {"duration": 60.0, "layer_order": "free", "tracks": [picture],
		"markers": [{"name": "一", "time": 1.0, "kind": "stop"}, {"name": "二", "time": 30.0, "kind": "stop"}]}
	return {"id": "sound_test", "name": "音", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "一", "next": "after", "shot": shot},
		{"id": "after", "kind": "shot", "title": "二", "next": "end", "shot": shot.duplicate(true)},
		{"id": "end", "kind": "end", "text": "終"}]}


func _open(document: Dictionary, preview := false, previous := {}) -> Control:
	var player := Player.new()
	player.preview = preview
	player.apply_player_audio_settings = not preview
	root.add_child(player)
	player.changed.connect(func(state: Dictionary) -> void: _latest = state)
	_check(player.begin(document, {}, previous), "台本を始める %s" % player.flow.problem)
	for i in 3:
		await process_frame
	return player


func _frame() -> void:
	await process_frame
	await process_frame


func _plays(player: Control) -> int:
	return player._canvas.script_sound_log.filter(func(e: Dictionary) -> bool: return e["op"] == "play").size()


func _key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)


func _click_wait() -> void:
	for preview: bool in [false, true]:
		var label := "下見の再生" if preview else "遊び"
		var player: Control = await _open(_doc("if input.key('z') then sound.play('thunder') end"), preview)
		player._process(2.0)
		await _frame()
		_check(player._stop_state.waiting and _plays(player) == 0, label + "：クリック待ち、まだ鳴らない")
		_key(KEY_Z)
		await _frame()
		await _frame()
		_check(_plays(player) == 1 and player._canvas.script_sound_count() == 1, label + "：キーで1件 %d" % _plays(player))
		_key(KEY_Z, false)
		player._set_dialogue_hidden(true)
		await _frame()
		_check(player._canvas.script_sound_paused_count() == 1 and player._canvas.script_sound_count() == 1, label + "：窓を隠すと一時停止")
		player._set_dialogue_hidden(false)
		await _frame()
		_check(player._canvas.script_sound_paused_count() == 0 and player._canvas.script_sound_count() == 1, label + "：戻すと再開")
		player._lines_read.append({"track": "x", "id": "1", "speaker": "人", "text": "台詞", "voice": ""})
		player._open_dialogue_history()
		await _frame()
		_check(player._canvas.script_sound_paused_count() == 1 and player._canvas.script_sound_count() == 1, label + "：履歴で一時停止")
		player._close_dialogue_history()
		await _frame()
		_check(player._canvas.script_sound_paused_count() == 0 and player._canvas.script_sound_count() == 1, label + "：閉じると再開")
		player.free()


func _scene_change() -> void:
	var player: Control = await _open(_doc("sound.play('thunder')"))
	_check(_plays(player) == 1, "最初の場面で1件 %d" % _plays(player))
	player._process(2.0)
	await _frame()
	_check(_plays(player) == 1 and player._stop_state.waiting, "呼び続けても1件")
	_check(_latest.keys().all(func(key: String) -> bool: return key in STATE_KEYS), "保存用の鍵は増えない %s" % [_latest.keys()])
	var saved := _latest.duplicate(true)
	player._advance()
	await _frame()
	_check(player.flow.current_id == "after" and player._canvas.script_sound_count() == 2 and _plays(player) == 2,
		"前の音は残り、次の場面はもう一度鳴る %d %d" % [player._canvas.script_sound_count(), _plays(player)])
	var canvas: Control = player._canvas
	root.remove_child(player)
	_check(canvas.script_sound_count() == 0, "閉じると0")
	player.free()
	player = await _open(_doc("sound.play('thunder')"), false, saved)
	_check(_plays(player) == 1, "中断から再開すると、成り立っていればもう一度鳴る %d" % _plays(player))
	player.free()


func _player_volume() -> void:
	var bridge := root.get_node("Bridge")
	var had: bool = bridge.settings.has("se_volume")
	var old: Variant = bridge.settings.get("se_volume")
	bridge.settings["se_volume"] = 40
	var player: Control = await _open(_doc("sound.play('thunder', {volume=50})"))
	var gains: Array = player._canvas.script_sound_gains()
	_check(gains.size() == 1 and is_equal_approx(gains[0], 0.2), "プレイヤー設定の効果音が掛かる %s" % [gains])
	player.free()
	if had:
		bridge.settings["se_volume"] = old
	else:
		bridge.settings.erase("se_volume")
