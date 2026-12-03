# 土煙と土砂の台本を、時間を進めた画面、直接移動した画面、巻き戻した画面で比較する。
# 二画面での描画に加え、保存と書き出しを経て通常戦闘に届くことを確かめる。
extends "res://tests/editor_gimmick_bridge_preview.gd"

const SCRIPT_NAME := "試験用の土煙と土砂"
const BEFORE := 0.2
const SAMPLE := 1.2
const RESUMED := 1.4
const AFTER_EMISSION := 2.1
const EXPIRED := 5.2


# 既存の真上と斜めの画面を使い、確認用の戦場を書き出して通常戦闘まで開く。
func _initialize() -> void:
	await launch()
	ed.new_tab(32, 24)
	ed.set_mode("gimmick")
	ed.new_gimmick_doc("", _fixture())
	_split()
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.select_event(ed.gimmick_docs.size() - 1)
	var list := ed.find_child("GimmickEventList", true, false) as ItemList
	var shows_fixture := list != null and list.item_count == 1 and list.get_item_text(0).contains(SCRIPT_NAME)
	check("試験用の土煙と土砂の台本が一覧にある", shows_fixture)
	if not shows_fixture:
		await finish("地表粒子の時間移動")
		return
	list.select(0)
	list.item_selected.emit(0)
	tool.select(0)
	tool._timeline.px_per_sec = 120.0
	tool._timeline.scroll = 0.0
	await settle()
	var authored: Dictionary = ed.map_for_save().duplicate(true)
	var expected := await _check_editor_times(tool)
	var moved := await _save_and_reopen(tool, authored, expected)
	if not moved.is_empty():
		await _check_battle(moved, expected)
		DirAccess.remove_absolute(moved)
		DirAccess.remove_absolute(moved.get_base_dir())
	await finish("地表粒子の時間移動")


# 土煙と土砂で出る場所と量を変え、重なる時刻と寿命で消える時刻を作る。
func _fixture() -> Dictionary:
	return {
		"format": "vahren-gimmick", "version": 1, "name": SCRIPT_NAME,
		"start": {"type": "time", "t": 0},
		"tracks": [
			{"type": "particles", "preset": "dust", "t0": 0.4, "t1": 1.8, "area": [[11, 9], [14, 12]],
				"rate": [[0.4, 0.2, "in"], [0.9, 0.85], [1.8, 0.3]]},
			{"type": "particles", "preset": "debris", "t0": 0.6, "t1": 1.7, "area": [[17, 10], [20, 13]]},
		],
	}


# 試験用の粒子範囲が両側の画面に映るようにする。
func _split() -> void:
	ed.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.46,
		"centers": {"top": Vector2(16, 12), "iso": Vector2(16, 12)},
		"zooms": {"top": 1.1, "iso": 1.1}})
	ed.minimap.hide()


# 再生・停止ボタンと固定した経過秒を使い、最後のコマを時間移動とそろえる。
func _play_to(tool, seconds: float) -> void:
	tool._play_button.pressed.emit()
	var rate: int = tool._preview_runner.rate
	for tick in range(roundi(tool.time * rate) + 1, roundi(seconds * rate) + 1):
		tool.process(float(tick) / rate - float(tool.time))
	tool._play_button.pressed.emit()
	await settle()


# 暫定の描画方式でもスクリプトを中断せず、粒子の新しい比較が失敗することを示す。
func _poses(view: Node) -> Array:
	return view.ground_particle_poses().duplicate(true) if view != null and view.has_method("ground_particle_poses") else []


# 描画対象の全粒子と二つの画面が、再生の経路によらず同じになることを確認する。
func _check_editor_times(tool) -> Array:
	await scrub(tool, BEFORE)
	var empty := await view_bytes()
	check("発生前に粒子がない", _poses(tool._gv).is_empty())
	await _play_to(tool, SAMPLE)
	var forward := _poses(tool._gv)
	var first := await view_bytes()
	check("再生と停止ボタンで同じコマに着く", is_equal_approx(tool.time, SAMPLE) and not tool.playing)
	check("土煙と土砂が同じコマに存在する",
		forward.any(func(p: Dictionary) -> bool: return p.preset == "dust")
		and forward.any(func(p: Dictionary) -> bool: return p.preset == "debris"))
	check("真上・斜めの両画面に粒子が描かれる", first[0] != empty[0] and first[1] != empty[1])
	await create_timer(0.15).timeout
	check("停止中は時間も二画面の粒子も進まない", is_equal_approx(tool.time, SAMPLE)
		and _poses(tool._gv) == forward and await view_bytes() == first)
	await _play_to(tool, RESUMED)
	var resumed := _poses(tool._gv)
	var resumed_picture := await view_bytes()
	check("再開すると次のコマの粒子になる", not resumed.is_empty() and resumed != forward)

	tool.stop()
	await scrub(tool, RESUMED)
	check("停止後に次のコマへ直接移動しても再開時と同じ", _poses(tool._gv) == resumed
		and await view_bytes() == resumed_picture)
	await scrub(tool, SAMPLE)
	check("逆方向のドラッグで、粒子と真上・斜めの画面が同じコマにそろう",
		is_equal_approx(tool.time, SAMPLE) and _poses(tool._gv) == forward and await view_bytes() == first)
	_capture("VAHREN_PARTICLE_SCRUB_CAPTURE")
	await scrub(tool, BEFORE)
	check("発生前まで戻すと、前のコマの粒子を残さない", _poses(tool._gv).is_empty()
		and await view_bytes() == empty)
	await scrub(tool, AFTER_EMISSION)
	check("出し終えたあとも寿命が残る粒子だけを描く", not _poses(tool._gv).is_empty())
	await scrub(tool, EXPIRED)
	check("寿命を過ぎたら両方の画面から粒子が消える", _poses(tool._gv).is_empty()
		and await view_bytes() == empty)
	tool.stop()
	await scrub(tool, SAMPLE)
	check("下見を終了して同じコマを直接選び直せる", _poses(tool._gv) == forward
		and await view_bytes() == first)
	return forward


