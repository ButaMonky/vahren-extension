# 自作の連番PNGを素材画面から登録し、地図・作品を別の環境で点検する。
extends SceneTree

const Library := preload("res://scripts/library.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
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

	if expectation == "portable":
		var reuse: Dictionary = tool.tracks()[0].duplicate(true)
		reuse.paths = []
		tool.tracks().append(reuse)
		var raw_id := asset_id + "_raw"
		var raw := _add_raw_sequence(world_path, raw_id, library, original)
		_check(raw, "横シートと同じ2コマを別IDの生の連番としても用意する")
		if raw:
			var sequence: Dictionary = reuse.duplicate(true)
			sequence.anim = raw_id
			tool.tracks().append(sequence)
	var single := exchange.path_join("single")
	DirAccess.make_dir_recursive_absolute(single)
	var map_path := single.path_join("sprite-map.json")
	if not _check(editor._export_map(map_path), "制作した地図を単体でゲーム用に書き出す"):
		return
	var doc := Document.new()
	if not _check(doc.open("res://data/strategy/city_workshop.json") == OK, "戦略作品を開く"):
		return
	doc.data.bases[0].maps.default = map_path
	if not _check(doc.export_portable(exchange.path_join("strategy")) == OK, "その地図を参照する戦略作品を書き出す"):
		print(doc.problem)
		return
	if expectation == "portable":
		_check(_sheet_count(single) == 1, "単体地図は参照が3本あっても同じシートは1枚だけ同梱する")
		_check(_sheet_count(exchange.path_join("strategy/assets")) == 1, "戦略作品は参照するアニメのシートを1枚だけ同梱する")
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(map_path))
		var tracks: Array = saved.gimmick_scripts.values()[0].tracks
		var saved_foot: Array = tracks[2].get("sprite_asset", {}).get("foot", [0, 0]) if tracks.size() == 3 else [0, 0]
		_check(tracks.size() == 3 and Vector2(float(saved_foot[0]), float(saved_foot[1])) == Vector2(5, 19)
			and tracks[2].get("sprite_asset", {}).get("frames") == 2
			and tracks[2].get("sprite_asset", {}).get("sheet") == tracks[0].get("sprite_asset", {}).get("sheet")
			and tracks[0].get("fps") == tool.tracks()[0].fps, "連番でもコマ数・足元・台本の速さとIDを残す")
		var packed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(exchange.path_join("strategy").path_join(Assets.FILE_NAME)))
		_check(String(packed.bases[0].maps.default).begins_with("./assets/"), "戦略作品の標準戦場を同梱地図に置き換えた")
		_check_export_collision(editor, single)
		_check_project_map(doc, single)
		_check_escaping_path(doc, saved, single)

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
	if expectation == "portable":
		_check_legacy_map(editor)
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
	var missing := phase == "missing-image" and expectation == "portable"
	var want := installed or (expectation == "portable" and not missing)
	_check(not available.is_empty() if installed else available.is_empty(),
		"このプロジェクトに期待した状態の素材がある")
	if installed and expectation == "portable":
		var local_path := "res://library".path_join(manifest.world).path_join(manifest.image)
		var other := Image.create_empty(2 * SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		other.fill(Color.GREEN)
		_check(other.save_png(local_path) == OK and Library.load_anim(asset_id)._img.get_pixel(8, 8).is_equal_approx(Color.GREEN),
			"受け手では同じIDの別の緑色画像が本当に登録されている")
	var map_path := exchange.path_join("single/sprite-map.json")
	var strategy := exchange.path_join("strategy").path_join(Assets.FILE_NAME)
	var doc := Document.new()
	if not _check(doc.open(strategy, false, missing) == OK, "別の環境で出力済みの戦略作品を開く"):
		print(doc.problem)
		return
	var scope := JSON.stringify(doc.asset_issues())
	_check(scope.contains(asset_id) == missing and (not missing or (scope.contains("点検用のコマ送り") and scope.contains("トラック1"))),
		"作品検査はシートがない場合に素材IDとギミック名を案内する")
	print("作品検査：固有IDの案内 ", scope.contains(asset_id))
	var strategic_stage := _strategy_stage(doc)
	if not _check(String(strategic_stage.get("map", "")).begins_with(strategy.get_base_dir().path_join("assets") + "/"),
			"戦略の通常出撃が作品内に移した地図を選ぶ"):
		return
	for pair: Array in [["単体地図", map_path, {}], ["戦略作品内の地図", String(strategic_stage.map), strategic_stage]]:
		var result := await _battle(pair[1], pair[2])
		_check(_matches(result.frames) if want else _fallback(result.frames),
			pair[0] + ("：固有色とコマを表示" if want else "：固有色の代わりに共通の岩を表示"))
		var warnings: String = result.warnings
		_check(warnings.contains(asset_id) == missing and (not missing or (warnings.contains("点検用のコマ送り") and warnings.contains("トラック1"))),
			pair[0] + "：地図検査はシートがない場合に素材IDとギミック名を案内する")
		print(phase, " ", pair[0], " ", result.frames, " 地図検査：固有IDの案内 ", String(result.warnings).contains(asset_id))
	if phase == "clean" and expectation == "portable":
		await _check_battle_switch(map_path)
		await _resave_and_show(map_path, doc)
	if missing:
		var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
		root.add_child(editor)
		await _render()
		_check(editor.open_tab(map_path) >= 0 and editor._notice.contains(asset_id)
			and editor._notice.contains("トラック1"), "地図編集で開いたときも欠けたトラックを案内する")
		editor.queue_free()
		await process_frame


# 地図と同じフォルダーの画像だけを数える。
func _sheet_count(folder: String) -> int:
	var count := 0
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension().to_lower() == "png":
			count += 1
	return count


# 連番形式の定義が残る旧ライブラリも、同じシートにまとめられる。
func _add_raw_sequence(world_path: String, id: String, library: Dictionary, original: PackedStringArray) -> bool:
	var files: Array[String] = []
	for i: int in original.size():
		var relative := "anims/%s_%d.png" % [id, i]
		if DirAccess.copy_absolute(original[i] + ".away", ProjectSettings.globalize_path(world_path.path_join(relative))) != OK:
			return false
		files.append(relative)
	library.anims[id] = {"sequence": files, "foot": [5, 19], "fps": 19}
	var output := FileAccess.open(world_path.path_join("library.json"), FileAccess.WRITE)
	if output == null:
		return false
	output.store_string(JSON.stringify(library))
	output.close()
	return true


# 同名の画像が違う場合は、既存地図と画像の両方を残す。
func _check_export_collision(editor: Node, single: String) -> void:
	var collision := exchange.path_join("collision")
	DirAccess.make_dir_recursive_absolute(collision)
	for file: String in DirAccess.get_files_at(single):
		if file.get_extension() != "png":
			continue
		var target := collision.path_join(file)
		var picture := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
		picture.fill(Color.GREEN)
		picture.save_png(target)
		var old_texture := FileAccess.get_sha256(target)
		var existing := collision.path_join("preserved.json")
		var map := FileAccess.open(existing, FileAccess.WRITE)
		map.store_string("もとの地図")
		map.close()
		_check(not editor._export_map(existing) and FileAccess.get_file_as_string(existing) == "もとの地図"
			and FileAccess.get_sha256(target) == old_texture, "名前の衝突では既存地図と既存画像を書き換えない")


# ゲーム内の相対名で開いている自作地図も、素材があれば作品へ移す。
func _check_project_map(doc, single: String) -> void:
	var inside := "maps/" + asset_id
	var folder := ProjectSettings.globalize_path("res://data/".path_join(inside))
	DirAccess.make_dir_recursive_absolute(folder)
	for file: String in DirAccess.get_files_at(single):
		DirAccess.copy_absolute(single.path_join(file), folder.path_join(file))
	var before: String = doc.data.bases[0].maps.default
	doc.data.bases[0].maps.default = inside.path_join("sprite-map.json")
	var target := exchange.path_join("strategy-from-project")
	var result: bool = doc.export_portable(target) == OK
	doc.data.bases[0].maps.default = before
	_check(result and _sheet_count(target.path_join("assets")) == 1, "ゲーム内相対名の自作地図と画像も作品へ同梱する")


# この画像が隣のフォルダーに本当にあっても、そこへ登る参照は許さない。
func _check_escaping_path(doc, model: Dictionary, single: String) -> void:
	var invalid := exchange.path_join("invalid")
	DirAccess.make_dir_recursive_absolute(invalid)
	var entry: Dictionary = model.gimmick_scripts.values()[0].tracks[0].sprite_asset
	var path := invalid.path_join("invalid.json")
	var external := single.path_join(String(entry.sheet).get_file())
	entry.sheet = "./../single/" + external.get_file()
	var output := FileAccess.open(path, FileAccess.WRITE)
	output.store_string(JSON.stringify(model))
	output.close()
	var before: String = doc.data.bases[0].maps.default
	doc.data.bases[0].maps.default = path
	var issues: Array = doc.asset_issues()
	var target := exchange.path_join("invalid-out")
	var refused: bool = doc.export_portable(target) != OK
	doc.data.bases[0].maps.default = before
	_check(FileAccess.file_exists(external) and refused and not DirAccess.dir_exists_absolute(target)
		and JSON.stringify(issues).contains(asset_id), "別フォルダーを読む地図を案内し、書き出しを止める")


# 本体の橋のアニメだけを使う旧地図は、そのまま書き出す。
func _check_legacy_map(editor: Node) -> void:
	var original := "res://data/maps/town_workshop.json"
	var folder := exchange.path_join("stock")
	DirAccess.make_dir_recursive_absolute(folder)
	var target := folder.path_join("stock.json")
	_check(editor.open_tab(original) >= 0 and editor._export_map(target) and _sheet_count(folder) == 0
		and FileAccess.get_sha256(target) == FileAccess.get_sha256(original),
		"既定の素材を使う旧地図を読み直し、画像追加やJSONの変更がない")


# 別環境で地図を下見し、別名の作業ファイルや作品から出し直しても素材を保つ。
func _resave_and_show(map_path: String, doc) -> void:
	var editor := (load("res://scenes/editor.tscn") as PackedScene).instantiate()
	root.add_child(editor)
	await _render()
	var moved := exchange.path_join("receiver-input")
	DirAccess.make_dir_recursive_absolute(moved)
	for file: String in DirAccess.get_files_at(map_path.get_base_dir()):
		DirAccess.copy_absolute(map_path.get_base_dir().path_join(file), moved.path_join(file))
	if not _check(editor.open_tab(moved.path_join(map_path.get_file())) >= 0, "同梱素材ごと移した単体地図を編集画面で開く"):
		return
	editor.set_mode("gimmick")
	editor.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.5,
		"centers": {"top": Vector2(16,12), "iso": Vector2(16,12)},
		"zooms": {"top": 0.95, "iso": 0.88}})
	editor.minimap.hide()
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	var captures: Array[bool] = []
	for i in TICKS.size():
		tool.seek(float(TICKS[i]) / 30.0)
		await _render()
		await _render()
		var image := root.get_texture().get_image()
		for kind: String in ["top", "iso"]:
			var box: Rect2 = editor.split_view.area(kind)
			var rect := Rect2i(box).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
			captures.append(_has_color(image, rect, Color("#" + COLOR[i])))
	_check(captures == [true, true, true, true], "受け手の真上と斜めの画面に2コマの固有画素が出る")
	print("受け手の真上・斜め ", captures)
	tool.stop()
	tool.select(0)
	if not _check(_press(tool._props, "コマと道筋を編集…"), "受け手がコマと道筋の編集を開く"):
		return
	var animation: ConfirmationDialog
	for candidate: ConfirmationDialog in editor._ui.find_children("*", "ConfirmationDialog", true, false):
		if candidate.title == "アニメーションのコマと道筋":
			animation = candidate
			break
	if not _check(animation != null and animation.textures.size() == 2
			and animation.textures[0].get_image().get_pixel(8, 8).to_html(false) == COLOR[0],
			"受け手のコマ編集にも同梱の2枚が表示される"):
		return
	animation.sequence.select(1)
	if not _check(_press(animation, "前へ"), "2コマ目を先頭へ動かす"):
		return
	animation.confirmed.emit()
	animation.hide()
	var edited: Dictionary = tool.tracks()[0]
	_check(edited.frames == [1, 0], "適用すると台本のコマ順が変わる")

	var work := exchange.path_join("receiver-work")
	var again := exchange.path_join("receiver-output")
	DirAccess.make_dir_recursive_absolute(work)
	DirAccess.make_dir_recursive_absolute(again)
	var work_path := work.path_join("sprite.work.json")
	if not _check(editor._save(work_path) and _sheet_count(work) == 1, "別名の作業ファイルも参照画像を保存する"):
		return
	_check(not FileAccess.get_file_as_string(work_path).contains("_sprite_origin"), "作業ファイルに送り手の絶対パスを保存しない")
	editor.close_tab(editor.doc_i, true)
	if not _check(editor.open_tab(work_path) >= 0, "別名の作業ファイルを再度開く"):
		return
	var again_map := again.path_join("again.json")
	_check(editor._export_map(again_map) and _sheet_count(again) == 1, "開き直した作業地図を書き出してもシートは1枚")
	for folder: String in [moved, work]:
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() == "png":
				DirAccess.rename_absolute(folder.path_join(file), folder.path_join(file + ".away"))
	_check(_sheet_count(moved) == 0 and _sheet_count(work) == 0, "再出力元の2フォルダーからシートを外した")
	editor.queue_free()
	await _render()
	var again_battle := await _battle(again_map)
	_check(_matches(again_battle.frames, [1, 0]), "別名保存から再出力した地図で入れ替えた2コマを描く")
	var again_scenario := exchange.path_join("receiver-strategy")
	var ok: bool = doc.export_portable(again_scenario) == OK
	_check(ok and _sheet_count(again_scenario.path_join("assets")) == 1, "移動後の戦略作品を再出力してもシートは1枚")
	if ok:
		var original_map: String = doc.data.bases[0].maps.default
		var original_dir := original_map.get_base_dir()
		var withdrawn: PackedStringArray = []
		for file: String in DirAccess.get_files_at(original_dir):
			if file.begins_with("gimmick-sprite-") and file.get_extension() == "png":
				var old := original_dir.path_join(file)
				if DirAccess.rename_absolute(old, old + ".away") == OK:
					withdrawn.append(old)
		_check(withdrawn.size() == 1, "再出力前の戦略作品からシートを外した")
		var reloaded := Document.new()
		if _check(reloaded.open(again_scenario.path_join(Assets.FILE_NAME)) == OK, "戦略作品の再出力を開く"):
			var stage := _strategy_stage(reloaded)
			if _check(String(stage.get("map", "")).begins_with(again_scenario.path_join("assets") + "/"),
					"再出力した戦略作品で新しい地図へ通常の出撃が可能"):
				var replay := await _battle(String(stage.map), stage)
				_check(_matches(replay.frames), "再出力された戦略作品の戦闘も同じ2コマ")
		for file: String in withdrawn:
			DirAccess.rename_absolute(file + ".away", file)


