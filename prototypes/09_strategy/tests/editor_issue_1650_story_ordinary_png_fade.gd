# 私有の既存水門対照。編集フェードの通常試遊・登録本編への未接続を採点。実画素・物理入力・音は対象外。
extends "res://tests/editor_blank_project_campaign.gd"

const ORIGINAL_SHA := "c531aa5b72d6e9fc9fdcafc88d84c753a3958aabb7c413c0c68e89e60b9018b7"
const PNG := "res://data/strategy/assets/harbor_lantern_keeper.png"
const PNG_SHA := "5a7316506728cb89d4e5d8b65c0c5836b48377d8cb25c7a8e557feb3f9f8bc36"
const CASE_NAME := "私有対照：水門のPNGフェード"
const EVENT := "dot4_min_dialogue"
const A := "portrait_1"
const B := "portrait_2"
const T := 0.3
const EFFECT := "フェード"
const IN_KEY := "effect_57_01"
const OUT_KEY := "effect_57_02"
const FADE_IN := 0.60
const A_BASE := 0.50
const OUTLINE := "44ccffff"
const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const FadeCuts := preload("res://scripts/strategy/cutscene_sample.gd")
const FadeAttached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const FadePolicy := preload("res://scripts/strategy/cutscene_preview_fade.gd")
const ROLE := "watergate_test"
const SCENARIO := "scenario_1"
const BACK_A := "res://assets/illustrations/river_gate_twilight.png"
const BACK_B := "res://data/strategy/art/watergate-night.png"

var _stage_tag := "input"
var _states: Dictionary = {}
var _green := false


func _run() -> void:
	var argv: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = ""
	if argv == PackedStringArray(["--png-story-fade-author"]):
		mode = "author"
	elif argv == PackedStringArray(["--png-story-fade-trial-observe-old"]):
		mode = "trial"
	elif argv == PackedStringArray(["--png-story-fade-registered-old"]):
		mode = "registered"
	elif argv == PackedStringArray(["--png-story-fade-trial-check"]):
		mode = "trial"
		_green = true
	elif argv == PackedStringArray(["--png-story-fade-registered-check"]):
		mode = "registered"
		_green = true
	var src: String = OS.get_environment("VAHREN_FADE_SOURCE").simplify_path()
	var out: String = OS.get_environment("VAHREN_FADE_OUTPUT").simplify_path()
	var profile: String = OS.get_environment("VAHREN_FADE_PROFILE").simplify_path().trim_suffix("/")
	if mode.is_empty() or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not profile.contains("/dot3-fade-"+mode+"-") or not profile.is_absolute_path() \
			or profile != ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/") \
			or not src.is_absolute_path() or not out.is_absolute_path() or out.get_file() != "out" \
			or src.get_base_dir().get_file() != "input" or src.get_base_dir().get_base_dir() != out.get_base_dir() \
			or not DirAccess.dir_exists_absolute(out) or not DirAccess.get_files_at(out).is_empty() \
			or not DirAccess.get_directories_at(out).is_empty() or FileAccess.get_sha256(src) != ORIGINAL_SHA \
			or FileAccess.get_sha256(PNG) != PNG_SHA or FileAccess.file_exists("user://cutscene_effect_defaults.cfg") \
			or FileAccess.file_exists("user://read_lines.cfg") or not _no_saves() \
			or DirAccess.dir_exists_absolute("user://registered_games") or not Catalog.Portable.registered_games().is_empty():
		_fade_hold("exact isolated input/profile")
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366,768)
	root.content_scale_size = Vector2i(1366,768)
	_bridge = root.get_node("Bridge")
	if mode == "author":
		var target: String = out.path_join("watergate-fade-trial.json")
		var digest: String = await _author(src,target)
		if digest.length()!=64 or FileAccess.get_sha256(target)!=digest or FileAccess.get_sha256(src)!=ORIGINAL_SHA \
				or not _no_saves() or DirAccess.dir_exists_absolute("user://registered_games") \
				or DirAccess.get_files_at(out)!=PackedStringArray(["watergate-fade-trial.json"]) \
				or not DirAccess.get_directories_at(out).is_empty():
			_fade_hold(_stage_tag)
			return
		print("FADE_AUTHOR_ADMIT ",JSON.stringify({"phase":"author","source_sha":ORIGINAL_SHA,"png_sha":PNG_SHA,
			"draft_sha":digest,"editor":_states,"retired":true,"ran_game":false,"file_picker":false}))
		quit(0)
		return
	_stage_tag = mode+": exact admitted author handoff"
	var input: String = src.get_base_dir()
	var file: String = input.path_join("watergate-fade-trial.json")
	var a_file: String = input.path_join("fade-author-admit.json")
	var pinned_a: String = OS.get_environment("VAHREN_FADE_AUTHOR_RECEIPT_SHA")
	var pinned_draft: String = OS.get_environment("VAHREN_FADE_DRAFT_SHA")
	if pinned_a.length()!=64 or pinned_draft.length()!=64 or FileAccess.get_sha256(a_file)!=pinned_a \
			or FileAccess.get_sha256(file)!=pinned_draft:
		_fade_hold(_stage_tag)
		return
	var admission: Dictionary = _fade_read_json(a_file)
	var tests: Dictionary = admission.get("editor",{})
	var expected: Dictionary = _admitted_fade(file,admission,pinned_draft)
	if expected.is_empty() or tests.is_empty():
		_fade_hold(_stage_tag)
		return
	var authored_before: Dictionary = tests.before
	var run: Dictionary = {}
	if mode == "trial":
		run = await _trial_only(file,pinned_draft,expected,authored_before)
	else:
		run = await _registered(file,pinned_draft,expected,authored_before,out.path_join("register"))
	var output_ok: bool = DirAccess.get_files_at(out).is_empty() \
		and DirAccess.get_directories_at(out)==(PackedStringArray() if mode=="trial" else PackedStringArray(["register"]))
	if run.is_empty() or not output_ok or not _no_saves() or FileAccess.get_sha256(file)!=pinned_draft \
			or FileAccess.get_sha256(a_file)!=pinned_a or FileAccess.get_sha256(src)!=ORIGINAL_SHA or FileAccess.get_sha256(PNG)!=PNG_SHA:
		_fade_hold(_stage_tag)
		return
	var missing: bool = _old_missing(run)
	print("FADE_RUNTIME_RECEIPT ",JSON.stringify({"phase":mode,"draft_sha":pinned_draft,"a_receipt_sha":pinned_a,
		"source_sha":ORIGINAL_SHA,"png_sha":PNG_SHA,"run":run,"old_missing":missing,"green_mode":_green,
		"desired_first":A_BASE*T/FADE_IN,"other":1.0,"headless":true,"pixels":false,
		"physical_input":false,"file_picker":false,"ran_author":false,"user_game_saves":false}))
	if _green:
		if not _desired_fade(run):
			_fade_hold("candidate: not the single-clock fade or mixed/OFF contract")
			return
		print("FADE_STORY_LOGICAL_GREEN: same owner/time and narrow static PNG only")
		quit(0)
		return
	if not missing:
		_fade_hold("not the authorized fixed-old pattern; no automatic GREEN")
		return
	if mode == "registered":
		print("NG: ATTACHED_PNG_FADE_STORY_OPACITY_REQUIRED")
		quit(1)
	else:
		print("FADE_TRIAL_OBSERVED_OLD: observation only; not GREEN")
		quit(0)


