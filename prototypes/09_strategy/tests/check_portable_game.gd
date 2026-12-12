# 別の場所へ移したゲームを登録し直し、同じ枠を使う条件を確かめる。
extends SceneTree

const Package := preload("res://scripts/strategy/portable_game.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const AudioScript := preload("res://scripts/audio/audio.gd")
const SAMPLE := "res://data/strategy/wanderer_snow_trial.json"
const IMAGE := "res://data/strategy/world.png"
const MUSIC := "res://assets/sounds/rumble.wav"

var passed := 0
var failed := 0


func _initialize() -> void:
	var folder := ProjectSettings.globalize_path("user://game-export-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_absolute(folder)
	var draft := {"name": "雪の道", "description": "二人の旅人の物語", "background": IMAGE, "icon": IMAGE, "music_path": MUSIC, "music_loop_seconds": [0.375, 0.875],
			"factions": [{"id": "knights", "kind": "faction", "name": "王国"}, {"id": "pilgrim", "kind": "person", "name": "旅人"}],
			"scenarios": [{"id": "snow", "name": "峠", "source": SAMPLE, "factions": {"knights": "blue"}, "persons": {"pilgrim": "p01"}}]}
	_check(not Package.valid_game_id("standard") and not Package.valid_game_id("author_../escape"), "標準・パス文字は追加ゲームのIDにしない")
	for field in ["background", "icon", "music_path"]:
		var invalid := draft.duplicate(true)
		invalid[field] = folder.path_join("missing.png")
		_check(not Package.export_game(folder, invalid).problem.is_empty(), "指定した素材がないと通知 " + field)
	var invalid := draft.duplicate(true)
	invalid.factions.append(invalid.factions[0].duplicate())
	_check(not Package.export_game(folder, invalid).problem.is_empty(), "役割の重複を拒否")
	invalid = draft.duplicate(true)
	invalid.scenarios[0].persons.pilgrim = "unlisted"
	_check(not Package.export_game(folder, invalid).problem.is_empty(), "開始できない人材を拒否")
	invalid = draft.duplicate(true)
	invalid.scenarios[0].factions.knights = "wild"
	_check(not Package.export_game(folder, invalid).problem.is_empty(), "中立勢力を操作対象にしない")
	invalid = draft.duplicate(true)
	invalid.scenarios.append(invalid.scenarios[0].duplicate(true))
	_check(not Package.export_game(folder, invalid).problem.is_empty(), "作品の重複を拒否")
	invalid = draft.duplicate(true)
	invalid.scenarios.append({"id":"absent", "name":"未配置", "source":folder.path_join("missing.json"), "factions":{"knights":"blue"}, "persons":{}})
	_check(not Package.export_game(folder, invalid).problem.is_empty() and DirAccess.get_directories_at(folder).is_empty(), "後の作品で失敗しても書きかけを残さない")
	var incomplete: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAMPLE))
	incomplete.map_image = folder.path_join("ない絵.png")
	var unfinished := folder.path_join("未完成.json")
	Document._write_document(unfinished, incomplete)
	invalid.scenarios[1].source = unfinished
	_check(not Package.export_game(folder, invalid).problem.is_empty() and DirAccess.get_directories_at(folder).is_empty(),
			"最初の作品と素材をコピーした後でも次の作品の欠落で新しいフォルダーだけを片付ける")
	for loop_points: Variant in [[true, 1.0], [1.0, 0.5], [0.0, 0.00001], "0.375,0.875"]:
		var invalid_music := draft.duplicate(true)
		invalid_music.music_loop_seconds = loop_points
		_check(not Package.export_game(folder, invalid_music).problem.is_empty()
			and DirAccess.get_directories_at(folder).is_empty(), "無効なA/B指定では書き出し先を作らない")
	var orphaned := draft.duplicate(true)
	orphaned.music_path = ""
	_check(not Package.export_game(folder, orphaned).problem.is_empty(), "曲なしのA/B指定を拒否する")
	var result := Package.export_game(folder, draft)
	if _check(result.problem.is_empty() and FileAccess.file_exists(result.path), "ゲームと必要な素材をひとまとめに書き出す"):
		_register_and_move(folder, result.path, draft)
	var two := draft.duplicate(true)
	two.scenarios.append({"id":"ferry", "name":"渡し場", "source":"res://data/strategy/city_workshop.json",
			"factions":{"knights":"red"}, "persons":{}})
	result = Package.export_game(folder, two)
	if _check(result.problem.is_empty(), "同じ役割が別々の所属を持つ二作品を書き出せる"):
		var linked := Package.register(result.path)
		_check(linked.problem.is_empty() and linked.game.scenarios[0].factions.knights == "blue"
				and linked.game.scenarios[1].factions.knights == "red" and linked.game.scenarios[1].persons.is_empty(),
				"登録後も各作品の勢力IDと人材の有無が独立")
		if linked.problem.is_empty():
			DirAccess.remove_absolute(Package.REGISTRY_DIR.path_join(linked.game.id + ".json"))
	_remove(folder)
	print("ゲームの配布・登録　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _register_and_move(folder: String, path: String, draft: Dictionary) -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(raw.id.begins_with("author_") and Package.valid_game_id(raw.id) and raw.format == "vahren-game" and raw.version == 1, "ゲームIDと形式を記録")
	for field in ["background", "icon", "music_path"]:
		_check(not raw[field].is_absolute_path() and FileAccess.get_sha256(path.get_base_dir().path_join(raw[field])) == FileAccess.get_sha256(draft[field]), "素材の内容と相対パス " + field)
	_check(raw.get("music_loop_seconds", []) == draft.music_loop_seconds, "曲の秒単位A/B点を配布設定に残す")
	var file := Document.new()
	_check(not raw.scenarios[0].source.is_absolute_path() and file.open(path.get_base_dir().path_join(raw.scenarios[0].source)) == OK
			and file.data.get("portable_assets") == 1, "シナリオは独立した持ち運び作品")
	var result := Package.register(path)
	if not _check(result.problem.is_empty() and result.game.id == raw.id, "書き出したゲームを登録"): return
	for field in ["background", "icon", "music_path"]:
		_check(result.game[field].is_absolute_path() and FileAccess.file_exists(result.game[field]), "登録後に移動先の素材を読める " + field)
	_check(result.game.scenarios[0].source.is_absolute_path() and result.game.scenarios[0].persons.pilgrim == "p01", "本人開始の対応を保持")
	var changed := raw.duplicate(true)
	changed.background = "../outside.png"
	var mismatch := path.get_base_dir().path_join("invalid.json")
	DirAccess.copy_absolute(IMAGE, folder.path_join("outside.png"))
	Document._write_document(mismatch, changed)
	_check(not Package.register(mismatch).problem.is_empty(), "外に実在する画像でも配布フォルダーを出る参照を拒否")
	changed = raw.duplicate(true)
	changed.scenarios[0].source = result.game.scenarios[0].source
	Document._write_document(mismatch, changed)
	_check(not Package.register(mismatch).problem.is_empty(), "実在するシナリオでも絶対参照は受け付けない")
	changed = raw.duplicate(true)
	changed.scenarios[0].persons.pilgrim = "missing"
	Document._write_document(mismatch, changed)
	_check(not Package.register(mismatch).problem.is_empty(), "配布後に編集された人材の参照切れを登録時にも検出")
	changed = raw.duplicate(true)
	changed.icon = "missing.png"
	Document._write_document(mismatch, changed)
	_check(not Package.register(mismatch).problem.is_empty(), "配布したゲームのアイコン欠落を登録時に検出")
	changed = raw.duplicate(true)
	changed.music_loop_seconds = [2.0, 1.0]
	Document._write_document(mismatch, changed)
	_check("A/B" in Package.register(mismatch).problem, "手編集された配布用A/B点も登録時に検査する")
	var scenario_path: String = result.game.scenarios[0].source
	var source_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(scenario_path))
	var escaped := source_data.duplicate(true)
	escaped.map_image = folder.path_join("outside.png")
	Document._write_document(scenario_path, escaped)
	_check(not Package.register(path).problem.is_empty(), "持ち運びシナリオ内の画像を別PCの絶対パスから読まない")
	Document._write_document(scenario_path, source_data)
	var playback := AudioScript.new()
	playback.native = ClassDB.instantiate("AudioNative")
	var ready: bool = playback.native != null and playback.native.init(true, 48000)
	if _check(ready, "音声機器を開かず配布ゲームのタイトルBGMを試す"):
		Catalog.play_menu(result.game, playback)
		_check(playback.music.get("key", "") == result.game.music_path
			and playback.music_position().get("loop", []) == draft.music_loop_seconds,
			"通常のタイトル再生が同梱曲とA/B点を使う")
		var initial_voice := int(playback.music.get("voice", -1))
		Catalog.play_menu(result.game, playback)
		_check(initial_voice > 0 and int(playback.music.get("voice", -1)) == initial_voice,
			"同じ曲と区間を選んでも再生を始め直さない")
	var moved := folder.path_join("移動先")
	_check(DirAccess.rename_absolute(path.get_base_dir(), moved) == OK, "別の場所に作品を移す")
	var broken := _registered(raw.id)
	_check(not broken.is_empty() and not broken.problem.is_empty() and broken.name == raw.name, "行方不明のゲームも名前と理由を表示")
	var new_path := moved.path_join("game.json")
	result = Package.register(new_path)
	_check(result.problem.is_empty() and result.game.id == raw.id and result.game.manifest_path == new_path, "同一ゲームの移動では登録場所を更新")
	if result.problem.is_empty() and ready:
		Catalog.play_menu(result.game, playback)
		_check(playback.music.get("key", "") == result.game.music_path
			and String(result.game.music_path).begins_with(moved + "/")
			and playback.music_position().get("loop", []) == draft.music_loop_seconds,
			"同じIDで移設を登録し直した後、移設先の曲とA/Bに切り替える")
		var voice := int(playback.music.get("voice", -1))
		var pcm: PackedFloat32Array = playback.native.render(48000)
		var cursor: float = playback.native.voice_position(voice)
		_check(pcm.size() == 96000 and is_equal_approx(playback.music_position().sec, 0.5)
			and cursor >= 0.375 and cursor < 0.875,
			"移設先の曲を1秒再生するとBを越えてAから続く")
		var revised := raw.duplicate(true)
		revised.music_loop_seconds = [0.5, 1.0]
		Document._write_document(new_path, revised)
		var edited_loop := Package.register(new_path)
		if _check(edited_loop.problem.is_empty(), "同じ場所でA/B点だけを更新して登録できる"):
			Catalog.play_menu(edited_loop.game, playback)
			_check(playback.music.get("voice", -1) != voice
				and playback.music_position().get("loop", []) == revised.music_loop_seconds,
				"曲の場所が同じならA/B点が変わった場合だけ再生を始め直す")
		playback.native.shutdown()
	playback.free()
	var other := draft.duplicate(true)
	other.music_path = ""
	other.erase("music_loop_seconds")
	var second := Package.export_game(folder, other)
	if _check(second.problem.is_empty(), "曲のない作品も書き出せる"):
		var fake: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(second.path))
		fake.id = raw.id
		Document._write_document(second.path, fake)
		_check(not Package.register(second.path).problem.is_empty() and _registered(raw.id).manifest_path == new_path, "別作品の同じゲームIDを拒否し元の登録を保持")
	DirAccess.remove_absolute(Package.REGISTRY_DIR.path_join(raw.id + ".json"))


func _registered(id: String) -> Dictionary:
	for row in Package.registered_games():
		if row.id == id: return row
	return {}


func _remove(folder: String) -> void:
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
