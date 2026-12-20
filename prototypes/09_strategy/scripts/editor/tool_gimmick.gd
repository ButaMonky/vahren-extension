# マップギミックの台本を作る道具。選ぶと画面の下にタイムラインが出る。
#   右の設定欄：台本の選択・トラックを足す・選んだトラックの設定
#   下：タイムライン（timeline_view.gd）と再生ボタン
#   地図：選んだトラックの範囲・道筋・変わるマスを描く。「地図で引く」ボタンのあとは、左ドラッグで四角を引く
# 再生すると、地図の上で台本を実際に動かす（計算に効く部分も、見た目の部分も）。止めると地図はもとに戻る。
extends "res://scripts/editor/editor_tool.gd"

const EventList := preload("res://scripts/editor/gimmick_event_list.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const TimelineView := preload("res://scripts/editor/timeline_view.gd")
const GimmickRunner := preload("res://scripts/gimmick_runner.gd")
const GimmickView := preload("res://scripts/gimmick_view.gd")
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const ScenarioDocument := preload("res://scripts/strategy/scenario_authoring.gd")
const RATE := 30
# 時刻として丸めの説明を出す数の欄（#1166）。
const TIME_KEYS := ["at", "t0", "t1"]

var doc_i := 0                  # 編集中の台本（editor.gimmick_docs の番号）
var selected := -1              # 選んでいるトラック
var time := 0.0                 # 再生位置（秒）
var playing := false
var loop_span := false
var ensemble_preview := false     # 戦闘開始を起点に、時間指定の台本を重ねて下見する
var speed := 1.0
var picking := ""               # 地図で引いている項目（"area" など）。"path" は道筋をクリックで足す
var _pick_start := Vector2i(-1, -1)
var _pick_end := Vector2i(-1, -1)
var _path_i := -1

var _panel: Control             # 下の欄
var _timeline: TimelineView
var _time_label: Label
var _ensemble_button: CheckButton
var _ensemble_notice: Label
var _loop_button: CheckBox
var _timeline_picker: OptionButton
var _play_button: Button
var _props: VBoxContainer
var _events: VBoxContainer
var _add_track: MenuButton
var _selected_path := ""
var _event_map_id := 0
var _seen_docs: Array = []
var _ensemble_rows: Array[Dictionary] = []

# 再生（試しに動かす）
var _preview := false
var _snap_terrain: Array = []
var _snap_objects: Array = []
var _snap_cover := {}
var _snap_heights := PackedInt32Array()
var _snap_edge := PackedByteArray()
var _preview_runner: GimmickRunner  # 戦闘と同じ台本の計算を、表示する地図に適用する
var _ptick := 0
var _pchanged := {}             # 再生で変わったマス（止めたときに描き直す）
var _gv                         # GimmickView（見た目）

# 地形の変化を描いて記録する
var _record_track := -1
var _record_terrain: Array = []
var _record_heights := PackedInt32Array()


func _init() -> void:
	title = "マップギミック"
	hint = "[下のタイムライン] 棒・◆をドラッグで時間を動かす　目盛りをドラッグで再生位置　[Space] 再生・一時停止"
	key = KEY_M


func uses_brush() -> bool:
	return false


# ---------- 台本 ----------
func doc() -> Dictionary:
	var docs: Array = editor.gimmick_docs
	if docs.is_empty():
		return {}
	doc_i = clampi(doc_i, 0, docs.size() - 1)
	return docs[doc_i]["data"]


func select_event(i: int) -> void:
	if not ensemble_preview:
		stop()
	var docs: Array = editor.gimmick_docs
	doc_i = clampi(i, 0, maxi(0, docs.size() - 1))
	_selected_path = String(docs[doc_i].path) if not docs.is_empty() else ""
	selected = -1
	picking = ""
	if not ensemble_preview:
		time = 0.0
	_refresh_events()
	_redraw()


func _event_titles() -> Array:
	return editor.gimmick_docs.map(func(d): return String(d.data.get("name", d.path)))


func add_event() -> void:
	var title := String(editor.unique_name("新しいイベント", _event_titles()))
	editor.new_gimmick_doc(title)
	select_event(editor.gimmick_docs.size() - 1)


func duplicate_event() -> void:
	if doc().is_empty():
		return
	var copied := doc().duplicate(true)
	copied.name = editor.unique_name(String(copied.get("name", "イベント")) + "の写し", _event_titles())
	editor.new_gimmick_doc("", copied)
	select_event(editor.gimmick_docs.size() - 1)


func remove_event() -> void:
	if doc().is_empty():
		return
	stop()
	editor.begin_meta_edit()
	editor.map.gimmicks.erase(editor.gimmick_docs[doc_i].path)
	editor.gimmick_docs.remove_at(doc_i)
	editor.end_meta_edit()
	select_event(doc_i)


func rename_event(value: String) -> String:
	var event := doc()
	var name := value.strip_edges()
	if name.is_empty():
		return "イベント名を入力してください"
	if name == event.get("name", ""):
		return ""
	if _event_titles().has(name):
		return "同じ名前のイベントがあります"
	editor.begin_meta_edit()
	event.name = name
	editor.end_meta_edit()
	_redraw()
	return ""


func set_event_start(seconds: float) -> void:
	var event := doc()
	var previous: Variant = event.get("start", {})
	var timing: Dictionary = previous.duplicate() if previous is Dictionary else {"type": "time"}
	if float(timing.get("t", 0)) == seconds:
		return
	editor.begin_meta_edit()
	timing["t"] = seconds
	event.start = timing
	editor.end_meta_edit()


# 空欄は項目を消し、ほかの台本の編集と同じ履歴に記録する。
func set_event_result_signal(value: String) -> String:
	var event := doc()
	var signal_name: String = editor.DataLoader.normalize_gimmick_result_signal(value)
	if event.is_empty() or event.get("result_signal", null) == signal_name \
			or (signal_name.is_empty() and not event.has("result_signal")):
		return signal_name
	editor.begin_meta_edit()
	if signal_name.is_empty():
		event.erase("result_signal")
	else:
		event.result_signal = signal_name
	editor.end_meta_edit()
	return signal_name


func set_event_trigger(area: String, object_name: String, lua: String) -> void:
	var event := doc()
	if lua.strip_edges().is_empty() and area.is_empty() and object_name.is_empty():
		if not event.has("trigger"):
			return
		editor.begin_meta_edit()
		event.erase("trigger")
	else:
		var trigger := {"area": area, "object": object_name, "lua": lua}
		if event.get("trigger", {}) == trigger:
			return
		editor.begin_meta_edit()
		event.trigger = trigger
	editor.end_meta_edit()


func _refresh_events() -> void:
	var map_id: int = editor.map.get_instance_id()
	if not ensemble_preview:
		_ensemble_rows.clear()
	elif _ensemble_rows.is_empty() or map_id != _event_map_id or not is_same(_seen_docs, editor.gimmick_docs):
		_ensemble_rows = _collect_ensemble_rows()
	_event_map_id = map_id
	_seen_docs = editor.gimmick_docs
	if is_instance_valid(_events):
		_events.refresh()
	if is_instance_valid(_add_track):
		_add_track.disabled = ensemble_preview or doc().is_empty()
	if is_instance_valid(_ensemble_button):
		_ensemble_button.disabled = not ensemble_preview and editor.gimmick_docs.is_empty()
		_refresh_ensemble_notice()
	_build_props()


# 履歴や地図タブの切替後も、再生対象は台本の番号ではなく同じ保存名で選び直す。
func _sync_event_selection() -> void:
	var map_id: int = editor.map.get_instance_id()
	if map_id != _event_map_id:
		doc_i = 0
		selected = -1
		picking = ""
		time = 0.0
	else:
		for i in editor.gimmick_docs.size():
			if editor.gimmick_docs[i].path == _selected_path:
				doc_i = i
				return
		selected = -1
	doc_i = clampi(doc_i, 0, maxi(0, editor.gimmick_docs.size() - 1))
	_selected_path = String(editor.gimmick_docs[doc_i].path) if not editor.gimmick_docs.is_empty() else ""


func tracks() -> Array:
	var d := doc()
	return d.get("tracks", []) if not d.is_empty() else []


func battle_tick_rate() -> int:
	return maxi(1, int(editor.data["rules"].get("tick_rate", RATE)))


func add_frame_hazard(first_tick: int, end_tick: int, cell: Vector2i) -> void:
	if ensemble_preview or doc().is_empty():
		return
	if playing:
		toggle_play()
	var rate := battle_tick_rate()
	var hazard := Schema.make("hazard", float(first_tick) / rate, editor.map)
	hazard.t1 = float(end_tick) / rate
	hazard.rect = [[cell.x, cell.y], [cell.x, cell.y]]
	edit_begin()
	tracks().append(hazard)
	selected = tracks().size() - 1
	_timeline_picker.select(0)
	_set_timeline_view(0)
	edit_end()
	changed()


func select(i: int) -> void:
	if selected != i:
		picking = ""
	selected = i
	_build_props()
	_redraw()


func edit_begin() -> void:
	editor.begin_meta_edit()


func edit_end() -> void:
	editor.end_meta_edit()
	_build_props()


# 台本が変わった（再生中なら、その時間の様子を作り直す）
func changed() -> void:
	if not is_same(_seen_docs, editor.gimmick_docs):
		var old_path := _selected_path
		_sync_event_selection()
		if old_path != _selected_path:
			stop()
			time = 0.0
		_refresh_events()
	if _preview:
		if doc().is_empty():
			stop()
		else:
			_restart_at(time, true)
	_redraw()


func _redraw() -> void:
	if is_instance_valid(_timeline):
		_timeline.fit_if_event_changed()
		_timeline.queue_redraw()
	if is_instance_valid(_frame_sheet) and _frame_sheet.visible:
		_frame_sheet.sync()
	if is_instance_valid(_bulk_key_button):
		var trs := tracks()
		_bulk_key_button.disabled = ensemble_preview or selected < 0 or selected >= trs.size() or Schema.key_lists(trs[selected]).is_empty()


# ---------- 道具を選んだ・やめた ----------
func activate() -> void:
	if _panel == null:
		_make_panel()
	editor.set_bottom_panel(_panel)
	_panel.owner = editor
	_timeline.owner = editor


func deactivate() -> void:
	stop()
	picking = ""
	editor.set_bottom_panel(null)


func _make_panel() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	_play_button = editor._button("▶ 再生", toggle_play)
	_play_button.custom_minimum_size = Vector2(96, 30)
	bar.add_child(_play_button)
	bar.add_child(editor._button("■ 止める（地図を戻す）", stop))
	bar.add_child(editor._button("⏮ 最初へ", func() -> void: seek(0.0)))
	var sp := OptionButton.new()
	for s in [0.25, 0.5, 1.0, 2.0]:
		sp.add_item("×%s" % str(s))
	sp.selected = 2
	sp.item_selected.connect(func(i: int) -> void: speed = [0.25, 0.5, 1.0, 2.0][i])
	bar.add_child(sp)
	_time_label = Label.new()
	_time_label.custom_minimum_size = Vector2(120, 0)
	bar.add_child(_time_label)
	bar.add_child(editor._button("◀ 1コマ", _step_frame.bind(-1)))
	bar.add_child(editor._button("1コマ ▶", _step_frame.bind(1)))
	_loop_button = CheckBox.new()
	_loop_button.text = "選択区間をループ"
	_loop_button.toggled.connect(func(on: bool): loop_span = on)
	bar.add_child(_loop_button)
	var note := Label.new()
	note.text = "Ctrl＋ホイールで時間軸を拡大"
	note.clip_text = true
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_font_size_override("font_size", 12)
	note.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	bar.add_child(note)
	v.add_child(bar)
	var views := HBoxContainer.new()
	_timeline_picker = OptionButton.new()
	_timeline_picker.name = "GimmickTimelineMode"
	for caption in ["帯", "項目のキー", "コマ表"]:
		_timeline_picker.add_item(caption)
	_timeline_picker.tooltip_text = "同じ台本を別の形で表示する"
	_timeline_picker.item_selected.connect(_set_timeline_view)
	views.add_child(_timeline_picker)
	var fit: Button = editor._button("全体を表示", func() -> void: _timeline.fit_event())
	fit.tooltip_text = "下見に使う台本の始まりから最後までを時間軸に収める"
	views.add_child(fit)
	_bulk_key_button = editor._button("全項目にキー", _add_all_property_keys)
	_bulk_key_button.tooltip_text = "選んだトラックのすべての項目に、今のコマの値を記録する"
	_bulk_key_button.disabled = true
	views.add_child(_bulk_key_button)
	_ensemble_button = CheckButton.new()
	_ensemble_button.name = "GimmickEnsemblePreview"
	_ensemble_button.text = "戦闘全体の下見"
	_ensemble_button.tooltip_text = "戦闘開始を0秒として、複数の台本を重ねて確認する。帯は最後に設定した時刻までを示します"
	_ensemble_button.toggled.connect(set_ensemble_preview)
	views.add_child(_ensemble_button)
	_ensemble_notice = Label.new()
	_ensemble_notice.name = "GimmickEnsembleNotice"
	_ensemble_notice.clip_text = true
	_ensemble_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	views.add_child(_ensemble_notice)
	v.add_child(views)
	_timeline = TimelineView.new()
	_timeline.name = "TimelineView"
	_timeline.tool = self
	_timeline.font = editor._font
	_timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_timeline.custom_minimum_size = Vector2(0, 200)
	v.add_child(_timeline)
	_frame_sheet = preload("gimmick_frame_sheet.gd").new()
	_frame_sheet.name = "GimmickFrameSheet"
	_frame_sheet.tool = self
	_frame_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame_sheet.hide()
	v.add_child(_frame_sheet)
	_panel = v
	_ensemble_button.set_pressed_no_signal(ensemble_preview)
	_ensemble_button.disabled = not ensemble_preview and editor.gimmick_docs.is_empty()
	_refresh_ensemble_notice()
	_redraw()


var _frame_sheet: VBoxContainer
var _bulk_key_button: Button


func _set_timeline_view(index: int) -> void:
	_timeline.visible = ensemble_preview or index != 2
	_frame_sheet.visible = not ensemble_preview and index == 2
	if not ensemble_preview and index != 2:
		_timeline.set_display_mode("bands" if index == 0 else "keys")
	_redraw()


# 個別の時刻と戦闘全体の時刻を切り替える前に、元の地図へ戻す。
func set_ensemble_preview(enabled: bool) -> void:
	if enabled == ensemble_preview or (enabled and editor.gimmick_docs.is_empty()):
		return
	stop()
	ensemble_preview = enabled
	time = 0.0
	picking = ""
	_ensemble_button.set_pressed_no_signal(enabled)
	_timeline_picker.disabled = enabled
	_loop_button.disabled = enabled
	_refresh_events()
	_set_timeline_view(_timeline_picker.selected)
	if enabled:
		seek(0.0)
	else:
		_redraw()


# 実戦では部隊の状態で発動する台本を、発動時刻が決まっている台本から分ける。
func _has_lua_trigger(event: Dictionary) -> bool:
	var condition: Variant = event.get("trigger")
	return condition is Dictionary and not String(condition.get("lua", "")).strip_edges().is_empty()


# 戦闘開始を基準にして、イベントごとの帯と条件の有無を下段に表示する。
func ensemble_rows() -> Array[Dictionary]:
	return _ensemble_rows


func _collect_ensemble_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for entry: Dictionary in editor.gimmick_docs:
		var event: Dictionary = entry.data
		var start: float = float(event.get("start", {}).get("t", 0.0))
		var end := 0.0
		for track: Dictionary in event.get("tracks", []):
			end = maxf(end, Schema.span(track).y)
			for mark: Array in Schema.marks(track):
				end = maxf(end, float(mark[2]))
			for key: String in Schema.key_lists(track):
				for point: Array in track[key]:
					end = maxf(end, float(point[0]))
		rows.append({"name": String(event.get("name", entry.path)), "start": start,
			"end": start + end, "pending": _has_lua_trigger(event)})
	return rows


# 条件待ちの台本は一覧に残し、再生される条件を説明する。
func _refresh_ensemble_notice() -> void:
	_ensemble_notice.visible = ensemble_preview
	if not ensemble_preview:
		return
	var waiting := PackedStringArray()
	for entry: Dictionary in editor.gimmick_docs:
		if _has_lua_trigger(entry.data):
			waiting.append(String(entry.data.get("name", entry.path)))
	var caption := "戦闘開始からの時刻　・　帯をドラッグして下見"
	if not waiting.is_empty():
		caption = "Lua条件で始まる台本は待機中（%s）　・　個別の下見で確認できます" % "、".join(waiting)
	_ensemble_notice.text = caption
	_ensemble_notice.tooltip_text = caption


func _add_all_property_keys() -> void:
	var trs := tracks()
	if selected < 0 or selected >= trs.size():
		return
	var tr: Dictionary = trs[selected]
	var moment := float(roundi(time * RATE)) / float(RATE)
	var pending: Array[Dictionary] = []
	for field: Dictionary in Schema.fields(String(tr.type)):
		var property: String = field.key
		if field.kind != "keys" or not tr.get(property) is Array:
			continue
		var keys: Array = tr[property]
		if keys.any(func(key): return roundi(float(key[0]) * RATE) == roundi(moment * RATE)):
			continue
		var value: Variant = 0.0
		if not keys.is_empty():
			value = preload("res://scripts/keyframes.gd").sample(keys, moment)
			if value is Color:
				value = "#" + (value as Color).to_html(false)
		elif field.get("color", false):
			value = "#ffffff"
		pending.append({"keys": keys, "value": value})
	if pending.is_empty():
		return
	edit_begin()
	for addition in pending:
		preload("motion_key_insert.gd").insert_key(addition.keys, moment, addition.value)
	edit_end()
	changed()


# ---------- 右の設定欄 ----------
func build_options(box: VBoxContainer) -> void:
	_sync_event_selection()
	_events = EventList.new()
	box.add_child(_events)
	_events.setup(self)
	var add := MenuButton.new()
	add.text = "＋ トラックを足す（再生位置に）"
	add.flat = false
	for i in Schema.TYPES.size():
		add.get_popup().add_item(Schema.TYPES[i][1] + "　—　" + Schema.TYPES[i][3], i)
	add.get_popup().id_pressed.connect(func(id: int) -> void:
		edit_begin()
		tracks().append(Schema.make(Schema.TYPES[id][0], snappedf(time, 0.1), editor.map))
		selected = tracks().size() - 1
		editor.end_meta_edit()
		changed()
		_build_props())
	box.add_child(add)
	_add_track = add
	box.add_child(HSeparator.new())
	_props = VBoxContainer.new()
	_props.add_theme_constant_override("separation", 4)
	box.add_child(_props)
	_refresh_events()


func _build_props() -> void:
	if _props == null or not is_instance_valid(_props):
		return
	for ch in _props.get_children():
		_props.remove_child(ch)
		ch.queue_free()
	if ensemble_preview:
		return
	var trs := tracks()
	if selected < 0 or selected >= trs.size():
		_props.add_child(editor.make_note("タイムラインの行をクリックすると、そのトラックの設定がここに出ます"))
		return
	var tr: Dictionary = trs[selected]
	var head := HBoxContainer.new()
	var lab: Label = editor.make_label("%s の設定" % Schema.type_name(String(tr["type"])))
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(lab)
	head.add_child(editor._button("写す", func() -> void:
		edit_begin()
		trs.insert(selected + 1, tr.duplicate(true))
		selected += 1
		editor.end_meta_edit()
		changed()
		_build_props()))
	head.add_child(editor._button("消す", func() -> void:
		edit_begin()
		trs.remove_at(selected)
		selected = -1
		editor.end_meta_edit()
		changed()
		_build_props()))
	_props.add_child(head)
	_props.add_child(editor.make_note(Schema.info(String(tr["type"]))[3]))
	for f in Schema.fields(String(tr["type"])):
		if tr.type == "hazard" and f.key in ["t0", "t1"]:
			f.step = 1.0 / battle_tick_rate()
		# 流れ（#817）の欄は形が流れのときだけ、四角の範囲・押す向きは流れ以外のときだけ出す。
		if tr.type == "hazard" and f.has("flow") and bool(f.flow) != (String(tr.get("shape", "rect")) == "flow"):
			continue
		_add_field(tr, f)
	if tr["type"] == "cutscene":
		for problem: String in BattleCutscene.particle_anchor_issues(tr.get("shot", {}), editor.map):
			_props.add_child(editor.make_note(problem))
		_props.add_child(editor.make_note(String(tr.get("shot_name", "演出を選んでください。"))))
		_props.add_child(editor._button("演出を読み込む…", _choose_cutscene_file.bind(tr)))
		_add_cutscene_placement(tr)
		_add_cutscene_order(tr)
		_add_cutscene_cast(tr)
		var pause := CheckBox.new()
		pause.name = "BattleCutscenePause"
		pause.text = "演出中は戦闘を止める"
		pause.button_pressed = tr.get("pause_battle", false) == true
		pause.tooltip_text = "演出とクリック送りだけが進み、戦闘と制限時間は演出が終わるまで止まります。"
		pause.toggled.connect(func(enabled: bool):
			_set_field(tr, "pause_battle", enabled)
			_build_props())
		_props.add_child(pause)
		if pause.button_pressed:
			var action := FoldableContainer.new()
			action.title = "演出のあとに人材を変身させる"
			action.folded = String(tr.get("awakening_person", "")).is_empty()
			var fields := VBoxContainer.new()
			action.add_child(fields)
			_props.add_child(action)
			for item in [
				["awakening_person", "変身する人材のID"],
				["awakening_unit", "変身先の兵種ID"],
				["awakening_skill", "変身後の技ID（空欄で兵種の技）"],
			]:
				var field := LineEdit.new()
				var key: String = item[0]
				field.name = key
				field.placeholder_text = item[1]
				field.tooltip_text = item[1]
				field.text = String(tr.get(key, ""))
				var save := func():
					var value := field.text.strip_edges()
					if tr.get(key, "") != value:
						_set_field(tr, key, value)
				field.text_submitted.connect(func(_text: String): save.call())
				field.focus_exited.connect(save)
				fields.add_child(editor.make_label(item[1]))
				fields.add_child(field)
			fields.add_child(editor.make_note("作品の「人材」「兵種」「戦闘の技」で使うIDを指定します。人材と兵種を空欄にすると変身しません。"))
			var persistent := CheckBox.new()
			persistent.name = &"BattleAwakeningPersistent"
			persistent.text = "戦闘後も兵種・技を引き継ぐ"
			persistent.button_pressed = tr.get("awakening_persistent", false) == true
			persistent.tooltip_text = "変身した本人が生きて戻ると、次の出撃でも新しい兵種と技を使います。"
			persistent.toggled.connect(func(enabled: bool): _set_field(tr, "awakening_persistent", enabled))
			fields.add_child(persistent)


# 画面の前後と、戦場内に表示する場合の支点と幅を決める。
func _add_cutscene_placement(track: Dictionary) -> void:
	const MODES := ["top", "under_hud", "world"]
	var picker := OptionButton.new()
	picker.name = "BattleCutscenePlacement"
	picker.add_item("操作表示（HUD）の上")
	picker.add_item("操作表示（HUD）の下・天気の上")
	picker.add_item("戦場内（マスに固定）")
	var placement := BattleCutscene.placement(track)
	picker.select(MODES.find(placement))
	picker.item_selected.connect(func(index: int):
		_set_field(track, "cutscene_placement", MODES[index])
		_build_props())
	_props.add_child(editor.make_label("演出の表示先"))
	_props.add_child(picker)
	if placement != "world":
		return
	var middle := [floori(editor.map.width * 0.5), floori(editor.map.height * 0.5)]
	var cell: Variant = track.get("cutscene_world_cell", middle)
	if not cell is Array or cell.size() != 2:
		cell = middle
	var row := HBoxContainer.new()
	for axis in 2:
		var limit: int = editor.map.width if axis == 0 else editor.map.height
		var coordinate := _spin(float(cell[axis]), 0, limit - 1, 1, func(value: float):
			cell[axis] = roundi(value)
			_set_field(track, "cutscene_world_cell", cell.duplicate()))
		coordinate.name = ["BattleCutsceneWorldX", "BattleCutsceneWorldY"][axis]
		coordinate.prefix = ["横", "縦"][axis]
		coordinate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(coordinate)
	_props.add_child(row)
	_props.add_child(editor.make_label("戦場内での幅（px）"))
	var width := _spin(BattleCutscene.world_size(track).x, 32, 1920, 1,
		func(value: float): _set_field(track, "cutscene_world_width", value))
	width.name = "BattleCutsceneWorldWidth"
	_props.add_child(width)
	_props.add_child(editor.make_note("マスの中央に置き、戦場と一緒に動きます。地面がないマスには表示されません。"))


# 台本にあるボーンの立ち絵から差し替える素材を選び、出撃した人材をIDで指定する。
func _add_cutscene_cast(track: Dictionary) -> void:
	var cast := FoldableContainer.new()
	cast.title = "戦闘に出た人材の立ち絵を使う"
	cast.folded = String(track.get("cast_person", "")).is_empty()
	var fields := VBoxContainer.new()
	cast.add_child(fields)
	_props.add_child(cast)
	var person := LineEdit.new()
	person.name = "BattleCutsceneCastPerson"
	person.placeholder_text = "人材ID（空欄なら台本の立ち絵）"
	person.text = String(track.get("cast_person", ""))
	var save := func():
		var value := person.text.strip_edges()
		if track.get("cast_person", "") != value:
			_set_field(track, "cast_person", value)
	person.text_submitted.connect(func(_text: String): save.call())
	person.focus_exited.connect(save)
	fields.add_child(editor.make_label("立ち絵を使う人材"))
	fields.add_child(person)
	var choices := OptionButton.new()
	choices.name = "BattleCutsceneCastPortrait"
	choices.add_item("台本の立ち絵を差し替えない")
	choices.set_item_metadata(0, "")
	var current := String(track.get("cast_portrait", ""))
	var sources := {}
	for row: Variant in track.get("shot", {}).get("tracks", []):
		if not row is Dictionary or not row.get("id") is String:
			continue
		var path := String(row.get("source", ""))
		if row.get("kind") != "portrait" or path.get_extension().to_lower() != "json":
			continue
		if not sources.has(path):
			choices.add_item(String(row.get("name", row.id)) + "（" + path.get_file() + "）")
			choices.set_item_metadata(choices.item_count - 1, row.id)
			sources[path] = choices.item_count - 1
		if row.id == current:
			choices.select(sources[path])
	if not current.is_empty() and choices.selected == 0:
		fields.add_child(editor.make_note("前に選んだ立ち絵の帯が見つかりません。差し替える帯を選び直してください。"))
	choices.item_selected.connect(func(index: int):
		_set_field(track, "cast_portrait", choices.get_item_metadata(index)))
	fields.add_child(editor.make_label("差し替える立ち絵"))
	fields.add_child(choices)
	fields.add_child(editor.make_note("同じ素材を使う帯をまとめて差し替えます。人材に必要な動き・表情がなければ台本の立ち絵を使います。"))


# 重ねたい演出だけに順番を保存する。
func _add_cutscene_order(track: Dictionary) -> void:
	var current: Variant = BattleCutscene.layer_order(track)
	var overlap := CheckBox.new()
	overlap.name = "BattleCutsceneOverlap"
	overlap.text = "ほかの演出と重ねる"
	overlap.button_pressed = current != null
	_props.add_child(overlap)

	var row := HBoxContainer.new()
	row.add_child(editor.make_label("重ね順"))
	var order := SpinBox.new()
	order.name = "BattleCutsceneOrder"
	order.min_value = BattleCutscene.MIN_LAYER_ORDER
	order.max_value = BattleCutscene.MAX_LAYER_ORDER
	order.step = 1
	order.value = 0 if current == null else float(current)
	order.editable = overlap.button_pressed
	order.tooltip_text = "数字が小さい演出が下に重なります。同じ数字なら台本で後ろの演出が上になります。"
	row.add_child(order)
	_props.add_child(row)

	order.value_changed.connect(func(value: float) -> void:
		if overlap.button_pressed:
			_set_field(track, "cutscene_order", int(value)))
	overlap.toggled.connect(func(enabled: bool) -> void:
		order.editable = enabled
		if enabled:
			_set_field(track, "cutscene_order", int(order.value))
		else:
			edit_begin()
			track.erase("cutscene_order")
			editor.end_meta_edit()
			order.set_value_no_signal(0)
			changed())


# すでに保存した戦略作品を選び、そこにある演出を地図へ取り込む。
func _choose_cutscene_file(track: Dictionary) -> void:
	var chooser := FileDialog.new()
	chooser.title = "戦略シナリオを選ぶ"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.filters = PackedStringArray(["*.json ; 戦略シナリオ"])
	chooser.file_selected.connect(func(path: String) -> void:
		chooser.queue_free()
		await editor.get_tree().process_frame
		_choose_cutscene(path, track))
	chooser.canceled.connect(chooser.queue_free)
	editor._ui.add_child(chooser)
	chooser.popup_centered(Vector2i(780, 550))


func _choose_cutscene(path: String, track: Dictionary) -> void:
	var source := ScenarioDocument.new()
	if source.open(path) != OK:
		editor._message("戦略シナリオを開けませんでした：" + source.problem)
		return
	var clips: Array[Dictionary] = []
	for event: Dictionary in source.data.get("events", []):
		for node: Dictionary in event.get("nodes", []):
			if node.kind == "shot":
				var origin := {"event": event.id, "node": node.id}
				var resolved := Composition.resolve(node.shot, source.data, origin)
				if resolved.problem.is_empty():
					clips.append({"name": "%s ／ %s" % [event.get("name", event.id), node.get("title", node.id)], "shot": resolved.shot})
	if clips.is_empty():
		editor._message("この作品には演出の場面がありません。")
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "戦闘で使う演出"
	dialog.ok_button_text = "取り込む"
	var options := OptionButton.new()
	options.name = "BattleCutsceneChoice"
	options.custom_minimum_size.x = 410
	for clip: Dictionary in clips:
		options.add_item(clip.name)
	dialog.add_child(options)
	dialog.confirmed.connect(func() -> void:
		if tracks().has(track):
			var chosen: Dictionary = clips[options.selected]
			edit_begin()
			track.shot = BattleCutscene.copy_shot(chosen.shot, path)
			track.shot_name = chosen.name
			editor.end_meta_edit()
			changed()
			_build_props()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	editor._ui.add_child(dialog)
	dialog.popup_centered()


func _set_field(tr: Dictionary, k: String, v) -> void:
	edit_begin()
	if k == "anim" and tr.get(k) != v:
		tr.erase(GimmickSprites.FIELD)
		tr.erase(GimmickSprites.ORIGIN)
	if k == "result_signal" and v == "":
		tr.erase(k)
	else:
		tr[k] = v
	editor.end_meta_edit()
	changed()


# 時刻欄の下に、丸める単位と実際に使われる秒（刻みで判定する欄は刻み番号も）を出す（#1166）。
func time_note(spin: SpinBox, note_name: String, tick_rate := 0) -> Label:
	var note: Label = editor.make_note(Schema.time_step_note(spin.value, spin.step, tick_rate))
	note.name = note_name
	spin.value_changed.connect(_update_time_note.bind(note, spin.step, tick_rate))
	return note


# 確定した値に合わせて時刻欄の説明を書き直す。
func _update_time_note(seconds: float, note: Label, step: float, tick_rate: int) -> void:
	if is_instance_valid(note):
		note.text = Schema.time_step_note(seconds, step, tick_rate)


func _spin(v: float, lo: float, hi: float, st: float, cb: Callable) -> SpinBox:
	var s := preload("number_slider.gd").new()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = v
	s.custom_minimum_size = Vector2(70, 0)
	s.value_changed.connect(cb)
	return s


func _add_field(tr: Dictionary, f: Dictionary) -> void:
	var k: String = f["key"]
	var kind: String = f["kind"]
	_props.add_child(editor.make_label(String(f["label"])))
	match kind:
		"text", "result_signal":
			var field := LineEdit.new()
			field.name = "GimmickTrack_" + k
			field.text = String(tr.get(k, ""))
			if kind == "result_signal":
				field.placeholder_text = "空欄で合図なし"
				field.tooltip_text = "差し替えが起きた場合だけ記録します。UTF-8で64バイトまで。"
			var save := func() -> void:
				if not field.is_inside_tree():
					return
				var value := field.text.strip_edges()
				if kind == "result_signal":
					value = editor.DataLoader.normalize_gimmick_result_signal(value)
					field.text = value
				if tr.get(k, "") != value:
					_set_field(tr, k, value)
			field.text_submitted.connect(func(_text: String) -> void: save.call())
			field.focus_exited.connect(save)
			_props.add_child(field)
		"number":
			var spin := _spin(float(tr.get(k, f.get("default", 0))), f["min"], f["max"], f["step"], func(v: float) -> void: _set_field(tr, k, v))
			_props.add_child(spin)
			if k in TIME_KEYS:
				spin.name = "GimmickTrack_" + k
				var rate := battle_tick_rate() if tr.type == "hazard" and k in ["t0", "t1"] else 0
				_props.add_child(time_note(spin, "GimmickTrackTimeNote_" + k, rate))
		"bool":
			var cb := CheckBox.new()
			cb.name = "GimmickTrack_" + k
			cb.text = "はい"
			cb.button_pressed = bool(tr.get(k, false))
			cb.toggled.connect(func(on: bool) -> void: _set_field(tr, k, on))
			_props.add_child(cb)
		"choice":
			var ob := OptionButton.new()
			if tr.type in ["person_march", "person_arrival", "person_skill_area", "defeated_skill", "battle_finish", "hazard"]:
				ob.name = "GimmickTrack_" + k
			var cs := Schema.choices(String(f["choices"]), editor)
			var carried := k == "anim" and GimmickSprites.has_reference(tr)
			var id := String(tr.get(k, ""))
			if carried and not cs.any(func(item: Array) -> bool: return item[0] == id):
				cs.append([id, id])
			for i in cs.size():
				var selected_id: bool = cs[i][0] == id
				ob.add_item(id + "（地図に同梱）" if carried and selected_id else String(cs[i][1]))
				if selected_id:
					ob.selected = i
			ob.item_selected.connect(func(i: int) -> void:
				_set_field(tr, k, cs[i][0])
				if f.get("rebuild", false):   # 選んだ値で出す欄が変わる（当たり判定の形）
					_build_props.call_deferred())
			_props.add_child(ob)
		"vec2":
			var row := HBoxContainer.new()
			var v: Array = tr.get(k, [0, 0])
			row.add_child(editor.make_label("横"))
			row.add_child(_spin(float(v[0]), -20, 20, 0.1, func(x: float) -> void: _set_field(tr, k, [x, float(tr.get(k, [0, 0])[1])])))
			row.add_child(editor.make_label("縦"))
			row.add_child(_spin(float(v[1]), -20, 20, 0.1, func(y: float) -> void: _set_field(tr, k, [float(tr.get(k, [0, 0])[0]), y])))
			_props.add_child(row)
		"rect":
			var r: Array = tr.get(k, [[0, 0], [0, 0]])
			var row := HBoxContainer.new()
			var l: Label = editor.make_label("(%d, %d) 〜 (%d, %d)" % [r[0][0], r[0][1], r[1][0], r[1][1]])
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var b: Button = editor._button("地図で引く", func() -> void:
				stop()
				picking = k)
			row.add_child(b)
			_props.add_child(row)
		"points":
			_add_points(tr, k)
		"keys":
			_add_keys(tr, k, f)
		"times":
			for i in tr[k].size():
				var row := HBoxContainer.new()
				var idx: int = i
				row.add_child(_spin(float(tr[k][i]), 0, 9999, 0.1, func(v: float) -> void:
					edit_begin()
					tr[k][idx] = v
					editor.end_meta_edit()
					changed()))
				row.add_child(editor._button("×", func() -> void:
					edit_begin()
					tr[k].remove_at(idx)
					edit_end()
					changed()))
				_props.add_child(row)
			_props.add_child(editor._button("＋ 再生位置に足す", func() -> void:
				edit_begin()
				tr[k].append(snappedf(time, 0.1))
				tr[k].sort()
				edit_end()
				changed()))
		"cells":
			var n: int = tr.get(k, []).size()
			_props.add_child(editor.make_note("%d マスが変わります。「変化後の形を描く」を押すと、地形や高さの道具で変化後の形を描けます。描き終わったら上の「決定」を押します（地図はもとに戻り、描いた差分が変化になります）。上の方のマスから先に崩れます" % n))
			var row := HBoxContainer.new()
			row.add_child(editor._button("変化後の形を描く", func() -> void: start_record(selected)))
			row.add_child(editor._button("全部消す", func() -> void: _set_field(tr, k, [])))
			_props.add_child(row)
		"paths":
			_props.add_child(editor._button("コマと道筋を編集…", _open_animation.bind(tr)))
			_props.add_child(editor.make_note("道筋 %d 本。「道筋を足す」を押してから地図をクリックすると、点が足されます（1点ごとに 0.7 秒進む）。最初の点は再生位置の時刻です" % tr.get(k, []).size()))
			var row := HBoxContainer.new()
			row.add_child(editor._button("道筋を足す", func() -> void:
				stop()
				edit_begin()
				tr[k].append([])
				editor.end_meta_edit()
				_path_i = tr[k].size() - 1
				picking = "path"))
			row.add_child(editor._button("全部消す", func() -> void: _set_field(tr, k, [])))
			_props.add_child(row)


# 流れの道筋（#817）：「横,縦」を空白で区切って書くか、地図をクリックして点を足す。
func _add_points(tr: Dictionary, k: String) -> void:
	var field := LineEdit.new()
	field.name = "GimmickTrack_" + k
	field.text = Schema.points_text(tr.get(k, []))
	field.placeholder_text = "例：3,5 12,5 12,14"
	var save := func() -> void:
		if not field.is_inside_tree():
			return
		var points := Schema.parse_points(field.text)
		field.text = Schema.points_text(points)
		if tr.get(k, []) != points:
			_set_field(tr, k, points)
	field.text_submitted.connect(func(_text: String) -> void: save.call())
	field.focus_exited.connect(save)
	_props.add_child(field)
	var row := HBoxContainer.new()
	row.add_child(editor._button("地図で点を足す", func() -> void:
		stop()
		picking = "flow_path"))
	row.add_child(editor._button("全部消す", func() -> void:
		_set_field(tr, k, [])
		_build_props()))
	_props.add_child(row)


# コマの順序・再生方式・道筋を一度の操作で変更する。
func _open_animation(tr: Dictionary) -> void:
	var dialog := preload("animation_dialog.gd").new()
	editor._ui.add_child(dialog)
	dialog.open_track(tr, editor.map)
	dialog.applied.connect(func(values: Dictionary):
		edit_begin()
		tr.merge(values, true)
		picking = ""
		edit_end()
		changed())


func _add_keys(tr: Dictionary, k: String, f: Dictionary) -> void:
	var is_color := bool(f.get("color", false))
	var group := VBoxContainer.new()
	_props.add_child(group)
	for i in tr[k].size():
		var key: Array = tr[k][i]
		var row := HBoxContainer.new()
		row.add_child(_spin(float(key[0]), 0, 9999, 0.1, func(v: float) -> void:
			edit_begin()
			key[0] = v
			tr[k].sort_custom(func(a, b): return float(a[0]) < float(b[0]))
			editor.end_meta_edit()
			changed()))
		if is_color:
			var cp := ColorPickerButton.new()
			cp.color = Color(String(key[1]))
			cp.custom_minimum_size = Vector2(44, 0)
			cp.color_changed.connect(func(c: Color) -> void:
				edit_begin()
				key[1] = "#" + c.to_html(false)
				editor.end_meta_edit()
				changed())
			row.add_child(cp)
		else:
			row.add_child(_spin(float(key[1]), f["min"], f["max"], f["step"], func(v: float) -> void:
				edit_begin()
				key[1] = v
				editor.end_meta_edit()
				changed()))
		var ease_button: Button = editor._button(_ease_label(key), func() -> void:
			_toggle_ease(group, row, tr[k], key))
		ease_button.name = "MotionEaseEdit%d" % i
		ease_button.tooltip_text = "このキーから次のキーまでのイージングを開く"
		ease_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(ease_button)
		row.add_child(editor._button("×", func() -> void:
			var index := _key_index(tr[k], key)
			if index < 0:
				return
			edit_begin()
			tr[k].remove_at(index)
			edit_end()
			changed()))
		group.add_child(row)
	group.add_child(editor._button("＋ 再生位置にキーを足す", func() -> void:
		edit_begin()
		var t := snappedf(time, 0.1)
		var v = "#ffffff" if is_color else (float(tr[k][0][1]) if tr[k].size() > 0 else 0.0)
		if not is_color and tr[k].size() > 0:
			v = Keyframes_sample(tr[k], t)
		tr[k].append([t, v, "linear"])
		tr[k].sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		edit_end()
		changed()))


func _key_index(keys: Array, key: Array) -> int:
	for i in keys.size():
		if is_same(keys[i], key):
			return i
	return -1


func _ease_label(key: Array) -> String:
	const Ease := preload("motion_ease_editor.gd")
	var kind := String(key[2]) if key.size() > 2 else "linear"
	return Ease.NAMES[maxi(0, Ease.KINDS.find(kind))] + "…"


func _toggle_ease(group: VBoxContainer, row: HBoxContainer, keys: Array, key: Array) -> void:
	var old := group.get_node_or_null("MotionEaseEditor")
	if old != null:
		var same_segment: bool = old.get_index() == row.get_index() + 1
		old.finish_drag()
		group.remove_child(old)
		old.queue_free()
		if same_segment:
			return
	var index := _key_index(keys, key)
	if index < 0 or index + 1 >= keys.size():
		editor._message("最後のキーには次の区間がありません")
		return
	var panel := preload("motion_ease_editor.gd").new()
	panel.name = "MotionEaseEditor"
	panel.set_segment(String(key[2]) if key.size() > 2 else "linear", key[3] if key.size() > 3 else null)
	panel.progress_source = _ease_progress.bind(keys, key)
	panel.edit_started.connect(edit_begin)
	panel.edit_finished.connect(editor.end_meta_edit)
	panel.changed.connect(_change_ease.bind(keys, key, row.find_child("MotionEaseEdit*", false, false)))
	group.add_child(panel)
	group.move_child(panel, row.get_index() + 1)


func _ease_progress(keys: Array, key: Array) -> float:
	var index := _key_index(keys, key)
	if index < 0 or index + 1 >= keys.size():
		return -1.0
	var duration := float(keys[index + 1][0]) - float(key[0])
	return (time - float(key[0])) / duration if duration > 0.0 else -1.0


func _change_ease(kind: String, handles: Array, keys: Array, key: Array, button: Button) -> void:
	if _key_index(keys, key) < 0:
		return
	key.resize(4 if kind == "curve" else 3)
	key[2] = kind
	if kind == "curve":
		key[3] = handles
	button.text = _ease_label(key)
	if not _ease_preview_pending:
		_ease_preview_pending = true
		_refresh_ease_preview.call_deferred()


var _ease_preview_pending := false
func _refresh_ease_preview() -> void:
	_ease_preview_pending = false
	changed()


func Keyframes_sample(keys: Array, t: float) -> float:
	return float(preload("res://scripts/keyframes.gd").sample(keys, t))


# ---------- 地図の上の操作（範囲を引く・道筋を足す） ----------
func begin_stroke(start: Vector2i) -> void:
	if picking == "flow_path":   # 流れの道筋（#817）に点を足す
		var flows := tracks()
		if selected >= 0 and selected < flows.size():
			var points: Array = flows[selected].get("path", []).duplicate(true)
			points.append([start.x, start.y])
			_set_field(flows[selected], "path", points)
			_build_props()
		return
	if picking == "path":
		var trs := tracks()
		if selected < 0 or selected >= trs.size():
			return
		var paths: Array = trs[selected]["paths"]
		if _path_i < 0 or _path_i >= paths.size():
			return
		var path: Array = paths[_path_i]
		var t := snappedf(time, 0.1) if path.is_empty() else float(path[path.size() - 1][0]) + 0.7
		edit_begin()
		path.append([snappedf(t, 0.1), start.x + 0.5, start.y + 0.5])
		editor.end_meta_edit()
		changed()
		return
	if picking != "":
		_pick_start = start
		_pick_end = start


func apply(cells: Array[Vector2i]) -> void:
	if picking != "" and picking != "path" and picking != "flow_path" and not cells.is_empty():
		_pick_end = cells[0]


func end_stroke() -> void:
	if picking == "" or picking == "path" or picking == "flow_path" or _pick_start.x < 0:
		return
	var trs := tracks()
	if selected >= 0 and selected < trs.size():
		var a := Vector2i(mini(_pick_start.x, _pick_end.x), mini(_pick_start.y, _pick_end.y))
		var b := Vector2i(maxi(_pick_start.x, _pick_end.x), maxi(_pick_start.y, _pick_end.y))
		_set_field(trs[selected], picking, [[a.x, a.y], [b.x, b.y]])
	picking = ""
	_pick_start = Vector2i(-1, -1)
	_build_props()


func pick(_c: Vector2i) -> void:
	# 右クリック：範囲を引く・道筋を足すのをやめる
	picking = ""
	_build_props()


func draw_preview(node: Node2D) -> void:
	draw_projected_preview(node, editor)


# 二画面で同じ台本と相対時刻を使い、戦闘開始前の台本を描かない。
func _projected_tracks() -> Array[Dictionary]:
	var projected: Array[Dictionary] = []
	if ensemble_preview:
		if _preview_runner == null:
			return projected
		for event: Dictionary in _preview_runner.gimmicks:
			var start: int = event.start
			if _ptick >= start:
				for track: Dictionary in event.data.get("tracks", []):
					projected.append({"track": track, "selected": false, "tick": _ptick - start,
						"time": time - float(start) / _preview_runner.rate})
	else:
		var trs := tracks()
		for i in trs.size():
			projected.append({"track": trs[i], "selected": i == selected, "tick": _ptick, "time": time})
	return projected


func draw_projected_preview(node: Node2D, surface) -> void:
	if _preview and _gv != null and (surface != editor or editor.view_mode == "top"):
		var zoom: float = 1.0 if surface == editor else surface.zoom_value
		_gv.draw_ground_particles(node, Callable(surface, "_g"), zoom)
	for entry: Dictionary in _projected_tracks():
		var tr: Dictionary = entry.track
		var sel: bool = entry.selected
		if tr["type"] == "hazard":
			if _preview and not Schema.hazard_active_at(tr, entry.tick, _preview_runner.rate):
				continue
			if tr.get("shape") == "flow":   # 流れ（#817）：道筋と、下見では前線の位置を描く
				var flow_color := Schema.color("hazard")
				var pts := PackedVector2Array()
				for p: Vector2 in Schema.flow_points(tr):
					pts.append(surface._g(p.x, p.y))
				if pts.size() >= 2:
					node.draw_polyline(pts, Color(flow_color, 0.9 if sel or _preview else 0.4), 2.0)
				for p in pts:
					node.draw_circle(p, 3.0, Color(flow_color, 0.9))
				var front := Schema.flow_front(tr, entry.tick, _preview_runner.rate if _preview else battle_tick_rate())
				if _preview and front.x >= 0.0:
					editor.draw_ground_circle(node, front, float(tr.get("width", 1.0)) * 0.5, Color(flow_color, 0.9),
						Color(flow_color, 0.25), surface)
				continue
			if tr.get("shape") == "circle" and tr.get("center") is Array:
				var center := Vector2(float(tr.center[0]), float(tr.center[1]))
				var color := Schema.color("hazard")
				editor.draw_ground_circle(node, center, float(tr.get("radius", 0)), Color(color, 0.9), Color(color, 0.12), surface)
				continue
		var col := Schema.color(String(tr["type"]))
		var a := 0.9 if sel or (_preview and tr["type"] == "hazard") else 0.3
		var aims_at_area: bool = tr.type != "defeated_skill" or String(tr.get("target", "")).is_empty()
		if aims_at_area and tr["type"] in ["person_march", "person_arrival", "person_skill_area", "defeated_skill"] and sel:
			var destination: Rect2i = editor.map.areas.get(tr.get("area", ""), Rect2i())
			if destination.has_area():
				editor.draw_ground_rect(node, destination, Color(col, a), Color(col, 0.15), surface)
				if tr.type in ["person_skill_area", "defeated_skill"]:
					var center := Vector2(destination.position) + Vector2(destination.size) * 0.5
					editor.draw_ground_circle(node, center, 0.4, Color(col, a), Color(col, 0.3), surface)
		for k in ["area", "rect"]:
			if tr.has(k) and tr[k] is Array and tr[k].size() == 2 and tr[k][0] is Array:
				var r: Array = tr[k]
				var rr := Rect2i(int(r[0][0]), int(r[0][1]), int(r[1][0]) - int(r[0][0]) + 1, int(r[1][1]) - int(r[0][1]) + 1)
				editor.draw_ground_rect(node, rr, Color(col, a), Color(col, 0.20 if tr["type"] == "hazard" else (0.10 if sel else 0.0)), surface)
		if tr["type"] == "sprite":
			if _preview and surface != editor:
				_draw_projected_sprites(node, surface, tr, entry.time)
			for path in tr["paths"]:
				var pts := PackedVector2Array()
				for p in path:
					pts.append(surface._g(float(p[1]), float(p[2])))
				if pts.size() >= 2:
					node.draw_polyline(pts, Color(col, a), 2.0)
				for p in pts:
					node.draw_circle(p, 3.0, Color(col, a))
		if tr["type"] == "terrain" and sel:
			for c in tr["cells"]:
				var p: Vector2 = surface._g(float(c[0]) + 0.5, float(c[1]) + 0.5)
				node.draw_circle(p, 2.0, Color(0.4, 0.7, 1.0, 0.9) if int(c[2]) > 0 else Color(1.0, 0.5, 0.3, 0.9))
	if picking != "" and picking != "path" and _pick_start.x >= 0 and editor._painting:
		var a := Vector2i(mini(_pick_start.x, _pick_end.x), mini(_pick_start.y, _pick_end.y))
		var b := Vector2i(maxi(_pick_start.x, _pick_end.x), maxi(_pick_start.y, _pick_end.y))
		editor.draw_ground_rect(node, Rect2i(a, b - a + Vector2i.ONE), Color(1, 1, 0.6, 0.95), Color(1, 1, 0.6, 0.15), surface)


func _draw_projected_sprites(node: Node2D, surface, track: Dictionary, local_time: float) -> void:
	var portable: Dictionary = _gv.portable_sprite(track) if _gv != null else {}
	var clip := preload("res://scripts/map_anim_clip.gd").get_clip(String(track.get("anim", ""))) if portable.is_empty() else {}
	if clip.is_empty() and portable.is_empty():
		return
	var zoom: float = surface.zoom_value
	var art_scale := zoom * clampf(float(track.get("appearance", {}).get("scale", 1)), 0.1, 8.0)
	for path: Array in track.get("paths", []):
		var pose := GimmickView.sample_sprite(path, local_time, track, editor.view.step)
		if pose.is_empty():
			continue
		var p: Vector2 = pose.point
		var foot: Vector2 = surface._g(p.x, p.y) - Vector2(0, float(pose.lift) * zoom)
		var tint := Color(1.0, 1.0, 1.0, float(pose.fade))
		if portable.is_empty():
			var frame: Texture2D = clip.frames[GimmickView.frame_at(track, pose.frame_time, clip.frames.size())]
			node.draw_texture_rect(frame, Rect2(foot - Vector2(clip.foot) * art_scale, frame.get_size() * art_scale), false, tint)
		else:
			var sheet: Texture2D = portable.texture
			var size := sheet.get_size() / Vector2(portable.frames, 1)
			var index := GimmickView.frame_at(track, pose.frame_time, portable.frames)
			var region := Rect2(Vector2(size.x * index, 0), size)
			node.draw_texture_rect_region(sheet, Rect2(foot - Vector2(portable.foot) * art_scale, size * art_scale), region, tint)


func status_text() -> String:
	if picking == "flow_path":
		return "流れの道筋を足しています：地図をクリックで点を足す（右クリックでやめる）"
	if picking == "path":
		return "道筋を足しています：地図をクリックで点を足す（右クリックでやめる）"
	if picking != "":
		return "範囲を引いています：地図を左ドラッグ（右クリックでやめる）"
	return ""


# ---------- 再生 ----------
func process(delta: float) -> void:
	if _gv != null:
		_gv.show_map_sprites = not editor.split_view.enabled
		_gv.show_world_ground_particles = not editor.split_view.enabled and editor.view_mode != "top"
	if playing:
		var next := time + delta * speed
		if not ensemble_preview and loop_span and selected >= 0 and selected < tracks().size():
			var bounds := Schema.span(tracks()[selected])
			if bounds.x >= 0 and bounds.y > bounds.x:
				if next < bounds.x: next = bounds.x
				elif next >= bounds.y: next = bounds.x + fmod(next - bounds.x, bounds.y - bounds.x)
		seek(next, true)
	elif _preview and _gv != null:
		_gv.update(time, delta, false)
	if _time_label != null:
		var clock := "戦闘" if ensemble_preview else "台本"
		_time_label.text = "%s %.2f 秒%s" % [clock, time, "（再生中）" if playing else ("（止めている）" if _preview else "")]


# 再生を止め、選択した絵の速度で正確に1コマ進める・戻す。
func _step_frame(direction: int) -> void:
	if playing: toggle_play()
	var fps := float(editor.data["rules"].get("tick_rate", RATE))
	if not ensemble_preview and selected >= 0 and selected < tracks().size() and tracks()[selected].type == "sprite":
		fps = maxf(1, float(tracks()[selected].get("fps", 12)))
	seek(time + direction / fps)


func toggle_play() -> void:
	if not playing and doc().is_empty():
		return
	playing = not playing
	if _play_button != null:
		_play_button.text = "⏸ 一時停止" if playing else "▶ 再生"


# 再生ボタンで時間を進めたときだけ音を出し、目盛りの直接操作は無音にする。
func seek(t: float, play_audio := false) -> void:
	if doc().is_empty():
		return
	var prev := time
	time = maxf(0.0, t)
	if not _preview:
		_start_preview()
	var target := _completed_tick(time)
	if target < _ptick:
		_restart_at(time, false, play_audio)
		return
	_advance_preview(target)
	if _gv != null:
		_gv.update(time, maxf(0.0, time - prev), play_audio, speed)
	_redraw()


func _start_preview() -> void:
	if editor.gimmick_docs.is_empty():
		return
	_snap_terrain = editor.map.terrain.duplicate()
	_snap_heights = editor.map.heights.duplicate()
	_snap_edge = editor.map.edge.duplicate()
	_snap_objects = editor.map.objects.duplicate(true)
	_snap_cover = editor.map.cover.duplicate()
	_pchanged.clear()
	_preview = true
	_make_runner()


func _make_runner() -> void:
	_preview_runner = GimmickRunner.new()
	var preview_docs: Array = []
	if ensemble_preview:
		for entry: Dictionary in editor.gimmick_docs:
			if not _has_lua_trigger(entry.data):
				preview_docs.append(entry.data.duplicate(true))
	else:
		var local_doc := doc().duplicate(true)
		local_doc.erase("trigger")
		local_doc.start = {"type": "time", "t": 0}
		preview_docs.append(local_doc)
	_preview_runner.setup_preview(editor.map, preview_docs, int(editor.data["rules"].get("tick_rate", RATE)))
	_reset_preview_view()


# 巻き戻し時の音や粒子を止め、生成済みの素材を引き継ぐ。
func _reset_preview_view() -> void:
	_ptick = 0
	var previous = _gv
	_gv = GimmickView.new()
	_gv.timeline_preview = true
	if previous != null:
		_gv.inherit_resources(previous)
		editor.remove_child(previous)
		previous.queue_free()
	_gv.show_map_sprites = not editor.split_view.enabled
	_gv.show_world_ground_particles = not editor.split_view.enabled and editor.view_mode != "top"
	_gv.cutscene_preview_space = editor.split_view.space
	_gv.cutscene_map_projections = _project_particle_for_panes
	editor.add_child(_gv)
	_gv.setup(editor.view, editor.camera, _preview_runner)
	# 0 秒に置いた変化も最初のコマから表示する。
	_preview_runner.advance_preview(0, 0)


# 地面の投影をそれぞれの表示で求め、粒が隣のペインへ越えないようにする。
func _project_particle_for_panes(cell: Vector2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var split = editor.split_view
	if split.enabled:
		for kind: String in ["top", "iso"]:
			var pane = split.pane(kind)
			result.append({"at": pane.get_global_transform_with_canvas() * pane._g(cell.x, cell.y),
				"clip": split.area(kind), "zoom": pane.zoom_value})
	else:
		result.append({"at": editor.screen_at_ground(cell),
			"clip": split.space.get_global_rect(), "zoom": editor.camera.zoom.x})
	return result


# 地図・描画への通知は再生位置を動かすごとに一度だけ送る。
func _advance_preview(target: int) -> void:
	_preview_runner.advance_preview(_ptick + 1, target)
	_ptick = target
	_flush_changes()


func _flush_changes() -> void:
	var ch := _preview_runner.take_preview_changes()
	if _preview_runner.object_track_changed:
		_preview_runner.object_track_changed = false
		editor.view.rebuild_batch()
	if ch.is_empty():
		return
	for c in ch:
		_pchanged[c] = true
	editor.map._edges.clear()
	editor.revision += 1
	editor.view.terrain_changed(ch)
	if editor.overview.source == editor.map:
		editor.overview.update_cells(ch, true)



# 実戦と同様、次の刻みに届くまでは直前に完了した刻みを表示する。
func _completed_tick(seconds: float) -> int:
	return floori(seconds * _preview_runner.rate + 1e-7)


# 地図をもとに戻してから、時間 t の様子まで進め直す。
func _restart_at(t: float, tracks_changed := false, play_audio := false) -> void:
	_restore_map()
	if tracks_changed:
		_make_runner()
	else:
		_preview_runner.rewind_preview()
		_reset_preview_view()
	time = t
	_advance_preview(_completed_tick(time))
	if _gv != null:
		_gv.update(time, 0.0, play_audio, speed)
	_redraw()


func _restore_map() -> void:
	if _snap_terrain.is_empty():
		return
	editor.map.terrain = _snap_terrain.duplicate()
	editor.map.heights = _snap_heights.duplicate()
	editor.map.edge = _snap_edge.duplicate()
	editor.map.cover = _snap_cover.duplicate()
	if editor.map.objects != _snap_objects:
		editor.map.objects = _snap_objects.duplicate(true)
		editor.map.rebuild_objects()
		editor.view.rebuild_batch()
	if not _pchanged.is_empty():
		editor.map._edges.clear()
		editor.revision += 1
		var changed_cells: Array[Vector2i] = []
		changed_cells.assign(_pchanged.keys())
		editor.view.terrain_changed(changed_cells)
		if editor.overview.source == editor.map:
			editor.overview.update_cells(changed_cells, true)
		_pchanged.clear()


# 下見の状態を保存や試験戦闘に渡さず、編集開始時の地面と物を書き出す。
func preview_map_for_save() -> Dictionary:
	var objects: Array = editor.map.objects
	var cover: Dictionary = editor.map.cover
	editor.map.objects = _snap_objects
	editor.map.cover = _snap_cover
	var result: Dictionary = editor.map.to_dict(_snap_terrain, _snap_heights, _snap_edge)
	editor.map.objects = objects
	editor.map.cover = cover
	return result


func stop() -> void:
	if playing:
		toggle_play()
	if not _preview:
		return
	_restore_map()
	_preview = false
	_preview_runner = null
	_snap_terrain = []
	_snap_objects = []
	_snap_cover = {}
	if _gv != null:
		_gv.queue_free()
		_gv = null
	editor.camera.offset = Vector2.ZERO
	_redraw()


# ---------- 地形の変化を描いて記録する ----------
func start_record(i: int) -> void:
	var history = editor.history
	if not history.reserve_temporary_bytes(history.estimate(editor.layer_stack.layers)):
		editor._message("記録用のレイヤーを作れません。履歴の使用量に対する上限を確認してください。")
		return
	if not history.begin_temporary():
		history.release_temporary_bytes()
		return
	stop()
	editor.layer_stack.begin_terrain_record()
	_record_track = i
	_record_terrain = editor.map.terrain.duplicate()
	_record_heights = editor.map.heights.duplicate()
	editor.begin_recording(self)
	editor._select_tool(1)   # 高さの道具に切り替える（地形の道具も使える）


func finish_record(ok: bool) -> void:
	var m = editor.map
	var cells: Array = []
	if ok:
		# いちばん高い所（崩れ始め）から近い順に遅らせる
		var changed_idx: Array[int] = []
		for i in m.terrain.size():
			if m.heights[i] != _record_heights[i] or m.terrain[i] != _record_terrain[i]:
				changed_idx.append(i)
		var top := -1
		for i in changed_idx:
			if top < 0 or _record_heights[i] > _record_heights[top]:
				top = i
		for i in changed_idx:
			var x: int = i % m.width
			var y: int = i / m.width
			var dist := Vector2(x, y).distance_to(Vector2(top % m.width, top / m.width)) if top >= 0 else 0.0
			cells.append([x, y, m.heights[i] - _record_heights[i], m.terrain[i] if m.terrain[i] != _record_terrain[i] else "", snappedf(dist * 0.1, 0.01)])
	# 地図をもとに戻す（描いている間の「元に戻す」の記録も消す）
	var touched: Array = []
	var changed_rect := Rect2i()
	for i in m.terrain.size():
		if m.heights[i] != _record_heights[i] or m.terrain[i] != _record_terrain[i]:
			var cell := Vector2i(i % m.width, i / m.width)
			touched.append(cell)
			var spot := Rect2i(cell, Vector2i.ONE)
			changed_rect = changed_rect.merge(spot) if changed_rect.has_area() else spot
	m.terrain = _record_terrain
	m.heights = _record_heights
	editor.layer_stack.end_terrain_record(editor, changed_rect)
	editor.history.release_temporary_bytes()
	editor.history.end_temporary()
	if not touched.is_empty():
		editor.view.terrain_changed(touched)
	editor.end_recording()
	var trs := tracks()
	editor._select_tool(editor.tools.find(self))
	if ok and _record_track >= 0 and _record_track < trs.size():
		selected = _record_track
		_set_field(trs[_record_track], "cells", cells)
		_build_props()
	_record_track = -1
