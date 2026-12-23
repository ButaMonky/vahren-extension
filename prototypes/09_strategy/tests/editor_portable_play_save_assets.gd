# 空の別プロフィールで、同じ作品を選んで通常セーブを進行ごと再開する。
extends "res://tests/editor_portable_play_save_paths.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Story := preload("res://scripts/strategy/scenario_event_view.gd")
const ADDED := "added_during_play"


func _prepare_work_fixture(_path: String) -> bool:
	return true


func _record_saves() -> void:
	await super._record_saves()
	if _failed != 0:
		return
	var source := _folder.path_join("received")
	var path := source.path_join(SCENARIO_FILE)
	var recorded: Dictionary = Loader.load_json(_folder.path_join(SAVES["出撃待ち"]))
	var edition_hash := FileAccess.get_sha256(path)
	var editor := HarborEditor.new()
	root.add_child(editor)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "作者がプレイした作品を開き直す"):
		editor.queue_free()
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(FileAccess.get_sha256(path) == edition_hash and editor.portable_work.id == recorded.portable_work.id
			and _press(editor, "拠点を足す"), "作品を開いただけでは版を変更せず、拠点追加を選ぶ"):
		editor.queue_free()
		return
	var before: int = editor.doc.data.bases.size()
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(440, 750)))
	if not _check(editor.doc.data.bases.size() == before + 1
			and _press(editor, "名前を付けて保存…") and _last_file(editor) != null,
			"実際の地図操作で拠点を追加し、作者画面から保存を選ぶ"):
		editor.queue_free()
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(FileAccess.get_sha256(path) != edition_hash and editor.portable_work.id == recorded.portable_work.id
			and _press(editor, "作品を書き出す…") and _last_file(editor) != null,
			"作者が元の場所に編集を保存し、同じ作品として書き出す"):
		editor.queue_free()
		return
	var out := _folder.path_join("out")
	var repacked := out.path_join("作品-" + HARBOR_TITLE)
	_last_file(editor).dir_selected.emit(out)
	await process_frame
	_check(HarborEditor.Document.Assets.portable_identity(repacked.path_join(SCENARIO_FILE)).get("id") == recorded.portable_work.id,
		"作品の追加拠点を含む再書き出しで同じ作品識別子を保持")
	editor.queue_free()
	await process_frame
	var slot: String = ProjectSettings.globalize_path(_bridge.save_path(0))
	if not _check(_copy(_folder.path_join(SAVES["出撃待ち"]), slot), "編集前の実F5をロード枠に戻す"):
		return
	var game := await _title()
	_check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
			and game.core != null and game.core.scenario.bases.size() == before + 1 and game.map_picture.texture != null
			and _bridge.load_notice.contains("新しい版") and game.core.story == recorded.story and _harbor_state(game) == _saved_state(recorded),
			"作者が元の場所で保存し直した後は、同じ進行のまま新しい版の台本で続け、知らせる（#1130 作者の決定）")
	if _check(FileAccess.file_exists(repacked.path_join(SCENARIO_FILE)), "移すための再書き出し先を確認"):
		_remove_tree(source)
		_check(DirAccess.rename_absolute(repacked, source) == OK, "元の作品を外し、別プロフィールに再書き出し版を渡す")


func _prepare_portable_fixture(game: Node) -> void:
	# 現行の作者画面にはプレイ途中の拠点追加がないので、進行中の拠点一覧に用意する。
	if not game.core.bases.has(ADDED):
		var base: Dictionary = game.core.bases[EAST].duplicate(true)
		base.id = ADDED
		base.name = "北の新しい砦"
		base.x = 1260
		base.y = 750
		game.core.bases[ADDED] = base
		game.core.base_order.append(ADDED)


