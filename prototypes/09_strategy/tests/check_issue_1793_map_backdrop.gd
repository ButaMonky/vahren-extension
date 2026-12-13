# #1793 地図ごとの遠景PNG：保存・再読込・解除・欠落・作品の移設・画面を覆う大きさの計算を確かめる（画面なし）。
# 実行：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_1793_map_backdrop.gd
extends SceneTree

const Backdrop := preload("res://scripts/map_backdrop.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const MapPanel := preload("res://scripts/editor/panel_map.gd")

var _passed := 0
var _failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://issue-1793-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder.path_join("pick"))
	_check_cover_math()
	_check_refs()
	_check_old_map()
	var picked := _folder.path_join("pick/sky.png")
	_write_png(picked, Color(0.2, 0.4, 0.9, 0.5))
	var authored := _folder.path_join("authored.json")
	_write_text(authored, BattleMap.dict_to_text(BattleMap.blank_dict(24, 20, "遠景の試験")))
	var game := await _check_editor(authored, picked)
	if game.is_empty():
		_finish()
		return
	await _check_battle(game, true, "書き出した地図の通常戦闘で遠景を読む")
	_check_missing(game)
	await _check_relocation(game, picked)
	_finish()


func _finish() -> void:
	print("issue_1793_map_backdrop: RESULT ok=%d ng=%d" % [_passed, _failed])
	quit(int(_failed != 0))


# 画面を覆う大きさ：縦横比を保ち、中央ぞろえで余白を作らない。カメラの拡大率には関係しない。
func _check_cover_math() -> void:
	var image := Vector2(640, 360)
	for view: Vector2 in [Vector2(1920, 1080), Vector2(1280, 1024), Vector2(800, 1200), Vector2(2560, 1080), Vector2(500, 600)]:
		var r := Backdrop.cover_rect(image, view)
		var covers := r.position.x <= 0.001 and r.position.y <= 0.001 and r.end.x >= view.x - 0.001 and r.end.y >= view.y - 0.001
		var aspect := absf(r.size.x / r.size.y - image.x / image.y) < 0.0001
		var centred := absf(r.position.x + r.end.x - view.x) < 0.001 and absf(r.position.y + r.end.y - view.y) < 0.001
		var tight := absf(r.size.x - view.x) < 0.001 or absf(r.size.y - view.y) < 0.001
		_check(covers and aspect and centred and tight, "画面 %s を余白なく覆う（%s）" % [view, r])
	var same := Backdrop.cover_rect(image, Vector2(1920, 1080))
	_check(same == Rect2(Vector2.ZERO, Vector2(1920, 1080)), "同じ縦横比なら画面ぴったり")
	_check(not Backdrop.cover_rect(Vector2.ZERO, Vector2(100, 100)).has_area()
		and not Backdrop.cover_rect(image, Vector2.ZERO).has_area(), "大きさ0は何も出さない")


# 地図の隣のPNGだけを参照にし、別の場所や形式は無視する。JSONに書かれた読込元は信用しない。
func _check_refs() -> void:
	_check(Backdrop.image_ref({"backdrop": {"image": "./a.png"}}) == "./a.png", "地図の隣のPNGを参照にする")
	for bad: Variant in ["../a.png", "/tmp/a.png", "./sub/a.png", "./a.jpg", "a.png", "res://a.png", 3, null]:
		_check(Backdrop.image_ref({"backdrop": {"image": bad}}).is_empty(), "正しくない参照は遠景なし：%s" % [bad])
	_check(Backdrop.image_ref({"backdrop": "./a.png"}).is_empty(), "欄の形が違えば遠景なし")
	var forged := {"backdrop": {"image": "./a.png"}, Backdrop.SOURCE: "/etc/passwd.png"}
	Backdrop.attach_origin(forged, _folder.path_join("m.json"))
	_check(forged[Backdrop.SOURCE] == _folder.path_join("a.png"), "JSONに書かれた読込元は使わず、地図の場所から決め直す")


# 欄の無い旧地図は、読んで書いても同じ文字列になり、遠景の欄も出ない。
func _check_old_map() -> void:
	var path := "res://data/maps/castle.json"
	if not FileAccess.file_exists(path):
		path = "res://data/maps/small.json"
	var original: Dictionary = Loader.load_json(path)
	var m := _setup_map(original)
	var saved: Dictionary = m.to_dict()
	_check(not saved.has(Backdrop.FIELD) and not saved.has(Backdrop.SOURCE) and m.backdrop_image.is_empty(),
		"遠景の無い旧地図は欄を足さない（%s）" % path.get_file())
	_check(BattleMap.dict_to_text(saved) == BattleMap.dict_to_text(_setup_map(saved).to_dict()), "旧地図の保存文字列は読み直しても同じ")
	var with_field := original.duplicate(true)
	with_field[Backdrop.FIELD] = {"image": "./x.png"}
	var text := BattleMap.dict_to_text(_setup_map(with_field).to_dict())
	_check(text.contains("\"backdrop\": {\"image\":\"./x.png\"}") and not text.contains(Backdrop.SOURCE), "ゲーム用の地図には参照だけを書く")
	_check(int(_setup_map(with_field).to_dict().version) == 1, "地図の版は1のまま")


func _setup_map(model: Dictionary) -> BattleMap:
	var m := BattleMap.new()
	m.setup(model, Loader.load_json("res://data/terrains.json"), Loader.load_json("res://data/rules.json"), preload("res://scripts/library.gd").load_objects())
	return m


# 設定→保存→閉じる→開き直す。解除と元に戻すも確かめる。
func _check_editor(authored: String, picked: String) -> String:
	var editor := preload("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	if not _check(editor._read_tab(authored, false) >= 0, "マップエディターで地図を開ける"):
		editor.free()
		return ""
	var panel := MapPanel.new()
	panel.editor = editor
	_check(not panel.set_backdrop_file(_folder.path_join("pick/none.png")).is_empty(), "無いファイルは選べない")
	_write_text(_folder.path_join("pick/fake.png"), "not png")
	_check(not panel.set_backdrop_file(_folder.path_join("pick/fake.png")).is_empty(), "PNGとして開けないファイルは選べない")
	_check(editor.map.backdrop_image.is_empty(), "選べなかったときは地図を変えない")
	var expected := Backdrop.ref_for_bytes(FileAccess.get_file_as_bytes(picked))
	_check(panel.set_backdrop_file(picked).is_empty() and editor.map.backdrop_image == expected and editor.dirty,
		"透過PNGを選ぶと遠景になり、未保存になる")
	editor.sync_backdrop()
	_check(editor.backdrop.visible and editor.backdrop.has_image(), "斜め表示の編集画面に遠景を出す（下見）")
	editor.set_view_mode("top")
	editor.sync_backdrop()
	_check(not editor.backdrop.visible, "真上表示では遠景を出さない")
	editor.set_view_mode("iso")
	editor.sync_backdrop()
	_check(editor.backdrop.visible, "斜め表示に戻すと遠景が出る")
	var work_dir := _folder.path_join("editor")
	DirAccess.make_dir_recursive_absolute(work_dir)
	var work := work_dir.path_join("遠景.work.json")
	var game := work_dir.path_join("遠景.json")
	var leaf := expected.trim_prefix("./")
	_check(editor._save(work), "作業ファイルに保存できる")
	var work_model: Dictionary = Loader.load_json(work)
	_check(Backdrop.image_ref(work_model) == expected and not work_model.has(Backdrop.SOURCE)
		and FileAccess.get_file_as_bytes(work_dir.path_join(leaf)) == FileAccess.get_file_as_bytes(picked),
		"作業ファイルに相対参照を書き、画像を隣にコピーする")
	_check(editor.map.backdrop_source == work_dir.path_join(leaf), "保存後は隣にコピーした画像を読む")
	_check(editor._export_map(game), "ゲーム用の地図を書き出せる")
	var game_model: Dictionary = Loader.load_json(game)
	_check(Backdrop.image_ref(game_model) == expected and not game_model.has(Backdrop.SOURCE) and int(game_model.version) == 1,
		"ゲーム用の地図にも相対参照だけを書く（版1のまま）")
	# 閉じて開き直す
	_check(editor.close_tab(editor.doc_i, true), "地図を閉じる")
	editor.sync_backdrop()
	_check(not editor.backdrop.visible, "地図を閉じたら遠景も消す")
	_check(editor._read_tab(game, false) >= 0 and editor.map.backdrop_image == expected
		and editor.map.backdrop_source == work_dir.path_join(leaf), "開き直すと同じ遠景が戻る")
	editor.sync_backdrop()
	_check(editor.backdrop.visible and editor.backdrop.has_image(), "開き直した地図でも遠景を出す")
	# 解除と元に戻す
	panel.clear_backdrop()
	editor.sync_backdrop()
	_check(editor.map.backdrop_image.is_empty() and not editor.backdrop.visible, "解除すると遠景が消える")
	var cleared := work_dir.path_join("解除.json")
	_check(editor._export_map(cleared) and not Loader.load_json(cleared).has(Backdrop.FIELD), "解除した地図は遠景の欄を書かない")
	editor.undo()
	editor.sync_backdrop()
	_check(editor.map.backdrop_image == expected and editor.backdrop.visible, "元に戻すで遠景が戻る")
	editor.redo()
	_check(editor.map.backdrop_image.is_empty(), "やり直すで再び解除")
	editor.queue_free()
	await process_frame
	return game


func _check_battle(path: String, expect_image: bool, label: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 4, "y": 4, "facing": [1, 0], "troops": [], "hold": true},
			{"team": 1, "leader": "soldier", "x": 18, "y": 14, "facing": [-1, 0], "troops": [], "hold": true}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	var ok: bool = battle.sim != null and battle.backdrop.has_image() == expect_image and battle.backdrop.visible == expect_image
	_check(ok, label)
	if ok and expect_image:
		_check(battle.backdrop.layer < 0 and battle.backdrop.get_parent() == battle, "遠景は戦場より奥の層に置く")
		var map = battle.sim.map
		_check(not map.backdrop_image.is_empty() and map.heights.size() == map.width * map.height, "遠景は地図の計算には加わらない")
	bridge.battle_request = {}


# 画像が欠けても、編集も戦闘も遠景なしで続ける。
func _check_missing(game: String) -> void:
	var lone := _folder.path_join("missing")
	DirAccess.make_dir_recursive_absolute(lone)
	var copy := lone.path_join("欠落.json")
	DirAccess.copy_absolute(game, copy)
	var model: Dictionary = Loader.load_json(copy)
	Backdrop.attach_origin(model, copy)
	_check(not Backdrop.issue(model, copy).is_empty(), "欠けた遠景は警告の文字列を返す")
	var plan := Backdrop.plan_map(model)
	_check(plan.problem.is_empty() and plan.missing and plan.sheets.is_empty() and Backdrop.has_reference(model),
		"欠けていても保存は止めず、参照を残す")
	var m := _setup_map(model)
	_check(m.width == 24 and Backdrop.read_image(m.backdrop_source) == null, "欠けた地図も読み込める")


func _check_missing_battle(game: String) -> void:
	await _check_battle(_folder.path_join("missing/欠落.json"), false, "遠景が欠けた地図でも戦闘を始められる（遠景なし）")


# 作品へ書き出して別の場所へ移しても、作品の中の画像を読む。
func _check_relocation(game: String, picked: String) -> void:
	await _check_missing_battle(game)
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.bases[0].maps.default = game
	var out := _folder.path_join("out")
	if not _check(doc.export_portable(out) == OK, "遠景つきの地図を作品へ書き出せる"):
		print(doc.problem)
		return
	var received := _folder.path_join("received")
	_check(DirAccess.rename_absolute(out, received) == OK, "作品フォルダーを別の場所へ移す")
	var leaf := Backdrop.ref_for_bytes(FileAccess.get_file_as_bytes(picked)).trim_prefix("./")
	for path: String in [picked, game.get_base_dir().path_join(leaf)]:
		DirAccess.rename_absolute(path, path + ".offline")
	var target := Document.new()
	if not _check(target.open(received.path_join("シナリオ.json")) == OK, "移した作品を開ける"):
		print(target.problem)
		return
	var portable: String = target.data.bases[0].maps.default
	var model: Dictionary = Loader.load_json(portable)
	_check(portable.begins_with(received) and Backdrop.has_reference(model)
		and FileAccess.file_exists(portable.get_base_dir().path_join(leaf)), "作品の中の地図の隣に遠景がある")
	await _check_battle(portable, true, "元の画像が無くても、移した作品の遠景を読む")
	for path: String in [picked, game.get_base_dir().path_join(leaf)]:
		DirAccess.rename_absolute(path + ".offline", path)


func _write_png(path: String, color: Color) -> void:
	var image := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.fill_rect(Rect2i(0, 24, 64, 8), Color(0, 0, 0, 0))
	image.save_png(path)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
