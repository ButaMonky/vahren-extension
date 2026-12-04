# 作品とF5枠を、元のゲームと保存先がない別の実行環境へ送る。
extends "res://tests/check_returning_tide_f5.gd"

const RECEIPT := "receipt.json"
const SLOT_COPY := "slot_0.json"
const OUTGOING := "original-work"
const MOVED := "moved-work"
const CHART := "strategy/assets/returning_tide_chart.png"
const SHOTS := ["returning_tide_keep_before.png", "returning_tide_keep_rise.png"]
const FIELDS := ["maps/field_reeds_w.json", "maps/field_flat_e.json"]

var _transfer := ""
var _side := ""
var _completed := false


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var profile := OS.get_environment("VAHREN_TIDE_F5_PROFILE").replace(String.chr(92), "/").simplify_path()
	var data_path := OS.get_user_data_dir().replace(String.chr(92), "/").simplify_path()
	var bridge := root.get_node("Bridge")
	_slot = ProjectSettings.globalize_path(bridge.save_path(0))
	if _check(args.size() == 3 and args[0] in ["send", "receive"]
			and args[1].is_absolute_path() and args[2] in ["west", "east"]
			and profile.get_file().begins_with(PROFILE_PREFIX)
			and data_path.to_lower().begins_with(profile.to_lower() + "/")
			and not FileAccess.file_exists(_slot), "空の試験専用プロフィールと移設先を指定"):
		_transfer = args[1].simplify_path()
		_side = args[2]
		if args[0] == "send":
			await _send_portable()
		else:
			await _receive_portable()
		_check(_completed, "引き渡し、または移設した戦闘の結末まで到達")
	_finish()


