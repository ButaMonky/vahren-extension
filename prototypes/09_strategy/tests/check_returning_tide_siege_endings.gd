# 返し潮の両勢力で、実際の攻城から時間切れ・手動撤退・敗北の結末を通す。
extends "res://tests/check_returning_tide_field_timeout.gd"

const DIALOGUE := {
	"west": {"speaker": "櫂のサヤ", "timeout": "合図が三つだった。刻限だ。引き潮を待とう。",
		"retreat": "水が上がる。足場が残るうちに舟を引け。", "loss": "橋板は流された。船渠の灯だけは消すまい。"},
	"east": {"speaker": "灯守のトウマ", "timeout": "退路の三灯が消える時刻だ。負傷者と一緒に帰る。",
		"retreat": "この先は足が届かない。合図を返しながら尾根へ戻れ。", "loss": "城の門は閉じた。山道だけは麓まで守ろう。"},
}
const ENDING := {"timeout": "時間切れ。", "retreat": "撤退。", "loss": "敗北。"}
var _endings := 0


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	if _check(ClassDB.class_exists("BattleNative"), "戦闘エンジンを使用できる"):
		await _play_routes()
	_check(_endings == 6, "両勢力で3種類の攻城の結末を閉じた")
	print("返し潮の攻城の結末　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 各勢力の試遊、野戦、再開発、城の浮上は既存試験の実戦経路を使う。
# 浮上後の出撃直前から分岐し、各結末の後は元の戦略状態で既存の勝利経路を続ける。
func _fight_and_return(game: Node, attack: Dictionary, stage: Dictionary, siege := false) -> Node:
	if siege:
		var original = game.core
		var bridge := root.get_node("Bridge")
		var snapshot: Dictionary = original.to_dict().duplicate(true)
		for ending: String in ["timeout", "retreat", "loss"]:
			var copy = Strategy.make_core(original.scenario)
			if not _check(copy.from_dict(snapshot.duplicate(true)).is_empty(), "城の浮上後の出撃待ちを復元"):
				return null
			bridge.core = copy
			game._after_load()
			game = await _siege_ending(game, attack, stage.sides["0"].dir, ending)
			if game == null:
				return null
		bridge.core = original
		game._after_load()
	return await super._fight_and_return(game, attack, stage, siege)


func _siege_ending(game: Node, full_attack: Dictionary, direction: String, ending: String) -> Node:
	var chapter := ("w" if direction == "west" else "e") + "_siege_" + ending
	var source := "west_slip" if direction == "west" else "east_slip"
	var is_timeout := ending == "timeout"
	var withdraw := ending == "retreat"
	var keep: Dictionary = game.core.bases.tide_keep
	if not _check(keep.owner == "sill_order" and keep.revealed_from == source and keep.battle_time_limit_sec == 300
			and game.core.story.get("waiting") and game.core.story.get("base") == "tide_keep",
			chapter + "：浮上した城は潮門衆が領有し、出撃を待つ"):
		return null
	if is_timeout:
		keep.battle_time_limit_sec = 2
	var army: Array = full_attack.attackers
	if ending == "loss":
		army = ["w_reserve" if direction == "west" else "e_reserve"]
	var attack: Dictionary = game.core.make_attack(army, "tide_keep")
	attack.seed = 643
	if not _check(game.core.can_attack(army, "tide_keep").is_empty() and attack.from == source
			and attack.defenders == ["razu", "muro"], chapter + "：正規の攻め口と城の守備隊"):
		return null
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), chapter + "：通常戦闘へ進む"):
		return null
	var battle := await _wait_for_scene(BATTLE_SCENE)
	var bridge := root.get_node("Bridge")
	if not _check(battle != null and battle.sim.native != null and bridge.battle_request.stage.map == SIEGE
			and bridge.battle_request.stage.sides["0"].dir == direction, chapter + "：作品の戦場と攻城方向"):
		return null
	if ending == "loss":
		if not battle.sim.auto_teams[0]:
			_key(KEY_C)
		_key(KEY_3)
	var deadline := Time.get_ticks_msec() + 90000
	while battle.sim.winner == -1 and Time.get_ticks_msec() < deadline:
		if withdraw and battle.sim.tick >= 6:
			break
		await process_frame
	var decided: bool = battle.sim.winner == 1 and battle.end_label.visible and "敗北" in battle.end_label.text
	if is_timeout:
		decided = battle.sim.winner == BattleTime.TIMEOUT_WINNER and battle.sim.tick == 60 and "守り側の勝ち" in battle.end_label.text
	elif withdraw:
		decided = battle.sim.winner == -1 and battle.sim.tick >= 6 and "退却して戦略画面へ" in battle.hud.text
	if not _check(decided, "%s：期待した戦況でEnterを押せる（%d刻み、判定%d）" % [chapter, battle.sim.tick, battle.sim.winner]):
		return null
	var troops := {}
	for commander: String in army:
		var slot: int = bridge.battle_request.stage._owners.find(commander)
		if not _check(slot >= 0, chapter + "：出撃した隊の番号を照合　" + commander):
			return null
		var members: Array = battle.sim.squad_members[battle.sim.stage_squad_ids[slot]]
		var count := 0
		for soldier: int in members.slice(1):
			count += int(battle.sim.alive[soldier])
		troops[commander] = count
	print("%s　%d刻み、帰還兵 %s" % [chapter, battle.sim.tick, troops])
	_enter()
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.bases.tide_keep.owner == "sill_order" and game.core.story.get("battle_won") == false
			and game.core.story.get("battle_timed_out", false) == is_timeout and game.core.story.get("battle_withdrew", false) == withdraw,
			chapter + "：領有を保ち、今回の決着を戦略に記録"):
		return null
	for commander: String in army:
		var person: Dictionary = game.core.persons[commander]
		_check(person.base == source and person.acted and person.troops == troops[commander]
				and (ending == "loss" or person.troops > 0), chapter + "：戦場の生存兵を出撃元に戻す　" + commander)
	if not _check(_press(game.dialog, "閉じる [Esc]"), chapter + "：戦闘結果を閉じる"):
		return null
	deadline = Time.get_ticks_msec() + 10000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var story: Control = game._story_view
	if not _check(story != null and story.flow.current_id == chapter and _displays(story, DIALOGUE[direction].speaker)
			and _displays(story, DIALOGUE[direction][ending]), chapter + "：専用の話者と台詞が表示された"):
		return null
	if not _check(_press(story, "次へ") and story.flow.current_id == chapter + "_end"
			and _displays(story, ENDING[ending] + "生存者は出撃元へ帰還した。"), chapter + "：専用の結末の帰還文"):
		return null
	if not _check(_press(story, "閉じる") and game.core.story.is_empty() and game._story_view == null,
			chapter + "：結末を閉じ、戦略へ戻る"):
		return null
	_endings += 1
	return game


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var input := InputEventKey.new()
		input.keycode = code
		input.pressed = pressed
		root.push_input(input, true)
