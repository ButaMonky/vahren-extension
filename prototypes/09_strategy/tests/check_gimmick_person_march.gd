extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const DESTINATION := Vector2(19.5, 12.5)
const PERSON := "harbor_guard"
var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	data = Loader.load_all()
	var track := _move()
	var marks := Schema.marks(track)
	_check(marks.size() == 1 and marks[0][2] == 0.2, "移動命令をタイムラインで置ける")
	var sim := _fixture([track])
	var restored := _fixture([track])
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "同じ戦場で保存と再開を準備")
	_advance(sim, 5)
	_check(not sim.squad_goal[0].is_equal_approx(DESTINATION), "指定時刻より前に動かさない")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "命令の前の状態から再開")
	sim.step()
	restored.step()
	_check(sim.squad_goal[0].is_equal_approx(DESTINATION), "指定の刻みで区域の中心へ移動命令")
	_check(restored.checksum() == sim.checksum(), "再開後も同じ刻みに同じ命令")
	var origin: Vector2 = sim.pos[0]
	_advance(sim, 33)
	_check(sim.pos[0].distance_to(DESTINATION) < origin.distance_to(DESTINATION), "実際に部隊が前進")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "命令を受けた後も保存と再開")
	var alternate := Vector2(7.5, 20.5)
	restored.order_move(0, alternate)
	_advance(restored, 36)
	_check(restored.squad_goal[0].is_equal_approx(alternate), "済んだ命令を再発行しない")
	var zero := _fixture([_move(0.0)], true, {"lua": "return battle_tick() == 3"})
	_advance(zero, 2)
	_check(not zero.squad_goal[0].is_equal_approx(DESTINATION), "Lua条件が成立するまで待機")
	zero.step()
	_check(zero.squad_goal[0].is_equal_approx(DESTINATION), "条件成立でおまかせ側にも移動命令")
	for invalid: Dictionary in [_move(0.0, "absent"), _move(0.0, PERSON, "unknown"), _move(-1.0)]:
		var other := _fixture([invalid])
		other.step()
		_check(not other.squad_goal[0].is_equal_approx(DESTINATION), "欠場・欠損・負の時刻を飛ばす")
	var duplicate := _fixture([_move(0.0)], false, {}, PERSON)
	duplicate.step()
	_check(not duplicate.squad_goal[0].is_equal_approx(DESTINATION), "同じ人材が複数の部隊にいる場合は送らない")
	var defeated := _fixture([_move()])
	defeated.native.add_hazard({"shape": "circle", "center": defeated.pos[0], "radius": 0.1,
		"t0": 1, "t1": 2, "dps": 300000.0})
	_advance(defeated, 6)
	_check(defeated.battle_person_state(PERSON) == "defeated" and
		not defeated.squad_goal[0].is_equal_approx(DESTINATION), "本人の戦闘不能後は後任の隊長を動かさない")
	_deadline()
	if DisplayServer.get_name() != "headless":
		await _author()
	print("戦闘台本の部隊移動　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 時間切れ直前の変更、再開をまたぐ順序、同じ刻みの加減を確かめる。
func _deadline() -> void:
	var extend := {"type": "deadline_change", "at": 1.0, "seconds": 2}
	var shorten := {"type": "deadline_change", "at": 1.5, "seconds": -1}
	var bad := {"type": "deadline_change", "at": 0.1, "seconds": "30"}
	var tracks := [extend, shorten, bad]
	var authored := Schema.make("deadline_change", 1.0, Map.new())
	var marks := Schema.marks(extend)
	_check(authored.has("seconds") and marks.size() == 1 and marks[0][2] == 1.0,
		"制限時間の変更をタイムラインで作成できる")
	var sim := _fixture(tracks, false, {}, "enemy", 1)
	var restored := _fixture(tracks, false, {}, "enemy", 1)
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "時間変更つきの保存を準備")
	_advance(sim, 29)
	_check(sim.time_limit_ticks() == 30 and sim.remaining_seconds() == 1, "不正な秒数は無視し、変更前は残り1秒")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "延長前の保存を開く")
	sim.step()
	restored.step()
	_check(sim.winner == -1 and sim.time_limit_ticks() == 90 and restored.time_limit_ticks() == 90
		and sim.remaining_seconds() == 2, "時間切れの刻みに延長し、両方の残り時間に反映")
	var after := _fixture(tracks, false, {}, "enemy", 1)
	_check(after.prepare_checkpoint() and after.restore_checkpoint(sim.capture_checkpoint())
		and after.time_limit_ticks() == 90, "延長済みの期限は新しい戦闘を用意しても復元できる")
	_advance(after, 59)
	_check(after.time_limit_ticks() == 60 and after.winner == -1, "短縮を一度だけ適用し、新しい期限直前も進行中")
	after.step()
	_check(after.tick == 60 and after.winner == 2, "短縮後の期限に防衛側勝利")
	var immediate := _fixture([{"type": "deadline_change", "at": 0.2, "seconds": -90}], false, {}, "enemy", 1)
	_advance(immediate, 7)
	_check(immediate.tick == 6 and immediate.winner == 2, "残り時間を超える短縮はその刻みで時間切れ")
	var combined := _fixture([{"type": "deadline_change", "at": 0.2, "seconds": -90},
		{"type": "deadline_change", "at": 0.2, "seconds": 2}], false, {}, "enemy", 1)
	_advance(combined, 7)
	_check(combined.winner == -1 and combined.time_limit_ticks() == 66, "同時刻の複数変更をトラック順に適用")