func _send_portable() -> void:
	var work := Document.new()
	if not _check(work.open(CAMPAIGN) == OK, "作者用の戦略作品を開く"):
		return
	if _side == "west":
		var raw_folder := _transfer.path_join("built-in-references")
		if not _check(work.export_portable(raw_folder) == OK, "本体内の参照の書き出し方を確認"):
			return
		var raw: Dictionary = Loader.load_json(raw_folder.path_join(Document.Assets.FILE_NAME))
		print("本体内の攻城地図参照：", _base(raw, "tide_keep").maps.default)
	# 作者がファイル選択で素材を指定したときと同じ絶対パスを使い、作品フォルダーに同梱する。
	work.data.map_image = ProjectSettings.globalize_path(Loader.battle_map_path(work.data.map_image))
	for id: String in ["west_reed", "east_flat", "tide_keep"]:
		var spot := _base(work.data, id)
		spot.maps.default = ProjectSettings.globalize_path(Loader.battle_map_path(spot.maps.default))
	for event: Dictionary in work.data.events:
		for node: Dictionary in event.nodes:
			if node.kind == "shot":
				for track: Dictionary in node.shot.tracks:
					if track.kind == "background":
						track.source = ProjectSettings.globalize_path(track.source)
	var package_root := _transfer.path_join(OUTGOING)
	var package := package_root.path_join(Document.Assets.FILE_NAME)
	if not _check(work.export_portable(package_root) == OK, "使う戦場と絵を作品に同梱　" + work.problem):
		return
	var portable: Dictionary = Loader.load_json(package)
	var paths := [_base(portable, "tide_keep").maps.default, _base(portable, "west_reed").maps.default,
		_base(portable, "east_flat").maps.default, portable.map_image]
	for node: Dictionary in _event(portable, "w_ready").nodes:
		if node.kind == "shot":
			for track: Dictionary in node.shot.tracks:
				if track.kind == "background":
					paths.append(track.source)
	if not _check(paths.size() == 6 and paths.all(func(path: String) -> bool:
			return path.begins_with("./assets/") and FileAccess.file_exists(package_root.path_join(path))),
			"戦場3枚、背景、浮上前後の絵の参照が作品内にある"):
		return
	change_scene_to_file(STRATEGY_SCENE)
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_strategy_workshop()
	var workshop: Editor
	for child: Node in game.get_children():
		if child is Editor and not child.is_queued_for_deletion():
			workshop = child
	if not _check(workshop != null, "通常タイトルの作者画面を開く"):
		return
	workshop._load(package)
	var west := _side == "west"
	var prefix := "w" if west else "e"
	var faction := "boat_union" if west else "beacon_watch"
	var name_prefix := "汐杭の舟組" if west else "岬守の烽火隊"
	var target := "west_reed" if west else "east_flat"
	var slip := "west_slip" if west else "east_slip"
	var main := ["saya", "w_line"] if west else ["toma", "e_line"]
	if not _check(_press(workshop, "試遊") and _press(game.dialog, name_prefix, true)
			and game.core.player_faction() == faction and game.core.portable_work.get("path") == package,
			"同梱した作品から通常の勢力選択を行う"):
		return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("base") == target, "選んだ側の野戦を開始する"):
		return
	var field_attack: Dictionary = game.core.make_attack(main, target)
	field_attack.seed = 643
	var field_stage := Battle.build_stage(game.core, field_attack, "attack")
	game = await _fight_and_return(game, field_attack, field_stage)
	if not _check(game != null and game.core.bases[target].owner == faction
			and _press(game._story_view, "閉じる") and _press(game._story_view, "次へ")
			and _press(game._story_view, "道を開く") and _press(game._story_view, "次へ")
			and _press(game._story_view, "閉じる"), "野戦勝利から再開発・山道開通・乗っ取りへ進む"):
		return
	if not _check(game._story_view.flow.current_id == "watch_takeover_scene"
			and _press(game._story_view, "次へ") and _press(game._story_view, "次へ")
			and game._story_view.flow.current_id == prefix + "_landing_notice"
			and game.core.is_base_visible("tide_keep") and game.core.bases.tide_keep.revealed_from == slip,
			"作品の浮上を実行し、選んだ側の桟橋を開く"):
		return
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
			and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
			and game.core.story.get("base") == "tide_keep", "通常の出撃待ちへ進む"):
		return
	var army: Array = _prepare_siege(game, target, slip, main)
	if army.is_empty():
		return
	var attack: Dictionary = game.core.make_attack(army, "tide_keep")
	attack.seed = 643
	var stage := Battle.build_stage(game.core, attack, "attack")
	if not _check(stage.map.begins_with(package_root.path_join("assets") + "/")
			and stage.sides["0"].dir == _side, "同梱した攻城地図と攻め口を使う"):
		return
	var state := JSON.stringify(_war_state(game.core, attack))
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "通常の攻城戦を開始"):
		return
	var battle := await _wait_scene(game, BATTLE_SCENE)
	if battle == null:
		return
	battle.paused = true
	var sim = battle.sim
	sim.set_auto(0, true)
	var gate := _entry_gate(battle, _side)
	if gate.is_empty():
		_check(false, "保存する門が見つからない")
		return
	while sim.winner == -1 and sim.tick < 5000 and is_equal_approx(sim.hp[gate.unit], sim.max_hp[gate.unit]):
		sim.step()
	var tick: int = sim.tick
	var health: float = sim.hp[gate.unit]
	var bytes: PackedByteArray = sim.capture_checkpoint()
	if not _check(sim.winner == -1 and health > 0 and health < sim.max_hp[gate.unit], "門を傷めた途中で保存"):
		return
	_send_key(KEY_F5)
	await process_frame
	var record: Dictionary = Loader.load_json(_slot)
	if not _check(record.get("portable_work", {}).get("path") == package
			and Marshalls.base64_to_raw(record.get("active_battle", {}).get("checkpoint", "")) == bytes,
			"通常のF5で作品のIDと現在の戦闘を保存"):
		return
	if not _check(_press(battle, "保存してタイトルへ"), "通常の保存操作で元の戦闘を中断"):
		return
	var title := await _wait_scene(battle, STRATEGY_SCENE)
	if title == null:
		return
	var suspended: Dictionary = Loader.load_json(_slot)
	if not _check(Marshalls.base64_to_raw(suspended.get("active_battle", {}).get("checkpoint", "")) == bytes
			and DirAccess.copy_absolute(_slot, _transfer.path_join(SLOT_COPY)) == OK,
			"タイトルに戻った後も同じ戦闘記録のF5枠を複製"):
		return
	var receipt := {"project": _project_root(), "profile": OS.get_user_data_dir(), "slot": _slot,
		"package": package, "tick": tick, "hp": health, "state": state,
		"sha256": FileAccess.get_sha256(_slot)}
	_completed = _check(Document._write_document(_transfer.path_join(RECEIPT), receipt) == OK, "照合用に刻みと元の場所を記録")
	print("%s：F5 %d、門 %.1f" % [_side, tick, health])


