# 移設した戦場の書体を壊し、ふだんの作品検査と素材選択で修復する。
# 元の素材を隠した再配布先から出撃し、日本語の字形と画面に描いた文字粒子を確かめる。
extends "res://tests/editor_issue_1426_battle_cutscene_audio_repair.gd"

const Presets := preload("res://scripts/strategy/cutscene_gpu_presets.gd")
const TextSource := preload("res://scripts/strategy/cutscene_gpu_text.gd")
const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const BASE_ID := "workshop_city"
const GIMMICK_ID := "canal_warning"
const TRACK_ID := "gate_title_particles"
const TITLE_TEXT := "星の門"
const BROKEN_BYTES := "damaged after packaging"

# 試験だけで使う自作の書体。3文字の字形と書体名が異なる二組を用意する。
const ORIGINAL_TTF := (
	"AAEAAAAKAIAAAwAgT1MvMnVN42oAAAEoAAAAYGNtYXBmNMZXAAABlAAAAERnbHlmSxbn1QAAAeQAAAE8aGVhZC338QUAAACs" +
	"AAAANmhoZWEHQQOuAAAA5AAAACRobXR4BM4AggAAAYgAAAAKbG9jYQDXAGcAAAHYAAAACm1heHAADQAiAAABCAAAACBuYW1l" +
	"ULzYMQAAAyAAAAC9cG9zdAADAAAAAAPgAAAAIAABAAAAAQAAQQ/ZPl8PPPUAAwPoAAAAAOV6VoAAAAAA5XpWgABfACgDjgL9" +
	"AAAAAwACAAAAAAAAAAEAAANS/2oAAAPoAF8AWgOOAAEAAAAAAAAAAAAAAAAAAAABAAEAAAAEACAACAAAAAAAAgAAAAAAAAAA" +
	"AAAAAAAAAAAAAwPoAZAABQAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAIAAAAAAAAAAAAAPz8/PwAA" +
	"MG6VgANS/2oAAANSAJYAAAAAAAAAAAAAAAAAAAAgAAAD6AAAAF8AggCHAAAAAAACAAAAAwAAABQAAwABAAAAFAAEADAAAAAI" +
	"AAgAAgAAMG5mH5WA//8AADBuZh+VgP//z5SZ4mqDAAEAAAAAAAAAAAAAAAAAOQBnAJ4AAAAIAF8AKAOOAuQAAwAHAAsADwAT" +
	"ABcAGwAfAAATNSEVJTUhFQU1MxUhNTMVBTUhFQU1IRUFNSEVJREzEXgC+P0IAvj9CFACWFD9MAKy/Y8CMP1OAy/+QVUCElVV" +
	"fVVVfdLS0tLXVVWCVVWRWloeAZr+ZgAGAIIAZANmAoUAAwAHAAsADwATABcAABM1IRUlNSEVATUhFSU1MxUlETMRBREzEbQC" +
	"bP7AAWj9bAFo/mZVAjpV/nBVAUVVVetVVf40VVVL0tKWARj+6IwBfP6EAAgAhwAtA2EC/QADAAcACwAPABMAFwAbAB8AADcR" +
	"MxEhETMRATUhFTM1IRUFNSEVMzUhFSU1MxUzNTMVh1UCMFX9JgExeAEx/SYBMXgBMf4MS3hLLQLQ/TAC0P0wAnZaWlpapVBQ" +
	"UFAK0tLS0gAAAAAGAE4AAQAAAAAAAQAQAAAAAQAAAAAAAgAHABAAAQAAAAAABgAOABcAAwABBAkAAQAgACUAAwABBAkAAgAO" +
	"AEUAAwABBAkABgAcAFNWYWhyZW4gRml4dHVyZSAxUmVndWxhclZhaHJlbkZpeHR1cmUxAFYAYQBoAHIAZQBuACAARgBpAHgA" +
	"dAB1AHIAZQAgADEAUgBlAGcAdQBsAGEAcgBWAGEAaAByAGUAbgBGAGkAeAB0AHUAcgBlADEAAAAAAwAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAA==")