func _load_moved_saves() -> void:
	var moved := _folder.path_join("new-parent/project")
	var path := moved.path_join(SCENARIO_FILE)
	var project := HarborEditor.Document.new()
	if not _check(project.open(path) == OK, "同じ作品を移設先で直接開ける"):
		return
	var relocated := _asset_paths(project.data)
	var foreign := moved.path_join("同じ名前の別作品.json")
	var foreign_data: Dictionary = Loader.load_json(path)
	# 名前やパスでは区別できない、独立した作品を用意する。
	foreign_data.portable_work_id = Crypto.new().generate_random_bytes(16).hex_encode()
	var file := FileAccess.open(foreign, FileAccess.WRITE)
	file.store_string(JSON.stringify(foreign_data))
	file.close()
	var current: Dictionary = HarborEditor.Document.Assets.portable_identity(path)
	for label: String in SAVES:
		var received := _folder.path_join(SAVES[label])
		var saved: Dictionary = Loader.load_json(received)
		var slot: String = ProjectSettings.globalize_path(_bridge.save_path(0))
		DirAccess.make_dir_recursive_absolute(slot.get_base_dir())
		var original_hash := FileAccess.get_sha256(received)
		if not _check(_copy(received, slot) and FileAccess.get_sha256(slot) == original_hash
				and saved.portable_work.id == current.id and saved.portable_work.sha256 != current.sha256
				and project.data.bases.size() == saved.scenario.bases.size() + 1
				and _asset_paths(saved.scenario).all(func(asset: String) -> bool: return asset.begins_with("./assets/"))
				and _record(saved.bases, ADDED).maps.default == _asset_paths(saved.scenario)[2],
				label + "では同じ作品の識別と、埋め込み・進行の相対素材参照を記録"):
			return
		var game := await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
				and game.core == null and _shows(game.dialog, "元の作品が見つかりません"),
				label + "では通常タイトルが移設先の作品を案内"):
			return
		if label == "出撃待ち":
			await _reject_other_or_incomplete_work(game, foreign, path, relocated[0])
			if not _check(FileAccess.get_sha256(slot) == original_hash and FileAccess.get_sha256(path) == current.sha256,
					"別作品、不足、キャンセルではセーブと作品を上書きしない"):
				return
		if not _check(await _choose_work(game, path) and game.core != null,
				label + "から同じ作品を指定して通常ロード"):
			return
		var snapshot := _harbor_state(game)
		_check(snapshot == _saved_state(saved) and int(game.core.rng.state) == int(saved.rng_state)
				and game.core.round_no == int(saved.round),
				label + "の領有・残兵・経験値・ターン・乱数を維持")
		# 古いセーブは新しい版の台本で続ける（#1130）ので、台本の拠点には追加分も入り、F5 は今の版を記録する。
		_check(_asset_paths(game.core.scenario) == relocated and game.map_picture.texture != null
				and game.core.portable_work.path == path and game.core.portable_work.id == current.id
				and game.core.scenario.bases.size() == saved.scenario.bases.size() + 1 and not DirAccess.dir_exists_absolute(_folder.path_join("received")),
				label + "の作品と背景を新しい場所だけから表示")
		_check(game.core.bases[EAST].maps.default == relocated[2]
				and game.core.bases[ADDED].maps.default == relocated[2] and game.core.bases[ADDED].owner == "red"
				and FileAccess.get_sha256(slot) == original_hash,
				label + "の既存・進行中の追加拠点の戦場と領有を合わせ、ロードでは上書きしない")
		if label == "出撃待ち":
			await _capture_map("B-title-load-reconnected")
			await _restored_portrait(game)
			_prepare_extra_stage(game, relocated[2])
			await _sortie_after_move(game, saved.story)
		else:
			_end_after_move(game, saved.story, snapshot)
			_key(KEY_F5)
			var again: Dictionary = Loader.load_json(slot)
			_check(again.portable_work.path == path and again.portable_work.sha256 == current.sha256
					and again.portable_work.id == current.id
					and again.scenario.map_image == saved.scenario.map_image and not again.has("story"),
					"再開後に操作して保存したときだけ、新しい場所と続きの進行でF5を更新")
		_bridge.battle_request.clear()
		_bridge.battle_result.clear()


func _reject_other_or_incomplete_work(game: Node, foreign: String, right: String, art: String) -> void:
	var canceled := await _pick_work(game)
	if _check(canceled != null, "作品選択を操作"):
		canceled.canceled.emit()
		await process_frame
		_check(game.core == null and _bridge.core == null, "作品指定をキャンセルしても進行を開かない")
	_check(await _choose_work(game, foreign) and game.core == null and _bridge.core == null
			and _shows(game.dialog, "異なる"),
			"同じ題名の別作品を指定したときに、違う作品だと案内")
	var original_work := right + ".held"
	if not _check(DirAccess.rename_absolute(right, original_work) == OK, "同じ場所で別作品を選ぶ状況を一時的に作る"):
		return
	var replaced := _copy(foreign, right)
	_check(replaced and await _choose_work(game, right) and game.core == null and _shows(game.dialog, "異なる"),
		"同じ題名で同じパスでも、識別子が違えば別作品と案内")
	DirAccess.remove_absolute(right)
	if not _check(DirAccess.rename_absolute(original_work, right) == OK, "元の作品ファイルを確認して戻す"):
		return
	var held := art + ".held"
	if not _check(DirAccess.rename_absolute(art, held) == OK, "背景素材を試験用に一時隔離"):
		return
	_check(await _choose_work(game, right) and game.core == null and _bridge.core == null
			and _shows(game.dialog, art.get_file()),
			"同じ作品でも同梱素材が足りなければ不足箇所を案内")
	_check(DirAccess.rename_absolute(held, art) == OK, "不足を解消すると同じ作品を選び直せる")


func _shows(dialog: Node, message: String) -> bool:
	if dialog == null:
		return false
	for label: Label in dialog.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.contains(message):
			return true
	return false


func _pick_work(game: Node) -> FileDialog:
	if not _press(game.dialog, "作品ファイルを選ぶ…"):
		return null
	await process_frame
	return _last_file(game)


func _choose_work(game: Node, path: String) -> bool:
	var dialog := await _pick_work(game)
	if dialog == null:
		return false
	dialog.file_selected.emit(path)
	await process_frame
	return true


func _restored_portrait(game: Node) -> void:
	var held: Dictionary = game.core.story.duplicate(true)
	var story := Story.new()
	story.project = game.core.scenario
	game.add_child(story)
	story.begin(story.project.events[0], {"faction": game.core.player_faction()})
	var limit := Time.get_ticks_msec() + 13000
	while story._shot_active and story._clock < TIMES[1] and Time.get_ticks_msec() < limit:
		await process_frame
	_check(story._clock >= TIMES[1] and _is_skin((await _pixels(story._canvas))[1]) and game.core.story == held,
		"移設セーブから戻した立ち絵を通常の演出画面で描き、進行位置を維持")
	story.queue_free()
	await process_frame


func _prepare_extra_stage(game: Node, map: String) -> void:
	var stage := Battle.build_stage(game.core, {"from": HOME, "to": ADDED,
		"attackers": ["pilot"], "defenders": ["marshal"], "seed": 77}, "attack")
	var data: Dictionary = Loader.load_all(stage)
	_check(stage.map == map and data.get("map", {}).get("format") == "vahren-map" and stage.squads.size() == 2,
		"進行中に追加した拠点の外部戦場を、通常戦闘の設定から読み出せる")