func _receive_portable() -> void:
	var package := _transfer.path_join(MOVED).path_join(Document.Assets.FILE_NAME)
	var receipt: Dictionary = Loader.load_json(_transfer.path_join(RECEIPT))
	if not _check(not receipt.is_empty() and FileAccess.file_exists(package)
			and _project_root() != receipt.project and OS.get_user_data_dir() != receipt.profile
			and not DirAccess.dir_exists_absolute(receipt.project) and not DirAccess.dir_exists_absolute(receipt.profile)
			and not FileAccess.file_exists(receipt.slot) and not FileAccess.file_exists(receipt.package),
			"元のゲーム、プロフィール、作品、保存枠の場所を参照できない"):
		return
	var source_assets := FIELDS + [SIEGE, CHART, "strategy/returning_tide_campaign.json"]
	for image: String in SHOTS:
		source_assets.append("strategy/assets/" + image)
	if not _check(source_assets.all(func(path: String) -> bool:
			return not FileAccess.file_exists(Loader.battle_map_path(path))), "受け取り側にも元の戦場と画像を置かない"):
		return
	if not _check(DirAccess.make_dir_recursive_absolute(_slot.get_base_dir()) == OK
			and DirAccess.copy_absolute(_transfer.path_join(SLOT_COPY), _slot) == OK
			and FileAccess.get_sha256(_slot) == receipt.sha256, "元と同じF5枠を独立した空の保存先に置く"):
		return
	var record: Dictionary = Loader.load_json(_slot)
	var checkpoint := Marshalls.base64_to_raw(String(record.active_battle.checkpoint))
	change_scene_to_file(STRATEGY_SCENE)
	await scene_changed
	var game := current_scene
	game.set_process(false)
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
			and _press(game.dialog, "作品ファイルを選ぶ…"), "タイトルのF5枠から移した作品を尋ねられる"):
		return
	var picker := game.find_child("PortableSaveProject", true, false) as FileDialog
	if not _check(picker != null, "同じ作品を選ぶファイルダイアログが開く"):
		return
	picker.file_selected.emit(package)
	var battle := await _wait_scene(game, BATTLE_SCENE)
	if battle == null:
		return
	var bridge := root.get_node("Bridge")
	var sim = battle.sim
	var gate := _entry_gate(battle, _side)
	if not _check(battle.paused and sim.tick == int(receipt.tick) and not gate.is_empty()
			and is_equal_approx(sim.hp[gate.unit], float(receipt.hp)) and sim.capture_checkpoint() == checkpoint
			and JSON.stringify(_war_state(bridge.core, bridge.battle_request.attack)) == receipt.state
			and bridge.battle_request.stage.map.begins_with(package.get_base_dir().path_join("assets") + "/"),
			"移設先だけで同じ戦闘記録、傷んだ門、領有、隊、同梱の戦場を復元"):
		return
	var broken := -1
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
		if broken < 0 and gate.state == "broken":
			broken = sim.tick
	if not _check(sim.winner == 0 and broken > int(receipt.tick), "移設先で攻め口の門を破壊して勝利"):
		return
	print("%s：再開 %d、門破壊 %d、勝利 %d" % [_side, int(receipt.tick), broken, sim.tick])
	_send_key(KEY_ENTER)
	game = await _wait_scene(battle, STRATEGY_SCENE)
	if game == null:
		return
	game.set_process(false)
	var finished: Dictionary = Loader.load_json(_slot)
	if not _check(not finished.has("active_battle") and finished.portable_work.path == package
			and finished.story.get("battle_won", false), "勝利結果を移設した作品の保存へ書き戻す"):
		return
	game._close_dialog()
	game._process(0.0)
	var end_event := "w_end_open" if _side == "west" else "e_end_three"
	_completed = _check(_press(game._story_view, "閉じる") and game.core.story.event == end_event
		and _press(game._story_view, "次へ") and _press(game._story_view, "閉じる"),
		"移設した攻城戦から勢力固有の結末へ進む")


func _project_root() -> String:
	return ProjectSettings.globalize_path("res://").trim_suffix("/")