func _fade_hold(why: String) -> void:
	print("FADE_STORY_SETUP: ",why)
	quit(3)


func _no_saves() -> bool:
	return not DirAccess.dir_exists_absolute("user://saves") \
		and not DirAccess.dir_exists_absolute("user://game_saves") \
		and not DirAccess.dir_exists_absolute("user://trial_saves")


func _author(src: String, file: String) -> String:
	# 原本の地図、6行、次場面を借りる。Aの材料をBにそろえ、2人が重ならない表示とBの既存輪郭だけを準備。
	var author_script := load("res://scripts/strategy/scenario_authoring.gd") as GDScript
	if author_script == null:
		return ""
	var seed := author_script.new() as RefCounted
	if seed == null or int(seed.call("open",src)) != OK or bool(seed.get("repairing_assets")):
		return ""
	var payload: Dictionary = seed.get("data")
	seed = null
	payload.name = CASE_NAME
	var base: Dictionary = payload.events[0].nodes[0].shot
	var left: Dictionary = _by_id(base.tracks,A)
	var right: Dictionary = _by_id(base.tracks,B)
	if left.is_empty() or right.is_empty() or right.source != PNG or left.has("attached_effects") or right.has("attached_effects"):
		return ""
	left.source = PNG
	left.properties.scale = 0.5
	left.properties.opacity = A_BASE
	left.keys.erase("opacity")
	right.properties.scale = 0.5
	right.properties.figure_outline_size = 12.0
	right.properties.figure_outline_color = "#" + OUTLINE
	var game: Node = await _title()
	_stage_tag = "title/normal workshop with private document seed"
	if game == null or bool(_bridge.get("trial_play")) or not game.get("_workshop_scenario").is_empty() \
			or not game.get("_workshop_portable_work").is_empty() or not game.get("_workshop_session").is_empty():
		return ""
	# 通常の制作入口が読む初期データだけを私有作品にする。ファイル欄・選択窓は開かない。
	game.set("_workshop_scenario", payload.duplicate(true))
	if not _press(game.get("dialog"),"戦略地図を作る"):
		return ""
	await process_frame
	var editor: Node = game.get_child(game.get_child_count() - 1)
	var opened := editor.get("doc") as RefCounted
	if opened == null or bool(opened.get("repairing_assets")) or opened.get("data") != payload \
			or not _press(editor,"イベントを作る"):
		return ""
	await process_frame
	var events: Node = editor.get_child(editor.get_child_count() - 1)
	var panel := events.get("_nodes") as ItemList
	if panel == null or panel.item_count != 3:
		return ""
	panel.select(0)
	panel.item_selected.emit(0)
	await process_frame
	var board := events.get("_shot") as Control
	if board == null or not board.is_visible_in_tree():
		return ""
	var authored: Dictionary = board.get("shot")
	var clean: Dictionary = authored.duplicate(true)
	if clean.tracks.size() != base.tracks.size() or _by_id(clean.tracks,A).get("source") != PNG \
			or _by_id(clean.tracks,B).get("source") != PNG:
		return ""
	var pick: int = -1
	for i: int in clean.tracks.size():
		if clean.tracks[i].id == A:
			pick = i
	if pick < 0:
		return ""
	board.call("select_track",pick)
	board.call("seek",T)
	await process_frame
	var canvas := board.get("_canvas") as Control
	var base_witness: Dictionary = _snap(canvas, {})
	if base_witness.is_empty() or not _pose_alpha(base_witness,A_BASE):
		return ""
	_states.before = base_witness

	_stage_tag = "stock plus / transition effect"
	if not await _add_fade(board):
		return ""
	var current: Dictionary = board.call("_current")
	var defaults: Array = current.get("attached_effects",[])
	if current.get("id") != A or defaults.size() != 1 or defaults[0].get("filter_name") != EFFECT \
			or defaults[0].get("properties") != {IN_KEY:0.5,OUT_KEY:0.5}:
		return ""
	_stage_tag = "actual In / Out fields"
	if not await _set_fade_field(board,IN_KEY,FADE_IN) or not await _set_fade_field(board,OUT_KEY,0.0):
		return ""
	var on_shot: Dictionary = board.get("shot").duplicate(true)
	var on_track: Dictionary = _by_id(on_shot.tracks,A)
	if on_track.get("attached_effects",[]).size() != 1:
		return ""
	var fx: Dictionary = on_track.attached_effects[0]
	var without: Dictionary = on_shot.duplicate(true)
	_by_id(without.tracks,A).erase("attached_effects")
	if without != clean or not _is_on(fx):
		return ""
	if not _at_editor(board,canvas,"on",fx,base_witness,pick,A_BASE*T/FADE_IN):
		return ""

	_stage_tag = "eye control"
	var head := board.find_child("StoryEffectHeading_attached_0",true,false) as Control
	var eye := head.get_node_or_null("StoryHeadingVisible") as BaseButton if head != null else null
	if eye == null or eye.disabled or not eye.is_visible_in_tree():
		return ""
	var start_history: int = int(board.call("get_edit_history").get("position",-1))
	var off_shot: Dictionary = on_shot.duplicate(true)
	var off: Dictionary = _by_id(off_shot.tracks,A).attached_effects[0]
	off.enabled = false
	eye.pressed.emit()
	await process_frame
	_stage_tag = "eye off: complete shot"
	if board.get("shot") != off_shot:
		return ""
	_stage_tag = "eye off: history increment"
	if int(board.call("get_edit_history").get("position",-2)) != start_history+1:
		return ""
	_stage_tag = "eye off: preview witness"
	if not _at_editor(board,canvas,"off",off,base_witness,pick,A_BASE):
		return ""
	_stage_tag = "undo: normal Edit menu"
	if not _press_cutscene_undo(board):
		return ""
	await process_frame
	_stage_tag = "undo: complete shot"
	if board.get("shot") != on_shot:
		return ""
	_stage_tag = "undo: history position"
	if int(board.call("get_edit_history").get("position",-2)) != start_history:
		return ""
	_stage_tag = "undo: preview witness"
	if not _at_editor(board,canvas,"undo",fx,base_witness,pick,A_BASE*T/FADE_IN):
		return ""

	_stage_tag = "return/Document save and reopen"
	var board_id: int = board.get_instance_id()
	var editor_canvas_id: int = canvas.get_instance_id()
	var event_id: int = events.get_instance_id()
	var editor_id: int = editor.get_instance_id()
	if not _press(events,"地図に戻る"):
		return ""
	await process_frame
	await process_frame
	if is_instance_id_valid(board_id) or is_instance_id_valid(editor_canvas_id) or is_instance_id_valid(event_id) \
			or not is_instance_id_valid(editor_id):
		return ""
	var before_save: Dictionary = opened.get("data")
	if not is_same(opened, editor.get("doc")) or before_save.events[0].nodes[0].shot != on_shot \
			or FileAccess.file_exists(file) or DirAccess.dir_exists_absolute(file):
		return ""
	# 制作画面の実Documentで別の私有先へ保存・再読込する。保存メニューやOSの選択は使わない。
	var canonical_document: Variant = JSON.parse_string(JSON.stringify(before_save," ",false,true))
	if not canonical_document is Dictionary or int(opened.call("save",file)) != OK:
		return ""
	var saved_sha: String = FileAccess.get_sha256(file)
	opened = null
	var verify := author_script.new() as RefCounted
	if saved_sha.length()!=64 or verify == null or int(verify.call("open",file)) != OK or bool(verify.get("repairing_assets")):
		return ""
	var persisted: Dictionary = verify.get("data")
	verify = null
	if persisted != canonical_document or FileAccess.get_sha256(file) != saved_sha:
		return ""

	_stage_tag = "ordinary author Map file close / unsaved confirmation"
	if not await _author_map_close(editor):
		return ""
	if is_instance_id_valid(editor_id) or is_instance_id_valid(board_id) or is_instance_id_valid(editor_canvas_id) \
			or is_instance_id_valid(event_id) or FileAccess.get_sha256(file)!=saved_sha:
		return ""
	_stage_tag = "authority: author finished without starting gameplay"
	return saved_sha