# 下見中の一時状態を書き込まず、台本を含む地図を別の場所へ渡す。
func _save_and_reopen(tool, authored: Dictionary, expected: Array) -> String:
	var work := temp_dir.path_join("particles.work.json")
	var exported := temp_dir.path_join("particles.json")
	var received := temp_dir.path_join("受け取った戦場")
	var moved := received.path_join("粒子の戦場.json")
	check("下見の粒子を保存する代わりに、編集した台本を保存する", ed.map_for_save() == authored)
	if not (ed._save(work) and ed._export_map(exported)):
		check("作業ファイルの保存とゲーム用地図の書き出しができる", false)
		return ""
	check("作業ファイルの保存とゲーム用地図の書き出しができる", true)
	ed.close_tab(ed.doc_i, true)
	ed._open_path(work)
	ed.set_mode("gimmick")
	_split()
	await settle()
	check("作業ファイルを開き直すと同じ台本と地図が残る",
		JSON.parse_string(JSON.stringify(ed.map_for_save())) == JSON.parse_string(JSON.stringify(authored)))
	tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.select_event(0)
	tool.seek(SAMPLE)
	check("読み直した作業ファイルの同じコマに同じ粒子が出る",
		not expected.is_empty() and _poses(tool._gv) == expected)
	tool.stop()
	if DirAccess.make_dir_recursive_absolute(received) != OK or DirAccess.rename_absolute(exported, moved) != OK:
		check("書き出した地図を別のフォルダーへ移せる", false)
		DirAccess.remove_absolute(received)
		return ""
	check("書き出した地図を別のフォルダーへ移せる", not FileAccess.file_exists(exported))
	return moved


# 実戦の表示を決まったコマへ進め、見本と同じ粒子が画面に出ることを確認する。
func _check_battle(path: String, expected: Array) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 30, "y": 21, "facing": [-1, 0], "troops": []}]}}
	var battle: Node = load("res://scenes/main.tscn").instantiate()
	ed.hide()
	ed._ui.hide()
	ed.camera.enabled = false
	root.add_child(battle)
	battle.camera.make_current()
	battle.set_process(false)
	battle.paused = true
	await settle()
	var center: Vector2 = battle.view.world(16.0, 12.0, battle.view.renderer.ground_at(16.0, 12.0))
	var point: Vector2 = battle.view.get_global_transform_with_canvas() * center
	var region := Rect2(point - Vector2(150, 115), Vector2(300, 230))
	_tick_battle(battle, BEFORE)
	var empty := await snap(region)
	check("通常戦闘でも発生前は粒子がない", _poses(battle.gimmick_view).is_empty())
	_tick_battle(battle, SAMPLE)
	var active := await snap(region)
	var matches := not expected.is_empty() and _poses(battle.gimmick_view) == expected
	# 同じ戦闘のコマで粒子の描画だけを隠し、地面やユニットの動きを比較から除く。
	battle.gimmick_view.show_world_ground_particles = false
	battle._process(0.0)
	var without_particles := await snap(region)
	check("移した地図を使う通常戦闘の同じコマに、編集時と同じ粒子が画面に出る",
		matches and active != empty and active != without_particles)
	battle.gimmick_view.show_world_ground_particles = true
	battle._process(0.0)
	await RenderingServer.frame_post_draw
	_capture("VAHREN_PARTICLE_BATTLE_CAPTURE")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


# 戦闘シーンの実際の刻みと描画更新を使い、計測する秒を固定する。
func _tick_battle(battle: Node, seconds: float) -> void:
	var sim = battle.sim
	for i in range(sim.tick, roundi(seconds / sim.dt)):
		sim.step()
		battle.view.on_step()
	battle._process(0.0)


# 指定された実行だけで検証用の画面を残す。
func _capture(key: String) -> void:
	var destination := OS.get_environment(key)
	if not destination.is_empty():
		root.get_texture().get_image().save_png(destination)