func _move(at := 0.2, person := PERSON, area := "crossing") -> Dictionary:
	return {"type": "person_march", "at": at, "person": person, "area": area}


func _fixture(tracks: Array, automatic := false, trigger := {}, other := "enemy", limit := 0) -> Sim:
	var map := Map.new()
	var blank := Map.blank_dict(40, 30)
	blank.areas = {"crossing": [[18, 11], [20, 13]]}
	map.setup(blank, data.terrains, data.rules, data.objects)
	var stage := {"_owners": [PERSON, other], "squads": [
		{"team": 0, "leader": "soldier", "x": 6.5, "y": 6.5, "facing": [1, 0], "hold": true,
			"troops": [{"type": "soldier", "count": 2}]},
		{"team": 1, "leader": "soldier", "x": 37.5, "y": 27.5, "facing": [-1, 0], "hold": true, "troops": []},
	]}
	if limit > 0:
		stage["time_limit_sec"] = limit
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 331, [{"name": "渡し場へ", "tracks": tracks, "trigger": trigger}],
		data.effects, data.move_types)
	sim.set_auto(0, automatic)
	sim.set_auto(1, false)
	return sim


func _advance(sim: Sim, until: int) -> void:
	while sim.tick < until and sim.winner == -1:
		sim.step()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)

func _author() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	var map := Map.blank_dict(40, 30)
	map.areas = {"crossing": [[18, 11], [20, 13]]}
	editor._open_dict(map)
	editor.set_mode("gimmick")
	editor.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.5,
		"centers": {"top": Vector2(19.5, 12.5), "iso": Vector2(19.5, 12.5)},
		"zooms": {"top": 1.0, "iso": 0.85}})
	editor.minimap.hide()
	var create := editor.find_child("GimmickEventNew", true, false) as Button
	create.pressed.emit()
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "person_march":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var person := editor.find_child("GimmickTrack_person", true, false) as LineEdit
	var area := editor.find_child("GimmickTrack_area", true, false) as OptionButton
	if person == null or area == null:
		_check(false, "ギミックに人材の部隊を移動を追加する")
		editor.queue_free()
		return
	person.text = PERSON
	person.text_submitted.emit(PERSON)
	for i in area.item_count:
		if area.get_item_text(i) == "crossing":
			area.select(i)
			area.item_selected.emit(i)
			break
	var track: Dictionary = tool.tracks()[0]
	_check(track.person == PERSON and track.area == "crossing", "画面で人材と行き先を編集")
	var timeline = tool._timeline
	var y: float = timeline.RULER_H + timeline.ROW_H * 0.5
	var point := Vector2(timeline.t_to_x(0.2), y)
	timeline._press(Vector2(timeline.t_to_x(0.0), y))
	timeline._motion(point)
	timeline._release(point)
	_check(is_equal_approx(track.at, 0.2), "タイムラインの◆をドラッグして時刻を変える")
	await process_frame
	await RenderingServer.frame_post_draw
	var screenshot := OS.get_environment("VAHREN_MARCH_CAPTURE")
	if not screenshot.is_empty():
		root.get_texture().get_image().save_png(screenshot)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "deadline_change":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var numbers: Array[Node] = tool._props.find_children("*", "SpinBox", true, false)
	if numbers.size() != 2:
		_check(false, "画面から制限時間を変更するトラックを追加")
		editor.queue_free()
		return
	(numbers[0] as SpinBox).value = 1.0
	(numbers[1] as SpinBox).value = 2
	var deadline: Dictionary = tool.tracks()[1]
	_check(is_equal_approx(deadline.at, 1.0) and deadline.seconds == 2, "画面で制限時間を延長する時刻と秒数を設定")
	await process_frame
	await RenderingServer.frame_post_draw
	var deadline_shot := OS.get_environment("VAHREN_DEADLINE_CAPTURE")
	if not deadline_shot.is_empty():
		root.get_texture().get_image().save_png(deadline_shot)
	var saved := "user://person-march-%s.json" % Time.get_ticks_usec()
	var file := FileAccess.open(saved, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(editor.map_for_save()))
	file.close()
	var decoded: Variant = Loader.load_json(saved)
	DirAccess.remove_absolute(saved)
	editor.queue_free()
	await process_frame
	if not decoded is Dictionary or decoded.gimmick_scripts.is_empty():
		_check(false, "地図を保存して開き直す")
		return
	var scripts := Loader.load_gimmicks(decoded.gimmicks, decoded.gimmick_scripts)
	_check(not scripts.is_empty() and scripts[0].tracks[0] == track, "命令の時刻と指定を地図から読み直す")
	if not scripts.is_empty():
		_check(scripts[0].tracks.size() == 2 and scripts[0].tracks[1] == deadline, "制限時間の変更を地図から読み直す")
		var sim := _fixture(scripts[0].tracks, false, {}, "enemy", 1)
		_advance(sim, 6)
		_check(sim.squad_goal[0].is_equal_approx(DESTINATION), "作者画面で保存した命令を戦闘で適用")
		_advance(sim, 30)
		_check(sim.winner == -1 and sim.remaining_seconds() == 2, "作者画面で保存した延長を戦闘で適用")