func _by_id(items: Array, key: String) -> Dictionary:
	for item: Dictionary in items:
		if item.get("id") == key:
			return item
	return {}


func _is_on(fx: Dictionary) -> bool:
	var values: Dictionary = fx.get("properties",{})
	return fx.get("enabled") == true and fx.get("filter_name") == EFFECT \
		and values.size() == 2 and is_equal_approx(float(values.get(IN_KEY,-1.0)),FADE_IN) \
		and is_zero_approx(float(values.get(OUT_KEY,-1.0))) and fx.get("keys",{}).is_empty()


func _index(menu: PopupMenu, label: String) -> int:
	for i: int in menu.item_count:
		if menu.get_item_text(i) == label and not menu.is_item_disabled(i):
			return i
	return -1


func _add_fade(board: Control) -> bool:
	var inspector: Variant = board.get("_inspector")
	var plus := inspector.get("effects") as Button if inspector != null else null
	if plus == null or plus.disabled or not plus.is_visible_in_tree():
		return false
	plus.pressed.emit()
	await process_frame
	var menu: PopupMenu
	for node: PopupMenu in root.find_children("StoryInspectorMenu","PopupMenu",true,false):
		if node.visible and not node.is_queued_for_deletion():
			if menu != null:
				return false
			menu = node
	if menu == null:
		return false
	var branch: int = _index(menu,"切り替え効果")
	if branch < 0 or menu.get_item_submenu(branch).is_empty():
		return false
	var child := menu.get_node_or_null(menu.get_item_submenu(branch)) as PopupMenu
	if child == null:
		return false
	var item: int = _index(child,EFFECT)
	if item < 0:
		return false
	child.index_pressed.emit(item)
	menu.hide()
	await process_frame
	return true


