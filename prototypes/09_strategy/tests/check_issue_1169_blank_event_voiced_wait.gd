# 代表作品の声付き台詞を下見・移設・実F5で照合し、検証した作品を保管する。
extends "res://tests/check_issue_1169_blank_event_all_results.gd"

var _voice_path := ""
var _voice_sha := ""
var _editable := ""


# 保存後も本文にクリック待ちの印が残ることを確認する。
func _expected_shot_text() -> String:
	return SHOT_TEXT + "<p>"


# 最初の下見前に、既存のテキスト帯へ作者の入力と同じシグナルを送る。
func _preview(events: Node, side: int, outcome: String) -> bool:
	if outcome == "勝利した場合":
		if _voice_path.is_empty() and not _prepare_voice():
			return false
		_selected_row(events._nodes, "演出", "街道の演出")
		events._shot.select_track(0)
		var body := events._shot.find_child("TextBody", true, false) as TextEdit
		var voice := events._shot.find_child("TextVoice", true, false) as LineEdit
		if not _check(body != null and voice != null, "作者画面の本文と声の欄を開く"):
			return false
		body.text = _expected_shot_text()
		body.text_changed.emit()
		voice = events._shot.find_child("TextVoice", true, false) as LineEdit
		if not _check(voice != null, "本文確定後に声の欄を開ける"):
			return false
		voice.text = _voice_path
		voice.text_changed.emit(_voice_path)
		var shot: Dictionary = events._shot.shot
		if not _check(shot.tracks[0].get("voice") == _voice_path
			and shot.tracks[0].properties.text == _expected_shot_text(), "既存欄から声とクリック待ちを設定する"):
			return false
	return await super._preview(events, side, outcome)


# 短い自作PCMを用意し、移設後に同じバイト列であることを照合する。
func _prepare_voice() -> bool:
	_voice_path = _folder.path_join("作者の台詞確認.wav")
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 8000
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(6400)
	for index: int in 3200:
		samples.encode_s16(index * 2, roundi(800.0 * sin(TAU * 330.0 * index / wav.mix_rate)))
	wav.data = samples
	if not _check(wav.save_to_wav(_voice_path) == OK, "作者用の試験音声を作る"):
		return false
	_voice_sha = FileAccess.get_sha256(_voice_path)
	return not _voice_sha.is_empty()


# 作者下見と通常演出の両方で、音声を読み、本文を表示して実際に止まる。
func _reach_voiced_wait(view: Control) -> bool:
	if not _check(_press(view, "次へ") and view._shot_active and view._stops.size() == 1,
		"開始会話から一か所のクリック待ちがある演出へ進む"):
		return false
	var track: Dictionary = view.flow.current().shot.tracks[0]
	var source: String = track.get("voice", "")
	var packed := source.begins_with(_folder.path_join("登録の移設先") + "/")
	if not _check(FileAccess.get_sha256(source) == _voice_sha and (source == _voice_path or packed),
		"下見の元音声または移設先の同梱音声を参照する"):
		return false
	view._process(0.05)
	if not _check(view._canvas._playing.values().any(
		func(player: AudioStreamPlayer) -> bool: return player.playing and player.stream is AudioStreamWAV),
		"テキスト帯の音声を再生する"):
		return false
	view._process(15.0)
	return _check(_waiting_on_line(view), "全文を表示しクリックまで時間が止まる")


# 待ちを進めない間の時刻と描画へ渡す本文を検査する。
func _waiting_on_line(view: Control) -> bool:
	var stopped: float = view._clock
	view._process(0.2)
	var frames: Array = view._canvas._pose.get("texts", [])
	if not view._shot_active or not view._stop_state.waiting or not is_equal_approx(view._clock, stopped):
		return false
	for frame: Dictionary in frames:
		var count := int(frame.get("visible_characters", -1))
		if frame.get("pose", {}).get("text") == SHOT_TEXT and (count < 0 or count >= SHOT_TEXT.length()):
			return true
	return false