# 2画面のそれぞれに、彩色した領域が実際に描かれていることを確かめる。
func _has_color(image: Image, region: Rect2i, color: Color) -> bool:
	for y in range(region.position.y, region.end.y, 2):
		for x in range(region.position.x, region.end.x, 2):
			var found := image.get_pixel(x, y)
			if absf(found.r - color.r) < 0.03 and absf(found.g - color.g) < 0.03 and absf(found.b - color.b) < 0.03:
				return true
	return false


# 戦略の出撃から、地図と部隊を通常どおり選ぶ。
func _strategy_stage(doc) -> Dictionary:
	var core = StrategyData.make_core(doc.data)
	core.new_game(711)
	if not core.persons.has("keeper") or not core.bases.has("workshop_west"):
		return {}
	# 単体地図と同じ照明で実画素を比べるため、通常出撃も晴れにそろえる。
	var region: String = core.bases.workshop_west.region
	core.weather[region] = "clear"
	var sortie: Dictionary = core.make_attack(["keeper"], "workshop_west")
	return StrategyBattle.build_stage(core, sortie, "attack")


# 戦闘を始めた地図と、同じIDで別のシートを持つ地図を順に描く。
func _check_battle_switch(map_path: String) -> void:
	var colors := ["ff8931", "706cff"]
	var relative := "maps/" + asset_id + "_arrive"
	var folder := ProjectSettings.globalize_path("res://data/".path_join(relative))
	DirAccess.make_dir_recursive_absolute(folder)
	var atlas := Image.create_empty(SIZE.x * 2, SIZE.y, false, Image.FORMAT_RGBA8)
	for i: int in colors.size():
		atlas.fill_rect(Rect2i(i * SIZE.x, 0, SIZE.x, SIZE.y), Color("#" + colors[i]))
	if not _check(atlas.save_png(folder.path_join("arrive.png")) == OK, "別の2色を描く切り替え先シートを用意する"):
		return
	var model: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(map_path))
	for event: Dictionary in model.gimmick_scripts.values():
		for track: Dictionary in event.tracks:
			if track.has("sprite_asset"):
				track.sprite_asset.sheet = "./arrive.png"
	var output := FileAccess.open(folder.path_join("arrive.json"), FileAccess.WRITE)
	output.store_string(JSON.stringify(model))
	output.close()
	var stage := _battle_stage(map_path)
	stage.events = [{"when": {"type": "time", "t": 5.0 / 30.0},
		"do": [{"type": "switch_map", "map": relative.path_join("arrive.json"), "mode": "keep"}]}]
	var check := await _battle(map_path, stage, [1, 7, 9], true)
	var frames: Array = check.frames
	var before: bool = frames[0].get("frame") == 0 and frames[0].get("texture") == COLOR[0] and frames[0].get("pixel") == COLOR[0]
	_check(before and check.switches == 1 and frames[1].get("texture") == colors[1] and frames[1].get("pixel") == colors[1]
		and frames[2].get("texture") == colors[0] and frames[2].get("pixel") == colors[0]
		and not String(check.warnings).contains(asset_id),
		"戦闘中の地図切替で元の絵を外し、同じIDの新しい画像の2コマを描く")
	print("戦闘中の地図切替 ", check)


