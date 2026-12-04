# 地図に置いた物のコマ素材を、共有台帳を使わず別の場所で開く。
# 書き出しと読み込みを別プロファイルでも試せる。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const ScenarioAssets := preload("res://scripts/strategy/scenario_assets.gd")
const Library := preload("res://scripts/library.gd")
const Timing := preload("res://scripts/map_anim_clip.gd")
const Sheets := preload("res://scripts/gimmick_sprite_assets.gd")
const MODULE := "res://scripts/object_loop_assets.gd"
const CLIP := "portable_loop_527"
const FLAG := "portable_flag_527"
const GONE := "portable_rubble_527"
const COLORS := [Color("#bb293f"), Color("#56ce8c"), Color("#4778dd")]
const OTHER := [Color("#cf59ea"), Color("#f4b747"), Color("#379abf")]
var _ok := 0
var _ng := 0
var _assets


func _initialize() -> void:
	_check(not Library.load_objects().has(FLAG) and Library.load_anim(CLIP).is_empty(),
		"元の素材はアプリの共有台帳に登録されていない")
	if not _check(ResourceLoader.exists(MODULE), "物のコマ素材を地図に同梱する入口がある"):
		_finish()
		return
	_assets = load(MODULE)
	var args := OS.get_cmdline_user_args()
	var root_path := OS.get_temp_dir().path_join("vahren-527-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var action := ""
	for arg in args:
		if arg.begins_with("send="):
			action = "send"
			root_path = arg.trim_prefix("send=")
		elif arg.begins_with("receive="):
			action = "receive"
			root_path = arg.trim_prefix("receive=")
	if action != "receive":
		_create_work(root_path)
	if action != "send":
		_receive_work(root_path)
		_check_battle(root_path)
	if action.is_empty():
		_remove_fixture(root_path)
	_finish()


func _create_work(root_path: String) -> void:
	var received := root_path.path_join("received")
	var native := root_path.path_join("author-library")
	DirAccess.make_dir_recursive_absolute(received)
	if not _check(_make_library(native, COLORS, false), "作者の連番三枚の素材を用意"):
		return
	var model := _board()
	var defs := _definitions()
	var src := received.path_join("戦場.json")
	var plan: Dictionary = _assets.plan_map(model, "", defs, native)
	if not _check(plan.problem.is_empty() and plan.changed and plan.sheets.size() == 3,
			"連番・静止絵・接続絵を内容の異なる三枚にまとめる"):
		print(plan.get("problem", ""))
		return
	_check(Sheets.write_sheets(plan.sheets, src).is_empty() and _write(src, model),
		"地図と隣接画像を書き出せる")
	var other_lib := root_path.path_join("other-library")
	_check(_make_library(other_lib, OTHER, true), "別の地図では同じIDの横一列シートを使う")
	var alt := _board()
	alt.name = "別の戦場"
	var other_plan: Dictionary = _assets.plan_map(alt, "", defs, other_lib)
	var dest := received.path_join("別の戦場.json")
	_check(other_plan.problem.is_empty() and Sheets.write_sheets(other_plan.sheets, dest).is_empty()
		and _write(dest, alt), "同じIDの別の画像も同一フォルダーで上書きせず書ける")
	_remove_fixture(native)
	_remove_fixture(other_lib)
	var authored := {"bases": [{"id": "harbor", "name": "船着き場", "maps": {"default": src},
		"battle_map_switch": {"map": dest}}]}
	var exporter := ScenarioAssets.new()
	var origin := root_path.path_join("author-project")
	if _check(exporter.export_folder(origin, authored, _write_scenario) == OK, "作品の書き出しで二つの地図とコマ素材を同梱"):
		_check(DirAccess.rename_absolute(origin, root_path.path_join("received-project")) == OK,
			"作者の場所を残す必要なしで作品フォルダーを移設")
	else:
		print(exporter.problem)


func _receive_work(root_path: String) -> void:
	var src := root_path.path_join("received/戦場.json")
	var dest := root_path.path_join("received/別の戦場.json")
	var model: Variant = JSON.parse_string(FileAccess.get_file_as_string(src))
	var alt: Variant = JSON.parse_string(FileAccess.get_file_as_string(dest))
	if not _check(model is Dictionary and alt is Dictionary and not DirAccess.dir_exists_absolute(root_path.path_join("author-library")),
			"新しい場所には地図と同梱素材だけがある"):
		return
	var original: Dictionary = _assets.read_map(model, src)
	var other: Dictionary = _assets.read_map(alt, dest)
	_check(original.issues.is_empty() and other.issues.is_empty() and original.definitions.has(FLAG)
		and original.definitions.has(GONE), "素材台帳無しで物と状態変更先の定義を解決")
	_check(_clip_colors(original) == COLORS and _clip_colors(other) == OTHER, "同名の連番とシートの画素を地図ごとに保持")
	var animation: Dictionary = original.clips.get(CLIP, {})
	_check(int(animation.get("frames", 0)) == 3 and animation.get("durations_ms") == [80.0, 190.0, 470.0]
		and animation.get("tags") == {"湯気": [1.0, 2.0]}, "コマ固有時間と区間を正しいPNGと一緒に戻せる")
	var definition: Dictionary = original.definitions.get(FLAG, {})
	_check(definition.get("anim_tag") == "湯気" and definition.get("foot") == [4.0, 6.0]
		and definition.get("transitions", {}).get("broken") == GONE
		and definition.get("_link_img", {}).has(1), "物の区間、足元、接続絵、破損時の定義を維持")
	var copy := model.duplicate(true) as Dictionary
	var path := root_path.path_join("repacked/もう一つ.json")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var again: Dictionary = _assets.plan_map(copy, src, {}, "user://共有素材なし")
	_check(again.problem.is_empty() and Sheets.write_sheets(again.sheets, path).is_empty() and _write(path, copy)
		and _clip_colors(_assets.read_map(copy, path)) == COLORS, "移設先から元のライブラリ無しで再書き出し")
	var damaged := model.duplicate(true) as Dictionary
	damaged.object_loop_assets.clips[CLIP].sheet = "./../not-local.png"
	var invalid: Dictionary = _assets.read_map(damaged, src)
	_check(not invalid.issues.is_empty() and invalid.issues[0].unsafe and invalid.clips.get(CLIP, {}).is_empty(),
		"外の場所を読む参照は拒否し、同名のローカル素材にすり替えない")
	var missing := model.duplicate(true) as Dictionary
	missing.object_loop_assets.clips[CLIP].sheet = "./missing-frame.png"
	var absent: Dictionary = _assets.read_map(missing, src)
	_check(not absent.issues.is_empty() and not absent.issues[0].unsafe
		and String(absent.issues[0].message).contains(CLIP), "画像の欠落を地図とアニメの名前つきで案内する")
	var blank := Map.blank_dict(16, 12)
	var before: String = Map.dict_to_text(blank)
	var unchanged: Dictionary = _assets.plan_map(blank, "", _definitions(), "user://共有素材なし")
	_check(not unchanged.changed and unchanged.sheets.is_empty() and Map.dict_to_text(blank) == before,
		"旧地図は操作前の文字列と変わらない")



# 同梱画像の探索は作品の新しいフォルダーと、その時点で使う戦場だけが基準。
func _check_battle(root_path: String) -> void:
	var folder := root_path.path_join("received-project")
	var story: Variant = Loader.load_json(folder.path_join(ScenarioAssets.FILE_NAME))
	if not _check(story is Dictionary, "移設した作品の目録を開ける"):
		return
	var assets := ScenarioAssets.new()
	assets.resolve(story, folder, false, true)
	if not _check(assets.problem.is_empty() and ScenarioAssets.issues(story, folder).is_empty(), "作品の移設先で同梱した地図と画像を検査"):
		print(assets.problem)
		return
	var source: String = story.bases[0].maps.default
	var target: String = story.bases[0].battle_map_switch.map
	var stage := {"map": source, "squads": [
		{"team": 0, "leader": "soldier", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 13.5, "y": 10.5, "facing": [-1, 0], "troops": [], "hold": true},
	], "events": [
		{"when": {"type": "time", "t": 0.1}, "do": [{"type": "switch_map", "map": target, "register_destination_structures": true}]},
		{"when": {"type": "time", "t": 0.8}, "do": [{"type": "switch_map", "map": source, "register_destination_structures": true}]},
	]}
	var db := Loader.load_all(stage)
	var first := _battle_sim(db)
	var second := _battle_sim(db)
	_check(source.get_base_dir().get_base_dir() == folder and target.get_base_dir().get_base_dir() == folder
		and _clip_colors({"clips": first.map.object_loop_clips}) == COLORS
		and not first.map.common_object_defs.has(FLAG) and first.map.objects.size() == 2,
		"通常の出撃で移設先の定義と連番を使い、共有定義には加えない")
	var prepared := first.prepare_checkpoint() and second.prepare_checkpoint()
	_check(prepared, "同梱素材のある戦闘も途中復元を準備できる")
	for i in 9: first.step()
	_check(first.map_switches == 1 and _clip_colors({"clips": first.map.object_loop_clips}) == OTHER
		and first.map.objects.size() == 2, "同名IDの切替先で先のシートへ変わる")
	var record := first.capture_checkpoint()
	var restored := second.restore_checkpoint(record) if not record.is_empty() else false
	if _check(restored, "同名IDの切替先で保存し、初めの地図から復元できる"):
		_check(second.tick == first.tick and _clip_colors({"clips": second.map.object_loop_clips}) == OTHER
			and second.capture_checkpoint() == record, "復元の直後は切替先の絵と刻みを保持")
		for i in 22:
			first.step()
			second.step()
		_check(second.map_switches == 2 and _clip_colors({"clips": second.map.object_loop_clips}) == COLORS
			and second.capture_checkpoint() == first.capture_checkpoint(), "通常進行で元の地図へ戻ると元の画像を使う")
	else:
		print(first.checkpoint_problem, " / ", second.checkpoint_problem)
	var animation := Timing.from_art(first.map.object_loop_clips.get(CLIP, {}))
	_check(not animation.is_empty() and Timing.frame_at(animation, 0.06, true, "湯気") == 1
		and Timing.frame_at(animation, 0.3, true, "湯気") == 2
		and Timing.frame_at(animation, 0.7, true, "湯気") == 1, "描画へ渡すコマの参照も区間と個別時間を適用")
	var missing_map: Dictionary = Loader.load_json(source)
	var leaf: String = missing_map.object_loop_assets.clips[CLIP].sheet.trim_prefix("./")
	var filename := source.get_base_dir().path_join(leaf)
	if _check(DirAccess.rename_absolute(filename, filename + ".old") == OK, "同梱PNGだけを一時的に外す"):
		var issues := ScenarioAssets.issues(story, folder)
		_check(not issues.is_empty() and String(issues[0].message).contains(FLAG)
			and String(issues[0].message).contains(CLIP), "作品検査は欠落した地図、物、コマ素材を案内する")
		DirAccess.rename_absolute(filename + ".old", filename)


func _battle_sim(db: Dictionary) -> Sim:
	var board := Map.new()
	board.setup(db.map, db.terrains, db.rules, db.objects)
	var sim := Sim.new()
	sim.setup(board, db.stage, db.units, db.rules, 527, db.gimmicks, db.effects, db.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _write_scenario(path: String, model: Dictionary) -> Error:
	return OK if _write(path, model) else ERR_CANT_CREATE


func _board() -> Dictionary:
	var model := Map.blank_dict(16, 12)
	model.name = "試験の戦場"
	model.objects = [{"id": FLAG, "x": 5, "y": 6}, {"id": FLAG, "x": 8, "y": 6}]
	return model


func _definitions() -> Dictionary:
	var picture := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color("#7f552e"))
	var link := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	link.fill(Color("#cc995a"))
	return {
		FLAG: {"name": "合図旗", "cells": [[0, 0]], "hp": 30, "passable": true, "connect": "flag",
			"anim": CLIP, "anim_tag": "湯気", "foot": [4, 6], "_img": picture, "_link_img": {1: link},
			"transitions": {"broken": GONE}},
		GONE: {"name": "壊れた旗", "cells": [[0, 0]], "passable": true, "foot": [4, 6], "_img": picture}
	}


func _make_library(dir: String, colors: Array, horizontal: bool) -> bool:
	var sub := dir.path_join("試験")
	DirAccess.make_dir_recursive_absolute(sub)
	var frames: Array[Image] = []
	var sequence: Array[String] = []
	for i in colors.size():
		var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
		image.fill_rect(Rect2i(2, 1, 4, 6), colors[i])
		frames.append(image)
		if not horizontal:
			var name := "frame%d.png" % i
			if image.save_png(sub.path_join(name)) != OK: return false
			sequence.append(name)
	var def := {"name": "三コマの旗", "fps": 9, "foot": [4, 6], "durations_ms": [80, 190, 470],
		"tags": {"湯気": [1, 2]}}
	if horizontal:
		if Library.join_frames(frames).save_png(sub.path_join("sheet.png")) != OK: return false
		def.merge({"image": "sheet.png", "frames": 3})
	else: def.sequence = sequence
	return _write(sub.path_join("library.json"), {"anims": {CLIP: def}})


func _clip_colors(result: Dictionary) -> Array:
	var out := []
	var clip: Dictionary = result.clips.get(CLIP, {})
	var image: Image = clip.get("_img")
	if image == null: return out
	for i in range(int(clip.frames)):
		out.append(image.get_pixel(i * 8 + 4, 3))
	return out


func _write(path: String, model: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(model))
	file.close()
	return true


func _remove_fixture(path: String) -> void:
	for child: String in DirAccess.get_directories_at(path): _remove_fixture(path.path_join(child))
	for file: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(condition: bool, note: String) -> bool:
	if condition: _ok += 1
	else:
		_ng += 1
		print("NG: " + note)
	return condition


func _finish() -> void:
	print("物のコマ素材を持ち運ぶ：成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))