# 待ちを実際の決定入力で解除し、従来どおり二択へ進める。
func _release_to_choice(view: Control) -> bool:
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	root.push_input(accept, true)
	if not _check(not view._stop_state.waiting, "決定入力がクリック待ちを解除する"):
		return false
	view._process(15.0)
	return _check(_shows(view, QUESTION), "台詞から既存の二択へ進む")


func _show_choice(view: Control) -> bool:
	return _reach_voiced_wait(view) and _release_to_choice(view)


# 作者画面で同じ帯を開き、本文と同梱音声の欄を再編集できることを確かめる。
func _author_and_move(map_path: String) -> String:
	var moved := await super._author_and_move(map_path)
	if moved.is_empty():
		return ""
	var events := current_scene.get_child(-1).get_child(-1)
	events._shot.select_track(0)
	var body := events._shot.find_child("TextBody", true, false) as TextEdit
	var voice := events._shot.find_child("TextVoice", true, false) as LineEdit
	if not _check(body != null and body.editable and body.text == _expected_shot_text()
		and voice != null and voice.editable and voice.text.begins_with(moved.get_base_dir() + "/assets/")
		and FileAccess.get_sha256(voice.text) == _voice_sha, "移設先の作者画面で本文と同梱音声を編集できる"):
		return ""
	if not _check(DirAccess.rename_absolute(_voice_path, _voice_path + ".offline") == OK, "元の音声を試遊前に外す"):
		return ""
	_editable = moved
	return moved


# 同じ登録作品の声付き台詞の待ちをF5で開き直し、戦闘結果の既存受入も通す。
func _play(path: String, side: int) -> void:
	await super._play(path, side)
	if side != 1 or _played != FACTIONS.size() or _failed != 0:
		return
	var game := await _registered_title()
	if not _check(game != null and _named(game, "GameMenuNew") and _named(game, "GameFaction_" + _factions[0]),
		"登録した同じ作品を台詞の保存確認用に始める"):
		return
	if not _reach_voiced_wait(game._story_view):
		return
	var view: Control = game._story_view
	var node: String = view.flow.current_id
	var clock: float = view._clock
	game = await _f5_resume()
	if not _check(game != null and game._story_view != null and game._story_view.flow.current_id == node
		and is_equal_approx(game._story_view._clock, clock) and _waiting_on_line(game._story_view),
		"F5再開後も同じ本文と同じクリック待ちに戻る"):
		return
	if _release_to_choice(game._story_view):
		_keep_packages()


# 一時の試験作品を削除する前に、検証済みの両フォルダーを保管する。
func _keep_packages() -> void:
	var output := ProjectSettings.globalize_path("user://event-editor-sample-%d" % Time.get_ticks_usec())
	var editable := output.path_join("編集用")
	var playable := output.path_join("登録用")
	if not _check(_copy_package(_editable.get_base_dir(), editable)
		and _copy_package(_folder.path_join("登録の移設先"), playable), "編集用と登録用の作品を保存する"):
		return
	var reopened := preload("res://scripts/strategy/scenario_authoring.gd").new()
	var edit_file := editable.path_join(_editable.get_file())
	var game_file := playable.path_join("game.json")
	_check(reopened.open(edit_file) == OK and not Loader.load_json(game_file).is_empty(),
		"保管した成果物の入口を読み込む")
	print("EDITABLE_SAMPLE=", edit_file)
	print("PLAYABLE_SAMPLE=", game_file)


# 試験の新規フォルダーへ配布構成を保ったまま個々のファイルをコピーする。
func _copy_package(source: String, target: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(target) != OK:
		return false
	var dir := DirAccess.open(source)
	if dir == null:
		return false
	for folder: String in dir.get_directories():
		if not _copy_package(source.path_join(folder), target.path_join(folder)):
			return false
	for file: String in dir.get_files():
		if DirAccess.copy_absolute(source.path_join(file), target.path_join(file)) != OK:
			return false
	return true