# 地図試戦と切り替え試験で使う部隊を用意する。
func _battle_stage(map_path: String) -> Dictionary:
	return {"map": map_path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 30, "y": 21, "facing": [-1, 0], "troops": []}]}


# 実際の戦闘画面を、同じ戦場とコマまで進める。
func _battle(map_path: String, strategy_stage: Dictionary = {}, ticks: Array = TICKS, wait_for_flash := false) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": _battle_stage(map_path) if strategy_stage.is_empty() else strategy_stage}
	var battle := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(battle)
	battle.camera.make_current()
	battle.set_process(false)
	battle.paused = true
	var frames: Array[Dictionary] = []
	for tick: int in ticks:
		while battle.sim.tick < tick:
			battle.sim.step()
			battle.view.on_step()
		battle._process(0.0)
		if wait_for_flash and battle.sim.map_switches > 0:
			battle._process(2.0)
			battle._process(2.0)
		await _render()
		frames.append(_sprite(battle.gimmick_view))
	var warnings := JSON.stringify(MapCheck.run(battle.sim.map))
	var switches: int = battle.sim.map_switches
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame
	return {"frames": frames, "warnings": warnings, "switches": switches}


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
		return {"frames": sprite.hframes, "frame": sprite.frame, "texture": seen.to_html(false), "offset": sprite.offset,
			"pixel": visible_pixel.to_html(false), "visible": sprite.visible}
	return {}


func _matches(frames: Array, order := [0, 1]) -> bool:
	if frames.size() != COLOR.size():
		return false
	for i in frames.size():
		var sample: Dictionary = frames[i]
		var source: int = order[i]
		if (not sample.get("visible", false) or sample.get("frames") != 2
				or sample.get("frame") != source or sample.get("texture") != COLOR[source] or sample.get("offset") != Vector2(-12, -23)):
			return false
		var expected := Color("#" + COLOR[source])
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