const REPLACEMENT_TTF := (
	"AAEAAAAKAIAAAwAgT1MvMnVN42oAAAEoAAAAYGNtYXBmNMZXAAABlAAAAERnbHlmcKfySwAAAeQAAAE8aGVhZC4Z8QUAAACs" +
	"AAAANmhoZWEHYwOPAAAA5AAAACRobXR4BNQAkAAAAYgAAAAKbG9jYQDXAGcAAAHYAAAACm1heHAADQAiAAABCAAAACBuYW1l" +
	"Ub3aMQAAAyAAAAC9cG9zdAADAAAAAAPgAAAAIAABAAAAAQAA81fAdF8PPPUAAwPoAAAAAOV6VoAAAAAA5XpWgABiACgDrQL9" +
	"AAAAAwACAAAAAAAAAAEAAANS/2oAAAPoAGIAOwOtAAEAAAAAAAAAAAAAAAAAAAABAAEAAAAEACAACAAAAAAAAgAAAAAAAAAA" +
	"AAAAAAAAAAAAAwPoAZAABQAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAIAAAAAAAAAAAAAPz8/PwAA" +
	"MG6VgANS/2oAAANSAJYAAAAAAAAAAAAAAAAAAAAgAAAD6AAAAGIAkACKAAAAAAACAAAAAwAAABQAAwABAAAAFAAEADAAAAAI" +
	"AAgAAgAAMG5mH5WA//8AADBuZh+VgP//z5SZ4mqDAAEAAAAAAAAAAAAAAAAAOQBnAJ4AAAAIAGIAKAOtAuQAAwAHAAsADwAT" +
	"ABcAGwAfAAATNSEVJTUhFQU1MxUhNTMVBTUhFQU1IRUFNSEVJREzEaQC//0LAv/892ECR2H9DQK5/X0CN/07Azb+PHgCElVV" +
	"fVVVfdLS0tLXVVWCVVWRWloeAZr+ZgAGAJAAZAOYAoUAAwAHAAsADwATABcAABM1IRUlNSEVATUhFSU1MxUlETMRBREzEc8C" +
	"c/7MAW/9PwFv/mVnAjVs/k11AUVVVetVVf40VVVL0tKWARj+6IwBfP6EAAgAigAtA6AC/QADAAcACwAPABMAFwAbAB8AADcR" +
	"MxEhETMRATUhFTM1IRUFNSEVMzUhFSU1MxUzNTMVipEB9JH9HwE4cQE4/REBOHEBOP4GXGdcLQLQ/TAC0P0wAnZaWlpapVBQ" +
	"UFAK0tLS0gAAAAAGAE4AAQAAAAAAAQAQAAAAAQAAAAAAAgAHABAAAQAAAAAABgAOABcAAwABBAkAAQAgACUAAwABBAkAAgAO" +
	"AEUAAwABBAkABgAcAFNWYWhyZW4gRml4dHVyZSAyUmVndWxhclZhaHJlbkZpeHR1cmUyAFYAYQBoAHIAZQBuACAARgBpAHgA" +
	"dAB1AHIAZQAgADIAUgBlAGcAdQBsAGEAcgBWAGEAaAByAGUAbgBGAGkAeAB0AHUAcgBlADIAAAAAAwAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAA==")