# 表示されない補助バーでなく、公式「編集 > 元に戻す」の項目 callback。
# Godot 内信号だけを使う。外部ウィンドウや物理入力の確認ではない。
func _press_cutscene_undo(board: Control) -> bool:
	var main_menu := board.get_node_or_null("StoryMainMenu") as Control
	if main_menu == null or not main_menu.is_visible_in_tree():
		return false
	var edit: MenuButton
	for child: Node in main_menu.get_children():
		if child is MenuButton and (child as MenuButton).text == "編集":
			if edit != null:
				return false
			edit = child as MenuButton
	if edit == null or edit.disabled or not edit.is_visible_in_tree():
		return false
	var popup: PopupMenu = edit.get_popup()
	popup.about_to_popup.emit()
	var entry: int = _index(popup,"元に戻す")
	if entry < 0 or popup.get_item_id(entry) != 41280:
		return false
	popup.index_pressed.emit(entry)
	return true


func _at_editor(board: Control, canvas: Control, phase: String, fx: Dictionary, baseline: Dictionary, pick: int, opacity: float) -> bool:
	if int(board.get("selected")) != pick or bool(board.get("_playing")) or not is_equal_approx(float(board.get("time")),T):
		return false
	var now: Dictionary = _snap(canvas,fx)
	if not _same_geometry(now,baseline,true) or not _pose_alpha(now,opacity):
		return false
	_states[phase] = now
	return true


func _same_geometry(a: Dictionary, b: Dictionary, same_time: bool) -> bool:
	if a.is_empty() or b.is_empty() or a.outline != b.outline or a.raw_pose_colors != b.raw_pose_colors:
		return false
	for i: int in 2:
		for j: int in a.geometry[i].size():
			if i == 0 and (j == 8 or (j == 3 and not same_time)):
				continue  # Aの透明度は専用判定。別時刻のXは通常キーが動かす。
			var left: Variant = a.geometry[i][j]
			var right: Variant = b.geometry[i][j]
			if (not is_equal_approx(float(left),float(right)) if j >= 3 else left != right):
				return false
	return true


func _snap(canvas: Control, expected: Dictionary, at := T) -> Dictionary:
	if not is_instance_valid(canvas) or not canvas.is_visible_in_tree() or not is_equal_approx(float(canvas.get("seconds")),at):
		return {}
	var texture := canvas.call("_texture",PNG) as Texture2D
	if texture == null or Vector2i(texture.get_size()) != Vector2i(1217,1293):
		return {}
	var pose: Dictionary = canvas.get("_pose")
	if not pose.get("grayscale_regions",[]).is_empty():
		return {}
	var actors: Array = pose.get("portraits",[])
	var a: Dictionary = _by_id(actors,A)
	var b: Dictionary = _by_id(actors,B)
	if actors.size() != 2 or a.is_empty() or b.is_empty() or a.source != PNG or b.source != PNG \
			or a.track.get("attached_effects",[]) != ([] if expected.is_empty() else [expected]) \
			or not b.track.get("attached_effects",[]).is_empty() or a.pose.has("_preview_tint") or b.pose.has("_preview_tint"):
		return {}
	if not is_same(texture,canvas.call("_texture",a.source)) or not is_same(texture,canvas.call("_texture",b.source)):
		return {}
	var outputs: Dictionary = canvas.get("_portrait_outputs")
	var entry: Dictionary = outputs.get(B,{})
	var layer := entry.get("layer") as Control
	var outline: Dictionary = layer.get_meta(&"outline",{}) if layer != null else {}
	var outline_color: Color = outline.get("color",Color.TRANSPARENT)
	var box := entry.get("surface") as SubViewport
	if box == null or layer == null or not layer.has_node("OutlineHorizontal") or outline.get("width") != 12.0 \
			or outline_color.to_html(true) != OUTLINE:
		return {}
	var geometry: Array = []
	var colors: Array[String] = []
	for item: Dictionary in [a,b]:
		var p: Dictionary = item.pose
		var color: Color = p.get("color",Color.WHITE)
		geometry.append([item.id,item.source,item.blend,p.x,p.y,p.get("z",0.0),p.rotation,p.scale,p.opacity])
		colors.append(color.to_html(true))
	return {"geometry":geometry,"outline":[12.0,outline_color.to_html(true)],"at":at,
		"raw_pose_colors":colors,"a_setting":"none" if expected.is_empty() else ("on" if bool(expected.get("enabled")) else "off")}


func _set_fade_field(board: Control, key: String, v: float) -> bool:
	var spin := board.find_child("StoryPropertyValue_attached_0_"+key,true,false) as SpinBox
	if spin == null or not spin.is_visible_in_tree() or not spin.editable:
		return false
	spin.value = v
	await process_frame
	var track: Dictionary = board.call("_current")
	var effects: Array = track.get("attached_effects",[])
	return track.get("id") == A and effects.size() == 1 and is_equal_approx(float(effects[0].properties[key]),v)


func _pose_alpha(sample: Dictionary, expected: float) -> bool:
	return not sample.is_empty() and is_equal_approx(float(sample.geometry[0][8]),expected) \
		and is_equal_approx(float(sample.geometry[1][8]),1.0)


