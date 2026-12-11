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
	# #1322 と同じ前提：野戦で元の隊長が倒れた部隊は街へ下がるので、主力を実際の移動で桟橋へ集め、満員まで補充する。
	var gathered := true
	for turn in 4:
		var away: Array = route.army.filter(func(id: String) -> bool: return core.persons[id].base != slip)
		if away.is_empty():
			break
		gathered = _next_turn(core)
		for id: String in away:
			var step := _next_step(core, core.persons[id].base, slip, faction)
			gathered = gathered and not step.is_empty() and core.move([id], step).is_empty()
	if not _check(gathered and route.army.all(func(id: String) -> bool: return core.persons[id].base == slip)
			and _next_turn(core), side_name + "：生き残った隊を道に沿って開通した山道から桟橋へ動かす"):
		return
	var army: Array = core.persons_in(slip, faction).map(func(person: Dictionary) -> String:
		if person.troops < core.max_troops(person):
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


# 西門が開いたら3隊を分け、ムロ、それからラズへ狙いを切り替える。
const WEST_APPROACH := {"nagi": Vector2(25.5, 21.5), "w_line": Vector2(25.5, 25.5),
	"w_reserve": Vector2(26.5, 20.5)}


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
	var manual_west := siege and direction == "west"
	var squads := {}
	var focus := -1
	if manual_west:
		for i in stage._owners.size():
			squads[stage._owners[i]] = sim.stage_squad_ids[i]
		if not _check(squads.has_all(["nagi", "w_line", "w_reserve", "muro", "razu"]),
				"西側の手動指揮に使う部隊が出撃する"):
			return null
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
		if siege and broke_gate < 0:
			for row: Dictionary in sim.structures.list:
				if row.ob.id == "gate_wood" and floori(sim.pos[row.unit].x) == gate_x and row.state == "broken":
					broke_gate = sim.tick
					if manual_west and not _check(_spread_west_squads(battle, squads),
							"西門を破った後、戦闘画面で自動指揮を解除し、3隊を別々に動かす"):
						return null
					break
		if siege and entered_court < 0:
			for i in army.size():
				var leader: int = sim.squad_leader[sim.stage_squad_ids[i]]
				if sim.alive[leader] == 1 and COURT.has_point(sim.pos[leader]):
					entered_court = sim.tick
		if manual_west and broke_gate >= 0 and sim.winner == -1 and sim.tick >= broke_gate + 120:
			var next: int = squads.muro if sim.squad_alive[squads.muro] else squads.razu
			if next != focus:
				focus = next
				if not _check(_focus_west_squads(battle, focus),
						"戦闘画面で%sへ集中攻撃を指示する" % ("ムロ隊" if focus == squads.muro else "ラズ隊")):
					return null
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


# キーと地面への右クリックを処理する戦闘画面の経路に命令を渡す。
func _spread_west_squads(battle: Node, squads: Dictionary) -> bool:
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_C
	toggle.pressed = true
	battle._unhandled_input(toggle)
	var sim = battle.sim
	if sim.auto_teams[0]:
		return false
	for person: String in WEST_APPROACH:
		var sid: int = squads[person]
		var point: Vector2 = WEST_APPROACH[person]
		var chip := _squad_chip(battle, sid, 0)
		if not chip.is_finite():
			return false
		battle._click_select(chip, false)
		if battle.view.selected.size() != 1 or not battle.view.selected.has(sid):
			return false
		var height: float = battle.view.renderer.ground_at(point.x, point.y)
		var before: int = sim.order_log.size()
		battle._command(battle.view.world(point.x, point.y, height))
		if sim.order_log.size() != before + 1:
			return false
		var order: Array = sim.order_log[-1]
		if order[1] != sid or order[2] != "move" or not order[3].is_equal_approx(point):
			return false
	return true


# 敵隊のチップを指し、味方をまとめて選んで右クリックする。
func _focus_west_squads(battle: Node, target: int) -> bool:
	var pixel := _squad_chip(battle, target, 1)
	if not pixel.is_finite():
		return false
	var sim = battle.sim
	battle._select_all()
	var before: int = sim.order_log.size()
	var selected: int = battle.view.selected.size()
	battle._command(pixel)
	if selected == 0 or sim.order_log.size() != before + selected:
		return false
	for i in range(before, sim.order_log.size()):
		var order: Array = sim.order_log[i]
		if order[2] != "attack" or order[3] != target:
			return false
	return true


# 絵が重なったときは、手前の別部隊を誤って指さない位置を使う。
func _squad_chip(battle: Node, squad: int, team: int) -> Vector2:
	var sim = battle.sim
	for unit: int in sim.squad_members[squad]:
		if sim.alive[unit] == 0:
			continue
		var pixel: Vector2 = battle.view.foot_of(unit) - Vector2(0, 3)
		var hit: int = battle._unit_at(pixel, team)
		if hit >= 0 and sim.squad_of[hit] == squad:
			return pixel
	return Vector2.INF


# 自勢力の拠点だけを通る最短の道の、次の1歩を返す（無ければ空）。
func _next_step(core, from: String, goal: String, faction: String) -> String:
	var previous := {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var here: String = queue.pop_front()
		if here == goal:
			while previous[here] != from:
				here = previous[here]
			return here
		for next: String in core.roads[here]:
			if not previous.has(next) and core.bases[next].owner == faction:
				previous[next] = here
				queue.append(next)
	return ""


func _next_turn(core) -> bool:
	for i in core.turn_order.size() + 1:
		core.end_faction_turn()
		if core.is_player_turn():
			return true
	return false
