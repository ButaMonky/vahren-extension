# 空から作り直した作品そのものを両勢力で遊び、野戦と攻城を経て結末に到達する。
extends "res://tests/editor_returning_tide_author_events.gd"

const COURT := Rect2(Vector2(23, 14), Vector2(23, 19))
const ROUTES := [
	{"side": "boat_union", "town": "west_quay", "field": "west_reed", "slip": "west_slip",
		"other_slip": "east_slip", "army": ["saya", "w_line"], "prefix": "w",
		"new_town": "返し潮の船渠", "end": "w_end_open", "dir": "west"},
	{"side": "beacon_watch", "town": "east_lodge", "field": "east_flat", "slip": "east_slip",
		"other_slip": "west_slip", "army": ["toma", "e_line"], "prefix": "e",
		"new_town": "三灯の詰所", "end": "e_end_three", "dir": "east"},
]


# 見本を開く入口を使わず、書き出して移した作品を通常のタイトルから開く。
func _verify_exported_play(path: String) -> void:
	for route: Dictionary in ROUTES:
		await _play_authored(path, route)
	_bridge.core = null


func _play_authored(path: String, route: Dictionary) -> void:
	var game := await _title()
	game.set_process(false)
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…"), "通常タイトルから配布用の作品を選択する"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	var faction: String = _made_factions[route.side]
	var side_name: String = _entry(_reference.factions, route.side).name
	var field: String = _made_bases[route.field]
	var slip: String = _made_bases[route.slip]
	var other_slip: String = _made_bases[route.other_slip]
	var town: String = _made_bases[route.town]
	var tower: String = _made_bases.signal_post
	var castle: String = _made_bases.tide_keep
	var watch: String = _made_factions.shore_watch
	var order: String = _made_factions.sill_order
	if not _check(editor.doc.data.get("portable_assets", 0) == 1
			and _press(editor, "試遊") and _press(game.dialog, side_name + "　（", true)
			and game.core.player_faction() == faction, side_name + " を書き出した作品から選ぶ"):
		return
	_check(not game.core.is_base_visible(castle) and not game.core.roads[field].has(slip)
		and game.core.faction(watch).leader_person == "osagi", side_name + "：公開前の城・山道・最初の指揮役")
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.base == field, side_name + "：制作した序章から野戦の出撃待ちへ"):
		return
	game = await _battle(game, route.army, field, route.dir, false)
	if game == null:
		return
	if not _check(game.core.bases[field].owner == faction and _press(game._story_view, "閉じる")
			and game.core.bases[town].name == route.new_town, side_name + "：野戦の勝利を受け、同じ街を改名する"):
		return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "地図を見直す")
			and _press(game._story_view, "次へ") and not game.core.roads[field].has(slip),
			side_name + "：選択肢で見直す間は山道を開かない"):
		return
	if not _check(_press(game._story_view, "道を開く") and _press(game._story_view, "次へ")
			and _press(game._story_view, "閉じる") and game.core.roads[field].has(slip)
			and game.core.faction(watch).leader_person == "haku" and game.core.persons.ren.faction == order
			and game.core.bases[tower].owner == order, side_name + "：開通・指揮交代・合図塔とレンの移管"):
		return
	var slot := -1
	for i in range(1, 7):
		if not FileAccess.file_exists(_bridge.save_path(i)):
			slot = i
			break
	var saved: bool = slot > 0 and _bridge.save_game(slot)
	var loaded: bool = saved and _bridge.load_game(slot)
	if saved:
		DirAccess.remove_absolute(_bridge.save_path(slot))
	if not _check(loaded, side_name + "：途中の戦略セーブを空き枠に作り、配布した作品から再開する"):
		return
	game._after_load()
	if not _check(game.core.bases[town].name == route.new_town and game.core.roads[field].has(slip)
			and game.core.faction(watch).leader_person == "haku" and game.core.bases[tower].owner == order
			and _press(game._story_view, "次へ") and game._story_view.flow.current().kind == "shot"
			and not game.core.is_base_visible(castle), side_name + "：保存からの再開で浮上前の状態まで戻る"):
		return
	if route.dir == "west":
		game._story_view._process(float(game._story_view.flow.current().shot.duration))
	else:
		_press(game._story_view, "次へ")
	if not _check(game.core.is_base_visible(castle) and game.core.bases[castle].revealed_from == slip
			and game.core.roads[slip].has(castle) and not game.core.roads[other_slip].has(castle)
			and game.core.persons.razu.base == castle and game.core.persons.muro.base == castle
			and _press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.base == castle, side_name + "：選んだ桟橋と守備隊を公開し、攻城の章へ出る"):
		return
	var core = game.core
	var movers: Array = route.army.filter(func(id: String) -> bool: return core.persons[id].base == field)
	if not _check(_next_turn(core) and not movers.is_empty() and core.move(movers, slip).is_empty()
			and _next_turn(core), side_name + "：生き残った隊を開通した山道から桟橋へ動かす"):
		return
	var army: Array = core.persons_in(slip, faction).map(func(person: Dictionary) -> String:
		if person.troops < 7:
			core.hire_troops(person.id, person.troop)
		return person.id)
	game = await _battle(game, army, castle, route.dir, true)
	if game == null:
		return
	var finish_chapter: String = _chapter_ids[route.end]
	if not _check(game.core.bases[castle].owner == faction and _press(game._story_view, "閉じる")
			and game.core.story.event == finish_chapter, side_name + "：城を取り、固有の結末へ進む"):
		return
	var capture := OS.get_environment("VAHREN_TIDE_AUTHORED_ENDING_CAPTURE")
	if route.dir == "east" and not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "岬側の固有の結末を画面に記録する")
	_check(_press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
		and game.core.story.is_empty(), side_name + "：固有の結末を最後まで読む")


func _battle(game: Node, army: Array, target: String, direction: String, siege: bool) -> Node:
	if not _check(game.core.can_attack(army, target).is_empty(), "作者の道と編成で有効な出撃を作る"):
		return null
	var attack: Dictionary = game.core.make_attack(army, target)
	attack.seed = 643
	var stage := Battle.build_stage(game.core, attack, "attack")
	if not _check(stage.sides["0"].dir == direction and (not siege or attack.defenders == ["razu", "muro"]),
			"正しい進軍方向と守備側の出撃を使う"):
		return null
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃の窓から実戦へ入る"):
		return null
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	sim.set_auto(0, true)
	var broke_gate := -1
	var entered_court := -1
	var gate_x := 22 if direction == "west" else 46
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
		if siege and broke_gate < 0:
			for row: Dictionary in sim.structures.list:
				if row.ob.id == "gate_wood" and floori(sim.pos[row.unit].x) == gate_x and row.state == "broken":
					broke_gate = sim.tick
		if siege and entered_court < 0:
			for i in army.size():
				var leader: int = sim.squad_leader[sim.stage_squad_ids[i]]
				if sim.alive[leader] == 1 and COURT.has_point(sim.pos[leader]):
					entered_court = sim.tick
	var played := "%sの%s：勝者%d、決着%d、門破壊%d、入城%d" % [
		direction, "攻城" if siege else "野戦", sim.winner, sim.tick, broke_gate, entered_court]
	print(played)
	_check(sim.winner == 0 and (not siege or (broke_gate > 0 and entered_court >= broke_gate)), played)
	battle._back_to_strategy()
	await scene_changed
	var returned := current_scene
	returned.set_process(false)
	returned._close_dialog()
	returned._process(0.0)
	return returned


func _next_turn(core) -> bool:
	for i in core.turn_order.size() + 1:
		core.end_faction_turn()
		if core.is_player_turn():
			return true
	return false