# 下見の試遊（trial=true）と登録作品（false）は同じViewだが、別に採点。
func _story_journey(view: Control, game: Node, kind: String, fx: Dictionary, baseline: Dictionary) -> Dictionary:
	_stage_tag = kind+": genuine first wait"
	var flow: Variant = view.get("flow")
	var core: Variant = game.get("core")
	if core == null or core.story.get("event") != EVENT or bool(view.get("preview")) \
			or view.get_viewport() != root or bool(_bridge.get("trial_play")) != (kind == "trial"):
		return {}
	var receipts: Dictionary = {"trial":kind == "trial","waits":[],"clicks":{"down":0,"up":0},"first":{},"hold":{},"advance":{},"second":{}}
	var clicks: Dictionary = receipts.clicks
	view.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				clicks.down += 1
			else:
				clicks.up += 1)
	var uid: int = view.get_instance_id()
	var canvas := view.get("_canvas") as Control
	if canvas == null:
		return {}
	var canvas_uid: int = canvas.get_instance_id()
	var ordinal := 0
	var gate_seen := false
	for step: int in range(1450):
		if not is_instance_valid(view):
			return {}
		var node: String = flow.current_id
		if node == "done":
			break
		var pose: Dictionary = canvas.get("_pose")
		var state: Dictionary = view.get("_stop_state").to_dict()
		var at: float = float(view.get("_clock"))
		if node == "talk" and not bool(state.get("waiting",false)) and ordinal == 1 \
				and at > T+0.025 and at < FADE_IN-0.02 and receipts.advance.is_empty():
			_stage_tag = kind+": one naturally advancing frame"
			var adv: Dictionary = _snap(canvas,fx,at)
			if not _same_geometry(adv,baseline,false) or not is_equal_approx(float(adv.geometry[1][8]),1.0):
				return {}
			receipts.advance = adv
		if node == "gate" and bool(view.get("_shot_active")):
			var backgrounds: Array = pose.get("backgrounds",[])
			gate_seen = gate_seen or (backgrounds.size()==1 and backgrounds[0].source==BACK_B)
		if node == "talk" and bool(view.get("_shot_active")) and bool(state.get("waiting",false)):
			_stage_tag = kind+": wait %d"%(ordinal+1)
			var caption: Dictionary = {}
			for item: Dictionary in pose.get("texts",[]):
				if item.get("dialogue",false):
					caption = item
					break
			if ordinal >= 6 or int(state.get("next_stop",-1)) != ordinal or caption.get("id") != "text_%d"%(ordinal+1):
				return {}
			if ordinal == 0:
				var back: Array = pose.get("backgrounds",[])
				if back.size()!=1 or back[0].source != BACK_A or not is_equal_approx(at,T):
					return {}
				var first: Dictionary = _snap(canvas,fx,at)
				if not _same_geometry(first,baseline,true) or not is_equal_approx(float(first.geometry[1][8]),1.0):
					return {}
				receipts.first = first
				var held_for: int = Time.get_ticks_msec()
				await create_timer(0.18).timeout
				if not is_instance_valid(view) or flow.current_id != "talk" or Time.get_ticks_msec()-held_for < 100 \
						or clicks.down != 0 or clicks.up != 0 or not is_equal_approx(float(view.get("_clock")),T):
					return {}
				var still: Dictionary = view.get("_stop_state").to_dict()
				var held: Dictionary = _snap(canvas,fx,T)
				if not bool(still.get("waiting",false)) or int(still.get("next_stop",-1)) != 0 or held != first:
					return {}
				receipts.hold = held
				receipts.hold_ms = Time.get_ticks_msec()-held_for
				if _green:
					_stage_tag = kind+": same-clock fresh sampling / mixed controls"
					var saved_shot: Dictionary = canvas.get("shot").duplicate(true)
					var reseek: Array[float] = []
					for attempt: int in range(3):
						view.call("_apply_clock")
						var pass_frame: Dictionary = _snap(canvas,fx,T)
						if pass_frame!=first or canvas.get("shot")!=saved_shot \
								or not bool(view.get("_stop_state").to_dict().get("waiting",false)):
							return {}
						reseek.append(float(pass_frame.geometry[0][8]))
					var mixed: Dictionary = _mix_fade_isolated(canvas,saved_shot,fx)
					if mixed.is_empty() or canvas.get("shot")!=saved_shot:
						return {}
					receipts.reseek = reseek
					receipts.mixed_local = mixed
			elif ordinal == 1:
				var second: Dictionary = _snap(canvas,fx,at)
				if at <= FADE_IN or not _same_geometry(second,baseline,false) or not _pose_alpha(second,A_BASE) \
						or is_equal_approx(float(second.geometry[0][3]),float(baseline.geometry[0][3])):
					return {}
				receipts.second = second
			receipts.waits.append([ordinal,String(caption.id),at])
			_possessed_scene_click(view)
			ordinal += 1
			if clicks.down != ordinal or clicks.up != ordinal or int(view.get("_stop_state").to_dict().get("next_stop",-1)) != ordinal:
				return {}
		await process_frame
	_stage_tag = kind+": next background and stock close"
	if ordinal != 6 or not gate_seen or flow.current_id != "done" or receipts.advance.is_empty() \
			or receipts.second.is_empty() or not _press(view.get("_footer"),"閉じる"):
		return {}
	await process_frame
	await process_frame
	if game.get("_story_view") != null or not core.story.is_empty() or is_instance_id_valid(uid) or is_instance_id_valid(canvas_uid):
		return {}
	receipts.gate = gate_seen
	receipts.retired = true
	return receipts


func _possessed_scene_click(view: Control) -> void:
	var point: Vector2 = view.get_global_transform_with_canvas() * (view.size * Vector2(0.30,0.28))
	for down: bool in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.position = point
		ev.global_position = point
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.pressed = down
		root.push_input(ev,true)