# 書体の破損を起こすまでの準備と、再配布した作品での試遊を順に実行する。
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "文字粒子の描画を確かめるため、画面つきで実行する")
	else:
		_folder = ProjectSettings.globalize_path("user://battle-font-repair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
		if _check(DirAccess.make_dir_recursive_absolute(_folder) == OK, "試験専用のフォルダーを作る"):
			await _exercise_font_repair()
			_clear_font_fixture(_folder)
	print("戦場の同梱書体の修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 二種類の書体と戦場を作り、同梱した書体だけを移設後に壊す。
func _exercise_font_repair() -> void:
	var original := _folder.path_join("original.ttf")
	var replacement := _folder.path_join("replacement.ttf")
	if not _check(_write_font(original, ORIGINAL_TTF) and _write_font(replacement, REPLACEMENT_TTF),
			"元の書体と差し替え書体を試験専用フォルダーに用意する"):
		return
	var original_sha := FileAccess.get_sha256(original)
	var replacement_sha := FileAccess.get_sha256(replacement)
	var gpu := Presets.make("text")
	gpu.emitter.text.value = TITLE_TEXT
	gpu.emitter.text.font = "./original.ttf"
	gpu.emitter.erase("wipe")
	var text_options: Dictionary = gpu.emitter.text
	var original_mask := _fixture_mask(text_options, original)
	var replacement_mask := _fixture_mask(text_options, replacement)
	if not _check(not original_sha.is_empty() and not replacement_sha.is_empty() and original_sha != replacement_sha
			and original_mask != null and replacement_mask != null
			and original_mask.get_used_rect().has_area() and replacement_mask.get_used_rect().has_area()
			and original_mask.get_data() != replacement_mask.get_data(),
			"両書体に星・の・門の字形があり、字形の透過画像が異なる"):
		return
	var map_path := _folder.path_join("field.json")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmicks = [GIMMICK_ID]
	map.gimmick_scripts = {GIMMICK_ID: {"start": {"type": "time", "t": 0.0}, "tracks": [
		{"type": "cutscene", "shot": {"duration": 2.0, "tracks": [
			{"id": TRACK_ID, "kind": "gpu_particle", "start": 0.0, "end": 2.0, "gpu": gpu},
		]}},
	]}}
	_write(map_path, JSON.stringify(map))
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	for base: Dictionary in doc.data.bases:
		if base.id == BASE_ID:
			base.maps.default = map_path
	doc.data.events[0].start = "siege"
	var out := _folder.path_join("package")
	if not _check(doc.export_portable(out) == OK, "戦場演出の書体を同梱して配布する　" + doc.problem):
		return
	var moved := _folder.path_join("moved")
	if not _check(DirAccess.rename_absolute(out, moved) == OK
			and DirAccess.rename_absolute(original, original + ".offline") == OK, "配布物を移設し、元の書体を隠す"):
		return
	var manifest := moved.path_join(Document.Assets.FILE_NAME)
	var portable := Document.new()
	if not _check(portable.open(manifest) == OK, "元の書体を隠しても移設先で作品を開く　" + portable.problem):
		return
	var bundled_map := _battle_map(portable.data)
	var loaded: Dictionary = Loader.load_all({"map": bundled_map})
	var broken: String = loaded.map.gimmick_scripts[GIMMICK_ID].tracks[0].shot.tracks[0].gpu.emitter.text.font
	if not _check(broken.begins_with(moved + "/assets/") and FileAccess.get_sha256(broken) == original_sha,
			"試験用配布先の書体が元の書体と同じ内容である"):
		return
	_write(broken, BROKEN_BYTES)
	var damaged := Document.new()
	if not _check(damaged.open(manifest) != OK and broken in damaged.problem
			and FileAccess.file_exists(broken), "通常読込が、ファイルのある壊れた同梱書体のパスを示して止まる　" + damaged.problem):
		return
	await _repair_font_package(manifest, moved, bundled_map, broken, replacement, replacement_sha, replacement_mask)


# 埋め込んだ試験書体を同梱できるファイルにする。
func _write_font(path: String, encoded: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(Marshalls.base64_to_raw(encoded))
	var result := file.get_error()
	file.close()
	return result == OK


# 試験書体だけで日本語3文字を描けることを確かめ、比較する字形の画像を作る。
func _fixture_mask(options: Dictionary, path: String) -> Image:
	var font := Gpu.load_font(path)
	if font == null:
		return null
	for codepoint in TITLE_TEXT.length():
		if not font.has_char(TITLE_TEXT.unicode_at(codepoint)):
			return null
	var texture := TextSource.texture(options, font)
	return texture.get_image() if texture != null else null


# 作者画面で対象の帯と書体欄を選び、修復した作品を保存し直す。
func _repair_font_package(manifest: String, old_package: String, map_path: String, broken: String,
		replacement: String, replacement_sha: String, expected_mask: Image) -> void:
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	editor._load(manifest)
	await process_frame
	# 読み込み直後の案内を閉じ、メニューで開き直した検査を使う。
	var initial_list := _visible_font_issue_list(editor)
	if initial_list != null:
		initial_list.get_window().hide()
	var verified := Document.new()
	var saved := _folder.path_join("repaired.json")
	var can_publish := false
	if _check(editor.doc.repairing_assets and Menu.press_item(editor, "作品の検査…"), "作者画面で配布作品を開き、作品を検査する"):
		await process_frame
		var list := _visible_font_issue_list(editor)
		var rows := _font_rows(list)
		if _check(rows.size() == 1, "検査に戦場の書体の指摘が一件出る"):
			var issue: Dictionary = list.get_item_metadata(rows[0])
			if _check(issue.id == BASE_ID and issue.map_path == map_path and issue.path == broken
					and issue.track == 0 and issue.field == "gpu/font" and issue.track_kind == "gpu_particle"
					and TRACK_ID in list.get_item_text(rows[0]) and "文字の書体" in list.get_item_text(rows[0]),
					"検査が正しい拠点・戦場・文字粒子帯の書体欄へ案内する"):
				await _replace(editor, list, rows[0], replacement, false)
				if _check(editor.doc.asset_issues().is_empty() and Menu.press_item(editor, "作品の検査…"),
						"素材選択で差し替え、通常の作品検査をやり直す"):
					await process_frame
					var refreshed := editor._project_issues.find_child("StrategyProjectIssues", true, false) as ItemList
					_check(refreshed != null and refreshed.is_visible_in_tree() and _font_rows(refreshed).is_empty(),
						"再検査の一覧から戦場の書体の指摘が消える")
					can_publish = _check(editor.doc.save(saved) == OK and verified.open(saved) == OK
						and FileAccess.get_file_as_string(broken) == BROKEN_BYTES,
						"別名保存を通常読込でき、元の壊れた書体はそのままである")
	editor.queue_free()
	await process_frame
	if not can_publish:
		return
	var out := _folder.path_join("republished")
	var moved := _folder.path_join("redistributed")
	if not _check(verified.export_portable(out) == OK and DirAccess.rename_absolute(out, moved) == OK
			and DirAccess.rename_absolute(old_package, old_package + ".offline") == OK
			and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK,
			"再配布物を移設し、旧配布フォルダーと差し替え元の書体を隠す　" + verified.problem):
		return
	if _check(verified.open(moved.path_join(Document.Assets.FILE_NAME)) == OK,
			"移設先だけで再配布した作品を通常読込する　" + verified.problem):
		await _play_battle_title(verified.data, moved, replacement_sha, expected_mask)


# 同じ戦場の指摘でも書体欄以外を数えない。
func _font_rows(list: ItemList) -> Array[int]:
	var found: Array[int] = []
	if list != null:
		for i in list.item_count:
			var issue: Dictionary = list.get_item_metadata(i)
			if issue.get("route") == "repair_embedded" and issue.get("kind") == "gpu_font":
				found.append(i)
	return found


# 隠れている過去の検査窓から、修復や再検査の判定を行わない。
func _visible_font_issue_list(editor: Control) -> ItemList:
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if list.get_window().visible and not _font_rows(list).is_empty():
			return list
	return null


# 拠点の並び順に依存せず、戦場への実際の参照を読む。
func _battle_map(data: Dictionary) -> String:
	for base: Dictionary in data.bases:
		if base.id == BASE_ID:
			return base.maps.default
	return ""


# 通常の出撃から戦闘に入り、再配布した地図が起こす演出で字形と描画を調べる。
func _play_battle_title(data: Dictionary, package: String, replacement_sha: String, expected_mask: Image) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	if not _check(change_scene_to_file(STRATEGY_SCENE) == OK, "再配布した作品を戦略画面で開く"):
		return
	var game := await _wait_scene(STRATEGY_SCENE)
	if not _check(game != null, "戦略画面が開く"):
		return
	game._workshop_scenario = data
	game._start_new("blue")
	if not _check(_press_visible(game._story_view, "戦略地図へ"), "章から戦略地図の出撃待ちへ進む"):
		return
	var attack: Dictionary = game.core.make_attack(["pilot"], BASE_ID)
	attack.seed = 3987
	game._open_battle_dialog(attack, "attack")
	if not _check(_press_visible(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘開始ボタンで出撃する"):
		return
	var battle := await _wait_scene(BATTLE_SCENE)
	if not _check(battle != null and _battle_map(data).begins_with(package + "/")
			and bridge.battle_request.stage.map == _battle_map(data)
			and battle.sim != null and battle.sim.native != null, "再配布の地図で通常戦闘の計算が始まる"):
		return
	battle.set_process(false)
	var initial_tick: int = battle.sim.tick
	for step in 15:
		battle._process(battle.sim.dt)
	var canvas: Control = battle.gimmick_view._cutscene
	if not _check(battle.sim.tick > initial_tick and canvas != null and canvas._gpu_bands.has(TRACK_ID),
			"戦闘の刻みを進めると地図のギミックが実際に文字粒子帯を開く"):
		return
	var band: Dictionary = canvas._gpu_bands[TRACK_ID]
	var particles: Node2D = band.node
	var rendered_text: Dictionary = particles.config.get("emitter", {}).get("text", {})
	var font_path: String = rendered_text.get("font", "")
	if not _check(canvas.gpu_band_problem(TRACK_ID).is_empty() and band.clip.is_visible_in_tree()
			and particles.is_visible_in_tree() and particles.count > 0 and rendered_text.get("value") == TITLE_TEXT,
			"通常戦闘で星の門の粒が生成され、帯が表示される"):
		return
	_check(font_path.begins_with(package + "/assets/") and FileAccess.get_sha256(font_path) == replacement_sha,
		"通常戦闘が再配布先に同梱した差し替え書体を使う")
	var texture: Texture2D = particles.source_texture
	var mask := texture.get_image() if texture != null else null
	_check(mask != null and mask.get_used_rect().has_area() and mask.get_size() == expected_mask.get_size()
		and mask.get_data() == expected_mask.get_data(), "粒の発生源が差し替え書体の字形と同じ透過画像である")
	battle.process_mode = Node.PROCESS_MODE_DISABLED
	await _check_particle_pixels(particles)
	battle.queue_free()
	await process_frame


# 発生源の画像は描かず、粒だけの表示を切り替えた時に実画面の画素が変わることを確かめる。
func _check_particle_pixels(particles: Node2D) -> void:
	particles.hide()
	await RenderingServer.frame_post_draw
	var hidden := root.get_texture().get_image()
	particles.show()
	await RenderingServer.frame_post_draw
	var shown := root.get_texture().get_image()
	particles.hide()
	await RenderingServer.frame_post_draw
	var hidden_again := root.get_texture().get_image()
	particles.show()
	_check(hidden != null and shown != null and hidden_again != null and not hidden.is_empty()
		and hidden.get_data() == hidden_again.get_data() and hidden.get_data() != shown.get_data(),
		"通常戦闘の実画面で、粒の表示を切り替えると画素が変わる")


# 隔離した試験フォルダー内に作成した素材と配布物を片付ける。
func _clear_font_fixture(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_clear_font_fixture(folder.path_join(child))
	for filename in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(filename))
	DirAccess.remove_absolute(folder)
