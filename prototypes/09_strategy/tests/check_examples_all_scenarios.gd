# 同梱の見本作品「水路と海の物語」の5シナリオを、両勢力で、作品のタイトルから結末まで通す（#1124、完成の定義の条件1）。
# 場面は画面のボタンで進め、戦闘は「おまかせ」で決着させる。勝ち・負け・引き返すの道ごとに、届いた結末を確かめる。
# 空の XDG_DATA_HOME を渡して回す（利用者の保存枠を汚さないため）。
# 引数（-- の後ろ）に「city」「harbor/beacon_watch」「returning/boat_union/win」のように書くと、その道だけを回す。
extends SceneTree

const WATERWAY := ["ferry_council", "road_guard"]
const COAST := ["boat_union", "beacon_watch"]
const STEP_LIMIT := 200  # 1つの道で、場面やダイアログを進める回数の上限
const BATTLE_LIMIT := 4
const GATHER_TURNS := 8  # 出撃先の隣へ部隊を集めるのに使ってよい手番の数
const CPU_STEP_LIMIT := 400

var _passed := 0
var _failed := 0
var _summary: Array[String] = []

# ここから下は、いま回している道の状態
var _label := ""
var _plan := ""  # win / lose / lose_siege / turnback
var _ends: Array[String] = []
var _battles: Array[String] = []
var _problem := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var bridge := root.get_node("Bridge")
	if not bridge.select_game_profile("examples"):
		print("NG: 見本作品 examples を選べない")
		quit(1)
		return
	bridge.settings["auto_battle_default"] = false
	var only := OS.get_cmdline_user_args()
	for id: String in ["city", "bridge", "watergate"]:
		for faction: String in WATERWAY:
			for plan: String in ["win", "lose", "turnback"]:
				await _route(only, id, faction, plan)
	for id: String in ["harbor", "returning"]:
		for faction: String in COAST:
			for plan: String in ["win", "lose", "lose_siege"]:
				await _route(only, id, faction, plan)
	bridge.core = null
	print("\n---- 届いた結末 ----")
	for line: String in _summary:
		print(line)
	print("見本5本の通し　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 1つの道：開始できた／戦闘を進めた／狙った結末に届いた、の3つを判定する。
func _route(only: PackedStringArray, id: String, faction: String, plan: String) -> void:
	_label = "%s/%s/%s" % [id, faction, plan]
	if not only.is_empty() and not Array(only).any(func(prefix: String) -> bool: return _label.begins_with(prefix)):
		return
	_plan = plan
	_ends = []
	_battles = []
	_problem = ""
	print("\n== ", _label)
	var game := await _start(id, faction)
	if game == null:
		_summary.append("NG %s　開始できない　%s" % [_label, _problem])
		return
	_check(true, "開始できた")
	await _play(game)
	var played := _check(_problem.is_empty(), "物語と戦闘を最後まで進めた　%s" % _problem)
	var reached := "" if _ends.is_empty() else _ends[-1]
	var expected := _expected_ends(id, faction)
	var ok := played and _check(reached in expected, "狙った結末に届いた（実際 %s、狙い %s）" % [reached, str(expected)])
	_summary.append("%s %s　結末 %s　戦闘 %s　%s" % ["OK" if ok else "NG", _label,
		" → ".join(PackedStringArray(_ends)), str(_battles), _problem])
	print(_summary[-1])


# 作品のタイトルから「はじめから → 勢力 → シナリオ」の順にボタンを押して始める。
func _start(id: String, faction: String) -> Node:
	var bridge := root.get_node("Bridge")
	# 前の道の作品を持ち越さず、起動し直したのと同じ状態から始める。
	bridge.core = null
	bridge.clear_workshop_hold()
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	for button_name: String in ["GameMenuNew", "GameFaction_" + faction, "GameScenario_" + id]:
		var button: Node = game.dialog.find_child(button_name, true, false) if game.dialog != null else null
		if not _check(button is Button, "タイトルに %s のボタンがある" % button_name):
			_problem = "タイトルに %s が無い" % button_name
			return null
		(button as Button).pressed.emit()
	var side := "blue" if faction == "ferry_council" else ("red" if faction == "road_guard" else faction)
	if id == "harbor":
		side = "blue" if faction == "boat_union" else "red"
	var intro := "river_story"
	if id == "watergate":
		intro = "watergate_night"
	elif id == "harbor":
		intro = "west_field_chapter" if faction == "boat_union" else "east_field_chapter"
	elif id == "returning":
		intro = "w_field" if faction == "boat_union" else "e_field"
	if not _check(game.core != null and game.core.player_faction() == side
			and game._story_view != null and game.core.story.get("event") == intro,
			"選んだ勢力で %s の物語が始まる" % intro):
		_problem = "冒頭の物語が始まらない（story=%s）" % str(game.core.story if game.core != null else null)
		return null
	if id == "bridge" and not _check(game.core.bases.workshop_city.maps.default == "maps/town_workshop_bridge.json",
			"木橋の戦いは橋の地図を使う"):
		_problem = "橋の地図ではない"
		return null
	return game


# 場面・ダイアログ・戦略の手番を、物語が閉じるまで進める。
func _play(game: Node) -> void:
	for step in STEP_LIMIT:
		if game.dialog != null:
			await _handle_dialog(game)
		elif is_instance_valid(game._story_view):
			_advance_story(game)
		elif game.core.story.get("battle_won") is bool:
			game._process(0.0)
			if game.core.story.get("battle_won") is bool:
				_problem = "戦闘の後、物語が再開しない　%s" % str(game.core.story)
		elif game.core.story.is_empty():
			return
		elif game.core.story.get("waiting", false):
			await _sortie(game)
		else:
			_problem = "物語の画面も出撃待ちもない　%s" % str(game.core.story)
		if not _problem.is_empty():
			return
		await process_frame
	_problem = "進行の上限 %d 回に達した　%s" % [STEP_LIMIT, _where(game)]


# いまの場面の種類に合うボタンを押す。
func _advance_story(game: Node) -> void:
	var view: Control = game._story_view
	var node: Dictionary = view.flow.current()
	var event: String = game.core.story.get("event", "")
	if not view.flow.problem.is_empty():
		_problem = "物語の場面でエラー：%s　%s" % [view.flow.problem, _where(game)]
		return
	var kind: String = node.get("kind", "")
	var done := false
	match kind:
		"shot":
			done = _press(view._footer, ["次へ", "演出を飛ばす"])
		"dialogue":
			done = _press(view._footer, ["次へ", "戦略地図へ", "閉じる"])
		"choice":
			# 引き返す道は「進むか引き返すか」で引き返し、ほかは先頭（先へ進む方）を選ぶ。
			var option: Dictionary = node.options[0]
			for candidate: Dictionary in node.options:
				if _plan == "turnback" and candidate.value == "stop":
					option = candidate
			done = _press(view._footer, [option.label])
		"battle":
			done = _press(view._footer, ["戦略地図へ"])
			done = done and game.core.story.get("waiting", false)
		"end":
			_ends.append("%s/%s" % [event, node.id])
			done = _press(view._footer, ["閉じる"])
	if not done:
		_problem = "場面を進めるボタンが効かない（ボタン %s）　%s" % [str(_buttons(view._footer)), _where(game)]


# 戦果・防衛戦・その他の知らせを閉じる。防衛戦はおまかせで戦う。
func _handle_dialog(game: Node) -> void:
	if game.core.game_over != "":
		_problem = "物語の途中で勝敗がついた（game_over=%s）　%s" % [game.core.game_over, _where(game)]
		return
	if _press(game.dialog, ["おまかせ（画面を出さずに計算で決着）"]):
		for frame in 4:
			await process_frame
	else:
		game._close_dialog()


# 自分の手番になるまで、CPU の番を画面の処理で進める。
func _wait_player_turn(game: Node) -> bool:
	for step in CPU_STEP_LIMIT:
		if game.dialog != null:
			await _handle_dialog(game)
		elif game.core.is_player_turn():
			return true
		else:
			game.cpu_timer = 0.0
			game._process(1.0)
		if not _problem.is_empty():
			return false
	_problem = "CPU の番が終わらない　%s" % _where(game)
	return false


# 出撃先の隣へ部隊を集めて、おまかせで戦う。
func _sortie(game: Node) -> void:
	if _battles.size() >= BATTLE_LIMIT:
		_problem = "戦闘が %d 回を超えた　%s" % [BATTLE_LIMIT, _where(game)]
		return
	var target: String = game.core.story.get("base", "")
	var weak := _plan == "lose" or (_plan == "lose_siege" and not _battles.is_empty())
	for turn in GATHER_TURNS:
		if not await _wait_player_turn(game):
			return
		var core = game.core
		var faction: String = core.player_faction()
		var army := _muster(core, faction, target, weak, turn < GATHER_TURNS / 2)
		if not army.is_empty():
			await _fight(game, army, target, weak)
			return
		core.end_faction_turn()
		if core.is_player_turn():
			game._on_player_turn_start()
	_problem = "%d 手番待っても %s へ出撃できない　%s" % [GATHER_TURNS, target, _where(game)]


# 出撃できる顔ぶれを返す。集合の途中なら移動させて空を返す。
# weak：兵が一番少ない1部隊だけを出す（負ける道）。
func _muster(core, faction: String, target: String, weak: bool, may_gather: bool) -> Array:
	var people: Array = core.person_order.filter(func(id: String) -> bool:
		return core.persons[id].faction == faction and core.is_base_visible(core.persons[id].base))
	if weak:
		people.sort_custom(func(a: String, b: String) -> bool: return core.persons[a].troops < core.persons[b].troops)
		people = people.slice(0, 1)
	else:
		for id: String in people:
			if core.persons[id].troops < core.max_troops(core.persons[id]):
				core.hire_troops(id, core.persons[id].troop)
	var moving := false
	for id: String in people:
		var here: String = core.persons[id].base
		if target in core.roads[here]:
			continue
		var next := _next_step(core, here, target, faction)
		if not next.is_empty() and may_gather:
			moving = true
			core.move([id], next)
	if moving:
		return []
	# 出撃は1つの拠点から。いちばん人数の多い拠点を選ぶ。
	var by_base := {}
	for id: String in people:
		if core.can_attack([id], target).is_empty():
			by_base.get_or_add(core.persons[id].base, []).append(id)
	var army: Array = []
	for base: String in by_base:
		if by_base[base].size() > army.size():
			army = by_base[base]
	var limit: int = core.sortie_limit()
	if limit > 0:
		army = army.slice(0, limit)
	return army


# 自勢力の拠点を通って、出撃先の隣へ向かう次の1歩（無ければ空）。
func _next_step(core, from: String, target: String, faction: String) -> String:
	var first := {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var here: String = queue.pop_front()
		if target in core.roads[here]:
			return first[here]
		for next: String in core.roads[here]:
			if not first.has(next) and core.bases[next].owner == faction:
				first[next] = next if here == from else first[here]
				queue.append(next)
	return ""


func _fight(game: Node, army: Array, target: String, weak: bool) -> void:
	var core = game.core
	var attack: Dictionary = core.make_attack(army, target)
	attack.seed = 41902
	for region: String in core.weather:
		core.weather[region] = "clear"
	game._open_battle_dialog(attack, "attack")
	if not _press(game.dialog, ["おまかせ（画面を出さずに計算で決着）"]):
		_problem = "出撃の画面におまかせのボタンがない　%s" % _where(game)
		return
	for frame in 4:
		await process_frame
	if not core.story.get("battle_won") is bool:
		_problem = "戦闘の勝敗が物語に記録されない　%s" % _where(game)
		return
	var won: bool = core.story.battle_won
	var facts: Dictionary = core.last_battle_facts
	var how := "勝ち" if won else "負け"
	if facts.get("battle_timed_out", false):
		how += "（時間切れ）"
	_battles.append("%s %d部隊 %s" % [target, army.size(), how])
	print("　戦闘 ", target, "　", army.size(), "部隊　", how)
	_check(won != weak, "%s の戦闘が狙いどおり%s" % [target, "負け" if weak else "勝ち"])
	# 時間切れで止まったのを負けと取り違えない（時間切れの結末は別の試験で確かめる）。
	_check(not facts.get("battle_timed_out", false), "%s の戦闘が時間切れでなく決着した" % target)


# この道で届くはずの結末（章のID/場面のID）。
func _expected_ends(id: String, faction: String) -> Array:
	if id in ["city", "bridge", "watergate"]:
		var node: String = {"win": "won", "lose": "lost", "turnback": "withdraw"}[_plan]
		return ["river_story/" + node]
	var west := faction == "boat_union"
	if id == "harbor":
		var side := "west" if west else "east"
		var chapter := side + ("_castle_ending" if _plan == "win" else "_harbor_return")
		return [chapter + "/ending"]
	var prefix := "w" if west else "e"
	if _plan == "win":
		return ["w_end_open/ending" if west else "e_end_three/ending"]
	var chapter := prefix + ("_field" if _plan == "lose" else "_siege")
	return [chapter + "/" + chapter + "_loss_end"]


# 止まった場所（章・場面・種類）を1行にする。
func _where(game: Node) -> String:
	var node: Dictionary = game._story_view.flow.current() if is_instance_valid(game._story_view) else {}
	return "［%s　章=%s 場面=%s 種類=%s 出撃先=%s］" % [_label, game.core.story.get("event", ""),
		node.get("id", game.core.story.get("node", "")), node.get("kind", ""), game.core.story.get("base", "")]


func _buttons(node: Node) -> Array:
	return node.find_children("*", "Button", true, false).filter(func(button: Button) -> bool:
		return not button.is_queued_for_deletion()).map(func(button: Button) -> String: return button.text)


# 指定した文字のボタンを、先に書いたものから探して押す。
func _press(node: Node, labels: Array) -> bool:
	if node == null:
		return false
	var found := node.find_children("*", "Button", true, false)
	for label: String in labels:
		for button: Button in found:
			if button.text == label and not button.disabled and not button.is_queued_for_deletion():
				button.pressed.emit()
				return true
	return false


func _check(condition: bool, label: String) -> bool:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("NG: %s：%s" % [_label, label])
	return condition