func _old_missing(run: Dictionary) -> bool:
	return bool(run.get("retired",false)) and _pose_alpha(run.first,A_BASE) \
		and _pose_alpha(run.hold,A_BASE) and _pose_alpha(run.advance,A_BASE) \
		and _pose_alpha(run.second,A_BASE) and float(run.advance.at) < FADE_IN


func _registered(source: String, source_sha: String, fx: Dictionary, baseline: Dictionary, dest: String) -> Dictionary:
	_stage_tag = "registered: title launcher / empty private registry"
	var builtin: Array = Catalog.games()
	if builtin.is_empty() or not Catalog.Portable.registered_games().is_empty() \
			or DirAccess.make_dir_absolute(dest) != OK \
			or change_scene_to_file("res://scenes/game_launcher.tscn") != OK:
		return {}
	await scene_changed
	await process_frame
	var launcher: Node = current_scene
	if launcher == null or not _named(launcher,"CreateRegisteredGame"):
		return {}
	await process_frame
	_stage_tag = "registered: stock form fields, never file chooser"
	var reg := launcher.find_child("GameRegistration",true,false) as AcceptDialog
	if reg == null or not reg.visible or not _fill_reg(reg,"GameRegistrationName",CASE_NAME) \
			or not _fill_reg(reg,"GameRegistrationScenarioPath",source) or not _named(reg,"GameRegistrationAddScenario"):
		return {}
	await process_frame
	if not _fill_reg(reg,"GameRegistrationRole_faction_ferrymen",ROLE) \
			or not _fill_reg(reg,"GameRegistrationDestination",dest):
		return {}
	var emitted: Array[String] = []
	reg.connect("registered",func(id: String) -> void: emitted.append(id))
	if not _named(reg,"GameRegistrationSubmit"):
		return {}
	await process_frame
	await process_frame
	_stage_tag = "registered: exact package/registry/preserved event data"
	if emitted.size() != 1 or not Catalog.Portable.valid_game_id(emitted[0]):
		return {}
	var id: String = emitted[0]
	var reg_dir: String = "user://registered_games"
	var reg_file: String = reg_dir.path_join(id+".json")
	var receipt: Dictionary = _fade_read_json(reg_file)
	var manifest: String = receipt.get("manifest_path","")
	if not manifest.is_absolute_path() or manifest.get_file() != "game.json" or manifest.get_base_dir().get_base_dir() != dest \
			or receipt.get("id") != id or Catalog.Portable.registered_games().size() != 1:
		return {}
	var package: Dictionary = _fade_read_json(manifest)
	var packed_file: String = manifest.get_base_dir().path_join("scenario_1/シナリオ.json")
	var packed: Dictionary = _fade_read_json(packed_file)
	var authored: Dictionary = _fade_read_json(source)
	var identity: Dictionary = Catalog.work_identity(id,SCENARIO)
	var work: String = identity.get("id","")
	var packed_sha: String = FileAccess.get_sha256(packed_file)
	var manifest_sha: String = FileAccess.get_sha256(manifest)
	if not Assets.valid_work_id(work) or identity.get("path") != packed_file or identity.get("sha256") != packed_sha \
			or receipt.get("identities",{}).get(SCENARIO) != work or packed_sha.is_empty() or manifest_sha.is_empty() \
			or authored.is_empty() or packed.get("events") != authored.get("events") \
			or packed.get("intro_events") != authored.get("intro_events") or packed.get("portable_assets") != 1 \
			or package.get("format") != "vahren-game" or package.get("id") != id or package.get("scenarios",[]).size() != 1 \
			or package.scenarios[0].source != "scenario_1/シナリオ.json" or package.scenarios[0].factions != {ROLE:"ferrymen"}:
		return {}
	var done := launcher.find_child("GameRegistrationDone",true,false) as AcceptDialog
	if done == null or not done.visible or done.get_meta("folder","") != manifest.get_base_dir():
		return {}
	done.get_ok_button().pressed.emit()
	await process_frame
	_stage_tag = "registered: actual registered New Game and role"
	if not _named(launcher,"GameSelect_"+id) or launcher.get("_selected") != id or not _named(launcher,"LaunchSelectedGame"):
		return {}
	await scene_changed
	await process_frame
	var game: Node = current_scene
	if game == null or game.scene_file_path != "res://scenes/strategy.tscn" \
			or _bridge.get("game_profile") != id or bool(_bridge.get("trial_play")) \
			or not _named(game.get("dialog"),"GameMenuNew"):
		return {}
	await process_frame
	if not _named(game.get("dialog"),"GameFaction_"+ROLE):
		return {}
	await process_frame
	var view := game.get("_story_view") as Control
	var core: Variant = game.get("core")
	if view == null or core == null or bool(_bridge.get("trial_play")) or _bridge.get("game_scenario_id") != SCENARIO \
			or core.player_faction() != "ferrymen" or core.portable_work.get("id") != work \
			or core.portable_work.get("sha256") != packed_sha or view.get("dialogue_work_id") != "portable:"+work:
		return {}
	var run: Dictionary = await _story_journey(view,game,"registered",fx,baseline)
	var remaining: Array = Catalog.games().filter(func(row: Dictionary): return String(row.id) != id)
	if run.is_empty() or remaining != builtin or FileAccess.get_sha256(manifest) != manifest_sha \
			or FileAccess.get_sha256(packed_file) != packed_sha or FileAccess.get_sha256(source) != source_sha \
			or DirAccess.get_files_at(reg_dir) != PackedStringArray([id+".json"]) or not _no_saves():
		return {}
	run.package_sha = manifest_sha
	run.scenario_sha = packed_sha
	return run


func _named(parent: Node, id: String) -> bool:
	if parent == null:
		return false
	var button := parent.find_child(id,true,false) as BaseButton
	if button == null or not button.is_visible_in_tree() or button.disabled:
		return false
	button.pressed.emit()
	return true


