# 選択項目の絵は作者用の場所がなくても表示し、同じ帯で別々に修復できる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Battle := preload("res://scripts/battle_cutscene.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const FILE := "シナリオ.json"
var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var home := ProjectSettings.globalize_path("user://choice-%d" % Time.get_ticks_usec())
	if _check(DirAccess.make_dir_absolute(home) == OK, "専用の作業場所を作成"):
		await _exercise(home)
	print("選択項目の絵　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _exercise(home: String) -> void:
	var original := home.path_join("門.png")
	var image := Image.create(360, 46, false, Image.FORMAT_RGBA8)
	image.fill(Color("#008978"))
	if not _check(image.save_png(original) == OK, "元のPNGを作成"):
		return
	var items := [Choice.default_item(0, 3, "north", "北の門"), Choice.default_item(1, 3, "south", "南の門"),
		Choice.default_item(2, 3, "back", "戻る")]
	items[0].image = original
	items[1].image = original
	var shot := {"duration": 2.0, "tracks": [{"kind": "choice", "id": "gate", "start": 0.0, "end": 2.0,
		"properties": Choice.default_properties(), "items": items}]}
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "gate", "name": "城門", "start": "pick", "nodes": [
		{"id": "pick", "kind": "shot", "shot": shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "到着"}]}]
	data.intro_events = {"blue": "gate", "red": "gate"}
	var author := Document.new()
	author.begin_trial_edit(data, {})
	var sender := home.path_join("送付元")
	var receiver := home.path_join("受取先")
	if not _check(author.export_portable(sender) == OK, "配布作品を作成 " + author.problem):
		return
	var packed: Dictionary = Loader.load_json(sender.path_join(FILE)).events[0].nodes[0].shot
	var relative: String = packed.tracks[0].items[0].image
	_check(relative.begins_with("./") and packed.tracks[0].items[1].image == relative and items[0].image == original,
		"作者の参照を変えずに同じ画像を相対化")
	var digest := FileAccess.get_sha256(original)
	var spare := home.path_join("差し替え.png")
	if not _check(DirAccess.rename_absolute(original, spare) == OK and DirAccess.rename_absolute(sender, receiver) == OK,
			"元の画像と配布作品を別の場所へ移動"):
		return
	var path := receiver.path_join(FILE)
	var battle := Battle.copy_shot(packed, path)
	var expected := receiver.path_join(relative).simplify_path()
	_check(battle.tracks[0].items[0].image == expected and battle.tracks[0].items[1].image == expected
		and battle.tracks[0].items[2].image.is_empty() and packed.tracks[0].items[0].image == relative,
		"戦闘用の複製だけで各項目を移設先に解決し、絵なしはそのまま")
	var opened := Document.new()
	if not _check(opened.open(path) == OK, "受取先で開く " + opened.problem):
		return
	var received: Dictionary = opened.data.events[0].nodes[0].shot
	if not _check(expected.begins_with(receiver + "/") and received.tracks[0].items[0].image == expected
			and FileAccess.file_exists(expected) and FileAccess.get_sha256(expected) == digest, "受取先で同じPNGを読み込む"):
		return
	if DisplayServer.get_name() != "headless":
		await _draw(received)
		await _draw(battle)
	if not _check(opened.save(path) == OK and Loader.load_json(path).events[0].nodes[0].shot.tracks[0].items[0].image == relative,
			"同じ場所への上書き保存で相対参照を維持"):
		return
	if not _check(DirAccess.rename_absolute(expected, home.path_join("退避.png")) == OK, "試験用の配布画像を退避"):
		return
	var repair := Document.new()
	if not _check(repair.open(path, false, true) == OK, "修復用に開く"):
		return
	var issues := repair.asset_issues()
	if not _check(issues.size() == 2 and issues[0].slot != issues[1].slot and issues[0].label.contains("北の門")
			and issues[1].label.contains("南の門"), "絵のない項目を除き、欠落を項目別に案内"):
		return
	var fixed_items: Array = repair.data.events[0].nodes[0].shot.tracks[0].items
	_check(repair.repair_asset(issues[1], spare) and fixed_items[0].image != spare and fixed_items[1].image == spare,
		"同じファイルを使う南の門だけを修復")
	_check(repair.repair_asset(issues[0], spare) and repair.asset_issues().is_empty(), "北の門も修復")
	var fixed := home.path_join("修復版")
	_check(repair.export_portable(fixed) == OK and Document.new().open(fixed.path_join(FILE)) == OK, "修復後の作品を再配布")


func _draw(shot: Dictionary) -> void:
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	canvas.seek(0.5)
	await process_frame
	await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	var a := pixels.get_pixel(830, 468)
	var b := pixels.get_pixel(830, 540)
	_check(a.g > 0.35 and a.r < 0.15 and b.g > 0.35 and b.r < 0.15, "描画した両方の選択肢に緑の画像が出る")
	var capture := OS.get_environment("VAHREN_CHOICE_IMAGE_CAPTURE")
	if not capture.is_empty():
		_check(pixels.save_png(capture) == OK, "選択画面を記録")
	canvas.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print("OK " if ok else "NG ", label)
	return ok