func _fill_reg(parent: Node, id: String, value: String) -> bool:
	var box := parent.find_child(id,true,false) as LineEdit
	if box == null or not box.is_visible_in_tree() or not box.editable:
		return false
	box.text = value
	box.text_changed.emit(value)
	return box.text == value


func _fade_read_json(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

# Same ordinary Map retirement as the separately admitted author-only route.
func _author_map_close(editor: Node) -> bool:
	var menu_button := editor.find_child("StrategyFileMenu",true,false) as MenuButton
	if menu_button==null or not menu_button.is_visible_in_tree():
		return false
	var popup: PopupMenu = menu_button.get_popup()
	var entry: int = _index(popup,"閉じる")
	if entry<0:
		return false
	popup.id_pressed.emit(popup.get_item_id(entry))
	await process_frame
	var confirmations: Array[ConfirmationDialog] = []
	for item: Node in editor.get_children():
		if item is ConfirmationDialog and item.visible and item.dialog_text=="保存していない変更があります。閉じますか？":
			confirmations.append(item)
	if confirmations.size()!=1:
		return false
	var yes: Button = confirmations[0].get_ok_button()
	if yes==null or yes.disabled or not yes.is_visible_in_tree():
		return false
	yes.pressed.emit()
	await process_frame
	await process_frame
	return true


func _admitted_fade(file: String, admission: Dictionary, draft_sha: String) -> Dictionary:
	if admission.get("phase")!="author" or admission.get("source_sha")!=ORIGINAL_SHA \
			or admission.get("png_sha")!=PNG_SHA or admission.get("draft_sha")!=draft_sha \
			or admission.get("retired")!=true or admission.get("ran_game")!=false or admission.get("file_picker")!=false:
		return {}
	var cases: Dictionary = admission.get("editor",{})
	if cases.size()!=4:
		return {}
	for name: String in ["before","on","off","undo"]:
		var row: Dictionary = cases.get(name,{})
		var geo: Array = row.get("geometry",[])
		if geo.size()!=2 or not geo[0] is Array or not geo[1] is Array or geo[0].size()!=9 or geo[1].size()!=9 \
				or row.get("at",-1.0)!=T or row.get("outline")!=[12.0,OUTLINE] \
				or geo[0][0]!=A or geo[1][0]!=B or geo[0][1]!=PNG or geo[1][1]!=PNG \
				or not _pose_alpha(row,A_BASE*T/FADE_IN if name in ["on","undo"] else A_BASE):
			return {}
	for phase: String in ["on","off","undo"]:
		if not _same_geometry(cases[phase],cases.before,true):
			return {}
	var draft: Dictionary = _fade_read_json(file)
	if draft.get("name")!=CASE_NAME or draft.get("events",[]).is_empty() or draft.events[0].get("nodes",[]).is_empty():
		return {}
	var shot: Dictionary = draft.events[0].nodes[0].get("shot",{})
	var role_a: Dictionary = _by_id(shot.get("tracks",[]),A)
	var role_b: Dictionary = _by_id(shot.get("tracks",[]),B)
	var fx: Array = role_a.get("attached_effects",[])
	if role_a.get("source")!=PNG or role_b.get("source")!=PNG or fx.size()!=1 or not _is_on(fx[0]) \
			or not role_b.get("attached_effects",[]).is_empty() or not is_equal_approx(float(role_a.properties.get("opacity",-1.0)),A_BASE):
		return {}
	return fx[0].duplicate(true)


func _trial_only(file: String, file_sha: String, fx: Dictionary, baseline: Dictionary) -> Dictionary:
	_stage_tag = "trial: fresh Document and ordinary workshop, no author edit"
	var author_script := load("res://scripts/strategy/scenario_authoring.gd") as GDScript
	if author_script==null:
		return {}
	var doc := author_script.new() as RefCounted
	if doc==null or int(doc.call("open",file))!=OK or bool(doc.get("repairing_assets")):
		return {}
	var payload: Dictionary = doc.get("data")
	doc = null
	var game: Node = await _title()
	if game==null or bool(_bridge.get("trial_play")) or not game.get("_workshop_scenario").is_empty() \
			or not game.get("_workshop_portable_work").is_empty() or not game.get("_workshop_session").is_empty():
		return {}
	game.set("_workshop_scenario",payload.duplicate(true))
	if not _press(game.get("dialog"),"戦略地図を作る"):
		return {}
	await process_frame
	var editor: Node = game.get_child(game.get_child_count()-1)
	var live := editor.get("doc") as RefCounted
	if live==null or bool(live.get("repairing_assets")) or live.get("data")!=payload:
		return {}
	live = null
	var editor_id: int = editor.get_instance_id()
	if not _press(editor,"試遊") or game.get("_workshop_scenario")!=payload:
		return {}
	await process_frame
	if not bool(_bridge.get("trial_play")) or not _press(game.get("dialog"),"渡し守　（",true):
		return {}
	var view := game.get("_story_view") as Control
	if view==null or bool(view.get("preview")) or view.get_viewport()!=root:
		return {}
	var run: Dictionary = await _story_journey(view,game,"trial",fx,baseline)
	if run.is_empty() or is_instance_id_valid(editor_id) or FileAccess.get_sha256(file)!=file_sha:
		return {}
	return run

# 純サンプルだけの追加対照。実行中のゲームShot/Canvasへ設定を書かない。
func _mix_fade_isolated(canvas: Control, clean: Dictionary, fx: Dictionary) -> Dictionary:
	if not canvas.has_method("_fade_story_png_frame"):
		return {}
	var wipe: Dictionary = {"kind":FadeAttached.Filters.kind_for("ワイプ",true),"enabled":false}
	FadeAttached.Filters.initialize(wipe,"ワイプ")
	var live_wipe: Dictionary = wipe.duplicate(true)
	live_wipe.enabled = true
	var off_fade: Dictionary = fx.duplicate(true)
	off_fade.enabled = false
	var keyed: Dictionary = fx.duplicate(true)
	keyed.keys = {IN_KEY:[[0.0,FADE_IN,"linear"],[0.5,0.7,"linear"]]}
	if not FadeAttached.valid([wipe,fx,keyed,off_fade,live_wipe]):
		return {}
	var cases: Array = [[fx],[wipe,fx],[fx,wipe],[fx,live_wipe],[off_fade],[keyed],[fx],[fx],[fx],[fx]]
	var names: Array[String] = ["singleton","off-before","off-after","both-on","fade-off","effect-key","legacy-outline",
		"two-targets","two-targets-mask-b","two-targets-mask-a"]
	var game_expected: Array[float] = [0.25,0.50,0.50,0.50,0.50,0.50,0.50,0.50,0.50,0.50]
	# 既存編集の扱いは変えない。普通PNG単独に自己キー/既存輪郭がある従来例は
	# 元の編集ヘルパー側だけの値を記録し、新ゲーム対象に広げない。
	var editor_expected: Array[float] = [0.25,0.50,0.50,0.50,0.50,0.25,0.25,0.25,0.25,0.50]
	var got: Dictionary = {"editor_model":[],"game_model":[],"labels":names}
	for index: int in cases.size():
		var shot: Dictionary = clean.duplicate(true)
		var target: Dictionary = _by_id(shot.get("tracks",[]),A)
		var neighbor: Dictionary = _by_id(shot.get("tracks",[]),B)
		if target.is_empty() or neighbor.is_empty():
			return {}
		target.attached_effects = cases[index].duplicate(true)
		if names[index]=="legacy-outline":
			target.properties.figure_outline_size = 12.0
			target.properties.figure_outline_color = "#"+OUTLINE
		elif names[index].begins_with("two-targets"):
			neighbor.properties.erase("figure_outline_size")
			neighbor.properties.erase("figure_outline_color")
			neighbor.attached_effects = [fx.duplicate(true)]
			if names[index]=="two-targets-mask-a":
				target["mask"] = FadeCuts.MASK_DEFAULTS.duplicate(true)
			elif names[index]=="two-targets-mask-b":
				neighbor["mask"] = FadeCuts.MASK_DEFAULTS.duplicate(true)
		var unchanged: Dictionary = shot.duplicate(true)
		var sampled: Dictionary = FadeCuts.sample(shot,T,false)
		var sample_a: Dictionary = _by_id(sampled.get("portraits",[]),A)
		var peer: Dictionary = _by_id(sampled.get("portraits",[]),B).duplicate(true)
		if names[index].begins_with("two-targets"):
			# 「マスクで一方が後段除外」でも構造上2帯。別の全体clipが先に止めるだけではないことを採点する。
			if not sampled.get("clip_masks",[]).is_empty() or sample_a.is_empty() or peer.is_empty() \
					or (sample_a.get("mask",{}) != {}) != (names[index]=="two-targets-mask-a") \
					or (peer.get("mask",{}) != {}) != (names[index]=="two-targets-mask-b"):
				return {}
		var source_frame: Dictionary = {"time":T,"pose":sampled,"children":[],"clip_runs":{}}
		var frozen_frame: Dictionary = source_frame.duplicate(true)
		var game_frame: Dictionary = canvas.call("_fade_story_png_frame",source_frame,shot)
		var game_again: Dictionary = canvas.call("_fade_story_png_frame",source_frame,shot)
		var game_target: Dictionary = _by_id(game_frame.pose.portraits,A)
		if peer.is_empty() or game_target.is_empty() or source_frame!=frozen_frame or game_frame!=game_again \
				or _by_id(game_frame.pose.portraits,B)!=peer or shot!=unchanged:
			return {}
		if names[index].begins_with("two-targets") and game_frame!=frozen_frame:
			return {}
		var actual_game: float = float(game_target.pose.opacity)
		var edit_frame: Dictionary = frozen_frame.duplicate(true)
		var edit_only: Dictionary = _by_id(edit_frame.pose.portraits,A)
		FadePolicy.apply(edit_frame,shot)
		var actual_editor: float = float(edit_only.pose.opacity)
		if not is_equal_approx(actual_game,game_expected[index]) \
				or not is_equal_approx(actual_editor,editor_expected[index]) or shot!=unchanged:
			return {}
		var editor_peer: Dictionary = _by_id(edit_frame.pose.portraits,B)
		if names[index] in ["two-targets","two-targets-mask-a"]:
			if not is_equal_approx(float(editor_peer.pose.opacity),0.5):
				return {}
		elif editor_peer!=peer:
			return {}
		got.game_model.append(actual_game)
		got.editor_model.append(actual_editor)
	return got


func _desired_fade(run: Dictionary) -> bool:
	if not bool(run.get("retired",false)) or not _pose_alpha(run.first,A_BASE*T/FADE_IN) \
			or not _pose_alpha(run.hold,A_BASE*T/FADE_IN) or not _pose_alpha(run.second,A_BASE) \
			or not _pose_alpha(run.advance,A_BASE*clampf(float(run.advance.at)/FADE_IN,0.0,1.0)) \
			or run.get("reseek",[]).size()!=3 or run.get("mixed_local",{}).get("game_model",[]).size()!=10:
		return false
	for value: float in run.reseek:
		if not is_equal_approx(value,A_BASE*T/FADE_IN):
			return false
	return true
