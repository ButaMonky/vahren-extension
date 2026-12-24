# 演出のプレビューと時刻・項目ごとのキーを編集する。
extends VBoxContainer

signal edited
signal history_changed

const Cuts := preload("cutscene_sample.gd")
const Clock := preload("cutscene_clock.gd")
const MarkerAuto := preload("cutscene_marker_auto.gd")
const FaceKeys := preload("cutscene_face_keys.gd")
const LipSync := preload("cutscene_lip_sync.gd")
const Motion := preload("cutscene_motion.gd")
const MovementMenu := preload("cutscene_movement_menu.gd")
const Terms := preload("res://scripts/editor/editor_terms.gd")
const TEXT_MARKER_KIND := "種類"
const TEXT_PREVIEW_WAIT := "下見で待つ秒数"
const TEXT_PREVIEW_WAIT_HELP := "下見ではこの秒数で進みます。遊ぶ画面ではクリックするまで止まります。"
const TEXT_SKIP_WAIT := "クリック待ちを飛ばして再生"
const TEXT_RESUME_WAIT := "▶ 続ける（クリック待ち）"
# #1214：タイムラインや表を選んでいる間は、Space でも再生・一時停止を切り替えられる。
const TEXT_SPACE_HINT := "\nタイムラインでは Space で再生・停止、Ctrl+Space で再生・一時停止。"
const TEXT_DUPLICATE_STOP := "同じ時刻にクリック待ちは1つだけ置けます。"
const ObjectSelection := preload("cutscene_object_selection.gd")
const BandGroups := preload("cutscene_band_groups.gd")
const BandClipboard := preload("cutscene_band_clipboard.gd")
const KeyTools := preload("cutscene_key_tools.gd")
const MediaKeys := preload("cutscene_media_keys.gd")
const EffectMenu := preload("cutscene_effect_menu.gd")
const Shortcuts := preload("cutscene_shortcuts.gd")
const Composition := preload("cutscene_composition.gd")
const Layers := preload("cutscene_layers.gd")
const MediaPosition := preload("cutscene_media_position.gd")
const SharedEdge := preload("cutscene_shared_edge.gd")
const Choice := preload("cutscene_choice.gd")
const ChoicePlay := preload("cutscene_choice_play.gd")
const ChoiceCondition := preload("cutscene_choice_condition.gd")
const BandSplit := preload("cutscene_band_split.gd")
const ChoicePresets := preload("cutscene_choice_presets.gd")
const Canvas := preload("cutscene_canvas.gd")
const GpuPresets := preload("cutscene_gpu_presets.gd")
const GpuCurves := preload("cutscene_gpu_curve_editor.gd")
const CameraGuide := preload("cutscene_camera_guide.gd")
const ParticleCollisionEditor := preload("cutscene_particle_collision_editor.gd")
const Waveform := preload("cutscene_waveform.gd")
const WavPrepared := preload("cutscene_wav_drop_prepared.gd")
const WavColdPreview := preload("cutscene_wav_preview_playback_prepare.gd")
const Rig := preload("res://scripts/motion_rig.gd")
# 立ち絵の動きの編集画面は開いたときに読み込む（約6千行あり、起動のたびに組み立てると遅くなる）。
const MOTION_MAKER_PATH := "res://scripts/editor/motion_maker.gd"
const ObjectGuide := preload("cutscene_object_guide.gd")
const ScriptAnchorGuide := preload("cutscene_script_anchor_guide.gd")
const ReloadPng := preload("cutscene_preview_png_reload.gd")
const ObjectGeometry := preload("cutscene_object_geometry.gd")
const ColorRow := preload("res://scripts/strategy/cutscene_color_row.gd")
const Custom := preload("cutscene_custom_objects.gd")
const ParticleOutput := preload("cutscene_particle_output.gd")
const PropertySlider := preload("res://scripts/strategy/cutscene_track_bar.gd")
const DropPaths := preload("res://scripts/editor/image_drop_paths.gd")
const VideoObject := preload("cutscene_video_object.gd")
const FrameClip := preload("cutscene_frame_clip.gd")
const MediaImport := preload("cutscene_media_import.gd")
const PsdImport := preload("cutscene_psd_import.gd")
const Units := preload("cutscene_time_units.gd")
const ParticlePresets := preload("cutscene_particle_presets.gd")
const ParticlePreview := preload("cutscene_particle_preview.gd")
const Ease := preload("res://scripts/editor/motion_ease_editor.gd")
const PROPS := {"x":"横位置", "y":"縦位置", "zoom":"拡大", "opacity":"不透明度", "scale":"大きさ",
	"rotation":"角度", "size":"粒の直径（px）", "text":"文字", "color":"色", "clip":"動作", "facing":"向き", "expression":"表情", "mouth":"口の形", "volume":"音量", "strength":"白黒の強さ（%）", "silhouette":"影絵の強さ（%）",
	"figure_outline_size":"輪郭の太さ（px）", "figure_outline_color":"輪郭の色",
	"expression_motion":"表情の動き", "expression_progress":"表情の位置（%）",
	"gaze_motion":"視線の動き", "gaze_progress":"視線の位置（%）",
	"blink_motion":"まばたきの動き", "blink_progress":"まばたきの位置（%）",
	"mouth_open_motion":"口の開きの動き", "mouth_open_progress":"口の開きの位置（%）",
	"pan":"左右の位置", "speaker":"話者名", "outline_color":"縁取りの色", "mask_x":"マスクの横位置", "mask_y":"マスクの縦位置", "mask_width":"マスクの幅",
	"mask_height":"マスクの高さ", "mask_feather":"マスクのぼかし"}
const TRACK_MIN_LENGTH := 0.01
const SHORT_TEXT_LENGTH := 2.0  # #1213：「ここからテキスト」の既定の長さ（秒）
const HISTORY_LIMIT := 64
# タイムラインの1コマの長さの元。シーンの設定のフレームレート（未設定は 60）。描画の速さは縛らない。
var MARKER_FPS: float:
	get:
		return Cuts.scene_rate(shot)
const MARKER_TIME_EPSILON := 0.000001
const MASK_KINDS := {"rectangle":"四角", "ellipse":"楕円", "png_alpha":"PNGの透明度"}
const REGION_EFFECTS := {
	Cuts.REGION_DISTORTION: {
		"prefix":"Distortion", "default_rect":Cuts.DISTORTION_DEFAULT_RECT, "limit":Cuts.DISTORTION_MAX_TRACKS,
		"enabled_label":"ゆがみをかける",
		"guide":"位置は画面左上が基準です。揺れの向きは右が0°、下が90°です。再生位置を動かすと、その時刻の波が見えます。",
		"fields":Cuts.DISTORTION_FIELDS,
		"units":{"amount":"px", "wavelength":"px", "rate":"回/秒", "angle":"°", "feather":"px"},
	},
	Cuts.REGION_GLOW: {
		"prefix":"Glow", "default_rect":Cuts.GLOW_DEFAULT_RECT, "limit":Cuts.GLOW_MAX_TRACKS,
		"enabled_label":"発光をかける",
		"guide":"しきい値より明るい部分から光が広がります。位置は画面左上が基準です。",
		"fields":Cuts.GLOW_FIELDS,
		"units":{"strength":"%", "radius":"px", "threshold":"%", "feather":"px"},
	},
}

var shot := {}
var time := 0.0
var selected := -1
# 空白を押した段は、設定欄で選択中の帯とは独立している。
var _layer_cursor := -1
var _lock_origin := ""
var channel := ""
var selected_key := -1
var _key_selection := {}
var _band_clipboard: Array[Dictionary] = []
var _band_source := {}
var _band_origin := {}
var _last_copy_was_bands := false
var _effect_clipboard: Array = []
var _effect_from_camera := false
var _key_clipboard: Array[Dictionary] = []
# コピーした場面。別の場面へ貼るときに、同じIDの別の帯へ入れないために使う（#1228）。
var _key_clipboard_shot := {}
var _key_clipboard_origin := {}
var _key_status: Label
var _key_count: Label
var _key_shift: SpinBox
var _key_scale: SpinBox
var _key_move: Button
var _key_copy: Button
var _key_paste: Button
var _key_paste_here: Button
var _key_stretch: Button
var _key_band_stretch: Button
var _band_selection := {}
# 通常クリックで開いた設定対象と、Ctrlで明示した編集対象を区別する。
var _ctrl_bands := false
var _duplicate_selection := false
var _individual_bands := false
var _pending_place := {}  # 右クリックの「物の追加」で決めた段と時間 {layer, start, end}
# 地図の編集画面と共有し、演出の窓を開き直しても保存時点を引き継ぐ。
var saved_shots := {}
var _saved_model := {}
var _last_model := {}
var _media_import_thread: Thread
var _media_import_timer: Timer
var _media_import_job: MediaDropJob
var _wav_drop_seed := {}
var _wav_inspector_waiting := false
var _wav_inspector_generation := 0
var _wav_inspector_mode := Node.PROCESS_MODE_INHERIT
var _wav_inspector_alpha := 1.0
var _media_import_shot := {}
var _media_import_model := {}
var _media_import_target := {}
var _history: Array[Dictionary] = []
var _history_position := 0
var _group_view := {}
var _group_label := ""
var _pointer_owner: Control
var _pointer_embed_window: Window
var _pointer_embed_exit: Callable
var _pointer_gesture := 0
var _playing := false
# 主下見の再生速度。編集中だけの設定で、作品にも本番にも持ち込まない（#1210）。
var preview_speed := 1.0
# 下見の繰り返しと、フレーム範囲選択を再生範囲にするか（#1186）。どちらも作品には保存しない。
var preview_repeat := false
var preview_in_range := true
var _play_start := -1.0
const ListPanel := preload("res://scripts/strategy/cutscene_list_panel.gd")
var _scenes := ListPanel.new()
var _objects := ListPanel.new()
var _mark_panel := ListPanel.new()
const DetailPanel := preload("res://scripts/strategy/cutscene_detail_panel.gd")
var _text_panel := DetailPanel.new()
var _curve_panel := DetailPanel.new()
var _color_panel := DetailPanel.new()
const MonitorPanel := preload("res://scripts/strategy/cutscene_monitor_panel.gd")
var _histogram := MonitorPanel.new()
var _histogram_pending_mask := {}
var _edit_log := MonitorPanel.new()
var _scene_player := preload("res://scripts/strategy/cutscene_player_panel.gd").new()
var _layer_panel := preload("res://scripts/strategy/cutscene_layer_panel.gd").new()
var _panel_layout := preload("res://scripts/strategy/cutscene_panel_layout.gd").new()
var _preview_clock := Clock.State.new()
var _preview_stops := PackedFloat64Array()
var _preview_waits := PackedFloat64Array()
var _preview_markers: Array = []
var _skip_waits: CheckBox
var _manual_preview_wait: CheckBox
var _settings_open := false
var _expression_parameters_open := true
var _expression_parameter_serial := 0
var _expression_parameter_clipboard := {}
var _lifetime_open := false
var _audio_mix_open := false
var _audio_source_end_info: Label
var _audio_source_end_jump: Button
var _audio_source_end_at := -1.0
# 2つの既知PCM16を配置する同期commitの仮欄だけで使う。素材キャッシュとは別。
var _provisional_audio_end_owner := ""
var _audio_end_committing_media := false
var _canvas: Control
var _preview_stage: Control
var _timeline: Timeline
var _fields: VBoxContainer
var _property_rows := {}
var _trim_inspector_track: Dictionary = {}
var _trim_inspector_fields: Dictionary = {}
var _property_details: Control
var _property_details_dirty := false
var _inspector := preload("res://scripts/strategy/cutscene_object_inspector.gd").new()
# 帯ごとの設定欄の作り置き。帯を選び直すたびに作り直すと一瞬止まるため（cutscene_inspector_cache.gd）。
var _inspector_cache := preload("res://scripts/strategy/cutscene_inspector_cache.gd").new()
# 最後に操作された時刻（ミリ秒）。これから INSPECTOR_PREPARE_IDLE 秒たつまでは設定欄の作り置きをしない。
var _last_input_msec := 0
# 隠れて作り置きしている間は true。詳細の編集面（本文・色・時間制御）のつなぎ先を変えない。
var _preparing_inspector := false
# 作り置き中の設定欄が持つ色の項目（今の色設定には足さない）。
var _prepared_colors: Array[Dictionary] = []
const INSPECTOR_PREPARE_STEP := 0.25
const INSPECTOR_PREPARE_IDLE := 0.6
var _status := preload("res://scripts/strategy/cutscene_status_meter.gd").new()
var _preview_row := preload("res://scripts/strategy/cutscene_preview_row.gd").new()
var _undo_button: Button
var _redo_button: Button
var _history_menu: MenuButton
var _history_status: Label
var _play: Button
var _frame_previous: Button
var _frame_next: Button
var _toolbar_add_key: Button
var _kinds: OptionButton
var _display := 0
var _track_picker: OptionButton
var _track_up: Button
var _track_down: Button
var _track_split: Button
var _reveal_band: Button  # #1220
var _follow_play: CheckBox  # #1209
var follow_suspended := false  # 再生中に作者が横に動かしたら、その再生のあいだは追わない
var _trim_start: Button   # #1221：選んだ帯の開始を再生位置へ
var _trim_end: Button     # #1221：選んだ帯の終了を再生位置へ
var _motion_edit_button: Button
var frame_library_root := FrameClip.Library.ROOT
var _track_status: Label
var _preview_mute: CheckButton
var _preview_child_mute: CheckButton
var _preview_solo: CheckButton
var _preview_reset: Button
var _empty_hidden := {}
var _preview_hidden_ids := {}
var _anchor_locks := {}
# 段の編集対象に入れず、プレビューの枠だけを選べる帯。
var _preview_only_ids := {}
var _preview_only_primary := ""
var _heading_flags := {}
var _movement_groups := {}
var _preview_muted_ids := {}
var _preview_solo_id := ""
var _timeline_scroll: ScrollContainer
var _default_scene_title := "Root"
var _child_positions := {}
var _navigation := preload("cutscene_scene_navigation.gd").new()
var _timeline_area := HBoxContainer.new()
var _transport_bar := HFlowContainer.new()
var _timeline_actions := HFlowContainer.new()
var _marker_list: OptionButton
var _marker_kind: OptionButton
var _marker_wait: SpinBox
var _marker_auto: MarkerAuto
var _marker_name: LineEdit
var _marker_seconds: SpinBox
var _marker_frames: SpinBox
var _marker_conflict_notice: Label
var _marker_delete: Button
var _marker_previous: Button
var _marker_next: Button
var _marker_index := -1
var _frame_table: Tree
var _project := {}
var _origin := {}
var _composition_choices: Array[Dictionary] = []
var _composition_labels := {}
var _composition_status: Label
var _repair_track_path: Array[String] = []
var _mask_panel_open := false
var _mask_show_bounds := true
var _mask_overlay: BoundsOverlay
var _particle_collision := ParticleCollisionEditor.new()
var _emission_guide: EmissionGuide
var _camera_guide: CameraGuide
var _object_guide: ObjectGuide
var _anchor_guide: ScriptAnchorGuide
var _preview_portrait_move := {}
# 下見のドラッグを始めたときの操作枠とキー。AviUtl2 と同じく、つかんだ時点の値に動かした量を足す。
var _preview_edit_items := {}
var _preview_edit_tracks := {}
var _object_guide_mode: CheckButton
var _object_auto_key := true
var _camera_editing := false
var _camera_drag_refresh := false
var _camera_key_field: SpinBox
var _emission_inputs := {}
var _show_emission_guide := true
var _mask_notice: Label
var _mask_file_problem := ""
var _mask_jump: Button
var _mask_inputs := {}
var _mask_base_field: SpinBox
var _mask_key_field: SpinBox
var _mask_key_picker: OptionButton
var _region_show_bounds := {}
var _region_notice: Label
var _region_jump: Button
var _region_inputs := {}


# 色選びは別のビューポートなので、その中でマウスを押した時と離した時を受ける。
class ColorGesture extends Node:
	var pointer_input: Callable

	func _input(event: InputEvent) -> void:
		pointer_input.call(event)


class BoundsOverlay extends Control:
	const INK := Color("#84dac8")
	var workbench
	var stage_rect := Rect2()
	var view := Transform2D.IDENTITY
	var shape := ""
	var caption := ""
	var _change_bounds: Callable
	var _drag_mode := ""
	var _start := Vector2.ZERO
	var _original := Rect2()

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_PASS
		visibility_changed.connect(func():
			if not is_visible_in_tree():
				_finish_drag())
		hide()

	func present(area: Rect2, transform: Transform2D, kind: String, label: String, change: Callable) -> void:
		stage_rect = area
		view = transform
		shape = kind
		caption = label
		_change_bounds = change
		visible = view.determinant() > 0.0
		queue_redraw()

	func _draw() -> void:
		if shape == "ellipse":
			var points := PackedVector2Array()
			for i in 49:
				var local := stage_rect.get_center() + Vector2.from_angle(TAU * i / 48.0) * stage_rect.size * 0.5
				points.append(view * local)
			draw_polyline(points, INK, 1.5, true)
		elif is_zero_approx(view.x.y) and is_zero_approx(view.y.x) and view.x.x > 0.0:
			draw_rect(Rect2(view * stage_rect.position, stage_rect.size * view.get_scale()), INK, false, 1.5)
		else:
			var upper := view * Vector2(stage_rect.end.x, stage_rect.position.y)
			var lower := view * Vector2(stage_rect.position.x, stage_rect.end.y)
			draw_polyline(PackedVector2Array([view * stage_rect.position, upper, view * stage_rect.end,
				lower, view * stage_rect.position]), INK, 1.5, true)
		draw_rect(Rect2(view * stage_rect.end - Vector2(5, 5), Vector2(10, 10)), INK)
		draw_string(get_theme_default_font(), view * stage_rect.position + Vector2(4, 16),
			caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)


	func _gui_input(event: InputEvent) -> void:
		if view.determinant() <= 0.0:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var mode := _hit(event.position)
				if mode.is_empty():
					return
				workbench.pause()
				workbench._begin_edit_group()
				_drag_mode = mode
				_start = view.affine_inverse() * event.position
				_original = stage_rect
			elif _drag_mode.is_empty():
				return
			else:
				_finish_drag()
			accept_event()
		elif event is InputEventMouseMotion:
			var mode := _drag_mode if not _drag_mode.is_empty() else _hit(event.position)
			mouse_default_cursor_shape = CURSOR_FDIAGSIZE if mode == "size" else (CURSOR_MOVE if mode == "move" else CURSOR_ARROW)
			if not _drag_mode.is_empty():
				var delta: Vector2 = view.affine_inverse() * event.position - _start
				_change_bounds.call(_original, delta, _drag_mode)
				accept_event()

	func _hit(point: Vector2) -> String:
		if point.distance_to(view * stage_rect.end) <= 11.0:
			return "size"
		return "move" if stage_rect.has_point(view.affine_inverse() * point) else ""

	# 枠を隠した場合も、そこまでの移動を一操作で確定する。
	func _finish_drag() -> void:
		if not _drag_mode.is_empty():
			_drag_mode = ""
			workbench._finish_edit_group()


class Timeline extends Control:
	const RulerScale := preload("res://scripts/editor/timeline_ruler.gd")
	var _outline := preload("cutscene_band_outline.gd").new()
	var _band_text := preload("cutscene_band_text.gd").new()
	const Hint := preload("cutscene_timeline_hint.gd")
	const MarkerSnap := preload("cutscene_marker_snap.gd")
	const MARKER_SNAP_PX := 8.0
	const LABELS_DEFAULT := 96.0
	const LABELS_MAX := 420.0
	const LABELS_GRIP := 7.0
	var _labels_width := LABELS_DEFAULT
	var LABELS: float:
		get: return clampf(_labels_width, LABELS_DEFAULT, maxf(LABELS_DEFAULT, minf(LABELS_MAX, floorf(size.x * 0.45))))
	var _labels_resize := false
	var _labels_offset := 0.0
	const ROW_BUTTONS := {1:"layer.show", 2:"layer.audio", 4:"layer.solo"}
	const ROW_ACTION_BASE := 10
	const MARKER_TOP := 15.0
	const ScaleBar := preload("res://scripts/strategy/cutscene_timeline_scale.gd")
	const HEADER := 33.0
	const ROW := 32.0
	const BAND_TOP := 5.0
	const BAND_HEIGHT := ROW - BAND_TOP - 1.0
	const VIDEO := Color("3040e0")
	const AUDIO := Color("d04030")
	const CONTROL := Color("30b0c0")
	const ControlRanges := preload("cutscene_control_ranges.gd")
	const FILTER := Color("30b030")
	const AUDIO_FILTER := Color("b8b030")
	const MARKER_HIT := 7.0
	# 目印は最初の帯の上余白までつかめる。
	const MARKER_BOTTOM := HEADER + 3.0
	const EDGE_HIT := 8.0
	enum BandHit { OUTSIDE, BODY, LEFT_EDGE, RIGHT_EDGE }
	const WAVE_BUDGET_USEC := 1600
	const WAVE_READY_MP3_LIMIT := 4
	const MIXED_WAV_PREFIX_BUDGET_USEC := 480
	const MIXED_WAV_PREFIX_SECONDS := 0.25

	var _short_wav_pair: Array[Waveform] = []
	# 目盛りの1コマ。編集しているシーンのフレームレート（未設定は 60）。
	var FPS: float:
		get:
			return Cuts.scene_rate(workbench.shot) if workbench != null else Cuts.SceneValues.RATE_DEFAULT
	var workbench
	var dragging := false
	var marker_drag := -1
	var _key_range_start := -1.0
	var _key_range_end := -1.0
	var _marker_drag_start := 0.0
	var _marker_preview := 0.0
	var _marker_drag_x := 0.0
	var _marker_drag_view := {}
	var _marker_stop_notice_at := -1.0
	var _marker_stop_notice_detail := ""
	var _marker_stop_notice_serial := 0
	var select_group_on_click := true
	var focus_on_click := true
	var follow_selection := true
	var lock_preview_with_layer := true
	var select_layer_on_click := true
	var _double_band_press := false
	var show_waveform := true:
		set(value):
			if show_waveform == value:
				return
			show_waveform = value
			if value and not is_processing() and _waveforms.values().any(func(wave: Waveform) -> bool: return not wave.done):
				set_process(true)
	enum PreviewClick { OFF = -1, STOP, PAUSE, SEEK }
	var preview_click := PreviewClick.STOP
	var show_tempo := false
	var tempo := preload("cutscene_tempo_grid.gd").new()
	var absolute_waveform := false
	var hide_waveform_name := false
	var follow_band_name := false
	var ruler_frames := false
	var wheel_vertical := false
	var wheel_playhead := true
	var _waveforms := {}
	var _wave_load_owner: Waveform
	var _wave_load_source := ""
	var _wave_lines := {}
	var _wav_view_worker: Thread
	var _wav_view_retiring: WavPrepared.RetiredView
	var _wav_reader := WavPrepared.new()
	var _wav_view_request := {}
	var _wav_view_running := {}
	var _wav_view_rejected := {}
	var _wav_view_generation := 0
	var _view_start := 0.0
	var _zoom := 1.0
	var _scale_level := -1
	var _drag_scale := 0.0
	var _extent := 0.0
	var _extend_on_pan := false
	var _edge_scroll := preload("cutscene_layer_edge_scroll.gd").new()
	var _band_id := ""
	var _band_row: int:
		get:
			# 段を入れ替えた後も、つかんだ帯の現在の位置をIDから求める。
			if _band_id.is_empty():
				return -1
			var row := KeyTools.track_index(workbench.shot, _band_id)
			return row if row >= 0 and not workbench.shot.tracks[row].get("locked", false) else -1
	var _band_action := BandHit.OUTSIDE
	var _band_press := Vector2.ZERO
	var _range_drag := false
	var _alt_scene_press := false
	var _band_moved := false
	var _band_shift := 0.0
	var _edge_guides := {}
	var _edge_preview := {}
	var _band_snap := {}
	var show_edge_time := true
	var show_control_ranges := true
	var separate_video_audio := false
	var adjust_scene_by_drop := false
	var frame_cursor_wide := true
	var scale_control: Control
	var scrollbar_above := false:
		set(value):
			scrollbar_above = value
			scale_control.get_parent().move_child(scale_control, 0 if value else 1)
	var point_at_playhead := false
	var fixed_media_start := false
	var _points := preload("cutscene_band_points.gd").new()
	var move_adjacent := true
	var snap_objects := true
	var snap_cursor := false
	var _layer_snap := preload("cutscene_layer_snap.gd").new()
	var _band_point := Vector2.ZERO
	var _band_arrow := false
	var _edge_move := {}
	var _selected_edges := preload("cutscene_selected_edges.gd").new()
	var _group_ids: Array = []
	var _held_group := {}
	var _group_plan := {}
	var _band_guide := PackedFloat64Array([0.0, 0.0])
	const LayerRows := preload("cutscene_layer_rows.gd")
	var rows := LayerRows.new()
	var _base_rows := 0
	var _band_slots: Array[int] = []
	var _bands_end := 0.0
	var _hover_point := Vector2.INF
	var _hover_index := -1
	var _hover_heading := -1
	var frame_range := preload("cutscene_frame_range.gd").new()
	var _view_drag := preload("cutscene_layer_view_drag.gd").new()
	var row_height := ROW
	var band_height: float:
		get: return row_height - BAND_TOP - 1.0
	var _order_source := -1
	var _order_layers: LayerRows
	var _order_moved := false
	var _order_alt := false
	var _order_drag := false
	var _heading_key_used := false
	var _order_target := -1
	var _hit_track := -1
	var _band_layer := -1
	var _pressed_layer := -1

	func _ready() -> void:
		var scroll := get_parent() as ScrollContainer
		if scroll != null:
			scroll.get_v_scroll_bar().value_changed.connect(_vertical_changed.bind(scroll))
			scroll.resized.connect(refresh_height)
		resized.connect(clamp_view)
		focus_exited.connect(frame_range.cancel_drag.bind(self))
		visibility_changed.connect(frame_range.cancel_drag.bind(self))
		focus_exited.connect(_view_drag.cancel)
		focus_exited.connect(_clear_marker_stop_notice)
		focus_exited.connect(func(): _heading_key_used = false)
		visibility_changed.connect(_view_drag.cancel)
		visibility_changed.connect(_clear_marker_stop_notice)
		mouse_exited.connect(_hover_changed.bind(Vector2.INF))


	# 展開済みの表示行を使い、スクロール境界の前後も一行ずつ描く。
	func _visible_rows(count: int) -> Vector2i:
		var scroll := get_parent() as ScrollContainer
		if scroll == null:
			return Vector2i(0, count)
		var top := float(scroll.scroll_vertical)
		var first := clampi(floori(top / row_height) - 1, 0, count)
		var end := clampi(ceili((top + scroll.size.y - HEADER) / row_height) + 1, first, count)
		return Vector2i(first, end)


	# 同じ素材を使う複数の帯は解析を共有する。押した再生位置は解析に影響しない。
	func sync_waveforms(tracks: Array) -> void:
		var next := {}
		var pending := false
		for track: Dictionary in tracks:
			if track.kind != "audio" or track.has("clear_audio_buffer"):
				continue
			var source := String(track.get("source", ""))
			if not next.has(source):
				var wave: Waveform = _waveforms.get(source)
				if wave == null:
					var path := "" if source.is_empty() else Rig.image_path(Canvas.SOURCE_BASE, source)
					wave = Waveform.new(path)
				next[source] = wave
				pending = pending or not wave.done
		# Undo・削除で一方が消えたら、先行用の参照も同時に破棄する。
		if not _short_wav_pair.is_empty() and (next.size() != 2 \
				or not next.values().has(_short_wav_pair[0]) or not next.values().has(_short_wav_pair[1])):
			_short_wav_pair.clear()
		_waveforms = next
		_wave_lines.clear()
		set_process(pending or _wave_load_owner != null or _wav_view_worker != null or not _wav_view_request.is_empty())


	# 表示窓から、指定した帯の音源上の秒と画面列数を求める。
	func _wav_window(track_start: float, source_in: float, track_end := INF) -> Dictionary:
		var left := maxf(_view_start, track_start)
		var right := minf(track_end, _view_start + _visible_duration())
		var width := ceili(pixel(right) - pixel(left))
		if right <= left or width < 1 or width > WavPrepared.Reader.MAX_COLUMNS:
			return {}
		return {"first": left - track_start + source_in, "end": right - track_start + source_in,
			"columns": width}


	# 窓と世代が一致した準備結果だけ使い、シーク時は最新の要求を一つだけ残す。
	func _visible_wav_tile(track: Dictionary) -> Dictionary:
		var seed: Dictionary = workbench._wav_drop_seed
		if seed.is_empty() or track.get("kind") != "audio" or track.has("clear_audio_buffer") \
				or WavPrepared.resolved(String(track.get("source", ""))) != seed.source:
			return {}
		var view := _wav_window(float(track.start), float(track.get("source_in", 0.0)), float(track.end))
		if view.is_empty():
			return {}
		var rate: int = seed.stream.mix_rate
		var cap: int = roundi(float(seed.seconds) * rate)
		var start := clampi(floori(clampf(view.first, 0.0, seed.seconds) * rate), 0, cap)
		var stop := clampi(ceili(clampf(view.end, 0.0, seed.seconds) * rate), 0, cap)
		if stop <= start or stop - start > WavPrepared.Reader.MAX_WINDOW_FRAMES:
			return {}
		if seed.first == start and seed.end == stop and seed.columns == view.columns:
			return seed
		if not _wav_track_can_request(track, seed):
			return {}
		var token := {"source": seed.source, "mtime": seed.mtime, "size": seed.size,
			"track": String(track.id), "generation": _wav_view_generation, "view": view}
		if token != _wav_view_running and token != _wav_view_rejected and token != _wav_view_request:
			_wav_view_request = token
			set_process(true)
		return {}


	# 同じ窓の結果は共有できるが、新しい窓は選んだ帯か最初に追加した帯だけが要求する。
	func _wav_track_can_request(track: Dictionary, seed: Dictionary) -> bool:
		var selected_track: Dictionary = workbench._current()
		var selected_source := WavPrepared.resolved(String(selected_track.get("source", "")))
		var selected_id: String = String(selected_track.get("id", ""))
		var selected_wav: bool = selected_track.get("kind") == "audio" and not selected_track.has("clear_audio_buffer") \
			and selected_source == seed.source
		return String(track.id) == (selected_id if selected_wav else String(seed.get("track_id", "")))


	# 別窓へ移した直後も、終了待ちの読み取りを実行枠に数える。
	func _wav_reading() -> bool:
		return _wav_view_worker != null or (_wav_view_retiring != null and _wav_view_retiring.running())


	# 描画中の波形拡大・移動は再生資源を読み直さず、表示区間だけを別スレッドで読む。
	func _advance_wav_view() -> void:
		if _wav_view_retiring != null:
			if _wav_view_retiring.running():
				return
			_wav_view_retiring = null
		if _wav_view_worker != null:
			if _wav_view_worker.is_alive():
				return
			var raw: Variant = _wav_view_worker.wait_to_finish()
			_wav_view_worker = null
			var request := _wav_view_running
			_wav_view_running = {}
			var result: Dictionary = raw if raw is Dictionary else {}
			var seed: Dictionary = workbench._wav_drop_seed
			var track := KeyTools.track_index(workbench.shot, request.track)
			if _wav_view_request.is_empty() and request.generation == _wav_view_generation and track >= 0 \
					and not seed.is_empty() and seed.source == request.source and seed.mtime == request.mtime \
					and seed.size == request.size:
				var item: Dictionary = workbench.shot.tracks[track]
				var same_view: bool = _wav_window(float(item.start), float(item.get("source_in", 0.0)), float(item.end)) == request.view
				if same_view and _wav_track_can_request(item, seed) and not result.is_empty() \
						and WavPrepared.new().matches_source(seed.source, result):
					result.track_id = seed.track_id
					workbench._wav_drop_seed = result
					queue_redraw()
				elif same_view:
					_wav_view_rejected = request
		if _wav_view_request.is_empty():
			return
		var import_job: RefCounted = workbench._media_import_job
		if import_job != null and not import_job.wav_view.is_empty():
			return
		var data := _wav_view_request
		_wav_view_request = {}
		var current: Dictionary = workbench._wav_drop_seed
		if current.is_empty() or current.source != data.source or current.mtime != data.mtime or current.size != data.size:
			return
		# 選択や素材が変わった場合、未開始の古い窓は読み込まない。
		if data.generation != _wav_view_generation:
			return
		var track_index := KeyTools.track_index(workbench.shot, data.track)
		if track_index < 0:
			return
		var track: Dictionary = workbench.shot.tracks[track_index]
		if track.get("kind") != "audio" or track.has("clear_audio_buffer") \
				or WavPrepared.resolved(String(track.get("source", ""))) != current.source \
				or not _wav_track_can_request(track, current):
			return
		var worker := Thread.new()
		if worker.start(_wav_reader.prepare.bind(current.source, data.view, current, Callable(), false)) == OK:
			_wav_view_running = data
			_wav_view_worker = worker
		else:
			_wav_view_rejected = data


	# 場面切替後の古い窓を描かない。読み取り中の小さな窓は終了時に回収する。
	func _reset_wav_view() -> void:
		_wav_view_generation += 1
		_wav_view_request = {}
		_wav_view_rejected = {}


	func _exit_tree() -> void:
		var unfinished := _wav_view_worker
		_wav_view_worker = null
		_wav_view_running = {}
		_reset_wav_view()
		if unfinished != null:
			_wav_view_retiring = WavPrepared.RetiredView.new()
			_wav_view_retiring.reap(unfinished, _wav_reader, get_tree())
			_wav_reader = WavPrepared.new()


	# 帯の素材から、現在共有している解析を取り出す。
	func _audio_waveform(track: Dictionary) -> Waveform:
		if track.has("clear_audio_buffer"):
			return null
		return _waveforms.get(String(track.get("source", "")))

	# 後続MP3も既存ワーカーを順番に使い、先頭の本解析完了まで初表示を待たせない。
	func _advance_wave_read(source: String, wave: Waveform) -> void:
		wave.advance()
		if wave.has_compressed_loader():
			_wave_load_owner = wave
			_wave_load_source = source


	func _advance_wave_prefix() -> void:
		if _wave_load_owner != null:
			if _wave_load_owner.compressed_load_running():
				return
			var current: Waveform = _waveforms.get(_wave_load_source)
			var completed := _wave_load_owner
			_wave_load_owner = null
			if is_same(current, completed):
				_advance_wave_read(_wave_load_source, completed)
				queue_redraw()
		if _wave_load_owner != null or _waveforms.size() < 2:
			return
		# WAV/Oggとの混在中は従来の処理順を保つ。
		var prepared := 0
		for wave: Waveform in _waveforms.values():
			if wave.done:
				continue
			if not wave.is_mp3_wave():
				return
			if not wave.waits_for_mp3_prefix():
				prepared += 1
				# 全量解析前の圧縮データを大量に同時保持しない。
				if prepared >= WAVE_READY_MP3_LIMIT:
					return
		for source: String in _waveforms:
			var wave: Waveform = _waveforms[source]
			if wave.waits_for_mp3_prefix():
				_advance_wave_read(source, wave)
				break


	# 圧縮音声より後ろの選択済みPCMは、最初の見える山だけを同じ予算内で先に作る。
	func _advance_selected_mixed_wav(until: int) -> void:
		if not show_waveform or _waveforms.size() < 2:
			return
		var selected_track: Dictionary = workbench._current()
		var source := String(selected_track.get("source", ""))
		if selected_track.get("kind") != "audio" or selected_track.has("clear_audio_buffer") \
				or source.get_extension().to_lower() != "wav" or float(selected_track.get("source_in", 0.0)) > 0.0:
			return
		var wave: Waveform = _waveforms.get(source)
		if wave == null or wave.done or wave.analyzed >= MIXED_WAV_PREFIX_SECONDS:
			return
		var cached: Variant = workbench._canvas._sounds.get(Rig.image_path(Canvas.SOURCE_BASE, source))
		if not cached is AudioStreamWAV:
			return
		var compressed_ahead := false
		for earlier: String in _waveforms:
			if earlier == source:
				break
			if not _waveforms[earlier].done and earlier.get_extension().to_lower() in ["mp3", "ogg"]:
				compressed_ahead = true
				break
		if not compressed_ahead:
			return
		var limit := mini(until, Time.get_ticks_usec() + MIXED_WAV_PREFIX_BUDGET_USEC)
		var before := wave.analyzed
		while not wave.done and wave.analyzed < MIXED_WAV_PREFIX_SECONDS and Time.get_ticks_usec() < limit:
			wave.advance()
		if wave.done or wave.analyzed != before:
			queue_redraw()


	# 既存の2本PCM同時取り込みで作られた解析対象の組だけを保つ。
	func mark_short_wav_pair(first: Dictionary, last: Dictionary) -> void:
		if _waveforms.size() != 2 or float(first.end) - float(first.start) < 30.0 \
				or float(last.end) - float(last.start) > 5.0:
			return
		var ahead: Waveform = _waveforms.get(String(first.source))
		var tail: Waveform = _waveforms.get(String(last.source))
		if ahead != null and tail != null and not is_same(ahead, tail):
			_short_wav_pair.assign([ahead, tail])

	# 同時に置いた可視の2本のPCMで、長い先頭の本解析を待たず短い方の冒頭だけ描く。
	func _advance_short_wav_behind_long(until: int) -> void:
		if _short_wav_pair.is_empty() or not show_waveform or _waveforms.size() != 2:
			return
		var sources := _waveforms.keys()
		var long_source := String(sources[0])
		var short_source := String(sources[1])
		if long_source.get_extension().to_lower() != "wav" or short_source.get_extension().to_lower() != "wav":
			return
		var ahead: Waveform = _waveforms[long_source]
		var short_wave: Waveform = _waveforms[short_source]
		if not is_same(ahead, _short_wav_pair[0]) or not is_same(short_wave, _short_wav_pair[1]):
			_short_wav_pair.clear()
			return
		if ahead.done or short_wave.done or short_wave.analyzed >= 0.5:
			_short_wav_pair.clear()
			return
		if ahead.seconds < 30.0 or ahead.analyzed < maxf(0.25, ahead.seconds / Waveform.PEAK_LIMIT):
			return
		var cached: Variant = workbench._canvas._sounds.get(Rig.image_path(Canvas.SOURCE_BASE, short_source))
		if not cached is AudioStreamWAV or cached.format not in [AudioStreamWAV.FORMAT_8_BITS, AudioStreamWAV.FORMAT_16_BITS] \
				or cached.get_length() <= 0.0 or cached.get_length() > 5.0:
			return
		var scroll := get_parent() as ScrollContainer
		if scroll == null:
			return
		var first := _view_start
		for track: Dictionary in workbench.shot.tracks:
			if track.kind != "audio" or track.get("source", "") != short_source or track.has("clear_audio_buffer") \
					or float(track.get("source_in", 0.0)) != 0.0 or float(track.start) < first \
					or float(track.start) >= first + _visible_duration():
				continue
			var slot := layer_slot(Layers.of(workbench.shot, track))
			var target := _band_rect(track, HEADER + slot * row_height)
			if slot < 0 or target.end.y <= scroll.scroll_vertical + HEADER \
					or target.position.y >= scroll.scroll_vertical + scroll.size.y:
				continue
			var limit := mini(until, Time.get_ticks_usec() + MIXED_WAV_PREFIX_BUDGET_USEC)
			var before := short_wave.analyzed
			while not short_wave.done and short_wave.analyzed < 0.5 and Time.get_ticks_usec() < limit:
				short_wave.advance()
			if short_wave.done or short_wave.analyzed != before:
				queue_redraw()
			return


	# 1フレームの読み込み時間を抑え、長い音声でも編集操作を受け付ける。
	func _process(_delta: float) -> void:
		_advance_wav_view()
		var until := Time.get_ticks_usec() + WAVE_BUDGET_USEC
		_advance_wave_prefix()
		_advance_selected_mixed_wav(until)
		_advance_short_wav_behind_long(until)
		for source: String in _waveforms:
			var wave: Waveform = _waveforms[source]
			# 表示を外したWAVは概要解析を止め、再表示時に読みかけのまま再開する。
			if wave.done or (not show_waveform and source.get_extension().to_lower() == "wav"):
				continue
			var before := wave.analyzed
			while not wave.done and Time.get_ticks_usec() < until:
				if wave.has_compressed_loader() or (_wave_load_owner != null and wave.needs_compressed_loader()):
					break
				_advance_wave_read(source, wave)
			if wave.done or wave.analyzed != before:
				queue_redraw()
			if not wave.done:
				return
		set_process(_wave_load_owner != null or _wav_view_worker != null or not _wav_view_request.is_empty())


	# ラベルを固定し、右側の時間だけを拡大・横移動する。
	func _fixed_scale() -> float:
		return _drag_scale if _drag_scale > 0.0 else ScaleBar.SCALE[_scale_level]


	func _visible_duration() -> float:
		if _scale_level >= 0:
			return _timeline_width() / (_fixed_scale() * FPS)
		return maxf(0.01, float(workbench.shot.get("duration", 0.0))) / _zoom


	func scale_level() -> int:
		return _scale_level if _scale_level >= 0 else ScaleBar.nearest(_timeline_width() / (_visible_duration() * FPS))


	# 縮小時に見えた範囲は、再拡大してもスクロールで戻れる。
	func scroll_length() -> float:
		var end := maxf(workbench._memo_extent, workbench.shot.get("duration", 0.0))
		if show_tempo and workbench.shot.has("tempo_grid"):
			var items: Array = workbench.shot.tempo_grid
			if not items.is_empty():
				end = maxf(end, items.back().start + 1.0 / FPS)
		return maxf(_visible_duration(), maxf(_extent, end))


	func set_scale_level(level: int, anchor := -1.0) -> void:
		# 連続拡縮は左端の目盛りより小さくできる。縮小操作で逆に広げない。
		if level < 0 and _drag_scale > 0.0 and _drag_scale < ScaleBar.SCALE[0]:
			return
		level = clampi(level, 0, ScaleBar.SCALE.size() - 1)
		if level == _scale_level and _drag_scale == 0.0:
			return
		var before := _visible_duration()
		if anchor < 0:
			anchor = clampf(workbench.time, _view_start, _view_start + before)
		var ratio := (anchor - _view_start) / before
		_scale_level = level
		_drag_scale = 0.0
		_extent = maxf(_extent, _visible_duration())
		_view_start = anchor - ratio * _visible_duration()
		clamp_view()
		queue_redraw()


	func scroll_to_time(at: float) -> void:
		_view_start = at
		clamp_view()
		if workbench._playing:
			workbench.follow_suspended = true
		queue_redraw()


	func _timeline_width() -> float:
		return maxf(1.0, size.x - LABELS - 12.0)


	func ruler_time(x: float) -> float:
		return maxf(0.0, _view_start + (x - LABELS) * _visible_duration() / _timeline_width())


	func time_at(x: float) -> float:
		return minf(ruler_time(x), float(workbench.shot.get("duration", 0.0)))


	func pixel(at: float) -> float:
		return LABELS + (at - _view_start) * _timeline_width() / _visible_duration()

	func reveal_time(at: float) -> void:
		var visible := _visible_duration()
		if at < _view_start or at > _view_start + visible:
			_view_start = at - visible * 0.5
			clamp_view()


	func reset_view() -> void:
		_clear_marker_stop_notice()
		frame_range.clear()
		dragging = false
		_view_drag.cancel()
		_points.cancel()
		_box_from = Vector2.INF
		_order_drag = false
		_heading_key_used = false
		_order_target = -1
		_view_start = 0.0
		_zoom = 1.0
		_scale_level = -1
		_drag_scale = 0.0
		_extent = 0.0


	# 横の表示だけを場面全体に戻す。再生位置・選択・開いた行・縦の位置は変えない。
	func fit_view() -> void:
		_view_start = 0.0
		_zoom = 1.0
		_scale_level = -1
		_drag_scale = 0.0
		_extent = 0.0
		queue_redraw()


	static func _seconds_text(seconds: float) -> String:
		var value := String.num(seconds, 3)
		if "." in value:
			value = value.rstrip("0").trim_suffix(".")
		return value + "秒"


	func _step() -> float:
		return RulerScale.interval(_timeline_width() / _visible_duration())


	func _wheel(event: InputEventMouseButton) -> void:
		if workbench._display == 0:
			preload("cutscene_layer_wheel.gd").apply(self, event)
			return
		var amount := event.factor if event.factor > 0.0 else 1.0
		if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
			amount = -amount
		if event.is_command_or_control_pressed():
			var ratio := clampf((event.position.x - LABELS) / _timeline_width(), 0.0, 1.0)
			var anchor := _view_start + ratio * _visible_duration()
			if _scale_level >= 0:
				set_scale_level(_scale_level + (1 if amount > 0 else -1), anchor)
				return
			_zoom = clampf(_zoom * pow(1.5, amount), 1.0, 32.0)
			_view_start = anchor - ratio * _visible_duration()
		else:
			_view_start -= amount * _visible_duration() * 0.18
			if workbench._playing:
				workbench.follow_suspended = true
		clamp_view()
		queue_redraw()


	func clamp_view() -> void:
		_view_start = clampf(_view_start, 0.0,
			maxf(0.0, scroll_length() - _visible_duration()))


	func _row_at(point: Vector2) -> int:
		return floori((point.y - HEADER) / row_height)


	# 表示する行を帯の番号とは別に持つ。開いた複数の帯の項目も同じ操作に通す。
	# 1行＝1つの段（AviUtl の Layer）。段の中の物は時間をずらして何個でも並ぶ。
	# 開いた物の項目行は、その段の行のすぐ下に出す。
	func sync_rows() -> void:
		rows = LayerRows.new()
		_band_slots.clear()
		var tracks: Array = workbench.shot.get("tracks", [])
		_band_slots.resize(tracks.size())
		var track_layers := Layers.layers_in_track_order(workbench.shot)
		var members_by_layer: Dictionary[int, Array] = {}
		var last_layer := 0
		for key in workbench.shot.get("layer_names", {}).keys() + workbench.shot.get("layer_locks", {}).keys() \
				+ workbench.shot.get("layer_settings", {}).keys() + workbench._empty_hidden.keys():
			var named := int(key)
			if _order_drag:
				named = workbench._reordered_layer(named, _order_source, _order_target)
			last_layer = maxi(last_layer, named)
		# 手動尺や目印は背景を延ばさない。透明な帯も含め、行更新時に一度だけ集計する。
		var last_end := 0.0
		for index in track_layers.size():
			last_end = maxf(last_end, tracks[index].end)
			var layer := track_layers[index]
			if _order_drag:
				layer = workbench._reordered_layer(layer, _order_source, _order_target)
			var members: Array[int] = members_by_layer.get_or_add(layer, [] as Array[int])
			members.append(index)
			last_layer = maxi(last_layer, layer)
		_bands_end = ceili(last_end * FPS - 0.000001) / float(FPS)
		var used := members_by_layer.keys()
		used.sort()
		for layer: int in used:
			var members: Array[int] = members_by_layer[layer]
			var slot := rows.add_layer(layer, members, workbench.selected)
			for index in members:
				_band_slots[index] = slot
		_base_rows = Layers.rows_for_last_layer(last_layer)
		# 仮の並べ替えで末尾が縮むと、解放時に同じ画面位置が別の段を指す。
		if _order_drag:
			_base_rows = maxi(_base_rows, _order_layers.size())
		rows.resize(_base_rows)


	func layer_slot(layer: int) -> int:
		return rows.layer_slot(layer)


	func _row_data(point: Vector2) -> Dictionary:
		if point.y < _scroll_y() + HEADER:
			return {}
		var index := _row_at(point)
		return rows.at(index) if index >= 0 and index < rows.size() else {}


	# 帯を描く高さと同じ位置だけを操作対象にする。
	func _band_hit(point: Vector2, _range_hit := false) -> BandHit:
		var row := _row_at(point)
		var row_data := _row_data(point)
		if workbench._display != 0 or row_data.is_empty() \
			or point.x < LABELS or point.y - HEADER - row * row_height < BAND_TOP \
			or point.y - HEADER - row * row_height >= BAND_TOP + band_height:
			return BandHit.OUTSIDE
		_hit_track = -1
		var body := -1
		# 通常の伸縮とCtrl＋Shiftの範囲移動は、ともに[開始−8px, 終了＋8px)。
		var best_edge := EDGE_HIT
		var edge_hit := BandHit.OUTSIDE
		for index: int in row_data.members:
			var track: Dictionary = workbench.shot.tracks[index]
			if track.get("locked", false):
				continue
			var left := pixel(track.start)
			var right := pixel(track.end)
			var to_left := absf(point.x - left)
			var to_right := absf(point.x - right)
			if to_left < best_edge or (to_left == best_edge and (point.x >= left or edge_hit == BandHit.OUTSIDE)):
				best_edge = to_left
				edge_hit = BandHit.LEFT_EDGE
				_hit_track = index
			if to_right < best_edge or (to_right == best_edge and point.x < right):
				best_edge = to_right
				edge_hit = BandHit.RIGHT_EDGE
				_hit_track = index
			if point.x > left and point.x < right:
				body = index
		if edge_hit != BandHit.OUTSIDE:
			return edge_hit
		if body >= 0:
			_hit_track = body
			return BandHit.BODY
		return BandHit.OUTSIDE


	func _get_cursor_shape(point: Vector2) -> int:
		if marker_drag >= 0:
			return CURSOR_DRAG
		if _labels_resize or (workbench != null and not workbench.shot.is_empty() and _labels_grip(point)):
			return CURSOR_HSIZE
		if workbench != null and workbench._display == 0 and (_points._index >= 0 or _points.hit_track(self, point) >= 0):
			return CURSOR_HSIZE
		if workbench != null and not workbench.shot.is_empty() and point.x >= LABELS:
			var head_y := point.y - _scroll_y()
			if head_y >= MARKER_TOP and head_y < MARKER_BOTTOM:
				var index := _marker_at(point.x)
				if index >= 0 and not workbench._markers()[index].get("locked", false):
					return CURSOR_MOVE
		var hit := _band_action if not _band_id.is_empty() else _band_hit(point)
		if hit == BandHit.BODY:
			return CURSOR_MOVE
		if hit != BandHit.OUTSIDE or _at_seek_handle(point):
			return CURSOR_HSIZE
		return CURSOR_ARROW


	func _at_seek_handle(point: Vector2) -> bool:
		point.y -= _scroll_y()
		if point.x < LABELS or point.y >= MARKER_BOTTOM:
			return false
		return (point.y < HEADER and absf(pixel(workbench.time) - point.x) <= MARKER_HIT) \
			or (point.y >= MARKER_TOP and (_marker_at(point.x) >= 0 or tempo.hit(self, point.x) >= 0))


	func _layer_label(layer: int) -> String:
		if not _order_drag:
			return Layers.title(workbench.shot, layer)
		var source: int = workbench._reordered_layer(layer, _order_target, _order_source)
		return workbench.shot.get("layer_names", {}).get(str(source), "Layer%d" % layer)


	func _get_tooltip(point: Vector2) -> String:
		if _labels_grip(point):
			return "ドラッグで段名の列幅を変更。ダブルクリックで既定幅に戻します。"
		var head_y := point.y - _scroll_y()
		if head_y >= MARKER_TOP and head_y < MARKER_BOTTOM:
			var index := _marker_at(point.x)
			if index >= 0:
				var marker: Dictionary = workbench._markers()[index]
				if marker.get("kind") == Clock.KIND_STOP:
					return "%s：%s（%.1f秒）" % [Terms.text("marker.stop"), marker.name, marker.get("preview_wait", Clock.DEFAULT_WAIT)]
		var hit := _band_hit(point)
		if hit == BandHit.BODY:
			return Hint.band(workbench, workbench.shot.tracks[_hit_track]) + "\nドラッグで帯とキーを移動。\n途中でShiftを押すと近くの目印・クリック待ち、なければ目盛りに吸着。Altで吸着なし。"
		if hit != BandHit.OUTSIDE:
			return "ドラッグで帯の端を調整。Shiftで長さを保って帯全体を移動し、近くの目印・クリック待ちに吸着。Altで吸着なし。"
		if _at_seek_handle(point):
			return "ドラッグで再生位置か目印の時刻を移動します。"
		if point.x < LABELS and workbench._display == 0:
			var row := _row_data(point)
			if not row.is_empty():
				var source: int = workbench._reordered_layer(row.layer, _order_target, _order_source) if _order_drag else row.layer
				var corrections: String = workbench._layer_panel.correction_hint(source)
				if int(row.track) < 0:
					return "%s（空き）\n%s\n右の空いた所を右クリックすると、物を追加できます。" % [_layer_label(row.layer), corrections]
				var track: Dictionary = workbench.shot.tracks[row.track]
				var label: String = workbench._preview_track_label(track)
				if track.kind == Cuts.REGION_GLOW:
					label += "\n発光の帯は、今は段の位置に関係なくテキスト以外の全部にかかります。"
				return "%s：%s\n%s\nクリックで表示切替、ドラッグで並べ替え。Ctrlで段内選択、Altで他の段の表示切替。" % [_layer_label(row.layer), label, corrections]
		return tooltip_text


	# 押下中は表示だけを更新し、マウスを離したときに一度だけ編集する。
	func _start_band_drag(point: Vector2, hit: BandHit, range_ids := {}) -> void:
		_range_drag = not range_ids.is_empty()
		_band_hit(point, _range_drag)
		var track: Dictionary = workbench.shot.tracks[_hit_track]
		_band_snap = {}
		_extend_on_pan = false
		_edge_scroll.begin(self, point)
		_band_id = track.id
		_band_layer = Layers.of(workbench.shot, track)
		_pressed_layer = _band_layer
		_band_action = hit
		_band_press = point
		_band_moved = false
		_band_arrow = false
		_edge_move = {}
		_band_point = point
		_group_ids = []
		_group_plan = {}
		var ids := {}
		if hit == BandHit.BODY:
			ids = range_ids if _range_drag else workbench._band_targets(track, true)
			if _range_drag or ids.size() > 1:
				_group_ids = ids.keys()
		var group := BandGroups.group_of(track)
		var moving := _group_ids if not _group_ids.is_empty() else [track.id]
		_held_group.clear()
		if hit != BandHit.BODY and workbench._ctrl_bands:
			_selected_edges.begin(workbench,_held_group)
			moving = _held_group.keys()
		elif hit != BandHit.BODY:
			var linked := SharedEdge.connected(workbench.shot, track, hit == BandHit.LEFT_EDGE, move_adjacent)
			for index: int in linked:
				var member: Dictionary = workbench.shot.tracks[index]
				moving.append(member.id)
				_held_group[member.id] = rows.at(_band_slots[index]).layer
		elif not group.is_empty() and not _group_ids.is_empty():
			for i in _band_slots.size():
				var member: Dictionary = workbench.shot.tracks[i]
				if ids.has(member.id):
					_held_group[member.id] = rows.at(_band_slots[i]).layer
		if snap_objects:
			_layer_snap.prepare(workbench.shot.tracks, moving, workbench.time)
		_band_shift = 0.0
		_edge_guides.clear()
		_edge_preview.clear()
		_band_guide = PackedFloat64Array([track.start, track.end])
		dragging = false
		queue_redraw()


	# 複数選択でもつかんだ帯の両端を基準にし、すべてを同じ量だけ動かす。
	func _snap_delta(track: Dictionary, delta: float, shift: bool) -> float:
		var first := float(track.start)
		var last := float(track.end)
		var edges := PackedFloat64Array()
		if _band_action != BandHit.RIGHT_EDGE:
			edges.append(first + delta)
		if _band_action != BandHit.LEFT_EDGE:
			edges.append(last + delta)
		var anchor := last if _band_action == BandHit.RIGHT_EDGE else first
		var radius := MARKER_SNAP_PX * _visible_duration() / _timeline_width()
		_band_snap = MarkerSnap.nearest(workbench._markers(), edges, radius) if shift else _layer_snap.nearest(edges, radius)
		# 端のShift移動では、目印がないときも通常の隣接帯への吸着を残す。
		if shift and _band_action != BandHit.BODY and snap_objects and _band_snap.is_empty():
			_band_snap = _layer_snap.nearest(edges, radius)
		if _band_snap.is_empty():
			return snappedf(anchor + delta, _step()) - anchor if shift and _band_action == BandHit.BODY else delta
		if _band_snap.edge == 1:
			anchor = last
		return float(_band_snap.time) - anchor


	# どちらかの軸で4px動いたら、押下点付近へ戻っても1px単位で追従する。
	func _band_drag_started(point: Vector2) -> bool:
		_band_moved = _band_moved or _past_drag_threshold(point - _band_press)
		return _band_moved


	# 固定倍率では、同じ距離でも押下位置によって越えるフレーム境界が異なる。
	func _drag_frame(x: float) -> int:
		return floori(_view_start * FPS + (x - LABELS) / _fixed_scale() + 1e-8)


	func _pointer_shift(x: float) -> float:
		if _scale_level >= 0:
			return (_drag_frame(x) - _drag_frame(_band_press.x)) / FPS
		# 全体表示は秒単位の編集を保ち、Vector2 の座標誤差内だけフレーム境界に戻す。
		var pixels := _timeline_width() / _visible_duration()
		var distance := x - _band_press.x
		var exact := roundf(distance * FPS / pixels) / FPS
		var tolerance := maxf(absf(x), absf(_band_press.x)) * 1.2e-7
		return exact if absf(exact * pixels - distance) <= tolerance else distance / pixels


	func _update_band_guide(point: Vector2, shift: bool, alt: bool, reuse_guide := false) -> int:
		# 単独帯の矢印による衝突回避だけを解除し、押下時の複数選択は維持する。
		if _band_arrow and not _range_drag and _group_ids.size() == 1:
			_group_ids.clear()
			_group_plan = {}
		_band_arrow = false
		if not _band_drag_started(point):
			point = _band_press
		_band_point = point
		_band_snap = {}
		var row := _band_row
		if row < 0:
			_band_id = ""
			_edge_preview.clear()
			_edge_scroll.finish(self)
			queue_redraw()
			return -1
		var track: Dictionary = workbench.shot.tracks[row]
		if _range_drag:
			shift = false  # Shiftは範囲選択に使用済み。通常の帯への吸着は残す。
		var delta := _pointer_shift(point.x)
		if _band_action == BandHit.BODY:
			delta += _edge_scroll.time_shift(self, point.x, reuse_guide)
			if _band_moved and point.x > LABELS + _timeline_width():
				_extend_on_pan = true
		if not _band_moved:
			delta = 0.0
		elif _band_action != BandHit.BODY and workbench._ctrl_bands and not _selected_edges.rows.is_empty():
			return _plan_selected_edges(row,delta,shift,alt)
		elif not alt and (shift or snap_objects):
			delta = _snap_delta(track, delta, shift)
		if _band_action == BandHit.BODY:
			# 縦に動かすと別の段へ移せる（離したときに重なりを確かめる）。
			var destination := _row_data(_visible_target(point))
			if not destination.is_empty():
				_band_layer = int(destination.layer)
			elif point.y >= _scroll_y() + HEADER:
				_band_layer = rows.back().layer if not rows.is_empty() else Layers.LAYER_MIN
			elif not _group_ids.is_empty():
				_band_layer = Layers.LAYER_MIN
		else:
			_band_layer = Layers.of(workbench.shot, track)
		if shift and _band_moved and _band_action != BandHit.BODY:
			return _plan_shift_edge(row,track,delta)
		return _plan_band_delta(row, track, delta)


	func _plan_shift_edge(row: int, track: Dictionary, delta: float) -> int:
		var left := _band_action == BandHit.LEFT_EDGE
		var linked := SharedEdge.connected(workbench.shot, track, left, move_adjacent)
		var amount := delta
		if linked.values().has(not left):
			# 隣接帯の最小長、鍵、中間点の制約は通常の境界ドラッグと共通。
			var anchor := float(track.start if left else track.end)
			var limit: Dictionary = workbench._aligned_edge_plan(track, left, anchor + delta, linked, true, true, true)
			amount = float(limit.guide[0 if left else 1]) - anchor
		_edge_move = preload("cutscene_edge_motion.gd").plan(workbench.shot, row, left, amount, FPS, linked)
		_edge_preview.clear()
		_edge_guides = _edge_move.edges
		_band_guide = _edge_guides[row]
		for index: int in _edge_guides:
			var preview: Dictionary = workbench.shot.tracks[index].duplicate()
			if _edge_move.neighbors.has(index):
				workbench._apply_timeline_edge(preview, "end" if left else "start", _edge_guides[index][1 if left else 0])
			else:
				preview.start = _edge_guides[index][0]
				preview.end = _edge_guides[index][1]
				KeyTools.shift_source_origins(preview, _edge_move.shift)
			_edge_preview[index] = preview
		if not _edge_move.neighbors.is_empty():
			_edge_move.preview = _edge_preview.duplicate()
		if not is_equal_approx(_edge_move.shift, delta):
			_band_snap = {}
		queue_redraw()
		return row


	func _plan_selected_edges(row: int, delta: float, shift: bool, alt: bool) -> int:
		_edge_move = {}
		_edge_guides.clear()
		_edge_preview.clear()
		if not _selected_edges.valid(workbench.shot.tracks):
			return -1
		var first: Dictionary = workbench.shot.tracks[_selected_edges.rows[0]]
		if not alt and (shift or snap_objects):
			delta = _snap_delta(first,delta,shift)
		var left := _band_action == BandHit.LEFT_EDGE
		var result := _selected_edges.plan(workbench,left,delta,shift,FPS)
		if result.is_empty():
			return -1
		_edge_move = {"selected":result}
		_edge_guides = result.edges
		_edge_preview = result.preview.duplicate()
		_band_guide = _edge_guides[_selected_edges.rows[0]]
		if not _band_snap.is_empty() and not is_equal_approx(_band_snap.time,result.target):
			_band_snap = {}
		queue_redraw()
		return row


	# 押している帯を現在のガイドから一刻みずつ送る。次のマウス移動では押下点基準に戻す。
	func _nudge_band(key: Key, shift: bool) -> void:
		var row := _band_row
		if row < 0:
			return
		var track: Dictionary = workbench.shot.tracks[row]
		var horizontal := key in [KEY_LEFT, KEY_RIGHT]
		if not horizontal and _band_action != BandHit.BODY:
			# 上下では端を動かさない。解放で再生位置を飛ばさない。
			_band_arrow = true
			return
		if _band_action != BandHit.BODY and workbench._ctrl_bands and not _selected_edges.rows.is_empty():
			if not _selected_edges.valid(workbench.shot.tracks):
				return
			track = workbench.shot.tracks[_selected_edges.rows[0]]
			if not _band_moved:
				_band_guide = PackedFloat64Array([track.start,track.end])
		var direction := -1 if key in [KEY_LEFT, KEY_UP] else 1
		var delta := float(_group_plan.get("shift", _band_shift))
		if _band_action != BandHit.BODY:
			delta = _band_guide[0] - float(track.start) if _band_action == BandHit.LEFT_EDGE else _band_guide[1] - float(track.end)
		if horizontal:
			delta += float(direction) / FPS
			var anchor := float(track.end if _band_action == BandHit.RIGHT_EDGE else track.start)
			delta = KeyTools.frame_boundary(anchor + delta, FPS) - anchor
		elif _band_action == BandHit.BODY:
			var layers: Dictionary = _group_plan.get("layers", {})
			_band_layer = clampi(int(layers.get(track.id, _band_layer)) + direction, Layers.LAYER_MIN, Layers.LAYER_HARD_MAX)
			# 移動先の帯を避ける位置は複数選択と同じ計算で求める。
			if _group_ids.is_empty() and _band_layer != Layers.of(workbench.shot, track) and Layers.overlaps(
					workbench.shot, _band_layer, track.start + delta, track.end + delta, [track.id]):
				_group_ids = [track.id]
		_band_arrow = true
		_band_moved = true
		_band_snap = {}
		if _band_action != BandHit.BODY and workbench._ctrl_bands and not _selected_edges.rows.is_empty():
			_plan_selected_edges(row,delta,shift,true)
		elif _band_action != BandHit.BODY and shift:
			_plan_shift_edge(row,track,delta)
		else:
			_plan_band_delta(row, track, delta)


	# マウスとキーの両方に同じ衝突・隣接端・グループ制約を適用する。
	func _plan_band_delta(row: int, track: Dictionary, delta: float) -> int:
		_edge_move = {}
		var lane_drop := false
		# 押下後に段そのものを入れ替えた場合は、元の対象の識別と確定時の検査を優先する。
		if _band_action == BandHit.BODY and _group_ids.size() <= 1 \
				and _pressed_layer == Layers.of(workbench.shot, track):
			lane_drop = true
			var nearest := preload("cutscene_lane_drop.gd").nearest_shift(workbench.shot, track, _band_layer, delta)
			if nearest != delta:
				_band_snap = {}
				delta = nearest
		if not _group_ids.is_empty():
			var step := _band_layer - Layers.of(workbench.shot, track)
			_group_plan = KeyTools.group_drag_plan(workbench.shot, _group_ids, delta, step, workbench._ctrl_bands or _range_drag, true)
			if not _group_plan.has("layers") or _group_plan.shift != delta:
				_band_snap = {}
			queue_redraw()
			return row
		if lane_drop:
			# 空き位置は解決済み。伸縮用の隣接制限で移動前の隙間に戻さない。
			_band_guide = PackedFloat64Array([track.start + delta, track.end + delta])
			_band_shift = delta
			queue_redraw()
			return row
		var plan: Dictionary = workbench._band_drag_plan(track, _band_action, delta, _band_layer,
			_band_snap.get("time", NAN), _extend_on_pan)
		_edge_guides = plan.get("edges", {})
		_edge_preview.clear()
		for index: int in _edge_guides:
			var preview: Dictionary = workbench.shot.tracks[index].duplicate()
			var start: bool = plan.linked[index]
			workbench._apply_timeline_edge(preview, "start" if start else "end", _edge_guides[index][0 if start else 1])
			_edge_preview[index] = preview
		_band_guide = plan.guide
		if _edge_guides.is_empty() and _band_action != BandHit.BODY:
			var preview := track.duplicate()
			var start := _band_action == BandHit.LEFT_EDGE
			workbench._apply_single_edge(preview, start, _band_guide)
			_edge_preview[row] = preview
		_band_shift = plan.shift
		# 隣の帯やキーの制約で届かなければ吸着表示を残さない。
		if not _band_snap.is_empty():
			var edge := 1 if _band_action == BandHit.RIGHT_EDGE else int(_band_snap.edge)
			if _band_action != BandHit.BODY:
				if _band_guide[edge] != _band_snap.time:
					_band_snap = {}
			elif absf(_band_shift - delta) > KeyTools.TIME_EPSILON or Layers.overlaps(workbench.shot, _band_layer, _band_guide[0], _band_guide[1], [track.id]):
				_band_snap = {}
		queue_redraw()
		return row


	# Ctrlで囲む間は下見の時刻や選択を変えず、離したときだけ確定する。
	var _box_from := Vector2.INF
	var _box_to := Vector2.INF
	var _box_double := false
	var _box_range := false


	func _range_ids(track: Dictionary, selected: Dictionary) -> Dictionary:
		if selected.is_empty():
			return {track.id: true}
		var bounds := _band_rect(track, HEADER + _row_at(_box_from) * row_height)
		for index in _band_slots.size():
			var member: Dictionary = workbench.shot.tracks[index]
			if selected.has(member.id):
				bounds = bounds.merge(_band_rect(member, HEADER + _band_slots[index] * row_height))
		return _boxed_ids(bounds, false)


	func _past_drag_threshold(distance: Vector2) -> bool:
		return maxf(absf(distance.x), absf(distance.y)) >= 4.0


	func _begin_range_drag(point: Vector2) -> bool:
		if not _box_range or _box_double or not workbench._key_selection.is_empty():
			return false
		if not _past_drag_threshold(point - _box_from) or _band_hit(_box_from, true) == BandHit.OUTSIDE:
			return false
		var selected: Dictionary = workbench._band_selection.duplicate() if workbench._ctrl_bands else {}
		var ids := _range_ids(workbench.shot.tracks[_hit_track], selected)
		selected.merge(BandGroups.selectable(workbench.shot, ids, select_group_on_click))
		if BandGroups.protected_group(workbench.shot, selected):
			# 鍵付きの組は移動計画で拒否し、キー範囲選択に切り替えない。
			selected = BandGroups.expand(workbench.shot, selected)
		_alt_scene_press = false
		# Ctrl＋Shiftは左右端をつかんでも長さを保って範囲を移す。
		_start_band_drag(_box_from, BandHit.BODY, selected)
		_box_from = Vector2.INF
		return true


	# 帯の上で始めた選択を、Ctrlを先に離してもボタンを離すまで追う。
	func _band_box_input(event: InputEvent) -> bool:
		if _box_from != Vector2.INF:
			if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed):
				if _begin_range_drag(event.position):
					return false
			if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
				_box_from = Vector2.INF
			elif event is InputEventMouseMotion:
				_box_to = event.position
			elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				_box_to = event.position
				_finish_band_box()
				_box_from = Vector2.INF
			queue_redraw()
			return true
		if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT \
				or not event.is_command_or_control_pressed() or event.alt_pressed:
			return false
		var row := _row_data(event.position)
		if row.is_empty():
			return false
		# Ctrl＋Shiftでも空白・段名からは矩形選択。既存キーへの追加は時間軸内だけで扱う。
		var range_on_band: bool = event.shift_pressed and _band_hit(event.position, workbench._key_selection.is_empty()) != BandHit.OUTSIDE
		if event.shift_pressed and not range_on_band and event.position.x >= LABELS and not workbench._key_selection.is_empty():
			return false
		grab_focus()
		_box_from = event.position
		_box_to = event.position
		_box_double = event.double_click
		_box_range = range_on_band
		return true


	# 段名から始まる場合は横幅を全体に広げ、時間軸の外は切り落とす。
	func _band_box() -> Rect2:
		var box := Rect2(_box_from, _box_to - _box_from).abs()
		if _box_from.x < LABELS:
			box.position.x = 0.0
			box.size.x = size.x
		box.size = box.size.max(Vector2.ONE)
		var left := 0.0 if _box_from.x < LABELS else LABELS
		var top := _scroll_y() + HEADER
		return box.intersection(Rect2(left, top, size.x - left, size.y - top))


	# 同じ段に複数の帯があっても、実際に描く長方形と交差したものだけを拾う。
	func _boxed_ids(box: Rect2, whole_rows: bool) -> Dictionary:
		var ids := {}
		for slot in rows.used_slots(_row_at(box.position), ceili((box.end.y - HEADER) / row_height)):
			for index: int in rows.at(slot).members:
				var track: Dictionary = workbench.shot.tracks[index]
				if track.get("locked", false):
					continue
				if whole_rows or box.intersects(_band_rect(track, HEADER + slot * row_height)):
					ids[track.id] = true
		return ids


	# クリック・範囲・矩形を区別して、選んだ組と設定欄の対象を一度に更新する。
	func _finish_band_box() -> void:
		var labels := _box_from.x < LABELS
		var click := _box_from.distance_to(_box_to) < 4.0
		if _box_range and not _box_double and workbench._key_selection.is_empty():
			click = not _past_drag_threshold(_box_to - _box_from)
		if _box_range and not click:
			workbench._select_key_range(time_at(_box_from.x), time_at(_box_to.x), true)
			return
		var hit := _band_hit(_box_from, _box_range and workbench._key_selection.is_empty())
		var selected: Dictionary = workbench._band_selection.duplicate() if workbench._ctrl_bands else {}
		var ids := {}
		var toggle := false
		if click and not labels and hit != BandHit.OUTSIDE:
			var track: Dictionary = workbench.shot.tracks[_hit_track]
			if _box_double:
				for index: int in _row_data(_box_from).members:
					var other: Dictionary = workbench.shot.tracks[index]
					if other.get("locked", false):
						continue
					if hit == BandHit.LEFT_EDGE and other.start > track.start:
						continue
					if hit == BandHit.RIGHT_EDGE and other.end < track.end:
						continue
					ids[other.id] = true
			elif _box_range:
				ids = _range_ids(track, selected)
			else:
				ids[track.id] = true
				toggle = true
		elif click:
			if not labels:
				return
			# クリックとみなす微小な移動で、隣の段を巻き込まない。
			ids = _boxed_ids(Rect2(0, HEADER + _row_at(_box_from) * row_height, size.x, row_height), true)
		else:
			ids = _boxed_ids(_band_box(), labels)
		ids = BandGroups.selectable(workbench.shot, ids, select_group_on_click)
		if ids.is_empty():
			return
		if toggle and ids.keys().all(func(id): return selected.has(id)):
			for id: String in ids:
				selected.erase(id)
		else:
			selected.merge(ids)
		_set_box_selection(selected)


	func _set_box_selection(selected: Dictionary) -> void:
		workbench._key_selection.clear()
		workbench._band_selection = selected
		# 設定欄のスクロールや入力中の値は、Ctrlで選択を増減しても維持する。
		workbench._duplicate_selection = false
		workbench._ctrl_bands = not selected.is_empty()
		workbench._individual_bands = not select_group_on_click
		workbench._sync_split_button()
		workbench._sync_key_controls()
		queue_redraw()


	# 描画と矩形選択で短い帯の最小幅も一致させる。
	func _band_rect(track: Dictionary, top: float) -> Rect2:
		return Rect2(pixel(track.start), top + BAND_TOP, maxf(2, pixel(track.end) - pixel(track.start)), band_height)


	# OSポインターが窓外を指す場合も、実際にこの窓へ届いた入力位置を使う。
	var _pointer_window := 0
	var _pointer_position := Vector2.INF


	func _input(event: InputEvent) -> void:
		if event is InputEventMouse and is_visible_in_tree():
			_pointer_window = get_window().get_instance_id()
			_pointer_position = event.position


	func last_drop_point() -> Vector2:
		if get_window().get_instance_id() != _pointer_window:
			return Vector2.INF
		return get_global_transform_with_canvas().affine_inverse() * _pointer_position


	# 素材一覧から時間軸へのドロップだけを受け付ける。
	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("cutscene_files") is PackedStringArray and not workbench.shot.is_empty()


	# OSから渡したときと同じ素材読込と履歴を使う。
	func _drop_data(point: Vector2, data: Variant) -> void:
		if _can_drop_data(point, data):
			workbench._import_dropped_media(data.cutscene_files, MediaPosition.at_point(self, point))


	# 描画する目盛りの位置と、マウスから見た目盛りの位置をそろえる。
	func _scroll_y() -> float:
		var scroll := get_parent() as ScrollContainer
		return float(scroll.scroll_vertical) if scroll != null else 0.0


	# 固定目盛りに重なったとき、隠れている段を移動先にしない。
	func _visible_target(point: Vector2) -> Vector2:
		if _scroll_y() > 0:
			point.y = maxf(point.y, _scroll_y() + HEADER)
		return point


	# 下端に一部だけ見える行も対象。空き行だけでスクロールは発生させない。
	func visible_capacity() -> int:
		var scroll := get_parent() as ScrollContainer
		var height := scroll.size.y if scroll else 0.0
		return clampi(ceili((height - HEADER) / row_height), 1, Layers.LAYER_HARD_MAX)


	func append_blank_layers(count: int) -> void:
		rows.resize(rows.size() + count)


	var _vertical_end := -1

	func _vertical_changed(value: float, scroll: ScrollContainer) -> void:
		if _vertical_end >= 0 and value > _vertical_end:
			scroll.scroll_vertical = _vertical_end
		queue_redraw()


	func refresh_height() -> void:
		_vertical_end = -1
		if workbench._display == 1:
			custom_minimum_size.y = maxf(175, HEADER + row_height * workbench._current_channels().size())
		else:
			var capacity := visible_capacity()
			if _base_rows > 0 and not _edge_scroll.has_extra():
				var target := maxi(capacity, _base_rows)
				if rows.size() > target:
					rows.resize(target)
				elif rows.size() < target:
					append_blank_layers(target - rows.size())
			var height := HEADER + row_height * rows.size()
			var scroll := get_parent() as ScrollContainer
			if scroll and scroll.size.y > HEADER:
				# 端数は下の空き段に残し、送り幅を行高の整数倍にする。
				# 上限では最終段にも帯が置けるため、全体が見えるまで送る。
				if rows.last_layer() == Layers.LAYER_HARD_MAX:
					capacity = maxi(1, floori((scroll.size.y - HEADER) / row_height))
				_vertical_end = maxi(0, rows.size() - capacity) * roundi(row_height)
				height = scroll.size.y + _vertical_end
				# Vector2 が 2^24 を越えると奇数の高さを表せない。余白のみ切り上げる。
				if height > 16777216:
					height = ceilf(height / 2.0) * 2.0
				if scroll.scroll_vertical > _vertical_end:
					scroll.scroll_vertical = _vertical_end
				# リサイズ中に更新した高さをスクロール範囲にも反映する。
				if custom_minimum_size.y != height:
					scroll.queue_sort()
			custom_minimum_size.y = maxf(175, height)
		queue_redraw()


	# 空白、帯、段名を押した位置で区別する。
	func _open_row_menu(point: Vector2, ctrl_pressed := false, ctrl_started := false) -> bool:
		if point.y >= _scroll_y() and point.y < _scroll_y() + HEADER:
			if point.x < LABELS:
				preload("cutscene_scene_heading.gd").open(workbench)
			else:
				var bottom := point.y - _scroll_y() >= MARKER_TOP
				preload("cutscene_ruler_menu.gd").open(self, point.x, _marker_at(point.x) if bottom else -1, tempo.hit(self, point.x) if bottom else -1)
			return true
		var row := _row_data(point)
		if row.is_empty():
			return false
		if point.x < LABELS:
			workbench._open_layer_menu(row.track, int(row.layer))
			return true
		# ドラッグが成立しなかった場合だけ、押下・解放時のCtrlから対象を決める。
		if workbench._ctrl_bands and not (ctrl_started and ctrl_pressed):
			_set_box_selection({})
		var member: int = _points.hit_track(self, point)
		if ctrl_pressed:
			var ids: Dictionary = workbench._band_selection
			if workbench._ctrl_bands and not ids.is_empty():
				if member < 0 and _band_hit(point) != BandHit.OUTSIDE:
					member = _hit_track
				var pointed: Dictionary = {} if member < 0 else workbench.shot.tracks[member]
				# 選択外や余白なら最後に選んだ帯を整列の基準にする。
				if member < 0 or not ids.has(workbench.shot.tracks[member].id):
					member = KeyTools.track_index(workbench.shot, ids.keys().back())
				if member >= 0:
					workbench._open_band_menu(member, time_at(point.x), true, pointed)
					return true
			_focus_layer(int(row.layer))
			workbench._open_add_menu(int(row.layer), time_at(point.x), true)
			return true
		if member >= 0:
			workbench._open_band_menu(member, time_at(point.x))
		elif _band_hit(point) != BandHit.OUTSIDE:
			workbench._open_band_menu(_hit_track, time_at(point.x))
		else:
			# 鍵付きの帯はドラッグ判定に含まれないが、そこは余白ではない。
			var top := HEADER + _row_at(point) * row_height
			for index: int in row.members:
				var track: Dictionary = workbench.shot.tracks[index]
				if not track.get("locked", false):
					continue
				var on_point := point.y < top + BAND_TOP and track.has("midpoints") \
						and preload("cutscene_band_points.gd").nearest(self, track, time_at(point.x)) >= 0
				if on_point or _band_rect(track, top).has_point(point):
					workbench._open_band_menu(index, time_at(point.x))
					return true
			_focus_layer(int(row.layer))
			workbench._open_add_menu(int(row.layer), time_at(point.x), ctrl_pressed)
		return true


	# 選択中の帯と再生位置は維持する。右ドラッグの途中では呼ばない。
	func _focus_layer(layer: int) -> void:
		workbench._layer_cursor = layer
		workbench._layer_panel.sync_target()
		queue_redraw()


	func _cursor_time(event: InputEventMouse, prepare: bool) -> float:
		var at := time_at(event.position.x)
		if workbench._display == 0 and at >= workbench.shot.duration:
			return frame_range._frame(self, at) / FPS
		if workbench._display != 0 or not snap_cursor:
			return at
		if prepare:
			_layer_snap.prepare(workbench.shot.tracks)
		if event.alt_pressed:
			return at
		var radius := MARKER_SNAP_PX * _visible_duration() / _timeline_width()
		return _layer_snap.nearest(PackedFloat64Array([at]), radius).get("time", at)


	# 段名の見出し内だけ。時間軸や帯のドラッグ開始点を奪わない。
	func _labels_grip(point: Vector2) -> bool:
		var header_y := point.y - _scroll_y()
		return workbench._display == 0 and not workbench._playing and header_y >= 2.0 and header_y < HEADER - 2.0 \
			and point.x >= LABELS - LABELS_GRIP and point.x < LABELS


	func _set_labels_width(value: float) -> void:
		_labels_width = clampf(value, LABELS_DEFAULT, maxf(LABELS_DEFAULT, minf(LABELS_MAX, floorf(size.x * 0.45))))
		clamp_view()
		queue_redraw()


	func _handle_labels_resize(event: InputEvent) -> bool:
		if event is InputEventMouseMotion:
			if _labels_resize:
				if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
					_labels_resize = false
				else:
					_set_labels_width(event.position.x + _labels_offset)
					return true
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if _labels_resize and not event.pressed:
				_labels_resize = false
				return true
			if event.pressed and not event.alt_pressed and not event.shift_pressed \
					and not event.is_command_or_control_pressed() and _labels_grip(event.position):
				if event.double_click:
					_set_labels_width(LABELS_DEFAULT)
				else:
					_labels_resize = true
					_labels_offset = LABELS - event.position.x
				return true
		return false


	func _gui_input(event: InputEvent) -> void:
		if workbench.shot.is_empty():
			return
		if _handle_labels_resize(event):
			accept_event()
			return
		# 案内だけを消す。Escが元から届く先やドラッグの取消条件は変えない。
		if _marker_stop_notice_at >= 0.0 and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_clear_marker_stop_notice()
		if event is InputEventMouseMotion or event is InputEventMouseButton:
			_hover_changed(event.position)
		# 帯の中間点上でも子を開ける。固定見出しの下に隠れた段は除く。
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_alt_scene_press = false
			if event.alt_pressed and not event.is_command_or_control_pressed() and not event.shift_pressed \
					and event.position.y - _scroll_y() >= HEADER and _band_hit(event.position) != BandHit.OUTSIDE:
				var target: Dictionary = workbench.shot.tracks[_hit_track]
				_alt_scene_press = target.kind == Cuts.COMPOSITION and target.get("shot") is Dictionary \
						and event.position.x >= pixel(target.start) and event.position.x < pixel(target.end)
				if _alt_scene_press and event.double_click:
					accept_event()
					workbench._navigation.enter(workbench, target)
					return
		if workbench._playing and preview_click != PreviewClick.OFF and workbench._display == 0 and event is InputEventMouseButton \
				and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.position.x >= LABELS:
			grab_focus()
			match preview_click:
				PreviewClick.STOP:
					workbench._stop_preview()
				PreviewClick.PAUSE:
					workbench.pause()
					ObjectSelection.follow(workbench, workbench.time)
				PreviewClick.SEEK:
					workbench.pause()
					workbench.seek_display(frame_range._frame(self, time_at(event.position.x)) / FPS)
			accept_event()
			return
		if workbench._display == 0 and tempo.handle(self, event):
			accept_event()
			return
		var point_band_before: int = workbench.selected
		if workbench._display == 0 and _points.handle(self, event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				# 選択済み帯の中間点は、段選択が無効なら帯本体の単押しと同じ段を保つ。
				if select_layer_on_click or not focus_on_click or workbench.selected != point_band_before:
					workbench._layer_cursor = -1
				queue_redraw()
			accept_event()
			return
		# 操作を拒否した場合も、離すまでは別の帯に次のキーを送らない。
		if _heading_key_used:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				_heading_key_used = false
			elif event is InputEventKey:
				accept_event()
				return
		if _order_drag:
			if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
				_clear_layer_drag()
				_heading_key_used = true
			elif event is InputEventKey and event.pressed and not event.echo and not _order_moved \
					and event.get_modifiers_mask() == 0 and event.keycode in [KEY_DELETE, KEY_F2]:
				_layer_heading_key(event.keycode)
			elif event is InputEventMouseMotion:
				_update_layer_drag(event.position)
			elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				_finish_layer_drag(event.position)
			accept_event()
			return
		if _view_drag.handle(self, event):
			accept_event()
			return
		if workbench._display == 0 and _band_id.is_empty() and marker_drag < 0 and _box_from == Vector2.INF and frame_range.handle(self, event):
			accept_event()
			return
		if workbench._display == 0 and _band_box_input(event):
			accept_event()
			return
		if event is InputEventKey and not _band_id.is_empty() and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var vertical_ctrl: bool = event.get_modifiers_mask() == KEY_MASK_CTRL and event.keycode in [KEY_UP, KEY_DOWN] and _band_action == BandHit.BODY
			var edge_key: bool = _band_action != BandHit.BODY and event.keycode in [KEY_LEFT,KEY_RIGHT] \
				and event.get_modifiers_mask() in [KEY_MASK_SHIFT,KEY_MASK_CTRL]
			if event.pressed and (event.get_modifiers_mask() == 0 or vertical_ctrl or edge_key):
				_nudge_band(event.keycode,event.shift_pressed)
			accept_event()
			return
		# ポインターを止めたままでも、修飾キーを切り替えた時点の確定位置を示す。
		if event is InputEventKey and not event.echo and not _band_id.is_empty() and not _band_arrow and event.keycode in [KEY_SHIFT, KEY_ALT]:
			_update_band_guide(_band_point, event.pressed if event.keycode == KEY_SHIFT else event.shift_pressed,
				event.pressed if event.keycode == KEY_ALT else event.alt_pressed, true)
			accept_event()
			return
		# #1222：帯を動かしている・伸ばしている途中の Esc は、仮のガイドを消すだけで台本も履歴も変えない。
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and not _band_id.is_empty():
			_band_id = ""
			_edge_preview.clear()
			_edge_scroll.finish(self)
			queue_redraw()
			accept_event()
			return
		# #1244：クリック待ちなどの目印を動かしている途中の Esc も、移動を確定せずにやめ、再生位置をつかむ前に戻す。
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and marker_drag >= 0:
			_cancel_marker_drag_by_escape()
			accept_event()
			return
		if event is InputEventKey and event.pressed and not event.echo and (workbench.Shortcuts.matches("オブジェクトを上のレイヤーに移動", event) \
				or workbench.Shortcuts.matches("オブジェクトを下のレイヤーに移動", event)):
			workbench._move_selected_track(-1 if workbench.Shortcuts.matches("オブジェクトを上のレイヤーに移動", event) else 1)
			accept_event()
			return
		if event is InputEventKey and event.pressed and has_focus() and (not event.echo or event.keycode == KEY_TAB) \
				and _band_id.is_empty() and not dragging and marker_drag < 0 and _key_range_start < 0.0 \
				and not _order_drag:
			if workbench._timeline_shortcut(event):
				accept_event()
				return
		if workbench._display == 0 and _layer_input(event):
			accept_event()
			return
		if event is InputEventMouseButton and event.button_index in [
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			if workbench._display != 0 and event.position.x < LABELS and not event.is_command_or_control_pressed() \
				and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				return
			if event.pressed and _band_id.is_empty() and not dragging and marker_drag < 0 and _key_range_start < 0.0:
				_wheel(event)
			accept_event()
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed and not _band_id.is_empty():
				var row := _band_row if _band_arrow else _update_band_guide(_edge_scroll.release(self, event.position), event.shift_pressed, event.alt_pressed, true)
				_band_id = ""
				_edge_preview.clear()
				_edge_scroll.finish(self)
				# Altの1回目では親をシークしない。実際に動かしたときは通常のドラッグを確定。
				if _alt_scene_press and not _band_moved and not _band_arrow:
					queue_redraw()
					accept_event()
					return
				var click := not _band_moved and not _band_arrow
				if click and not focus_on_click and not _double_band_press:
					queue_redraw()
					accept_event()
					return
				var keep_layer := -1
				if click and not select_layer_on_click:
					keep_layer = workbench._layer_cursor
					if keep_layer < 1 and workbench.selected >= 0:
						keep_layer = Layers.of(workbench.shot, workbench._current())
				var at: float = workbench.time if _band_arrow or click else time_at(event.position.x)
				if snap_cursor and click:
					at = _cursor_time(event, true)
				if row >= 0 and not _edge_move.is_empty():
					if _edge_move.has("selected"):
						_selected_edges.commit(workbench,row,_edge_move.selected,at)
					elif _edge_move.has("preview"):
						workbench._commit_shared_shift(row, _edge_move, at)
					else:
						workbench._commit_group_drag(row, _edge_move.layers.keys(), _edge_move, at, FPS)
					_edge_move = {}
				elif row >= 0 and not _group_ids.is_empty() and not (click and workbench._ctrl_bands):
					workbench._commit_group_drag(row, _group_ids, _group_plan, at, FPS if _band_arrow or _scale_level >= 0 else 0.0, true, _range_drag)
				elif row >= 0:
					workbench._commit_band_drag(row, _band_action, _band_guide, at, _band_layer, _band_shift, FPS if _band_arrow or _scale_level >= 0 else 0.0)
				if keep_layer > 0:
					_focus_layer(keep_layer)
				accept_event()
				return
			if not event.pressed and marker_drag >= 0:
				var index := marker_drag
				var drop_time := _marker_drag_time(event.position.x)
				marker_drag = -1
				workbench._move_marker(index, drop_time, _marker_drag_view)
				_marker_drag_view = {}
				queue_redraw()
				accept_event()
				return
			if not event.pressed and _key_range_start >= 0.0:
				workbench._select_key_range(_key_range_start, time_at(event.position.x), event.is_command_or_control_pressed())
				_key_range_start = -1.0
				queue_redraw()
				accept_event()
				return
			if event.pressed:
				grab_focus()
				var head_y: float = event.position.y - _scroll_y()
				if event.position.x >= LABELS and head_y >= MARKER_TOP and head_y < MARKER_BOTTOM and _start_marker_drag(event.position.x, event.double_click):
					accept_event()
					return
				if head_y < HEADER:
					dragging = event.position.x >= LABELS
					if dragging:
						workbench.seek_display(_cursor_time(event, true))
					accept_event()
					return
				var hit := _band_hit(event.position)
				if workbench._display == 0 and hit == BandHit.OUTSIDE and event.position.x >= LABELS and not event.shift_pressed:
					var cursor_row := _row_data(event.position)
					if not cursor_row.is_empty():
						_focus_layer(int(cursor_row.layer))
				var edge := hit in [BandHit.LEFT_EDGE, BandHit.RIGHT_EDGE]
				if hit != BandHit.OUTSIDE and not event.is_command_or_control_pressed() and (edge or not event.shift_pressed):
					_double_band_press = event.double_click
					_start_band_drag(event.position, hit)
					accept_event()
					return
				if workbench._display == 0 and event.shift_pressed and event.position.x >= LABELS and event.position.y >= HEADER:
					_key_range_start = time_at(event.position.x)
					_key_range_end = _key_range_start
					queue_redraw()
					accept_event()
					return
				var i := floori((event.position.y - HEADER) / row_height)
				if workbench._display == 1:
					var props: Array = workbench._current_channels()
					if i >= 0 and i < props.size():
						if workbench._pick_timeline_key(props[i], time_at(event.position.x), event.position.x >= LABELS,
								event.is_command_or_control_pressed()):
							dragging = true
							accept_event()
							return
				else:
					var row := _row_data(event.position)
					if not row.is_empty() and event.position.x < LABELS and int(row.track) >= 0:
						workbench.select_track(row.track)
				dragging = event.position.x >= LABELS
			if dragging:
				workbench.seek_display(_cursor_time(event, event.pressed))
			if not event.pressed:
				dragging = false
			accept_event()
		elif event is InputEventMouseMotion and not _band_id.is_empty():
			var point: Vector2 = _edge_scroll.motion(self, event.position) if _band_action == BandHit.BODY and _band_drag_started(event.position) else event.position
			_update_band_guide(point, event.shift_pressed, event.alt_pressed)
			if _band_action == BandHit.BODY and _band_moved and not _band_id.is_empty():
				_edge_scroll.pan_after_motion(self, point.x)
			accept_event()
		elif event is InputEventMouseMotion and _key_range_start >= 0.0:
			_key_range_end = time_at(event.position.x)
			queue_redraw()
			accept_event()
		elif event is InputEventMouseMotion and marker_drag >= 0:
			_marker_preview = _marker_drag_time(event.position.x)
			if workbench._markers()[marker_drag].get("kind") == Clock.KIND_STOP:
				workbench.seek(_marker_preview)
			queue_redraw()
			accept_event()
		elif event is InputEventMouseMotion and dragging:
			workbench.seek_display(_cursor_time(event, false))
			accept_event()


	# 左端の操作と段の移動を、帯の時間方向のドラッグより先に扱う。
	func _layer_input(event: InputEvent) -> bool:
		if not event is InputEventMouseButton:
			return false
		if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
			return false
		var row := _row_data(event.position)
		if row.is_empty():
			return false
		if event.position.x >= LABELS:
			return false
		grab_focus()
		_order_source = int(row.layer)
		_order_target = _order_source
		_order_moved = false
		_order_alt = event.alt_pressed
		_order_layers = rows
		_order_drag = true
		queue_redraw()
		return true


	# 見出しを押したままの操作は、選択中の帯ではなく押し始めた段に送る。
	func _layer_heading_key(key: Key) -> void:
		var layer := _order_source
		_clear_layer_drag()
		_heading_key_used = true
		if key == KEY_DELETE:
			workbench._layer_menu_action(5, layer)
			return
		if workbench._layer_is_locked(layer):
			return
		_heading_key_used = false
		workbench._rename_layer(layer)


	# 押し始めの段番号を使い、展開行の高さが移動しても行先を安定させる。
	func _update_layer_drag(point: Vector2) -> void:
		var slot := clampi(_row_at(_visible_target(point)), 0, _order_layers.size() - 1)
		var target := int(_order_layers.at(slot).layer)
		if target == _order_target:
			return
		_order_moved = true
		_order_target = target
		if target != _order_source:
			var plan: Dictionary = workbench._layer_reorder_plan(_order_source, target)
			if plan.is_empty() or not workbench._clip_edit_problem(plan.changes, []).is_empty():
				_order_target = _order_source
		sync_rows()
		refresh_height()


	# 仮の並びだけを戻す。移動確定はボタンを離したときに一度だけ行う。
	func _clear_layer_drag() -> void:
		_order_drag = false
		_order_target = -1
		_order_layers = null
		sync_rows()
		refresh_height()


	func _finish_layer_drag(point: Vector2) -> void:
		_update_layer_drag(point)
		var target := _order_target
		_clear_layer_drag()
		if _order_moved:
			if target != _order_source:
				workbench._move_layer(_order_source, target)
		elif point.y >= _scroll_y() + HEADER and point.x >= 0 and point.x < LABELS and _row_at(point) >= 0 and _row_at(point) < rows.size():
			workbench._toggle_layer_preview(_order_source, _order_alt)


	func _marker_at(x: float) -> int:
		var markers: Array = workbench._markers()
		var found := -1
		var distance := MARKER_HIT
		for i in markers.size():
			var gap := absf(pixel(float(markers[i].time)) - x)
			if gap > distance:
				continue
			if gap < distance or found < 0 or i == workbench._marker_index:
				distance = gap
				found = i
		return found


	func _start_marker_drag(x: float, double_click := false) -> bool:
		var index := _marker_at(x)
		if index < 0:
			return false
		_clear_marker_stop_notice()
		if double_click:
			preload("cutscene_mark_dialog.gd").open(workbench, 0.0, index)
			return true
		if workbench._markers()[index].get("locked", false):
			return true
		marker_drag = index
		_marker_drag_x = x
		_marker_drag_start = float(workbench._markers()[marker_drag].time)
		_marker_drag_view = workbench._edit_view()
		dragging = false
		_marker_preview = _marker_drag_start
		workbench.pause()
		workbench._marker_index = index
		workbench._refresh_markers()
		if workbench._markers()[index].get("kind") == Clock.KIND_STOP:
			workbench.seek(_marker_drag_start)
		queue_redraw()
		return true


	# 目印のドラッグを取り消す。台本と履歴には触れず、つかむ前の再生位置へ戻す。
	func _cancel_marker_drag_by_escape() -> void:
		var view := _marker_drag_view
		marker_drag = -1
		_marker_drag_view = {}
		if view.has("time"):
			workbench.seek(float(view.time))
		queue_redraw()


	func cancel_marker_drag() -> void:
		_clear_marker_stop_notice()
		tempo.dragging = -1
		_box_from = Vector2.INF
		if not _band_id.is_empty():
			queue_redraw()
		_band_id = ""
		_edge_preview.clear()
		_edge_scroll.finish(self)
		marker_drag = -1
		_marker_drag_view = {}
		_key_range_start = -1.0


	func _marker_drag_time(x: float) -> float:
		if absf(x - _marker_drag_x) < 0.01:
			return _marker_drag_start
		var target := pixel(_marker_drag_start) + x - _marker_drag_x
		if workbench._markers()[marker_drag].get("kind") == Clock.KIND_MEMO:
			return ruler_time(target)
		return time_at(target)

	# 今の目盛りを保ち、右端を越える帯は段ごとの時間範囲を添える。
	func _draw_group_guides(font: Font, visible_end: float) -> void:
		var slots := {}
		var visible := _visible_rows(rows.size())
		for slot in range(visible.x, visible.y):
			slots[rows.at(slot).layer] = slot
		var beyond := {}
		for track: Dictionary in workbench.shot.tracks:
			var layer: int = _group_plan.layers.get(track.id, -1)
			if not slots.has(layer):
				continue
			var slot: int = slots[layer]
			var first := float(track.start) + float(_group_plan.shift)
			var last := float(track.end) + float(_group_plan.shift)
			if last > visible_end + 0.000001:
				if not beyond.has(slot):
					beyond[slot] = [first, last]
				else:
					beyond[slot][0] = minf(beyond[slot][0], first)
					beyond[slot][1] = maxf(beyond[slot][1], last)
		for slot: int in beyond:
			var note := "%s ～ %s ▶" % [_seconds_text(beyond[slot][0]), _seconds_text(beyond[slot][1])]
			var width := minf(_timeline_width(), font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0)
			var pos := Vector2(LABELS + _timeline_width() - width, HEADER + slot * row_height + BAND_TOP)
			draw_rect(Rect2(pos, Vector2(width, band_height)), Color("#fee095"))
			draw_string(font, pos + Vector2(5, 14), note, HORIZONTAL_ALIGNMENT_LEFT, width - 6, 13, Color("#19212b"))


	# 実機の時分秒と百分の一秒。先頭からの時刻で目盛の位相を保つ。
	func _ruler_label(at: float) -> String:
		return str(roundi(at * FPS) + 1) if ruler_frames else _stamp(at)


	static func _stamp(at: float) -> String:
		var ticks := floori(at * 100.0 + 0.00001)
		return "%02d:%02d:%02d.%02d" % [floori(ticks / 360000.0), floori(ticks / 6000.0) % 60, floori(ticks / 100.0) % 60, ticks % 100]


	# 小目盛りは整数コマの約数で区切る。拡大時は毎コマ描く。
	func _subdivisions(major: float, pixels: float) -> int:
		var frames := maxi(1, roundi(major * FPS))
		for n in range(mini(frames, 10), 1, -1):
			if frames % n == 0 and major * pixels >= 6 * n:
				return n
		return 1


	# 実機の見出しは外周1px、内側1pxは枠と地色の中間色。
	func _draw_header_box(box: Rect2, fill: Color) -> void:
		var edge := Color("909090")
		draw_rect(box, edge)
		draw_rect(box.grow(-1), fill.lerp(edge, 0.5))
		draw_rect(box.grow(-2), fill)
		# 内側の角だけ、上下と左右の半透明の縁が重なる。
		var corner := fill.lerp(edge,0.75)
		for x in [box.position.x+1,box.end.x-2]:
			for y in [box.position.y+1,box.end.y-2]:
				draw_rect(Rect2(x,y,1,1),corner)


	# ラベル間隔は読み取れる幅を確保し、小目盛は1コマ未満にしない。
	func _draw_clock(font: Font, last: float) -> void:
		draw_rect(Rect2(0, 0, size.x, HEADER), Color("202020"))
		draw_rect(Rect2(0, HEADER - 1, size.x, 1), Color("909090"))
		if workbench._display == 0:
			frame_range.draw(self)
		_draw_divisions(font, last)
		# 左端の見切れは固定の見出しで覆う。右端はTimelineのclip_contentsで切る。
		draw_rect(Rect2(0, 0, LABELS, HEADER - 1), Color("202020"))
		_draw_header_box(Rect2(0, 2, LABELS - 3, HEADER - 7), Color("606060"))
		draw_string(font, Vector2(-1, 20), workbench._scene_title(), HORIZONTAL_ALIGNMENT_CENTER, LABELS - 2, 13)


	func _draw_divisions(font: Font, last: float) -> void:
		var pixels := _timeline_width() / _visible_duration()
		var step := RulerScale.interval(pixels, FPS)
		if step <= 0:
			return
		var major := step * maxi(1, ceili(92.0 / (step * pixels)))
		if _scale_level >= 0:
			# 実機では10小目盛りを一組とし、拡大時は1コマまで刻む。
			major = maxi(1, floori(10.0 / _fixed_scale() + 0.00001)) * 10.0 / FPS
		var divisions := 10 if _scale_level >= 0 else _subdivisions(major, pixels)
		# 代替書体でも時刻の末尾を切らず、幅が足りない時だけ表示の間隔を広げる。
		var label_width := font.get_string_size(_ruler_label(last), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var stride := maxi(1, ceili((label_width + 4.0) / (major * pixels)))
		# 直前のラベルの末尾と、再生位置用の右余白に入るラベルの先頭も見せる。
		var first := floori(_view_start / major)
		var stop := floori(ruler_time(size.x) / major) + 1
		for i in range(first - posmod(first, stride), stop, stride):
			var at := i * major
			draw_string(font, Vector2(roundf(pixel(at)), 14), _ruler_label(at), HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		for i in range(first, stop):
			var at := i * major
			for j in divisions:
				var tick := pixel(at + major * j / float(divisions))
				if tick >= LABELS and tick < size.x:
					# 実機の目盛りは主16px、小8px。上端1pxだけ半透明。
					var height := 16 if j == 0 else 8
					var top := HEADER - 1 - height
					draw_rect(Rect2(roundf(tick), top, 1, 1), Color("90909080"))
					draw_rect(Rect2(roundf(tick), top + 1, 1, height - 1), Color("909090"))


	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#909090"))
		if workbench.shot.is_empty():
			return
		var font := preload("cutscene_ui_font.gd").regular()
		var last := _view_start + _visible_duration()
		if workbench._display == 1:
			var track: Dictionary = workbench._current()
			if not track.is_empty():
				_draw_channels(font, track)
		else:
			var end_y := HEADER + rows.size() * row_height
			if end_y < size.y:
				draw_rect(Rect2(0, end_y, size.x, size.y - end_y), Color("#303030"))
			_draw_bands(preload("cutscene_ui_font.gd").layer_object())
		if _box_from != Vector2.INF and _box_from.distance_to(_box_to) >= 4.0:
			var box := _band_box()
			if _box_range:
				draw_rect(Rect2(box.position.x, HEADER, box.size.x, size.y - HEADER), Color(0.91, 0.67, 0.28, 0.22))
			else:
				draw_rect(box, Color("#7fe0ff35"))
				draw_rect(box, Color("#7fe0ff"), false, 1.0)
		if _key_range_start >= 0.0:
			var left := maxf(LABELS, pixel(minf(_key_range_start, _key_range_end)))
			var right := pixel(maxf(_key_range_start, _key_range_end))
			draw_rect(Rect2(left, HEADER, maxf(1, right - left), size.y - HEADER), Color(0.91, 0.67, 0.28, 0.22))
		var band_row := _band_row
		if band_row >= 0 and _group_plan.has("layers"):
			_draw_group_guides(font, last)
		# 帯の上から目盛りを描き、縦スクロールしても目印と時刻を上端に保つ。
		draw_set_transform(Vector2(0, _scroll_y()))
		_draw_clock(preload("cutscene_ui_font.gd").time_gauge(), last)
		if workbench._display == 0:
			tempo.draw(self, last)
		_draw_markers(font)
		_draw_frame_cursor()
		if band_row >= 0 and not _band_snap.is_empty():
			_draw_marker_snap(font)
		if show_edge_time and band_row >= 0 and _band_action != BandHit.BODY and _band_moved:
			_draw_edge_time(font)
		if show_edge_time:
			_points.draw_time(self, font)
		_draw_marker_stop_notice(font)
		if workbench._display == 0:
			var divider := roundf(LABELS) - 4.0
			draw_line(Vector2(divider, 5.0), Vector2(divider, HEADER - 5.0), Color("747474"))
			draw_line(Vector2(divider + 2.0, 5.0), Vector2(divider + 2.0, HEADER - 5.0), Color("acacac"))

		draw_set_transform(Vector2.ZERO)


	# その目印を離した場所に理由だけを残す。前の案内の期限で次の案内を消さない。
	func _show_marker_stop_notice(at: float, detail: String = "") -> void:
		_marker_stop_notice_at = at
		_marker_stop_notice_detail = detail
		_marker_stop_notice_serial += 1
		get_tree().create_timer(2.5).timeout.connect(_expire_marker_stop_notice.bind(_marker_stop_notice_serial))
		queue_redraw()


	# 同じ案内の期限だけを有効にする。
	func _expire_marker_stop_notice(serial: int) -> void:
		if serial == _marker_stop_notice_serial:
			_clear_marker_stop_notice()


	# 案内を消しても、時計・選択・元の入力状態には触れない。
	func _clear_marker_stop_notice() -> void:
		if _marker_stop_notice_at < 0.0:
			return
		_marker_stop_notice_at = -1.0
		_marker_stop_notice_detail = ""
		_marker_stop_notice_serial += 1
		queue_redraw()


	# 狭い枠で長文を切って理由を隠さず、短いが意味の残る案内に切り替える。
	func _marker_stop_notice_text(font: Font) -> String:
		if _marker_stop_notice_at < 0.0:
			return ""
		for note: String in [_marker_stop_notice_detail, TEXT_DUPLICATE_STOP, "クリック待ちが重複"]:
			if not note.is_empty() and font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0 <= size.x - LABELS:
				return note
		return ""


	# 目印帯からはみ出さない枠を、既存の吸着案内と同じ寸法で置く。
	func _marker_stop_notice_bounds(font: Font) -> Rect2:
		var note := _marker_stop_notice_text(font)
		if note.is_empty():
			return Rect2()
		var width := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
		var left := clampf(pixel(_marker_stop_notice_at) + 4.0, LABELS, size.x - width)
		return Rect2(left, MARKER_TOP, width, HEADER - MARKER_TOP)


	# 描画だけにし、ポップアップや入力を受ける部品を作らない。
	func _draw_marker_stop_notice(font: Font) -> void:
		var bounds := _marker_stop_notice_bounds(font)
		if not bounds.has_area():
			return
		draw_rect(bounds, Color("#132333"))
		draw_string(font, Vector2(bounds.position.x + 6.0, HEADER - 6.0), _marker_stop_notice_text(font),
			HORIZONTAL_ALIGNMENT_LEFT, bounds.size.x - 10.0, 13, Color("#7fe0ff"))


	func _draw_edge_time(font: Font) -> void:
		var at := _band_guide[0 if _band_action == BandHit.LEFT_EDGE else 1]
		var length := _band_guide[1] - _band_guide[0]
		var note := "%s (%s)" % [_stamp(at), _stamp(length).trim_prefix("00:")]
		var width := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12
		var x := clampf(_band_point.x + 12, LABELS, maxf(LABELS, size.x - width))
		var y := _band_point.y - _scroll_y() + 16
		# 連動する行の境界を隠さないよう、空いている側に時刻を出す。
		var bottom := get_parent_control().size.y
		var above := _band_point.y - _scroll_y() - 38
		for index: int in _edge_guides:
			if index >= _band_slots.size():
				continue
			var top := HEADER + _band_slots[index] * row_height - _scroll_y()
			if top < bottom and top + row_height > HEADER:
				y = maxf(y, top + row_height)
				above = minf(above, top - 22)
		if y + 22 > bottom:
			y = maxf(HEADER, above)
		draw_rect(Rect2(x, y, width, 22), Color("fafafa"))
		draw_string(font, Vector2(x + 6, y + 16), note, HORIZONTAL_ALIGNMENT_LEFT, width - 10, 13, Color("202020"))


	func _draw_marker_snap(font: Font) -> void:
		var x := pixel(_band_snap.time)
		if x < LABELS or x > size.x:
			return
		var ink := Color("#7fe0ff")
		draw_line(Vector2(x, MARKER_TOP), Vector2(x, size.y), ink, 2.0)
		if _band_snap.get("object", false):
			return
		var note := MarkerSnap.label(_band_snap)
		var width := minf(_timeline_width(), font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0)
		var left := clampf(x + 4.0, LABELS, size.x - width)
		draw_rect(Rect2(left, MARKER_TOP, width, HEADER - MARKER_TOP), Color("#132333"))
		draw_string(font, Vector2(left + 6.0, HEADER - 6.0), note, HORIZONTAL_ALIGNMENT_LEFT, width - 12.0, 13, ink)


	# 目盛りの下に目印を置き、帯と波形の上へ細い目安線を通す。
	func _draw_markers(font: Font) -> void:
		var markers: Array = workbench._markers()
		var selected: int = workbench._marker_index
		for i in markers.size():
			if i != selected:
				_draw_marker(font, markers[i], Color("#7cb7cb"), float(markers[i].time))
		if selected >= 0 and selected < markers.size():
			var marker: Dictionary = markers[selected]
			var at: float = _marker_preview if selected == marker_drag else float(marker.time)
			_draw_marker(font, marker, Color("#fee095"), at)


	# 同じ位置に複数あるときも、選んだ目印を手前に描く。
	func _draw_marker(font: Font, marker: Dictionary, ink: Color, at: float) -> void:
		var x := pixel(at)
		if x < LABELS or x > size.x:
			return
		if marker.get("kind") == Clock.KIND_STOP:
			ink = ink.lerp(Color("#f29e78"), 0.75)
			draw_dashed_line(Vector2(x, HEADER), Vector2(x, size.y), Color(ink, 0.54), 1.0, 4.0)
			var center := Vector2(x, MARKER_TOP + 8)
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-6, 0), center + Vector2(0, -6),
				center + Vector2(6, 0), center + Vector2(0, 6)]), ink)
		else:
			ink = Color("#68c868")
			draw_line(Vector2(x, HEADER), Vector2(x, size.y), Color(ink, 0.24))
			draw_colored_polygon(PackedVector2Array([
				Vector2(x - 5, MARKER_TOP + 3), Vector2(x + 5, MARKER_TOP + 3),
				Vector2(x, MARKER_TOP + 12)]), ink)
		if marker.get("no_memo", false):
			return
		var left := x + 8.0 if x < size.x - 100.0 else maxf(LABELS, x - 96.0)
		draw_string(font, Vector2(left, HEADER - 5), String(marker.name), HORIZONTAL_ALIGNMENT_LEFT,
			minf(90.0, size.x - left), 13, ink)

	# 帯全体を基準に補間し、拡大で一部だけが見えても同じコマに同じ色を使う。
	func _fill_band(band: Rect2, ink: Color, opacity := 1.0, until := INF) -> void:
		var left := maxf(LABELS, band.position.x)
		var right := minf(minf(size.x, band.end.x), until)
		if right <= left:
			return
		var end := ink
		match ink:
			VIDEO: end = Color("2030c0")
			AUDIO: end = Color("b83020")
			CONTROL: end = Color("2090a0")
			FILTER: end = Color("209020")
			AUDIO_FILTER: end = Color("989020")
		var first := Color(ink.lerp(end, (left - band.position.x) / band.size.x), opacity)
		var last := Color(ink.lerp(end, (right - band.position.x) / band.size.x), opacity)
		draw_polygon(PackedVector2Array([Vector2(left, band.position.y), Vector2(right, band.position.y),
			Vector2(right, band.end.y), Vector2(left, band.end.y)]), PackedColorArray([first, last, last, first]))


	# シーンは上を映像色、下を音声色にする。標準の26pxでは中央から7pxで移行。
	func _scene_audio_color(band: Rect2) -> void:
		var left := maxf(LABELS, band.position.x)
		var right := minf(size.x, band.end.x)
		if right <= left:
			return
		var middle := band.position.y + band.size.y * 0.5
		# 帯の下端を含む最後の1/4を音声色に寄せる。半画素上の境界で赤が1行増えるのを防ぐ。
		var bottom := band.position.y + band.size.y * 0.75 + 0.25
		var ink := Color("b83020")
		var clear := Color(ink, 0.0)
		draw_polygon(PackedVector2Array([Vector2(left, middle), Vector2(right, middle),
			Vector2(right, bottom), Vector2(left, bottom)]), PackedColorArray([clear, clear, ink, ink]))
		draw_rect(Rect2(left, bottom, right - left, band.end.y - bottom), ink)


	# 効果帯は一覧ではフィルタ。レイヤー上の配色だけ制御帯と同じ。
	func object_category(kind: String) -> int:
		if kind in Cuts.FilterObjects.EFFECT_KINDS:
			return 1
		if kind in ControlRanges.KINDS or kind in ["camera", Cuts.CAMERA_SHAKE, Cuts.FilterObjects.TRANSITION]:
			return 2
		if kind in [Cuts.FilterObjects.IMAGE, Cuts.FilterObjects.AUDIO, "effect", Cuts.REGION_GRAYSCALE, Cuts.REGION_GLOW, Cuts.REGION_DISTORTION]:
			return 1
		return 0


	# 制御・フィルタ以外のメディアは映像と音声を色で分ける。
	func _band_color(kind: String) -> Color:
		if kind in Cuts.FilterObjects.EFFECT_KINDS:
			return CONTROL
		match object_category(kind):
			2: return CONTROL
			1: return AUDIO_FILTER if kind == Cuts.FilterObjects.AUDIO else FILTER
		return AUDIO if kind == "audio" else VIDEO


	# 選択とは別に、ポインターが乗っている帯だけに白い枠を重ねる。
	func _hover_at(point: Vector2) -> int:
		if point == Vector2.INF or point.x < LABELS or point.x >= size.x or workbench._display != 0:
			return -1
		var row := _row_data(point)
		if row.is_empty():
			return -1
		var top := HEADER + _row_at(point) * row_height
		# 縮小時の最小幅が重なる場合、後から描いた手前の帯を優先する。
		for slot in range(row.members.size() - 1, -1, -1):
			var i: int = row.members[slot]
			if _band_rect(workbench.shot.tracks[i], top).has_point(point):
				return i
		return -1


	# 段名に乗ったときだけ、帯の背後まで同じ段を明るくする。
	func _heading_at(point: Vector2) -> int:
		if point.x < 0 or point.x >= LABELS or workbench._display != 0:
			return -1
		return int(_row_data(point).get("layer", -1))


	# 帯のない段どうしを移動したときも背景を更新する。
	func _hover_changed(point: Vector2) -> void:
		_hover_point = point - Vector2(0, _scroll_y())
		if _hover_at(point) != _hover_index or _heading_at(point) != _hover_heading:
			queue_redraw()


	# 目盛りは固定、行は縦スクロールする。各行の末尾1pxは罫線を残す。
	func _draw_frame_cursor() -> void:
		var x := pixel(workbench.time)
		if workbench._display != 0:
			if x >= LABELS and x <= size.x:
				draw_line(Vector2(x, 0), Vector2(x, size.y), Color("#ad5252"), 1.0)
			return
		var width := 1.0
		if frame_cursor_wide:
			var frame := frame_range._frame(self, workbench.time)
			x = roundf(pixel(frame / FPS))
			width = maxf(1.0, roundf(pixel((frame + 1) / FPS)) - x)
		else:
			x = roundf(x)
		var thin := width == 1.0
		var ink := Color("#c83030e0") if thin else Color("#c8303080")
		width = minf(size.x, x + width) - maxf(LABELS, x)
		if width <= 0:
			return
		x = maxf(LABELS, x)
		# 1pxの再生線は罫線を覆わず、各区間の最初の画素が半分の濃さ。
		var tip := Color(ink,ink.a*0.5)
		if thin:
			draw_rect(Rect2(x,0,width,1),tip)
			draw_rect(Rect2(x,1,width,HEADER-2),ink)
		else:
			draw_rect(Rect2(x,0,width,HEADER),ink)
		var visible := _visible_rows(rows.size())
		var offset := _scroll_y()
		for slot in range(visible.x, visible.y):
			var top := HEADER + slot * row_height - offset
			var start := maxf(HEADER, top)
			var end := top + row_height - 1
			if thin and start == top and end > start:
				draw_rect(Rect2(x,start,width,1),tip)
				start += 1
			if end > start:
				draw_rect(Rect2(x, start, width, end - start), ink)


	# 中間点や端を動かしている間、帯と下段の対象範囲に同じ仮の位置を使う。
	func _display_band(i: int, track: Dictionary) -> Dictionary:
		if not _band_id.is_empty() and _edge_preview.has(i):
			track = _edge_preview[i]
		return _points.shown(track)


	# Ctrlで選んだ帯と設定対象の破線は別々に表示する。
	func _selection_color(kind: String) -> Color:
		if kind in Cuts.FilterObjects.EFFECT_KINDS:
			return Color("50c0d0")
		match object_category(kind):
			2: return Color("50c0d0")
			1: return Color("c8c050") if kind == Cuts.FilterObjects.AUDIO else Color("50c050")
		return Color("e06050") if kind == "audio" else Color("5868ff")


	# 伸縮中はつかんだ側だけ強調する。両脇の半透明部分は段名・隣の段に出さない。
	func _draw_trim_handle(band: Rect2) -> void:
		var x := roundf(band.position.x) if _band_action == BandHit.LEFT_EDGE else roundf(band.end.x) - 1
		if x < LABELS or x >= size.x:
			return
		var left := maxf(LABELS, x - 1)
		draw_rect(Rect2(left, band.position.y, minf(size.x, x + 2) - left, band.size.y), Color("e0e0e080"))
		draw_rect(Rect2(x, band.position.y + 1, 1, band.size.y - 1), Color("e0e0e0"))


	# 変更する帯だけを浅く複製し、描画用の段別索引を組み立てる。元の台本と当たり判定は維持。
	func _move_rows(tracks: Array, slots: Array[int], targets: Dictionary, shift: float) -> Dictionary:
		var by_slot := {}
		for i in tracks.size():
			var track: Dictionary = tracks[i]
			if targets.has(track.id):
				if _edge_preview.has(i):
					track = _edge_preview[i]
				else:
					track = track.duplicate()
					track.layer = targets[track.id]
					track.start += shift
					track.end += shift
					KeyTools.shift_source_origins(track, shift)
				tracks[i] = track
				slots[i] = layer_slot(targets[track.id])
			if not by_slot.has(slots[i]):
				by_slot[slots[i]] = []
			by_slot[slots[i]].append(i)
		return by_slot


	func _draw_bands(font: Font) -> void:
		var pointer := _hover_point + Vector2(0, _scroll_y())
		_hover_index = _hover_at(pointer)
		_hover_heading = _heading_at(pointer)
		var highlighted := _order_target if _order_drag else _hover_heading
		var shown_end := _bands_end
		var tracks: Array = workbench.shot.tracks
		var visible := _visible_rows(rows.size())
		var targets := {}
		var shift := _band_shift
		if not _band_id.is_empty() and _band_moved and _group_plan.has("layers"):
			targets = _group_plan.layers
			shift = _group_plan.shift
		elif not _band_id.is_empty() and not _held_group.is_empty() and (not _band_moved or not _edge_guides.is_empty()):
			targets = _held_group
			shift = 0.0
		elif not _band_id.is_empty() and _group_ids.is_empty():
			# 矢印で最下段を越えてもスクロール位置は変えず、元の段で横位置を示す。
			if layer_slot(_band_layer) < 0 and _band_row >= 0:
				targets[_band_id] = Layers.of(workbench.shot, workbench.shot.tracks[_band_row])
			else:
				targets[_band_id] = _band_layer
		var moving := not targets.is_empty()
		# 移動中はつかんだ元の段を選択色に保つ。帯だけが別の段へ移る。
		var pressed_row := _band_row if moving else -1
		var slots := _band_slots
		var by_slot := {}
		if moving:
			tracks = tracks.duplicate()
			slots = slots.duplicate()
			by_slot = _move_rows(tracks, slots, targets, shift)
			var last_end := 0.0
			for track: Dictionary in tracks:
				last_end = maxf(last_end, track.end)
			shown_end = ceili(last_end * FPS - 0.000001) / float(FPS)
			_hover_index = -1
		var boundary := roundf(pixel(shown_end))
		var draw_end := shown_end > 0.0 and boundary >= LABELS and boundary < size.x
		var spans: Array[Rect2] = []
		if show_control_ranges:
			spans = ControlRanges.collect(self, tracks, visible, slots)
		for slot in range(visible.x, visible.y):
			var item := rows.at(slot)
			var top: float = HEADER + slot * row_height
			var members: Array = by_slot.get(slot, []) if moving else item.members
			var active: bool = item.layer == workbench._layer_cursor if workbench._layer_cursor > 0 else workbench.selected in members
			if pressed_row >= 0:
				active = slot == _band_slots[pressed_row]
			var hovered: bool = item.layer == highlighted
			var shade := Color("#3c4054") if active else Color("#404040")
			if hovered:
				shade = Color("585858")
			var source: int = workbench._reordered_layer(item.layer, _order_target, _order_source) if _order_drag else item.layer
			var hidden: bool = not members.is_empty() or workbench._empty_hidden.has(source)
			draw_rect(Rect2(0, top, size.x, row_height - 1), shade)
			if not active and not hovered and boundary < size.x:
				var dark := maxf(LABELS, boundary)
				draw_rect(Rect2(dark, top, size.x - dark, row_height - 1), Color("#343434"))
			ControlRanges.draw_row(self, spans, slot, top)
			if Layers.reserved(workbench.shot, source):
				for x in range(LABELS, int(size.x) - 6, 8):
					draw_line(Vector2(x, top + row_height - 1), Vector2(x + 6, top), Color("#a7a0b285"))
			# 実機の末尾線は段ごとに描き直し、横罫線をまたがない。最短2pxの帯は線の上に描く。
			if draw_end:
				draw_rect(Rect2(boundary, top, 1, 1), Color("60606060"))
				draw_rect(Rect2(boundary, top + 1, 1, row_height - 2), Color("606060c0"))
			var hover_band := Rect2()
			var outlines: Array[Rect2] = []
			for i: int in members:
				var track: Dictionary = tracks[i]
				var selected: bool = i == workbench.selected
				var marked: bool = targets.has(track.id) if moving else workbench._ctrl_bands and workbench._band_selection.has(track.id)
				var ink := _selection_color(track.kind) if marked else _band_color(track.kind)
				var state: String = workbench._preview_state(track)
				if state.is_empty() or state == "単独":
					hidden = false
				if not state.is_empty():
					ink = Color("#ffd283") if state == "単独" else Color("#77838a")
				track = _display_band(i, track)
				var band := _band_rect(track, top)
				if band.end.x > LABELS and band.position.x < size.x:
					if track.kind == "audio":
						_draw_audio_band(font, track, band, ink)
					else:
						_fill_band(band, ink)
						if track.kind == Cuts.COMPOSITION and ink == VIDEO:
							_scene_audio_color(band)
					var shown := band.intersection(Rect2(LABELS, top, size.x - LABELS, row_height))
					if shown.has_area():
						_draw_band_name(font, track, band, shown)
					if i == _hover_index:
						hover_band = band
					if not moving and (selected or (not workbench._ctrl_bands and workbench._band_selection.has(track.id))):
						outlines.append(band)
					if track.has("midpoints"):
						_points.draw(self, track, top)
				if track.get("locked", false):
					var visible_band := band.intersection(Rect2(LABELS, top, size.x - LABELS, row_height))
					for x in range(floori(visible_band.position.x), floori(visible_band.end.x) - 6, 8):
						draw_line(Vector2(x, band.end.y), Vector2(x + 6, band.position.y), Color("#a7a0b285"))
				# 選んだ帯にキーの位置の点は描かない。AviUtl2 の帯に出るのは中間点の印だけで、点が中間点に見えて紛らわしい。
			# 隣の帯が外縁を覆わないように段内の帯を先に描く。
			if hover_band.has_area():
				_outline.draw_hover(self, hover_band, int(LABELS))
			for outline in outlines:
				_outline.draw(self, outline, int(LABELS))
			# 両側の帯を先に描き、境界の半透明部分が隣の帯に隠れないようにする。
			if moving and active and _band_action != BandHit.BODY:
				_draw_trim_handle(_band_rect(tracks[pressed_row], top))
			# 段名を左に寄せ、表示・鍵などは段名の右クリックにまとめる。
			var face := shade if active or hovered else Color("4a4a4a")
			_draw_header_box(Rect2(0, top - 1, LABELS, row_height + 1), face)
			var label_color := Color.WHITE.lerp(face, 2.0 / 3.0) if hidden else Color.WHITE
			var label := _layer_label(int(item.layer))
			var font_size := 16
			while font_size > 10 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > LABELS - 10:
				font_size -= 1
			draw_string(font, Vector2(4, top + floorf(row_height * 0.5) + roundf(font_size / 3.0)), label, 0, LABELS - 10, font_size, label_color)
		# 選んだキーの点も帯の上には描かない（キーは「項目のキー」の表示で見る）。

	# 段見出しは帯の後で描く。追従しない名前の左側は見出しで隠れる。
	func _draw_band_name(font: Font, track: Dictionary, band: Rect2, shown: Rect2) -> void:
		var label_x := shown.position.x if follow_band_name else band.position.x
		var caption := ""
		var wave := _audio_waveform(track) if track.kind == "audio" and show_waveform else null
		var visible_wav := not _visible_wav_tile(track).is_empty() if wave != null else false
		if wave == null or not hide_waveform_name or (not visible_wav and not _wave_lines.has(track.id)):
			caption = "%s%s%s" % [
				"↻ " if track.get("loop", false) else "",
				"∞ " if workbench._wait_clock_owner(track).get("run_during_wait", false) else "",
				workbench._band_caption(track)]
		if wave != null and not visible_wav and not wave.message.is_empty():
			if caption.is_empty():
				label_x = shown.position.x
			else:
				caption += "  ·  "
			caption += wave.message
		if not caption.is_empty():
			# 段の上の余白を含めず、帯の中心から文字のベースラインを決める。
			var origin := Vector2(label_x + 4, floorf(band.get_center().y) + 6)
			_band_text.draw(self, font, caption, origin, shown)


	# 濃い帯は音声が届く範囲。素材が先に終わった場合は残りを薄くする。
	func _draw_audio_band(font: Font, track: Dictionary, band: Rect2, ink: Color) -> void:
		if not show_waveform or track.has("clear_audio_buffer"):
			_fill_band(band, ink)
			return
		_fill_band(band, ink, 0.20)
		var wave := _audio_waveform(track)
		if wave == null:
			_wave_lines.erase(track.id)
			return
		var source_time := float(track.get("source_in", 0.0))
		var tile := _visible_wav_tile(track)
		if not tile.is_empty():
			_draw_wav_tile(track, band, ink, tile)
			return
		var visible_time := minf(maxf(wave.seconds - source_time, 0.0), float(track.end) - float(track.start))
		var analyzed_time := minf(visible_time, maxf(wave.analyzed - source_time, 0.0))
		var right := pixel(float(track.start) + analyzed_time)
		var audio_rect := Rect2(band.position, Vector2(right - band.position.x, band.size.y))
		if audio_rect.size.x < 1.0:
			_wave_lines.erase(track.id)
			return
		_fill_band(band, ink, 1.0, right)
		var middle := _wave_baseline(audio_rect)
		draw_line(Vector2(audio_rect.position.x, middle), Vector2(right, middle), Color("e0e0e038"))
		var fraction := analyzed_time / wave.seconds
		var source_fraction := source_time / wave.seconds
		var saved: Dictionary = _wave_lines.get(track.id, {})
		if saved.get("rect") != audio_rect or saved.get("fraction") != fraction or saved.get("source_fraction") != source_fraction \
				or saved.get("absolute") != absolute_waveform:
			saved = {"absolute": absolute_waveform, "rect": audio_rect, "fraction": fraction, "source_fraction": source_fraction,
				"lines": _audio_lines(wave.peaks, audio_rect, fraction, source_fraction)}
			_wave_lines[track.id] = saved
		if not saved.lines.is_empty():
			# 拡大しても隣り合う解析区間の間に無音のような隙間を作らない。
			var width := audio_rect.size.x / _wave_columns(audio_rect, wave.peaks.size() * fraction)
			draw_multiline(saved.lines, Color("f0f0f080"), width)


	# 既存と同じ色・高さで、読んだ窓のサンプルだけを実際の時間座標へ描く。
	func _draw_wav_tile(track: Dictionary, band: Rect2, ink: Color, tile: Dictionary) -> void:
		var rate: int = tile.stream.mix_rate
		var from_source := float(track.start) - float(track.get("source_in", 0.0))
		var left := maxf(band.position.x, pixel(from_source + float(tile.first) / rate))
		var right := minf(band.end.x, pixel(from_source + float(tile.end) / rate))
		if right - left < 1.0:
			return
		var rect := Rect2(left, band.position.y, right - left, band.size.y)
		_fill_band(rect, ink)
		var midpoint := _wave_baseline(rect)
		draw_line(Vector2(left, midpoint), Vector2(right, midpoint), Color("e0e0e038"))
		var extrema: RefCounted = tile.peaks
		var data := PackedFloat32Array()
		data.resize(extrema.maxima.size())
		for i in data.size():
			data[i] = float(maxi(absi(extrema.minima[i]), absi(extrema.maxima[i]))) / 32768.0
		var lines := _audio_lines(data, rect, 1.0)
		if not lines.is_empty():
			var width := rect.size.x / _wave_columns(rect, data.size())
			draw_multiline(lines, Color("f0f0f080"), width)


	func _wave_columns(bounds: Rect2, bins: float) -> int:
		return maxi(1, floori(minf(bounds.size.x, bins)))


	func _wave_baseline(bounds: Rect2) -> float:
		return bounds.get_center().y + (bounds.size.y * 0.45 if absolute_waveform else 0.0)


	# 縮小時に短いピークを捨てないよう、画面上の同じ列に来る山は最大値を使う。
	func _audio_lines(peaks: PackedFloat32Array, bounds: Rect2, fraction: float, source_fraction := 0.0) -> PackedVector2Array:
		var first := clampf(source_fraction, 0.0, 1.0) * peaks.size()
		var visible_bins := minf(fraction * peaks.size(), peaks.size() - first)
		if visible_bins <= 0.0:
			return PackedVector2Array()
		var columns := _wave_columns(bounds, visible_bins)
		var compressed := PackedFloat32Array()
		compressed.resize(columns)
		for i in range(floori(first), mini(peaks.size(), ceili(first + visible_bins))):
			var column := clampi(floori((i - first) * columns / visible_bins), 0, columns - 1)
			compressed[column] = maxf(compressed[column], peaks[i])
		var middle := _wave_baseline(bounds)
		var max_height := bounds.size.y * 0.45
		var result := PackedVector2Array()
		for i in columns:
			var height := compressed[i] * max_height
			if height < 0.5:
				continue
			var x := bounds.position.x + (i + 0.5) * bounds.size.x / columns
			result.append(Vector2(x, middle - (height * 2.0 if absolute_waveform else height)))
			result.append(Vector2(x, middle if absolute_waveform else middle + height))
		return result

	func _draw_channels(font: Font, track: Dictionary) -> void:
		var channels: Array = workbench._current_channels()
		var visible := _visible_rows(channels.size())
		for index in range(visible.x, visible.y):
			var prop: String = channels[index]
			_draw_channel_row(font, track, prop, HEADER + index * row_height, workbench.channel == prop)


	func _draw_channel_row(font: Font, track: Dictionary, prop: String, top: float, active: bool) -> void:
		var shade := Color("#3c4054") if active else Color("#333333")
		draw_rect(Rect2(0, top, size.x, row_height - 1), shade)
		if pixel(track.end) >= LABELS:
			draw_line(Vector2(maxf(LABELS, pixel(track.start)), top + row_height * 0.5),
				Vector2(pixel(track.end), top + row_height * 0.5), Color("#597489"))
		draw_string(font, Vector2(8, top + row_height * 0.5 + 5), workbench._property_title(prop, track.kind, track), 0, LABELS - 12, 14, Color.WHITE)
		var keys: Array = track.get("keys", {}).get(prop, [])
		var origin := Cuts.key_origin(track)
		for index in keys.size():
			var at := origin + float(keys[index][0])
			if not workbench._time_in_track(track, at) or pixel(at) < LABELS:
				continue
			var p := Vector2(pixel(at), top + row_height * 0.5)
			var marked: bool = workbench._key_selection.has([track.id, prop, float(keys[index][0])])
			var ink := Color("#ffbb6e") if marked else Color("#9adcc7")
			if track.get("locked", false):
				ink = Color("#838c95")
			var radius := 6.0 if active and index == workbench.selected_key else 4.0
			draw_colored_polygon(PackedVector2Array([p + Vector2.UP * radius, p + Vector2.RIGHT * radius,
				p + Vector2.DOWN * radius, p + Vector2.LEFT * radius]), ink)


func _ready() -> void:
	_use_japanese_fallback()
	# 上下の列をパネルに直結し、下端の枠をステータスに接する。
	add_theme_constant_override("separation", 0)
	get_window().files_dropped.connect(_drop_portraits)
	_media_import_timer = Timer.new()
	_media_import_timer.wait_time = 0.05
	_media_import_timer.timeout.connect(_poll_media_import)
	add_child(_media_import_timer)
	# 手が空いているときに、まだ開いていない帯の設定欄を1本ずつ作っておく（初めて選んだときも止まらないように）。
	var prepare := Timer.new()
	prepare.name = &"StoryInspectorPrepare"
	prepare.wait_time = INSPECTOR_PREPARE_STEP
	prepare.timeout.connect(_prepare_inspector)
	add_child(prepare)
	prepare.start()
	add_to_group("cutscene_terms")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var menu := preload("res://scripts/strategy/cutscene_main_menu.gd").new()
	add_child(menu)
	menu.setup(self)
	var bar := _transport_bar
	bar.hide()
	bar.name = &"StoryTransportBar"
	add_child(bar)
	_panel_layout.files_received.connect(_drop_panel_media)
	_panel_layout.panel_key.connect(_panel_key_input)
	_preview_row.setup(self)
	_play = _preview_row.play
	_play.tooltip_text = "演出を再生します。" + TEXT_SPACE_HINT
	_frame_previous = _preview_row.previous
	_frame_next = _preview_row.next
	# #1216：秒・コマ番号を打って、その位置へ移る。
	var go := LineEdit.new()
	go.name = &"StorySeekField"
	go.custom_minimum_size.x = 120
	go.placeholder_text = "移動：秒 / 757f"
	go.tooltip_text = "入力して Enter で再生位置を移します。\n12.5 … 12.5秒　757f … 先頭から757コマ目（60コマ＝1秒、時間単位では先頭は0、フレーム単位では1）　12:37 … 12秒と37コマ"
	go.text_submitted.connect(func(text: String) -> void:
		if seek_text(text):
			go.clear())
	bar.add_child(go)
	# 既定の区切り線が1px上の編集メニューまで伸びるのを防ぐ。
	var separator := VSeparator.new()
	var rule := StyleBoxLine.new()
	rule.vertical = true
	rule.color = Color("808080")
	rule.grow_begin = 0
	rule.grow_end = 0
	separator.add_theme_stylebox_override("separator", rule)
	bar.add_child(separator)
	_build_history_controls(bar)
	_object_guide_mode = _guide_toggle(bar, "StoryObjectGuideMode", "直接操作", true)
	_object_guide_mode.tooltip_text = "下見で画像やテキストを選び、移動・拡大・回転します。使える操作は帯の種類で変わります。" \
		+ "\n" + ObjectGuide.OVERLAP_PICK_HINT
	_object_guide_mode.toggled.connect(func(_on: bool): _sync_preview_bounds())
	var snap := _guide_toggle(bar, "StoryObjectGuideSnap", "吸着", true)
	snap.tooltip_text = "画面や他の物の端・中央に吸着します。Altで一時的に外します。"
	snap.toggled.connect(func(on: bool): _object_guide.snap_enabled = on)
	var auto_key := _guide_toggle(bar, "StoryObjectGuideAutoKey", "自動キー", true)
	auto_key.tooltip_text = "キーのある項目を編集中、今の時刻にキーが無ければ追加します。"
	auto_key.toggled.connect(func(on: bool):
		_object_auto_key = on
		_sync_property_rows())
	var spare := Control.new()
	spare.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spare)
	_kinds = OptionButton.new()
	_kinds.name = "StoryTrackKind"
	_kinds.fit_to_longest_item = false
	_kinds.custom_minimum_size.x = 122
	_kinds.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for kind: String in Cuts.KINDS:
		if kind in Cuts.FilterObjects.KINDS:
			continue
		_kinds.add_item(Cuts.KINDS[kind])
		_kinds.set_item_metadata(_kinds.item_count - 1, kind)
	bar.add_child(_kinds)
	_button(bar, "トラックを足す", func(): add_track(String(_kinds.get_selected_metadata()))).name = "StoryTrackAdd"
	# #1213：再生位置から短いテキストを足す（普通の「トラックを足す」は全尺のまま）。
	var short := _button(bar, "＋テキスト", add_short_text)
	short.name = "StoryShortTextAdd"
	short.tooltip_text = "＋ ここからテキスト：再生位置から%.0f秒のテキストの物を足します（場面の最後を越える分は短くします）。" % SHORT_TEXT_LENGTH
	_composition_status = Label.new()
	_composition_status.name = "StoryCompositionStatus"
	_composition_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_composition_status.hide()
	add_child(_composition_status)
	_panel_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_panel_layout)
	var bottom := VBoxContainer.new()
	var stage := preload("cutscene_preview_stage.gd").new()
	stage.custom_minimum_size = Vector2(240, 145)
	_canvas = preload("cutscene_preview_canvas.gd").new()
	_canvas.author_text_arrival = _author_preview_text_arrival
	_canvas.editor_backdrop = true
	_canvas.tree_entered.connect(_watch_preview_window.bind(true))
	_canvas.tree_exiting.connect(_watch_preview_window.bind(false))
	stage.mount(_canvas)
	stage.mount_overlay(_preview_row.parent_overlay)
	_preview_stage = stage
	_object_guide = ObjectGuide.new()
	_object_guide.name = &"StoryObjectGuide"
	stage.add_child(_object_guide)
	_object_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_object_guide.selection_changed.connect(_select_preview_objects)
	_object_guide.edit_started.connect(_begin_preview_object_edit)
	_object_guide.values_changed.connect(_set_preview_object_values)
	_object_guide.edit_finished.connect(_finish_preview_object_edit)
	_object_guide.section_pinned.connect(_sync_preview_section_pin)
	_anchor_guide = ScriptAnchorGuide.attach(self, stage)
	preload("cutscene_camera_drag.gd").attach(self, stage)  # #1563 O10：カメラ制御の右ドラッグ
	_mask_overlay = BoundsOverlay.new()
	_mask_overlay.focus_mode = Control.FOCUS_CLICK
	_mask_overlay.name = "StoryMaskPreviewBounds"
	_mask_overlay.workbench = self
	stage.add_child(_mask_overlay)
	_mask_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_emission_guide = EmissionGuide.new()
	_emission_guide.name = &"StoryEmissionGuide"
	_emission_guide.workbench = self
	stage.add_child(_emission_guide)
	_emission_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_particle_collision.mount(stage, _changed.bind("粒子の衝突ガイドを変更"), pause)
	_camera_guide = CameraGuide.new()
	_camera_guide.name = &"StoryCameraPathGuide"
	_camera_guide.clip_contents = true
	_camera_guide.hide()
	stage.add_child(_camera_guide)
	_camera_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_camera_guide.view_changed.connect(_sync_preview_bounds)
	_camera_guide.point_selected.connect(_pick_camera_path_point)
	_camera_guide.edit_started.connect(_begin_camera_path_edit)
	_camera_guide.center_changed.connect(_move_camera_center)
	_camera_guide.zoom_changed.connect(_resize_camera_frame)
	_camera_guide.edit_finished.connect(_finish_camera_path_edit)
	stage.resized.connect(_sync_preview_bounds)
	_preview_row.lens.attach(stage, _object_guide)
	_preview_row.mouse.attach(stage)
	_preview_row.mouse.toggle.toggled.connect(_sync_script_sound.unbind(1))
	var inspector := ScrollContainer.new()
	inspector.follow_focus = true
	inspector.custom_minimum_size = Vector2(120, 90)
	inspector.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scenes.setup(self, "scenes")
	_objects.setup(self, "objects")
	_mark_panel.setup(self, "markers")
	_layer_panel.setup(self)
	_text_panel.setup(self, "text")
	_curve_panel.setup(self, "curve")
	_color_panel.setup(self, "color")
	_scene_player.setup(self)
	var preview := VBoxContainer.new()
	preview.add_theme_constant_override("separation", 0)
	var picture := HBoxContainer.new()
	picture.add_theme_constant_override("separation", 1)
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.add_child(picture)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.add_child(stage)
	add_child(_status)
	_status.setup(self, picture)
	preview.add_child(_preview_row)
	_inspector.setup(self, inspector)
	_inspector.contents.resized.connect(_reveal_color_rows, CONNECT_DEFERRED)
	var panels := {"preview": preview, "inspector": _inspector, "timeline": bottom,
		"objects": _objects, "scenes": _scenes, "layer": _layer_panel, "markers": _mark_panel,
		"text": _text_panel, "curve": _curve_panel, "color": _color_panel, "player": _scene_player}
	for i in 4:
		var id := "media%d" % (i + 1)
		var explorer := preload("res://scripts/strategy/cutscene_explorer_panel.gd").new()
		explorer.setup(self, id)
		panels[id] = explorer
	for id: String in ["histogram", "log", "system"]:
		var monitor := _edit_log if id == "log" else (_histogram if id == "histogram" else MonitorPanel.new())
		monitor.setup(self, id)
		panels[id] = monitor
	_panel_layout.mount(panels)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fields.add_theme_constant_override("separation", 1)
	_inspector.body.add_child(_fields)
	var views := _timeline_actions
	views.hide()
	views.name = &"StoryTimelineActions"
	bottom.add_child(views)
	var pick := OptionButton.new()
	pick.name = "StoryTimelineDisplay"
	for title: String in ["帯", "項目のキー", "コマ表"]:
		pick.add_item(title)
	pick.item_selected.connect(_select_display)
	views.add_child(pick)
	_track_picker = OptionButton.new()
	_track_picker.fit_to_longest_item = false
	_track_picker.custom_minimum_size.x = 140
	_track_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_track_picker.item_selected.connect(select_track)
	views.add_child(_track_picker)
	_track_picker.hide()
	_track_up = _button(views, "上へ", _move_selected_track.bind(-1))
	_track_up.name = "StoryTrackUp"
	_track_down = _button(views, "下へ", _move_selected_track.bind(1))
	_track_down.name = "StoryTrackDown"
	for move_button in [_track_up, _track_down]:
		move_button.disabled = true
		move_button.tooltip_text = "選んだトラックを移動します。同じ描画の層では一覧の下の行を後に描きます。背景・立ち絵・テキストなど、描画の層の順番は固定です。"
	_track_split = _button(views, "分割", _split_current_track)
	_track_split.name = &"StoryTrackSplit"
	_track_split.disabled = true
	_track_split.tooltip_text = "選んだ帯を再生位置で前後に分けます（S）。左右にそれぞれ0.01秒以上残る位置で使えます。"
	_trim_start = _button(views, "開始をここに", _trim_current_track.bind(true))
	_trim_start.name = &"StoryTrimStart"
	_trim_end = _button(views, "終了をここに", _trim_current_track.bind(false))
	_trim_end.name = &"StoryTrimEnd"
	for trim in [_trim_start, _trim_end]:
		trim.disabled = true
	_build_preview_controls(views)
	_build_key_controls(views, bottom)
	_make_marker_controls(views)
	# #1206：拡大したあと、横の表示だけを場面全体（0秒〜最後）に戻す。
	var fit := _button(views, "全体", func() -> void: _timeline.fit_view())
	fit.name = &"StoryTimelineFit"
	fit.tooltip_text = "時間軸の横の表示を、場面の最初から最後までに戻します。再生位置・選択・編集は変わりません。"
	# #1220：選んでいる帯の行が縦のスクロールの外にあるときだけ、その行が見える所まで送る。
	_reveal_band = _button(views, "選択へ", reveal_selected_band)
	_reveal_band.name = &"StoryRevealSelected"
	_reveal_band.tooltip_text = "選んでいる帯の行が見えるところまで、タイムラインを縦に送ります。選択・再生位置・編集は変わりません。"
	# #1209：拡大したまま再生するとき、再生線が表示の外へ出たら横に送って追う。
	_follow_play = CheckBox.new()
	_follow_play.name = &"StoryFollowPlayhead"
	_follow_play.text = "追従"
	_follow_play.button_pressed = true
	_follow_play.tooltip_text = "再生中に再生線が表示の外へ出たら、拡大率はそのままで横に送ります。\n再生中にホイールで横に動かすと、その再生のあいだは追いません（次に再生を始めると戻ります）。一時停止中・クリック待ちでは動きません。"
	views.add_child(_follow_play)
	_track_status = _status.message

	_timeline_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_timeline_area.add_theme_constant_override("separation", 0)
	bottom.add_child(_timeline_area)
	var tracks := VBoxContainer.new()
	tracks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tracks.add_theme_constant_override("separation", 0)
	_timeline_area.add_child(tracks)
	_timeline_scroll = ScrollContainer.new()
	_timeline_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_timeline_scroll.custom_minimum_size.y = 175
	_timeline_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_timeline_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tracks.add_child(_timeline_scroll)
	_timeline = Timeline.new()
	_timeline.name = &"StoryTimelineCanvas"
	_timeline.clip_contents = true
	_timeline.focus_mode = Control.FOCUS_CLICK
	_timeline.workbench = self
	_timeline.tooltip_text = "Ctrl＋ホイールで拡大、ホイールで横移動（左の名前では縦に移動）。Shift＋ドラッグで時間範囲のキーを選びます。"
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.custom_minimum_size.y = 175
	_timeline_scroll.add_child(_timeline)
	var scale_bar := Timeline.ScaleBar.new()
	scale_bar.setup(_timeline)
	tracks.add_child(scale_bar)
	_timeline.scale_control = scale_bar
	var layer_bar := preload("res://scripts/strategy/cutscene_layer_scrollbar.gd").new()
	layer_bar.setup(_timeline_scroll, _timeline)
	_timeline_area.add_child(layer_bar)
	_frame_table = Tree.new()
	_frame_table.columns = 4
	_frame_table.column_titles_visible = true
	_frame_table.hide_root = true
	_frame_table.custom_minimum_size.y = 175
	var titles := ["時刻（秒）", "項目", "値", "次への変わり方"]
	for i in titles.size():
		_frame_table.set_column_title(i, titles[i])
	_frame_table.item_selected.connect(_select_frame_row)
	_frame_table.gui_input.connect(_frame_table_click)
	_frame_table.tooltip_text = "Ctrl＋クリックで複数のキーを選べます。"
	_frame_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom.add_child(_frame_table)
	_frame_table.hide()
	set_process(false)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_cancel_media_import()
			_finish_current_gesture()
			pause()
			_canvas.stop_script_sounds()
			_reset_track_preview())


func edit_shot(value: Dictionary, project_data: Dictionary = {}, event_id := "", node_id := "") -> void:
	# この写しは同じ作品の場面だけをまたぐ。履歴は今までどおり場面ごとに閉じる。
	if not _window_style_clipboard.is_empty() and not is_same(project_data, _window_style_owner):
		_window_style_clipboard = {}
		_window_style_owner = {}
	_layer_cursor = -1
	_lock_origin = ""
	_clear_preview_only()
	var previous_origin := _origin
	var origin := {"event": event_id, "node": node_id} if not event_id.is_empty() and not node_id.is_empty() else {}
	var same_shot := is_same(shot, value) and _origin == origin
	# 同じ作品でも、作品全体の資料が替わったら設定欄の中身（素材の一覧など）が変わりうる。
	if not same_shot or not is_same(project_data, _project):
		_inspector_cache.clear()
	if not same_shot:
		_preview_row.parent_overlay.reset({} if shot.is_empty() else _current(), previous_origin)
		_clear_wav_inspector_wait()
		_timeline._short_wav_pair.clear()
		_wav_drop_seed = {}
		_timeline._reset_wav_view()
		end_edit_session()
		_timeline.reset_view()
	else:
		_finish_current_gesture()
	_mark_numbered_embedded_layers(value)
	var upgraded := Cuts.upgrade_layer_order(value)
	if not is_same(value, upgraded):
		value.merge(upgraded, true)
	if Layers.layered(value):
		Layers.normalize(value)
	# 前に作った物でも、中間点の時刻に各項目のキーを置く（値はその時刻の補間値なので見た目は変わらない）。
	# 同じ場面の読み直しでは履歴の起点と食い違うので行わない。
	if not same_shot:
		for track: Variant in value.get("tracks", []):
			if track is Dictionary and track.has("midpoints"):
				BandPoints.fill_keys(track)
	shot = value
	_timeline.frame_range.cancel_drag(_timeline)
	_timeline.dragging = false
	_project = project_data
	_origin = origin
	_composition_choices.clear()
	if not _origin.is_empty():
		_composition_choices = Composition.choices(_project, _origin)
	_composition_labels.clear()
	for candidate: Dictionary in _composition_choices:
		_composition_labels[[candidate.event, candidate.node]] = candidate.label
	_playing = false
	_play_start = -1.0
	set_process(false)
	_play.text = "▶"
	if not same_shot:
		_canvas.set_script_sound(false)
		_canvas.reset_script_sounds()
	_canvas.present(_resolved_preview())
	_update_kind_choice()
	if same_shot:
		# 素材修復など別の画面で変わった文書に、以前の操作を上書きしない。
		if shot != _last_model:
			_history.clear()
			_history_position = 0
			_last_model = shot.duplicate(true)
			selected = clampi(selected, 0, shot.tracks.size() - 1) if not shot.tracks.is_empty() else -1
			if selected < 0:
				channel = ""
				selected_key = -1
		_rebuild()
		_sync_timeline()
		seek(time)
	else:
		_last_model = shot.duplicate(true)
		_saved_model = _last_model
		if not _origin.is_empty():
			var id := [event_id, node_id]
			if not saved_shots.has(id):
				saved_shots[id] = _last_model
			_saved_model = saved_shots[id]
		# 先頭がロック中でも選択なしで行を作り直し、直前の場面の帯を残さない。
		select_track(-1 if shot.tracks.is_empty() or shot.tracks[0].get("locked", false) else 0)
		seek(0.0)
	_refresh_markers()
	history_changed.emit()


# 段番号がすでにある埋め込みには、種類別の旧描画順を適用しない。
func _mark_numbered_embedded_layers(parent: Dictionary, depth := 0) -> void:
	if depth >= Cuts.COMPOSITION_MAX_DEPTH or not parent.get("tracks") is Array:
		return
	for track: Variant in parent.tracks:
		if track is Dictionary and track.get("kind") == Cuts.COMPOSITION and track.get("shot") is Dictionary:
			var child: Dictionary = track.shot
			if not child.has("layer_order") and child.get("tracks") is Array and Layers.layered(child):
				child.layer_order = "free"
			_mark_numbered_embedded_layers(child, depth + 1)


# 別の場面から前の場面を取り消せないよう、操作の列を閉じる。
func end_edit_session() -> void:
	_cancel_media_import()
	if shot.is_empty():
		return
	_finish_current_gesture()
	if not _navigation.parents.is_empty():
		_default_scene_title = _navigation.parents.front().fallback
		_navigation.parents.clear()
	_child_positions = {}
	_navigation.child_ranges = {}
	_navigation.scene_clipboard = {}
	_navigation.reset_visits()
	pause()
	_anchor_locks.clear()
	_heading_flags.clear()
	_movement_groups.clear()
	_reset_track_preview()
	_release_detail_panels()
	_trim_inspector_track = {}
	_trim_inspector_fields = {}
	shot = {}
	_preview_row.sync_sections(time)
	_inspector.clear_selection()
	_status.sync_time()
	_histogram.timing = {}
	_histogram.release_frame()
	_scene_player.sync_frame()
	_scenes.sync_rows()
	_objects.sync_rows()
	_mark_panel.sync_rows()
	_layer_panel.sync_target()
	_origin = {}
	_project = {}
	_repair_track_path.clear()
	_saved_model = {}
	_last_model = {}
	_history.clear()
	_history_position = 0
	selected = -1
	selected_key = -1
	_marker_index = -1
	_audio_mix_open = false
	_lifetime_open = false
	_duplicate_selection = false
	_ctrl_bands = false
	_key_selection.clear()
	_band_selection.clear()
	_key_status.hide()
	channel = ""
	history_changed.emit()


# 実際に保存できた時点を基準にする。取り消し・やり直しの列は保つ。
func mark_edit_saved(clear_saved_shots := true) -> void:
	_finish_current_gesture()
	if shot != _last_model:
		edit_shot(shot, _project, _origin.get("event", ""), _origin.get("node", ""))
	if clear_saved_shots:
		saved_shots.clear()
	_saved_model = _last_model if _navigation.parents.is_empty() else _navigation.document(shot).duplicate(true)
	if not _origin.is_empty():
		saved_shots[[_origin.event, _origin.node]] = _saved_model
	history_changed.emit()


# 保存時点と同じ内容に戻った場合も反映する。
func is_edit_dirty() -> bool:
	return _navigation.document(shot) != _saved_model


# 編集に伴って動く選択と時刻を、操作の前後で独立して記録する。
func _edit_view() -> Dictionary:
	var closed: Array = []
	if _inspector != null:
		for id: String in _inspector.folded:
			if id.begins_with("attached_") and _inspector.folded[id]:
				closed.append(id)
	return {"attached_closed":closed, "selected":selected, "layer_cursor":_layer_cursor, "lock_origin":_lock_origin, "channel":channel, "key":selected_key, "time":time,
		"preview_only":_preview_only_ids.duplicate(), "preview_primary":_preview_only_primary,
		"settings":_settings_open, "mask_panel":_mask_panel_open, "marker":_marker_index,
		"empty_hidden":_empty_hidden.duplicate(), "hidden_ids":_preview_hidden_ids.keys(), "muted_ids":_preview_muted_ids.keys(),
		"duplicate_selection":_duplicate_selection, "ctrl_bands":_ctrl_bands, "individual_bands":_individual_bands, "key_selection":_key_selection.duplicate(), "band_selection":_band_selection.duplicate()}


# ドラッグ中は下見だけ追随させ、履歴には動かす前後だけを置く。
func _begin_edit_group() -> void:
	if _group_view.is_empty():
		_group_view = _edit_view()
		_group_label = ""


# 離した時点の値で確定し、元と同じならやり直しを残す。
func _finish_edit_group() -> void:
	if _group_view.is_empty() or _pointer_owner != null:
		return
	var before := _group_view
	var label := _group_label
	_group_view = {}
	_group_label = ""
	if not label.is_empty():
		_record_edit(label, before)
	if _property_details_dirty:
		_refresh_property_details.call_deferred()


# 数値欄や色選びは押してから離すまでまとめる。最後に届く値も同じ操作にする。
func _pointer_edit_input(event: InputEvent, owner: Control) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_finish_current_gesture()
		_pointer_gesture += 1
		_pointer_owner = owner
		_begin_edit_group()
		_watch_figure_x_embedded_drag(owner)
	elif _pointer_owner == owner:
		_finish_pointer_edit.call_deferred(_pointer_gesture)


# 固定図形Xの横棒だけ、保持中に所有窓から埋込み子窓へ移った場合を待つ。
func _watch_figure_x_embedded_drag(owner: Control) -> void:
	if not owner is PropertySlider or owner.name != &"StoryPropertyValue_x" or owner.endpoint or owner.pair_active:
		return
	var track := _current()
	if track.get("kind") != Cuts.FRAME_CLIP or not track.get("keys", {}).get("x", []).is_empty():
		return
	var window := owner.get_window()
	if window == null or not window.gui_embed_subwindows:
		return
	_pointer_embed_window = window
	_pointer_embed_exit = _finish_figure_x_embedded_drag.bind(owner.get_instance_id(), window.get_instance_id(), _pointer_gesture)
	window.focus_exited.connect(_pointer_embed_exit, CONNECT_DEFERRED)


func _unwatch_figure_x_embedded_drag() -> void:
	if is_instance_valid(_pointer_embed_window) and _pointer_embed_window.focus_exited.is_connected(_pointer_embed_exit):
		_pointer_embed_window.focus_exited.disconnect(_pointer_embed_exit)
	_pointer_embed_window = null
	_pointer_embed_exit = Callable()


func _finish_figure_x_embedded_drag(owner_id: int, window_id: int, gesture: int) -> void:
	if not is_instance_id_valid(owner_id) or not is_instance_id_valid(window_id):
		return
	var owner := instance_from_id(owner_id) as PropertySlider
	var window := instance_from_id(window_id) as Window
	if owner == null or window == null or _pointer_owner != owner \
			or _pointer_gesture != gesture or owner.get_window() != window:
		return
	var next := Window.get_focused_window()
	if next == null or next == window or not next.is_embedded() or not window.is_ancestor_of(next):
		return
	if owner.finish_embedded_window_drag():
		_finish_pointer_edit(gesture)


# 離した直後に次の入力が始まっても、新しい操作を閉じない。
func _finish_pointer_edit(gesture: int) -> void:
	if _pointer_owner != null and _pointer_gesture == gesture:
		_unwatch_figure_x_embedded_drag()
		_pointer_owner = null
		_finish_edit_group()


# 再読込・履歴の移動・窓を閉じる操作では、途中のドラッグを先に確定する。
func _finish_current_gesture() -> void:
	_unwatch_figure_x_embedded_drag()
	_pointer_owner = null
	if _timeline != null:
		_timeline.cancel_marker_drag()
	if _mask_overlay != null:
		_mask_overlay._finish_drag()
	if _emission_guide != null:
		_emission_guide.finish_drag()
	if _camera_guide != null:
		_camera_guide.finish_drag()
	if _object_guide != null:
		_object_guide.finish_gesture()
	if _anchor_guide != null:
		_anchor_guide.finish_gesture()
	_finish_edit_group()


# 入力欄が途中で作り直された場合も、その欄で受けた値まで確定する。
func _watch_spin_edit(field: SpinBox) -> void:
	field.gui_input.connect(_pointer_edit_input.bind(field))
	field.tree_exiting.connect(func():
		if _pointer_owner == field:
			_finish_pointer_edit(_pointer_gesture))


# 前後で変わった文書だけを積む。隣り合う操作は同じ時点の写しを共有する。
func _record_edit(label: String, before: Dictionary) -> void:
	if shot == _last_model:
		return
	if not _navigation.parents.is_empty():
		var branch := _navigation.branch(shot)
		var problem := Composition.replacement_problem(branch, _project, _origin if is_same(branch, _navigation.document(shot)) else {})
		if not problem.is_empty():
			shot.clear()
			shot.merge(_last_model.duplicate(true))
			_restore_scene_view(before)
			_show_track_status(problem)
			return
	_history.resize(_history_position)
	var after := shot.duplicate(true)
	_history.append({"label":label, "before":_last_model, "after":after,
		"before_view":before, "after_view":_edit_view()})
	if _history.size() > HISTORY_LIMIT:
		_history.pop_front()
	_history_position = _history.size()
	_last_model = after
	_prune_child_positions(after)
	_edit_log.append_message(label)
	history_changed.emit()
	edited.emit()


# 適用済み件数を境に、戻せる操作とやり直せる操作を一覧にする。
func get_edit_history() -> Dictionary:
	var labels: Array[String] = []
	for entry in _history:
		labels.append(entry.label)
	return {"labels":labels, "position":_history_position}


# 今の場面で一つ前へ戻れるかを返す。
func can_undo_edit() -> bool:
	return _history_position > 0


# 今の場面で次の操作をやり直せるかを返す。
func can_redo_edit() -> bool:
	return _history_position < _history.size()


# 直前の操作の前に戻す。
func undo_edit() -> bool:
	_finish_current_gesture()
	return restore_edit_history_position(_history_position - 1)


# 次の操作の結果に進める。
func redo_edit() -> bool:
	_finish_current_gesture()
	return restore_edit_history_position(_history_position + 1)


# 開いた作品の場面辞書を共有したまま、指定位置の文書と選択と下見を復元する。
func restore_edit_history_position(position: int) -> bool:
	_finish_current_gesture()
	if shot != _last_model:
		_clear_wav_inspector_wait()
		_timeline._reset_wav_view()
		edit_shot(shot, _project, _origin.get("event", ""), _origin.get("node", ""))
		return false
	if position < 0 or position > _history.size() or position == _history_position:
		return false
	_clear_wav_inspector_wait()
	_timeline._reset_wav_view()
	var backward := position < _history_position
	var entry := _history[position] if backward else _history[position - 1]
	var view: Dictionary = entry.before_view if backward else entry.after_view
	pause()
	# 下見の切替自体は履歴に入れず、段の構成が変わった差分だけを往復する。
	for step in range(_history_position, position, -1 if backward else 1):
		var change := _history[step - 1 if backward else step]
		_prune_child_positions(change.before if backward else change.after)
		var old: Dictionary = (change.after_view if backward else change.before_view).get("empty_hidden", {})
		var next: Dictionary = (change.before_view if backward else change.after_view).get("empty_hidden", {})
		for layer in old:
			if not next.has(layer):
				_empty_hidden.erase(layer)
		for layer in next:
			if not old.has(layer):
				_empty_hidden[layer] = true
	_restore_returning_preview(view, position)
	_last_model = entry.before if backward else entry.after
	shot.clear()
	shot.merge(_last_model.duplicate(true))
	_history_position = position
	# 最後の音声帯を外した履歴では、同名で戻っても古いPCMを再投入しない。
	if not _wav_drop_seed.is_empty():
		var wav_source: String = _wav_drop_seed.source
		var still_used := false
		for item: Dictionary in shot.tracks:
			if item.get("kind") == "audio" and not item.has("clear_audio_buffer") \
					and WavPrepared.resolved(String(item.get("source", ""))) == wav_source:
				still_used = true
				break
		if not still_used:
			if is_same(_canvas._sounds.get(wav_source), _wav_drop_seed.stream):
				_canvas._sounds.erase(wav_source)
			_wav_drop_seed = {}
	_restore_scene_view(view)
	_restore_histogram_pending_mask()
	history_changed.emit()
	edited.emit()
	return true


func _restore_scene_view(view: Dictionary) -> void:
	selected = view.selected
	_layer_cursor = view.get("layer_cursor", -1)
	_lock_origin = view.get("lock_origin", "")
	_preview_only_ids = {} if _timeline.lock_preview_with_layer else view.get("preview_only", {}).duplicate()
	_preview_only_primary = "" if _preview_only_ids.is_empty() else view.get("preview_primary", "")
	channel = view.channel
	selected_key = view.key
	_key_selection = view.get("key_selection", {}).duplicate()
	_duplicate_selection = view.get("duplicate_selection", false)
	_ctrl_bands = view.get("ctrl_bands", false)
	_individual_bands = view.get("individual_bands", false)
	_band_selection = view.get("band_selection", {}).duplicate()
	_key_status.hide()
	_marker_index = int(view.get("marker", -1))
	time = view.time
	_settings_open = view.settings
	_mask_panel_open = view.mask_panel
	_show_track_status("")
	_update_kind_choice()
	_rebuild()
	# 効果の並べ替えや削除を取り消したとき、元の見出しの開閉に戻す。
	if view.has("attached_closed"):
		for id: String in _inspector.groups:
			if id.begins_with("attached_"):
				_inspector.folded[id] = id in view.attached_closed
		_inspector.refresh()
	_canvas.present(_resolved_preview())
	_feed_wav_preview()
	_sync_timeline()
	seek(time)
	_refresh_markers()


# 表示位置を明示的に移す操作だけを追従させる。履歴の復元・編集後の再描画は対象外。
func seek_display(seconds: float, clear_selection := false) -> void:
	seek(seconds)
	ObjectSelection.follow(self, time, clear_selection)


func seek(seconds: float) -> void:
	if not _playing:
		_play_start = -1.0
	var duration := float(shot.get("duration", 0))
	time = clampf(seconds, 0, duration)
	_preview_stops.clear()
	_preview_waits.clear()
	_preview_markers.clear()
	_preview_hold = {}
	if not _skip_waits.button_pressed:
		for marker: Dictionary in Clock.effective_stops(shot):
			_preview_markers.append(marker)
			_preview_stops.append(float(marker.time))
			_preview_waits.append(_preview_wait_of(marker))
	# #1613：通し再生では選択画面の「選んだ見た目」の時間も経過する。途中下見の経過時間にも足す。
	var elapsed_waits := _preview_waits.duplicate()
	for i in _preview_markers.size():
		var track := _choice_track(String(_preview_markers[i].choice)) if _preview_markers[i].has("choice") else {}
		if not track.is_empty():
			var pick := clampi(int(Choice.filled_properties(track.get("properties", {})).preview_pick), 0, track.items.size() - 1)
			elapsed_waits[i] += ChoicePlay.selected_seconds(track, pick)
	_preview_clock = Clock.preview_at(_preview_stops, elapsed_waits, duration, time)
	_preview_audio_seek = true
	_render_time()


func _render_time() -> void:
	_objects.sync_frame()
	_inspector.sync_time()
	_status.sync_time()
	_preview_row.sync_time(time, shot.get("duration", 0))
	_preview_row.parent_overlay.sync()
	_sync_split_button()
	_sync_marker_navigation()
	_sync_timeline_transport()
	var clock := {} if _preview_stops.is_empty() else {
		"e": _preview_clock.e, "stops": _preview_stops, "waits": _preview_clock.waits,
		"play_loops": _playing and _preview_clock.waiting}
	_histogram.timing = clock
	_sync_script_sound()
	_canvas.seek(time, _playing and not _preview_clock.waiting, clock, _preview_audio_seek)
	_preview_audio_seek = false
	if _scene_player.is_visible_in_tree():
		_scene_player.sync_frame(clock)
	_sync_preview_choice()
	_sync_preview_bounds()
	_sync_property_rows()
	_timeline.queue_redraw()


# 再生と編集を隠さず、数値入力が必要な設定は操作ボタンの上に開く。
func _toolbar_popup(bar: Control, id: String, title: String, tooltip: String) -> VBoxContainer:
	var popup := PopupPanel.new()
	popup.name = id + "Popup"
	bar.add_child(popup)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	popup.add_child(content)
	var anchor := Button.new()
	anchor.name = id
	anchor.text = title
	bar.add_child(anchor)
	anchor.tooltip_text = tooltip
	anchor.pressed.connect(func() -> void:
		var size_needed := Vector2i(content.get_combined_minimum_size().ceil()) + Vector2i(16, 16)
		var bounds := anchor.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, anchor.size)
		var x := clampi(int(bounds.position.x), 0, maxi(0, int(anchor.get_viewport_rect().size.x) - size_needed.x))
		var y := maxi(0, int(bounds.position.y) - size_needed.y)
		popup.popup_on_parent(Rect2i(Vector2i(x, y), size_needed)))
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			popup.hide())
	return content


func _make_marker_controls(parent: Control) -> void:
	var content := _toolbar_popup(parent, "StoryMarkerOptions", "目印…", "目印を足す・移動する・名前を変える。")
	var bar := HBoxContainer.new()
	content.add_child(bar)
	_button(bar, "再生位置に目印を足す", _add_marker).name = &"TimelineMarkerAdd"
	_marker_previous = _button(bar, "前の目印", _jump_marker.bind(-1))
	_marker_previous.name = &"TimelineMarkerPrevious"
	_marker_next = _button(bar, "次の目印", _jump_marker.bind(1))
	_marker_next.name = &"TimelineMarkerNext"
	_marker_list = OptionButton.new()
	_marker_list.name = &"TimelineMarkerList"
	_marker_list.fit_to_longest_item = false
	_marker_list.custom_minimum_size.x = 140
	_marker_list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_marker_list.item_selected.connect(func(row: int): _select_marker(int(_marker_list.get_item_metadata(row))))
	content.add_child(_marker_list)
	var fields := HBoxContainer.new()
	content.add_child(fields)
	_marker_name = LineEdit.new()
	_marker_name.name = &"TimelineMarkerName"
	_marker_name.placeholder_text = "目印の名前"
	_marker_name.custom_minimum_size.x = 130
	_marker_name.text_submitted.connect(_rename_marker)
	_marker_name.focus_exited.connect(func(): _rename_marker(_marker_name.text))
	fields.add_child(_marker_name)
	_marker_seconds = _number_input(0.0, 0.0, 0.0, _move_selected_marker, 0.001)
	_marker_seconds.name = &"TimelineMarkerSeconds"
	_marker_seconds.custom_minimum_size.x = 110.0
	_marker_seconds.suffix = "秒"
	fields.add_child(_marker_seconds)
	_marker_frames = _number_input(0.0, 0.0, 0.0,
		func(frames: float): _move_selected_marker(frames / MARKER_FPS), 1.0)
	_marker_frames.name = &"TimelineMarkerFrames"
	_marker_frames.custom_minimum_size.x = 110.0
	_marker_frames.suffix = "フレーム"
	_marker_frames.tooltip_text = "1秒を60フレームとして指定します。"
	fields.add_child(_marker_frames)
	_marker_delete = _button(fields, "目印を削除", _delete_marker)
	_marker_delete.name = &"TimelineMarkerDelete"
	# Popupの大きさを開いた後に変えず、秒・フレーム欄のそばに理由を出す。
	var notice_slot := MarginContainer.new()
	content.add_child(notice_slot)
	_marker_conflict_notice = Label.new()
	_marker_conflict_notice.name = &"TimelineMarkerNotice"
	_marker_conflict_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_marker_conflict_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_conflict_notice.hide()
	notice_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_slot.add_child(_marker_conflict_notice)
	var font := _marker_conflict_notice.get_theme_font("font")
	var font_size := _marker_conflict_notice.get_theme_font_size("font_size")
	notice_slot.custom_minimum_size.y = ceilf(font.get_height(font_size)) * 2.0
	var waits := HBoxContainer.new()
	content.add_child(waits)
	var kind_label := Label.new()
	kind_label.text = TEXT_MARKER_KIND
	waits.add_child(kind_label)
	_marker_kind = OptionButton.new()
	_marker_kind.name = &"TimelineMarkerKind"
	_marker_kind.add_item(Terms.text("marker.label"))
	_marker_kind.add_item(Terms.text("marker.stop"))
	_marker_kind.item_selected.connect(_change_marker_kind)
	waits.add_child(_marker_kind)
	var wait_label := Label.new()
	wait_label.text = TEXT_PREVIEW_WAIT
	waits.add_child(wait_label)
	_marker_wait = _add_time_pair(waits, Clock.DEFAULT_WAIT, 0.0, 60.0, _change_marker_wait, 0.1,
		&"TimelineMarkerPreviewWait")
	_marker_wait.tooltip_text = TEXT_PREVIEW_WAIT_HELP
	_marker_auto = MarkerAuto.new()
	_marker_auto.setup(self, content)
	_skip_waits = CheckBox.new()
	_skip_waits.name = &"TimelineSkipWaits"
	_skip_waits.text = TEXT_SKIP_WAIT
	_skip_waits.toggled.connect(func(_enabled: bool): seek(time))
	content.add_child(_skip_waits)
	_manual_preview_wait = CheckBox.new()
	_manual_preview_wait.name = &"TimelineManualPreviewWait"
	_manual_preview_wait.text = "クリックまで待つ（主下見）"
	content.add_child(_manual_preview_wait)
	_skip_waits.toggled.connect(func(_enabled: bool): _sync_manual_preview_wait())
	var popup := content.get_parent() as Window
	popup.about_to_popup.connect(_sync_manual_preview_wait)
	_sync_manual_preview_wait()
	_refresh_markers()


# 独立再生面が見えている、または主下見を分離済みなら、従来の時計を保つ。
func _manual_preview_wait_available() -> bool:
	return _preview_stage != null and _preview_stage.is_visible_in_tree() \
		and _preview_stage.get_window() == get_window() and not _scene_player.is_visible_in_tree() \
		and name != &"StoryCompositionWorkbench" and not _skip_waits.button_pressed


func _sync_manual_preview_wait() -> void:
	_manual_preview_wait.disabled = not _manual_preview_wait_available()
	_manual_preview_wait.tooltip_text = "主下見の普通のクリック待ちで「続ける」まで止まります。設定した待ち秒数は変更しません。" \
		if not _manual_preview_wait.disabled else "主下見を統合してシーン再生を閉じ、待ちを飛ばす設定を外すと使えます。"


func _manual_preview_wait_at_stop() -> bool:
	var index := _preview_clock.next_stop
	return _manual_preview_wait.button_pressed and _manual_preview_wait_available() \
		and index < _preview_markers.size() and not _preview_markers[index].has("choice")


func _markers() -> Array:
	return shot.get("markers", [])


var _memo_extent := 0.0


func _refresh_markers() -> void:
	_marker_conflict_notice.hide()
	var markers := _markers()
	_memo_extent = 0.0
	for marker: Dictionary in markers:
		if marker.get("kind") == Clock.KIND_MEMO:
			_memo_extent = maxf(_memo_extent, marker.time + 1.0 / MARKER_FPS)
	if _marker_index >= markers.size():
		_marker_index = -1
	var order := range(markers.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var first := float(markers[a].time)
		var second := float(markers[b].time)
		return a < b if first == second else first < second)
	_marker_list.clear()
	for index: int in order:
		var marker: Dictionary = markers[index]
		# #1203：止まるクリック待ちと、通り過ぎる目印を文字で見分ける（色だけに頼らない）。
		var stop: bool = marker.get("kind") == Clock.KIND_STOP
		_marker_list.add_item("%.3f秒　%s　%s" % [float(marker.time), "［止まる・クリック待ち］" if stop else "［通過］", marker.name]
			+ MarkerAuto.list_suffix(marker))
		var row := _marker_list.item_count - 1
		_marker_list.set_item_tooltip(row, "再生がここで止まり、クリックを待ちます。" if stop else "再生は止まらずに通り過ぎます（目印だけ）。")
		_marker_list.set_item_metadata(row, index)
		if index == _marker_index:
			_marker_list.select(row)
	if _marker_index < 0:
		_marker_list.select(-1)
	_marker_list.disabled = markers.is_empty()
	_mark_panel.sync_rows()
	var enabled := _marker_index >= 0 and _marker_index < markers.size()
	_marker_name.editable = enabled
	var movable: bool = enabled and not markers[_marker_index].get("locked", false)
	_marker_seconds.editable = movable
	_marker_frames.editable = movable
	_action_state(_marker_delete, "先に目印を選んでください。" if not enabled else "", "選んだ目印を削除します。")
	# 入力範囲の更新で値が丸められても、別の編集として扱わない。
	_marker_seconds.set_block_signals(true)
	_marker_frames.set_block_signals(true)
	var current: Dictionary = markers[_marker_index] if enabled else {}
	_marker_seconds.max_value = maxf(shot.get("duration", 0.0), current.get("time", 0.0))
	_marker_frames.max_value = floorf(_marker_seconds.max_value * MARKER_FPS + MARKER_TIME_EPSILON)
	var is_stop: bool = current.get("kind") == Clock.KIND_STOP
	_marker_kind.disabled = not enabled or _outside_memo(current)
	_marker_kind.select(1 if is_stop else 0)
	_set_time_pair_editable(_marker_wait, is_stop)
	_marker_wait.set_value_no_signal(current.get("preview_wait", Clock.DEFAULT_WAIT))
	_sync_frames(_marker_wait)
	_marker_auto.sync(current)
	var at := float(current.get("time", 0.0))
	_marker_name.text = String(current.get("name", ""))
	_marker_seconds.set_value_no_signal(at)
	_marker_frames.set_value_no_signal(roundf(at * MARKER_FPS))
	_marker_seconds.set_block_signals(false)
	_marker_frames.set_block_signals(false)
	_sync_marker_navigation()


func _sync_marker_navigation() -> void:
	_action_state(_marker_previous, "再生位置より前に目印がありません。" if _adjacent_marker(-1) < 0 else "", "前の目印へ移ります。")
	_action_state(_marker_next, "再生位置より後ろに目印がありません。" if _adjacent_marker(1) < 0 else "", "次の目印へ移ります。")


func _outside_memo(marker: Dictionary) -> bool:
	return marker.get("kind") == Clock.KIND_MEMO and marker.time >= shot.duration


func _adjacent_marker(direction: int) -> int:
	var result := -1
	var nearest := INF
	var markers := _markers()
	for i in markers.size():
		if _outside_memo(markers[i]):
			continue
		var distance := (float(markers[i].time) - time) * direction
		if distance > MARKER_TIME_EPSILON and distance < nearest:
			result = i
			nearest = distance
	return result


func _jump_marker(direction: int) -> void:
	_select_marker(_adjacent_marker(direction))


func _select_marker(index: int) -> void:
	var markers := _markers()
	if index < 0 or index >= markers.size():
		return
	_marker_index = index
	pause()
	_refresh_markers()
	if not _outside_memo(markers[index]):
		seek_display(float(markers[index].time))


func _mark_current_frame() -> void:
	if not shot.is_empty():
		var frame := _timeline.frame_range._frame(_timeline, time)
		preload("cutscene_mark_dialog.gd").open(self, frame / MARKER_FPS)


func _add_marker() -> void:
	_add_marker_at(time, "目印 %d" % (_markers().size() + 1))


func _add_marker_at(at: float, memo: String) -> void:
	var before := _edit_view()
	pause()
	var markers := _markers()
	var marker := {"name": memo, "time": at}
	if at >= shot.duration:
		marker.kind = Clock.KIND_MEMO
	if memo.is_empty():
		marker.name = "目印 %d" % (markers.size() + 1)
		marker.no_memo = true
	markers.append(marker)
	shot.markers = markers
	_marker_index = markers.size() - 1
	_markers_changed("目印を追加", before)


func _edit_mark_memo(index: int, memo: String) -> void:
	var marker: Dictionary = _markers()[index]
	if memo == ("" if marker.get("no_memo", false) else marker.name):
		return
	var before := _edit_view()
	_marker_index = index
	if memo.is_empty():
		marker.name = "目印 %d" % (index + 1)
		marker.no_memo = true
	else:
		marker.name = memo
		marker.erase("no_memo")
	_markers_changed("マークのメモを変更", before)


func _toggle_mark_lock(index: int) -> void:
	var marker: Dictionary = _markers()[index]
	var before := _edit_view()
	if marker.get("locked", false):
		marker.erase("locked")
	else:
		marker.locked = true
	_markers_changed("マークのロックを切り替え", before)


func _rename_marker(value: String) -> void:
	var markers := _markers()
	if _marker_index < 0 or _marker_index >= markers.size():
		return
	var marker: Dictionary = markers[_marker_index]
	var title := value.strip_edges()
	if title.is_empty():
		_marker_name.text = String(marker.name)
	elif title != marker.name:
		var before := _edit_view()
		marker.name = title
		marker.erase("no_memo")
		_markers_changed("目印の名前を変更", before)


func _stop_position_conflict(at: float, excluded: int) -> Dictionary:
	var markers := _markers()
	for index in markers.size():
		if index != excluded and markers[index].get("kind") == Clock.KIND_STOP and float(markers[index].time) == at:
			return markers[index]
	return {}



func _marker_conflict_text(conflict: Dictionary) -> String:
	return "%.3f秒には『%s』のクリック待ちがあります。" % [float(conflict.time), String(conflict.name)]


func _show_marker_conflict(conflict: Dictionary) -> void:
	_marker_conflict_notice.text = _marker_conflict_text(conflict)
	_marker_conflict_notice.show()

func _change_marker_kind(index: int) -> void:
	if _marker_index < 0:
		return
	var marker: Dictionary = _markers()[_marker_index]
	var is_stop := index == 1
	if _outside_memo(marker):
		return
	var conflict := _stop_position_conflict(float(marker.time), _marker_index) if is_stop else {}
	if not conflict.is_empty():
		_refresh_markers()
		_marker_kind.tooltip_text = TEXT_DUPLICATE_STOP
		_show_marker_conflict(conflict)
		return
	_marker_kind.tooltip_text = ""
	var before := _edit_view()
	marker.kind = Clock.KIND_STOP if is_stop else Clock.KIND_LABEL
	if not is_stop:
		marker.erase("preview_wait")
		marker.erase("auto")
		marker.erase("auto_wait")
	_markers_changed(TEXT_MARKER_KIND, before)


func _change_marker_wait(seconds: float) -> void:
	if _marker_index < 0 or not _marker_wait.editable:
		return
	var before := _edit_view()
	_markers()[_marker_index].preview_wait = seconds
	_markers_changed(TEXT_PREVIEW_WAIT, before)


func _move_selected_marker(at: float) -> void:
	_move_marker(_marker_index, at)


func _move_marker(index: int, at: float, before: Dictionary = {}) -> void:
	var markers := _markers()
	if index < 0 or index >= markers.size() or markers[index].get("locked", false):
		return
	var from_ruler := not before.is_empty()
	if not from_ruler:
		before = _edit_view()
	var memo: bool = markers[index].get("kind") == Clock.KIND_MEMO
	at = maxf(0.0, at) if memo else clampf(at, 0.0, float(shot.duration))
	var conflict := _stop_position_conflict(at, index) if markers[index].get("kind") == Clock.KIND_STOP else {}
	if not conflict.is_empty():
		_refresh_markers()
		_marker_kind.tooltip_text = TEXT_DUPLICATE_STOP
		if from_ruler:
			_timeline._show_marker_stop_notice(at, _marker_conflict_text(conflict))
		else:
			_show_marker_conflict(conflict)
		return
	_marker_kind.tooltip_text = ""
	_marker_conflict_notice.hide()
	pause()
	if (not from_ruler and not memo) or markers[index].get("kind") == Clock.KIND_STOP:
		seek(at)
	if absf(float(markers[index].time) - at) > MARKER_TIME_EPSILON:
		markers[index].time = at
		_markers_changed("目印を移動", before)


func _delete_marker(index := -1) -> void:
	var markers := _markers()
	if index < 0:
		index = _marker_index
	if index < 0 or index >= markers.size():
		return
	var before := _edit_view()
	markers.remove_at(index)
	if markers.is_empty():
		shot.erase("markers")
	_marker_index = -1
	_markers_changed("目印を削除", before)


# 目印だけでは素材の解析や演出の組み直しを必要としない。
func _markers_changed(label: String, before: Dictionary) -> void:
	_refresh_markers()
	seek(time)
	_timeline.queue_redraw()
	_queue_edit(label, before)


# 目印のフレーム表示と同じ60フレーム/秒を使う。再生中の操作は一時停止してから移動する。
func _step_timeline_frame(direction: int) -> void:
	pause()
	seek_display(time + float(direction) / MARKER_FPS)


# 境界と現在の選択を、その場で読める操作の説明に反映する。
func _sync_timeline_transport() -> void:
	var duration := float(shot.get("duration", 0.0))
	_action_state(_frame_previous, "すでに演出の先頭です。" if time <= 0.0 else "",
		"1コマ戻ります。1秒は60コマです。")
	_action_state(_frame_next, "すでに演出の末尾です。" if time >= duration else "",
		"1コマ進みます。1秒は60コマです。")
	var track := _current()
	var reason := ""
	if track.is_empty() or channel.is_empty():
		reason = "キーを追加する帯と項目を先に選んでください。"
	elif track.get("locked", false):
		reason = "鍵をかけた帯にキーを追加できません。"
	elif not _time_in_track(track, time):
		reason = "再生位置を選んだ帯の中に移してください。"
	_action_state(_toolbar_add_key, reason, "選んだ項目のキーを再生位置に追加します。")


func _show_aux_bars(show_bars: bool) -> void:
	_transport_bar.visible = show_bars
	_timeline_actions.visible = show_bars
	if _inspector != null:
		_inspector.refresh()


func _focus_seek() -> void:
	preload("cutscene_seek_dialog.gd").open(self)


# 秒・コマ番号・「秒:コマ」を読み、場面の中なら一時停止してそこへ移る。読めない・場面の外なら理由を出して動かさない。
func seek_text(text: String) -> bool:
	var parsed := Units.parse_position(text, int(_timeline.ruler_frames), MARKER_FPS)
	var seconds: float = parsed.seconds
	if seconds < 0.0:
		_show_track_status(String(parsed.reason))
		return false
	var duration := float(shot.get("duration", 0.0))
	if seconds > duration + 0.000001:
		_show_track_status("場面の長さ（%.2f 秒）より後には移れません。" % duration)
		return false
	pause()
	seek_display(seconds, true)
	_timeline.reveal_time(seconds)
	_timeline.queue_redraw()
	_show_track_status("")
	return true


func pause() -> void:
	WavColdPreview.lane().cancel(get_instance_id())
	if _playing:
		_set_playing(false)
		_render_time()


# 選択画面で止まったときの下見の待ち：帯の preview_wait。
func _preview_wait_of(marker: Dictionary) -> float:
	if marker.has("choice"):
		var track := _choice_track(String(marker.choice))
		if not track.is_empty():
			return float(Choice.filled_properties(track.get("properties", {})).preview_wait)
	return float(marker.get("preview_wait", Clock.DEFAULT_WAIT))


func _choice_track(id: String) -> Dictionary:
	for track: Dictionary in shot.get("tracks", []):
		if track.get("id") == id and track.get("kind") == Choice.KIND:
			return track
	return {}


# 下見の待ちを終える。選択画面なら preview_pick の項目を選んだことにして、行き先の目印へ飛ぶ。
func _release_preview_wait() -> void:
	var index := _preview_clock.next_stop
	var marker: Dictionary = _preview_markers[index] if index < _preview_markers.size() else {}
	var track := _choice_track(String(marker.get("choice", ""))) if marker.has("choice") else {}
	if track.is_empty():
		Clock.release(_preview_clock)
		return
	if not _preview_hold.is_empty():
		_finish_preview_hold()
		return
	var properties := Choice.filled_properties(track.get("properties", {}))
	var pick := clampi(int(properties.preview_pick), 0, track.items.size() - 1)
	_preview_clock.choices[String(properties.result_name) if not String(properties.result_name).is_empty() else String(track.id)] = String(track.items[pick].value)
	# 選んだ見た目へ変わるあいだ（selected.duration）止まったまま見せてから、行き先へ飛ぶ。
	_preview_hold = {"track": String(track.id), "pick": pick, "left": ChoicePlay.selected_seconds(track, pick)}
	if float(_preview_hold.left) <= 0.0:
		_finish_preview_hold()


var _preview_hold := {}


func _finish_preview_hold() -> void:
	var track := _choice_track(String(_preview_hold.get("track", "")))
	var pick := int(_preview_hold.get("pick", 0))
	_preview_hold = {}
	if track.is_empty():
		Clock.release(_preview_clock)
		return
	var goto := String(track.items[pick].get("goto", ""))
	var target := Clock.label_time(shot, goto) if not goto.is_empty() else -1.0
	if target >= 0.0:
		Clock.jump(_preview_clock, _preview_stops, target)
		_preview_audio_seek = true
	else:
		Clock.release(_preview_clock)


# 次の採時は時刻を指定した移動なので、音の響きを残さない。
var _preview_audio_seek := false


# 下見で選択画面に止まっているあいだ、カーソル（または選んだ項目）を舞台に出す。
func _sync_preview_choice() -> void:
	var marker: Dictionary = {}
	if _preview_clock.waiting and _preview_clock.next_stop < _preview_markers.size():
		marker = _preview_markers[_preview_clock.next_stop]
	var track := _choice_track(String(marker.get("choice", ""))) if marker.has("choice") else {}
	if track.is_empty():
		_preview_hold = {}
		_canvas.set_choice_state({})
		return
	var properties := Choice.filled_properties(track.get("properties", {}))
	_canvas.set_choice_state({"track": String(track.id), "cursor": int(properties.default_index),
		"selected": int(_preview_hold.get("pick", -1)) if not _preview_hold.is_empty() else -1})


func _stop_preview() -> void:
	if _play_start < 0.0 or shot.is_empty():
		return
	_set_playing(false)
	seek(_play_start)
	_timeline.reveal_time(time)


func _play_stop() -> void:
	if _playing:
		_stop_preview()
	else:
		_toggle()


func _toggle() -> void:
	if WavColdPreview.lane().consume_press(self):
		return
	if _playing and _preview_clock.waiting:
		_release_preview_wait()
		_process(0.0)
		return
	if not _playing and time >= shot.duration:
		seek(0.0)
	if _playing:
		pause()
		ObjectSelection.follow(self, time)
		return
	var span := _preview_span()
	if span.y > 0.0 and (time < span.x - 0.000001 or time >= span.y - 1.0 / _timeline.FPS - 0.000001):
		seek(span.x)
	var track := _wav_cold_preview_track()
	if not track.is_empty():
		var key := Rig.image_path(Canvas.SOURCE_BASE, String(track.source))
		if not _canvas._sounds.has(key):
			var meta := WavColdPreview.admission(key)
			if not meta.is_empty() and Cuts._media_time(track, time) < float(meta.seconds):
				var context := {"shot": shot, "clock": _preview_clock, "at": time, "track": track.duplicate(true),
					"canvas": _canvas.get_instance_id(), "window": _canvas.get_window().get_instance_id(), "key": key}
				WavColdPreview.lane().begin(self, _canvas, context, meta)
				return
	_start_preview_playback_now()


func _start_preview_playback_now() -> void:
	_set_playing(true)
	_render_time()


func _wav_cold_preview_track() -> Dictionary:
	if not is_visible_in_tree() or _playing or _canvas == null or _canvas.get_window() == null \
			or _media_import_thread != null or not _preview_stops.is_empty() \
			or not _preview_hidden_ids.is_empty() or not _preview_muted_ids.is_empty() or not _preview_solo_id.is_empty():
		return {}
	var found := {}
	for track: Dictionary in shot.get("tracks", []):
		var kind: String = track.get("kind", "")
		if kind in [Cuts.COMPOSITION, Cuts.FRAME_CLIP, "video", "message_window", "audio_buffer"] \
				or track.has("voice") or track.has("clear_audio_buffer"):
			return {}
		if kind != "audio":
			continue
		if not found.is_empty() or track.get("audio_effects", []) != [] or track.get("loop", false) \
				or not track.get("source") is String or String(track.source).is_empty():
			return {}
		found = track
	if found.is_empty() or time < float(found.start) or time >= float(found.end) or Cuts._media_time(found, time) < 0.0:
		return {}
	return found


func _wav_cold_preview_current(context: Dictionary) -> bool:
	return is_same(context.shot, shot) and is_same(context.clock, _preview_clock) and context.at == time \
		and not _wav_cold_preview_track().is_empty() and context.track == _wav_cold_preview_track() \
		and context.canvas == _canvas.get_instance_id() and context.window == _canvas.get_window().get_instance_id()


func _wav_cold_preview_resume(context: Dictionary, meta: Dictionary, ready: Dictionary) -> void:
	var key: String = context.key
	if not _canvas._sounds.has(key) and not ready.is_empty() \
			and String(ready.source) == String(meta.source) and int(ready.size) == int(meta.size) \
			and int(ready.mtime) == int(meta.mtime) and WavPrepared.new().matches_source(key, ready):
		_canvas._sounds[key] = ready.stream
	_start_preview_playback_now()


func _set_playing(enabled: bool) -> void:
	var flush_log := _playing and not enabled and is_instance_valid(_edit_log) and _edit_log.is_processing()
	if enabled and not _playing:
		_play_start = time
		follow_suspended = false
	_playing = enabled
	if flush_log:
		# 次の再生が同じ処理フレームに始まっても、停止した再生の保留はここで確定する。
		_edit_log._refresh_messages()
	_play.text = "Ⅱ" if _playing else "▶"
	_play.tooltip_text = ("再生を一時停止します。" if _playing else "演出を再生します。") + TEXT_SPACE_HINT
	set_process(_playing)
	_sync_script_sound()


# 台本の効果音は、下見の再生中と「マウスとキーを試す」が入の時だけ鳴らす。
func _sync_script_sound() -> void:
	# 別の場面を開いた直後（切に戻る前のコマ）は「試す」に数えない。
	var mouse: Control = _preview_row.mouse
	_canvas.set_script_sound(_playing or (mouse.toggle.button_pressed and is_same(mouse._shot, shot)))


func _process(delta: float) -> void:
	var was_waiting := bool(_preview_clock.waiting)
	# 速度は作品の時刻にだけ掛け、クリック待ちの秒数は実時間のまま数える。
	var step := delta if was_waiting else delta * preview_speed
	var span := _preview_span()
	if not was_waiting and span.y > 0.0 and _preview_clock.t + step >= span.y - 0.000001 \
			and not (_preview_clock.next_stop < _preview_stops.size() and _preview_stops[_preview_clock.next_stop] < span.y):
		# 終了の時刻は描かない。範囲外の字幕や音を一度も出さずに、折り返すか止める。
		# 帯の終わりの待ちは終了のわずか手前にあるので、上の条件で先に止まる。
		_leave_preview_span(span)
		return
	Clock.advance(_preview_clock, _preview_stops, float(shot.duration), step)
	time = _preview_clock.t
	if not _preview_hold.is_empty() and _preview_clock.waiting:
		_preview_hold.left = float(_preview_hold.left) - delta
		if float(_preview_hold.left) <= 0.0:
			_finish_preview_hold()
		time = _preview_clock.t
	elif _preview_clock.waiting and not _manual_preview_wait_at_stop() \
			and _preview_clock.waits[_preview_clock.next_stop] >= _preview_waits[_preview_clock.next_stop]:
		_release_preview_wait()
		time = _preview_clock.t
	# 選択肢の行き先などで範囲の外へ出たら、描く前に折り返すか止める。
	if span.y > 0.0 and not _preview_clock.waiting and (time < span.x - 0.000001 or time >= span.y) \
			and not (_preview_clock.finished and span.y >= float(shot.duration) and not preview_repeat):
		_leave_preview_span(span)
		return
	if _preview_clock.finished:
		_set_playing(false)
	elif _preview_clock.waiting:
		if not was_waiting:
			_follow_playhead()
		_play.text = "続ける"
		_play.tooltip_text = TEXT_RESUME_WAIT + "\n" + ("クリックするまでこの位置で待ちます。" \
			if _manual_preview_wait_at_stop() else TEXT_PREVIEW_WAIT_HELP)
	else:
		_play.text = "Ⅱ"
		_play.tooltip_text = "再生を一時停止します。" + TEXT_SPACE_HINT
		_follow_playhead()
	_render_time()


func _leave_preview_span(span: Vector2) -> void:
	if preview_repeat:
		seek(span.x)
		_follow_playhead()
	else:
		seek(maxf(span.x, span.y - 1.0 / _timeline.FPS))
		pause()


# 下見で流す区間 [x, y)。範囲も繰り返しも指定が無ければ y は -1（今までどおり最後まで）。
func _preview_span() -> Vector2:
	var duration := float(shot.get("duration", 0.0))
	var frames: RefCounted = _timeline.frame_range
	if preview_in_range and frames.anchor >= 0:
		return Vector2(frames.endpoint(_timeline, true) / float(_timeline.FPS),
			minf(duration, (frames.endpoint(_timeline, false) + 1) / float(_timeline.FPS)))
	return Vector2(0.0, duration) if preview_repeat else Vector2(0.0, -1.0)


# 1倍以外では音を作品の時刻に合わせられないため、下見の音を止めて画面に「無音」と出す。
func set_preview_speed(value: float) -> void:
	preview_speed = value
	_canvas.preview_speed = value
	_scene_player.surface.preview_speed = value
	_preview_row.sync_speed(value)
	if not shot.is_empty():
		_render_time()


# #1209：再生線が横の表示の外に出たときだけ、再生線が左寄りに来るよう送る。
func _follow_playhead() -> void:
	if _follow_play == null or not _follow_play.button_pressed or follow_suspended or not _playing:
		return
	var visible: float = _timeline._visible_duration()
	if time < _timeline._view_start or time > _timeline._view_start + visible:
		_timeline._view_start = time - visible * 0.1
		_timeline.clamp_view()
		_timeline.queue_redraw()


func add_track(kind: String, insert_at := -1, as_effect := false) -> void:
	if kind in Cuts.FilterObjects.KINDS:
		return
	var filter_name := kind if Cuts.FilterObjects.Fields.ROWS.has(kind) else ""
	if not filter_name.is_empty():
		kind = Cuts.FilterObjects.kind_for(filter_name, as_effect)
	var output := kind in ["particle_output", "camera_particle_output"]
	var camera_output := kind == "camera_particle_output"
	if output:
		kind = Cuts.PARTICLE
	var audio_buffer := kind == "audio_buffer"
	if audio_buffer:
		kind = "audio"
	var video := kind == "video"
	var figure := kind == "figure"
	var is_model := kind == "model_object"
	var source_type := kind if Cuts.FRAME_SOURCE_NAMES.has(kind) or Custom.Fields.NAMES.has(kind) else ""
	var media := video or figure or is_model or not source_type.is_empty()
	if media:
		kind = Cuts.FRAME_CLIP
	if not Cuts.KINDS.has(kind):
		return
	if kind == Cuts.COMPOSITION:
		_choose_composition({}, insert_at)
		return
	if kind == Cuts.REGION_GRAYSCALE and _has_grayscale():
		return
	if REGION_EFFECTS.has(kind) and _region_effect_count(kind) >= int(REGION_EFFECTS[kind].limit):
		return
	var before := _edit_view()
	var track := _new_track(kind)
	if not filter_name.is_empty():
		Cuts.FilterObjects.initialize(track, filter_name)
	if audio_buffer:
		track.clear_audio_buffer = true
	if is_model or figure or not source_type.is_empty():
		track.properties = {"x": Cuts.STAGE_SIZE.x * 0.5, "y": Cuts.STAGE_SIZE.y * 0.5, "scale": 1.0}
	if not source_type.is_empty():
		track.frame_source = {"type": source_type}
		if Custom.Fields.NAMES.has(source_type):
			Custom.initialize(track)
		elif Cuts.ScreenEffects.PROPS.has(source_type):
			Cuts.ScreenEffects.initialize(track)
		elif source_type == "frame_buffer":
			track.frame_source.merge({"keep_alpha": true, "clear_buffer": false})
	elif is_model:
		track.model_object = {"file": "", "adjust": false}
	elif figure:
		track.figure = {"type": "円", "rounded": false}
		for prop: String in Cuts.FIGURE_FIELDS:
			track.properties[prop] = Cuts.FIGURE_FIELDS[prop][4]
	elif video:
		VideoObject.initialize(track,Cuts.STAGE_SIZE * 0.5)
	elif kind == Cuts.REGION_GRAYSCALE:
		track.region = Cuts.GRAYSCALE_DEFAULT_RECT.duplicate()
		track.enabled = true
	elif REGION_EFFECTS.has(kind):
		track.region = REGION_EFFECTS[kind].default_rect.duplicate()
		track.enabled = true
	elif kind == Cuts.PARTICLE:
		track.emitter = Cuts.EMITTER_DEFAULT.duplicate()
		if output:
			track.particle_output = ParticleOutput.create(camera_output)
			track.properties.color = "#ffffffff"
	elif kind == "text":
		track.properties.text = "テキスト"
	elif kind == Choice.KIND:
		track.properties = Choice.default_properties()
		track.properties.title = "どちらへ進む？"
		track.items = [Choice.default_item(0, 2, "item_1", "項目1"), Choice.default_item(1, 2, "item_2", "項目2")]
		var length := minf(1.0, float(shot.duration))
		track.start = clampf(time, 0.0, float(shot.duration) - length)
		track.end = track.start + length
	elif kind == Cuts.GPU_PARTICLE:
		track.gpu = {"emitter": {"kind": "point"}}
	var index := _place_new_track(track, insert_at)
	if index < 0:
		return
	# 時間制御(オブジェクト)の位置は、置いた長さで 0→長さ（普通の速さ）にする。
	Cuts.ObjectControl.seed_track(shot.tracks[index])
	if kind == Choice.KIND:
		_choice_item = 0
	_update_kind_choice()
	_settings_open = true
	select_track(index)
	_changed(_object_kind_name(track) + "を追加" if media or audio_buffer or output or not filter_name.is_empty() else "トラックを追加（%s）" % Cuts.KINDS[kind], before)


# #1220：選んでいる帯（主選択）の行を、タイムラインの縦の表示範囲に入れる。見えていれば動かさない。
func reveal_selected_band() -> bool:
	return _reveal_track(selected)


# 検査で鍵がかかった帯を開くときにも、その帯の行を表示範囲に入れる。
func _reveal_track(index: int) -> bool:
	if _display != 0 or index < 0 or index >= shot.get("tracks", []).size():
		return false
	if index >= _timeline._band_slots.size():
		return false
	var row: int = _timeline._band_slots[index]
	var top: float = _timeline.HEADER + row * _timeline.row_height
	var bottom: float = top + _timeline.row_height
	var view := float(_timeline_scroll.scroll_vertical)
	var height := _timeline_scroll.size.y
	if top < view + _timeline.HEADER:
		_timeline_scroll.scroll_vertical = int(maxf(0.0, top - _timeline.HEADER))
	elif bottom > view + height:
		_timeline_scroll.scroll_vertical = ceili((bottom - height) / _timeline.row_height) * roundi(_timeline.row_height)
	return true


# #1213：再生位置から既定の長さ（最後を越えるなら最後まで）のテキストを足し、選ぶ。再生位置は動かさない。
func add_short_text() -> void:
	if shot.is_empty():
		return
	var duration := float(shot.duration)
	var finish := minf(time + SHORT_TEXT_LENGTH, duration)
	if finish - time < TRACK_MIN_LENGTH:
		_show_track_status("場面の最後なので、ここからはテキストを置けません。再生位置を前に戻してください。")
		return
	var before := _edit_view()
	var track := _new_track("text")
	track.properties.text = "テキスト"
	track.start = time
	track.end = finish
	var index := _place_new_track(track)
	if index < 0:
		return
	_update_kind_choice()
	_settings_open = true
	select_track(index)
	_show_track_status("")
	_changed("トラックを追加（%s・再生位置から）" % Cuts.KINDS["text"], before)
	# 入れ子の上限で取り消された追加は、同じ番号の元の帯を表示しない。
	if index < shot.tracks.size() and is_same(shot.tracks[index], track):
		_reveal_track(index)


# 選んだ場面に、手動の追加と同じ長さ・初期値の帯を作る。
func _new_track(kind: String, source := "", model := {}) -> Dictionary:
	var document := shot if model.is_empty() else model
	var track := {"id": _id(kind, document), "kind": kind, "start": 0.0, "end": document.duration,
		"source": source, "properties": {}, "keys": {}}
	if kind == "text":
		track.properties.text_size = 40.0
		track.text_style = {"anchor":0, "plain_default":true}
	elif kind == "portrait":
		# AviUtl2 の画像ファイルと同じく、新しく置く立ち絵は画面（シーンの枠）の中央に出す。
		# 一枚絵は絵の中央が基準点なので、絵の真ん中が画面の真ん中に来る。
		track.properties.x = Cuts.STAGE_SIZE.x * 0.5
		track.properties.y = Cuts.STAGE_SIZE.y * 0.5
	return track


var _last_placed := -1

# 新しい帯を段に置く。右クリックの「物の追加」なら、その段と時間に置く。
# それ以外は、使っている段の一番下（＝一番手前）に新しい段を作って置く。
# insert_at（配列の位置）は「その帯の段に新しい段を差し込む」意味にする。
func _place_new_track(track: Dictionary, insert_at := -1) -> int:
	var shift_at := 0
	var changes := {}
	if not _pending_place.is_empty():
		track.layer = int(_pending_place.layer)
		track.start = float(_pending_place.start)
		track.end = float(_pending_place.end)
		_pending_place = {}
	elif insert_at >= 0 and insert_at < shot.tracks.size() \
			and Layers.can_shift_down(shot, Layers.of(shot, shot.tracks[insert_at])):
		shift_at = Layers.of(shot, shot.tracks[insert_at])
		track.layer = shift_at
		for member: Dictionary in shot.tracks:
			var layer := Layers.of(shot, member)
			if layer >= shift_at:
				changes[member.id] = {"layer": layer + 1}
	else:
		var layer := _append_track_layer(shot, track)
		if layer <= 0:
			_show_track_status("追加できる空き段がありません。")
			return -1
		track.layer = layer
	if not _allow_clip_edit(changes, [], [track]):
		return -1
	Layers.normalize(shot)
	if shift_at > 0:
		Layers.shift_from(shot, shift_at, 1)
		_shift_empty_preview(shift_at, 1)
	shot.tracks.append(track)
	Layers.sort(shot)
	_last_placed = shot.tracks.find(track)
	return _last_placed


# 最後の段まで使っているときは、重ならない一番手前の空き段を探す。
static func _append_track_layer(model: Dictionary, track: Dictionary) -> int:
	var layer := clampi(Layers.max_layer(model) + 1, Layers.LAYER_MIN, Layers.LAYER_HARD_MAX)
	var start := float(track.start)
	var end := float(track.end)
	return Layers.free_layer(model, start, end) if Layers.reserved(model, layer) or Layers.overlaps(model, layer, start, end) else layer


# 空き時間が短い場合も、表示や選択の操作は使える。
func _open_add_menu(layer: int, at: float, ctrl_pressed := false) -> void:
	var span := Layers.free_span(shot, layer, at, 3.0)
	var can_place := not span.is_empty() and span[1] - span[0] >= TRACK_MIN_LENGTH
	var popup := preload("cutscene_blank_menu.gd").build(self, layer, at, can_place, ctrl_pressed)
	popup.popup_hide.connect(popup.queue_free)
	_panel_layout.popup_at_panel(popup, "timeline")


func _add_at_layer(kind: String, layer: int, at: float, as_effect := false) -> void:
	var span := Layers.free_span(shot, layer, at, 3.0)
	if span.is_empty() or span[1] - span[0] < TRACK_MIN_LENGTH:
		return
	if kind == Cuts.COMPOSITION:
		_choose_composition({}, -1, [], {"layer": layer, "at": at})
		return
	_pending_place = {"layer": layer, "start": span[0], "end": span[1]}
	add_track(kind, -1, as_effect)
	_pending_place = {}


# 配置だけを開いたときは編集対象を変えない。
func _open_band_menu(index: int, clicked := -1.0, explicit_selection := false, pointed := {}) -> void:
	var popup := preload("cutscene_band_menu.gd").build(self, index, clicked, explicit_selection, pointed)
	popup.popup_hide.connect(popup.queue_free)
	_panel_layout.popup_at_panel(popup, "timeline")


# この編集面が受けたドロップだけを処理する。
func _drop_portraits(paths: PackedStringArray) -> void:
	if not is_visible_in_tree() or shot.is_empty():
		return
	var owner_window := get_window()
	var exclusive := owner_window.get_last_exclusive_window()
	if exclusive != null and exclusive != owner_window:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered != self and not is_ancestor_of(hovered):
		return
	if preload("cutscene_scene_file.gd").drop_on_list(self,owner_window,paths):
		return
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	_import_dropped_media(paths, MediaPosition.from_window(_timeline, owner_window))


func _drop_panel_media(paths: PackedStringArray) -> void:
	if not preload("cutscene_scene_file.gd").drop_on_list(self,_panel_layout.drop_window,paths):
		_import_dropped_media(paths, MediaPosition.from_window(_timeline, _panel_layout.drop_window))


# 静止画だけならその場で読み込み、音声や動画がある場合は別スレッドで確認する。
func _import_dropped_media(paths: PackedStringArray, target := {}) -> void:
	if shot.is_empty():
		return
	var extensions := Canvas.IMAGE_EXTENSIONS + Canvas.AUDIO_EXTENSIONS + MediaImport.INPUT_FORMATS.keys() + PsdImport.EXTENSIONS
	var files := DropPaths.collect(paths, extensions + ["object"])
	if files.is_empty():
		return
	if _media_import_thread != null:
		_show_track_status("素材を取り込み中です。")
		return
	var aliases := Array(files).filter(func(path: String) -> bool: return path.get_extension().to_lower() == "object")
	if not aliases.is_empty():
		if aliases.size() != files.size():
			_show_track_status("エイリアスと素材は別々にドロップしてください。")
			return
		preload("cutscene_alias.gd").add_files(self, PackedStringArray(aliases), target.get("layer", _paste_layer()), target.get("at", time))
		return
	var job := MediaDropJob.new()
	if files.size() == 1 and paths.size() == 1 and WavPrepared.resolved(paths[0]) == files[0] \
			and files[0].get_extension().to_lower() == "wav" and not target.has("video_id") \
			and target.has("layer") and target.has("at") and not _timeline._wav_reading():
		job.wav_view = _timeline._wav_window(float(target.at), 0.0)
		job.wav_previous = _wav_drop_seed
	var needs_worker := Array(files).any(func(path: String) -> bool:
		return path.get_extension().to_lower() not in Canvas.IMAGE_EXTENSIONS)
	if not needs_worker:
		var result := job.read(files, files.size())
		if not String(result.problem).is_empty():
			_show_track_status(result.problem)
		else:
			_apply_dropped_media(result.entries, false, target)
		return
	var capacity: int = Cuts.COMPOSITION_MAX_TRACKS - shot.tracks.size()
	if target.has("video_id"):
		capacity = 2  # 既存帯の映像と付属音声を差し替える。追加の段は使わない。
	if files.size() > capacity:
		_show_track_status(MediaDropJob.TRACK_LIMIT_MESSAGE)
		return
	var worker := Thread.new()
	# ドロップ時の選択を保持する。位置指定なしの取り込みとファイル差し替えは従来どおり。
	var separate: bool = not target.has("layer") or _timeline.separate_video_audio
	if worker.start(job.read.bind(files, capacity, separate)) != OK:
		_show_track_status("素材の取り込みを開始できませんでした。")
		return
	_media_import_job = job
	_media_import_thread = worker
	_media_import_shot = shot
	_media_import_model = shot.duplicate(true)
	_media_import_target = target.duplicate()
	# 位置指定なしの空辞書は維持し、受理前から単独だった座標付きOggだけ印を付ける。
	if target.has("layer") and target.has("at") and not target.has("video_id") \
			and files.size() == 1 and paths.size() == 1 and WavPrepared.resolved(paths[0]) == files[0] \
			and files[0].get_extension().to_lower() == "ogg":
		_media_import_target["direct_vorbis_path"] = files[0]
	if target.has("layer"):
		_media_import_target.separate_audio = separate
		_media_import_target.adjust_scene = _timeline.adjust_scene_by_drop and shot.tracks.is_empty() and files.size() == 1
	_media_import_timer.start()
	_show_track_status("素材を取り込み中です。")


# 別の場面を開いた場合は、変換中の処理が戻っても帯を追加しない。
func _cancel_media_import() -> void:
	if _media_import_job != null:
		_media_import_job.cancel()
		if not _media_import_shot.is_empty():
			_show_track_status("")
	_media_import_shot = {}
	_media_import_model = {}
	_media_import_target = {}


# 操作中の編集面を止めずに完了を待ち、別の編集が入った場合は変換物を片付ける。
func _poll_media_import() -> void:
	if _media_import_thread.is_alive():
		return
	_media_import_timer.stop()
	var result: Dictionary = _media_import_thread.wait_to_finish()
	_media_import_thread = null
	_media_import_job = null
	var current := is_same(shot, _media_import_shot) and not shot.is_empty()
	var unchanged := current and shot == _media_import_model
	var target := _media_import_target
	_media_import_shot = {}
	_media_import_model = {}
	_media_import_target = {}
	if unchanged and String(result.problem).is_empty() and _apply_dropped_media(result.entries, true, target):
		return
	MediaDropJob.discard(result.entries)
	if current and not unchanged:
		_show_track_status("場面が変わったため、素材を取り込みませんでした。")
	elif current and not String(result.problem).is_empty():
		_show_track_status(result.problem)


# 編集面を閉じても、場面の外で変換の終了と素材の回収を待てるようにする。
func _exit_tree() -> void:
	if _media_import_thread != null:
		_media_import_job.cancel()
		_media_import_job.reap(_media_import_thread, get_tree())
		_media_import_thread = null
		_media_import_job = null
		_media_import_timer.stop()
		_media_import_shot = {}
		_media_import_model = {}
		_media_import_target = {}


# 複製に段と時間を割り当て、全部置けた場合だけ、場面と履歴に反映する。
func _apply_dropped_media(entries: Array[Dictionary], has_audio_or_video: bool, target := {}) -> bool:
	if target.has("video_id"):
		return VideoObject.apply(self,entries,target.video_id)
	var model := shot.duplicate(true)
	Layers.normalize(model)
	var has_psd := entries.any(func(entry: Dictionary) -> bool: return entry.has("psd"))
	var additions: Array[Dictionary] = []
	var primary: Dictionary
	for entry in entries:
		if entry.has("psd"):
			var first: int = model.tracks.size()
			var offset := (Cuts.STAGE_SIZE - Vector2(entry.size)) * 0.5
			if not _stage_psd_layers(model, entry.psd, offset):
				_show_track_status("PSDのレイヤーを順番どおりに置ける段がありません。")
				return false
			var expanded: Array = model.tracks.slice(first)
			additions.append_array(expanded)
			primary = expanded.back()
			continue
		var source := String(entry.source)
		var title := source.get_file().get_basename()
		var audio := String(entry.get("audio", ""))
		# 動画は音声の有無にかかわらず「動画ファイル」の物にする。GIF はコマ送りの帯のまま。
		var layer_video := entry.has("video")
		var separate_audio: bool = target.get("separate_audio", true)
		var tracks: Array[Dictionary] = []
		if entry.has("clip") or layer_video:
			var picture := _new_track(Cuts.FRAME_CLIP, "", model)
			if layer_video:
				VideoObject.initialize(picture, Cuts.STAGE_SIZE * 0.5)
				VideoObject.attach(picture, entry)
				picture.video.audio = not audio.is_empty() and not separate_audio
			else:
				picture.frame_clip = entry.clip
				picture.properties = {"x": Cuts.STAGE_SIZE.x * 0.5, "y": Cuts.STAGE_SIZE.y * 0.5, "scale": 1.0}
			picture.end = float(entry.duration)
			picture.name = title
			model.duration = maxf(float(model.duration), picture.end)
			tracks.append(picture)
		elif audio.is_empty():
			var picture := _new_track("portrait", ProjectSettings.localize_path(source), model)
			picture.end = target.get("still_length", shot.duration)
			picture.name = title
			tracks.append(picture)
		if not audio.is_empty() and (not layer_video or separate_audio):
			var sound := _new_track("audio", ProjectSettings.localize_path(audio), model)
			if not tracks.is_empty():
				sound.start = tracks[0].start
			sound.end = tracks[0].end if layer_video else float(sound.start) + float(entry.audio_duration)
			sound.name = title + ("（音声）" if entry.has("clip") or layer_video else "")
			model.duration = maxf(float(model.duration), sound.end)
			tracks.append(sound)
		for track in tracks:
			var layer := _psd_next_layer(model) if has_psd else _append_track_layer(model, track)
			if layer == 0:
				_show_track_status("素材を置ける空き段がありません。")
				return false
			track.layer = layer
			model.tracks.append(track)
			additions.append(track)
		primary = tracks[0]
	if additions.is_empty():
		return false
	if not target.is_empty():
		var placement := MediaPosition.arrange(model, additions, target, not has_psd and not has_audio_or_video)
		if not placement.is_empty():
			_show_track_status(placement)
			return false
	if has_psd:
		model.layer_order = "free"
		var problem := Cuts.validate(model)
		if problem.is_empty() and not String(_origin.get("event", "")).is_empty() and not String(_origin.get("node", "")).is_empty():
			problem = Composition.replacement_problem(model, _project, _origin)
		if not problem.is_empty():
			_show_track_status("PSDを取り込めません。" + problem)
			return false
	else:
		var problem := Cuts.clipping_problem(model)
		if not problem.is_empty():
			_show_track_status(problem)
			return false
	_finish_current_gesture()
	pause()
	var before := _edit_view()
	# 取り込みと配置の両方が成功してから、帯と同じ履歴にシーン設定を含める。
	if target.get("adjust_scene", false) and shot.tracks.is_empty() and entries.size() == 1 and entries[0].has("scene_format"):
		var settings := preload("cutscene_scene_dialog.gd")._settings(shot)
		settings.merge(entries[0].scene_format, true)
		shot.scene_settings = settings
	shot.duration = model.duration
	if has_psd:
		shot.layer_order = model.layer_order
	Layers.normalize(shot)
	shot.tracks.append_array(additions)
	Layers.sort(shot)
	_last_placed = shot.tracks.find(primary)
	_settings_open = true
	var first_wave := _adopt_wav_drop(entries, primary)
	if first_wave:
		_start_wav_inspector_wait()
	var direct_pcm_pair := false
	var previous_provisional_owner := _provisional_audio_end_owner
	_provisional_audio_end_owner = ""
	var original_ogg := String(target.get("direct_vorbis_path", ""))
	if not original_ogg.is_empty() and entries.size() == 1 and additions.size() == 1 \
			and primary.get("kind") == "audio" and entries[0].get("source") == original_ogg \
			and entries[0].get("audio") == original_ogg and _external_vorbis_identification(original_ogg):
		# 配置確定時に捨てる仮の照会だけを省き、従来どおり確定Canvasで開く。
		_provisional_audio_end_owner = String(primary.id)
	elif not first_wave and additions.size() == 2 and entries.size() == 2 and primary.get("kind") == "audio" \
			and entries.all(func(item: Dictionary) -> bool: return item.get("direct_pcm16_for_batch_end") == true) \
			and WavPrepared.resolved(String(entries[0].source)) != WavPrepared.resolved(String(entries[1].source)):
		direct_pcm_pair = true
		_provisional_audio_end_owner = String(primary.id)
	var previous_audio_end_commit := _audio_end_committing_media
	_audio_end_committing_media = true
	select_track(_last_placed)
	_provisional_audio_end_owner = previous_provisional_owner
	var label := "素材を帯として追加" if has_audio_or_video else "画像を立ち絵の帯として追加"
	_changed("PSDを編集できる帯として追加" if has_psd else label, before, true)
	_audio_end_committing_media = previous_audio_end_commit
	if direct_pcm_pair:
		_timeline.mark_short_wav_pair(additions[0], additions[1])
	if first_wave:
		_rebuild_wav_inspector_after_draw(_wav_inspector_generation, String(primary.id))
	return true


# 正の識別パケットだけを確認する。読みや再生の可否は変更しない。
static func _external_vorbis_identification(path: String) -> bool:
	if path.get_extension().to_lower() != "ogg" or ProjectSettings.localize_path(path).begins_with("res://") \
			or ResourceLoader.exists(path, "AudioStream"):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var page := file.get_buffer(27)
	if page.size() != 27 or page.slice(0, 4).get_string_from_ascii() != "OggS" \
			or page[4] != 0 or page[5] != 2 or page.decode_u32(18) != 0 or page[26] == 0:
		return false
	var lace := file.get_buffer(int(page[26]))
	if lace.size() != page[26] or lace[0] != 30:
		return false
	var ident := file.get_buffer(30)
	return ident.size() == 30 and ident[0] == 1 and ident.slice(1, 7).get_string_from_ascii() == "vorbis" \
		and ident.decode_u32(7) == 0 and ident[11] > 0 and ident.decode_u32(12) > 0 and ident[29] == 1


# 場面の配置と検査を通った単体WAVだけ、確定した時間と窓で再確認して渡す。
func _adopt_wav_drop(entries: Array[Dictionary], track: Dictionary) -> bool:
	if entries.size() != 1 or track.get("kind") != "audio":
		return false
	var entry: Dictionary = entries[0]
	var ready: Dictionary = entry.get("wav_prepared", {})
	var final_view := _timeline._wav_window(float(track.start), 0.0, float(track.end))
	if ready.is_empty():
		return false
	var same_view: bool = entry.get("wav_view", {}) == final_view
	if not same_view and (final_view.is_empty() or not ready.get("verified_pcm_snapshot", false) \
			or ready.get("snapshot_view_update", false) or not ready.get("stream") is AudioStreamWAV):
		return false
	if not WavPrepared.new().matches_source(String(track.source), ready):
		return false
	if not same_view:
		# 表示窓が変わっても検査済みPCMは渡す。旧窓の極値は渡さない。
		ready = ready.duplicate()
		ready.erase("peaks")
		ready.first = -1
		ready.end = -1
		ready.columns = 0
	ready.track_id = String(track.id)
	_wav_drop_seed = ready
	_timeline._reset_wav_view()
	_feed_wav_preview()
	return same_view


# Canvasリセットの後にだけ同じ実音のリソースを戻し、設定欄・再生の再読を避ける。
func _feed_wav_preview(track := {}) -> void:
	if _wav_drop_seed.is_empty():
		return
	var src: String = _wav_drop_seed.source
	if track.is_empty() or (track.get("kind") == "audio" and not track.has("clear_audio_buffer") \
			and WavPrepared.resolved(String(track.get("source", ""))) == src):
		_canvas._sounds[src] = _wav_drop_seed.stream


# 最初の切替だけ元の入力状態を控え、2件目の描画待ちが重なっても保持する。
func _start_wav_inspector_wait() -> void:
	_wav_inspector_generation += 1
	if _wav_inspector_waiting:
		return
	_wav_inspector_waiting = true
	var contents: ScrollContainer = _inspector.contents
	_wav_inspector_mode = contents.process_mode
	_wav_inspector_alpha = contents.modulate.a
	var focus := contents.get_viewport().gui_get_focus_owner()
	if focus != null and contents.is_ancestor_of(focus):
		focus.release_focus()
	contents.process_mode = Node.PROCESS_MODE_DISABLED
	contents.modulate.a = 0.0
	_release_detail_panels()
	_audio_source_end_info = null
	_audio_source_end_jump = null

# 旧選択の欄で編集させず、時間と帯の描画を先に済ませてから入力欄を取り替える。
func _rebuild_wav_inspector_after_draw(generation: int, id: String) -> void:
	if DisplayServer.get_name() == "headless" or not is_visible_in_tree():
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	if generation != _wav_inspector_generation or not _wav_inspector_waiting:
		return
	_clear_wav_inspector_wait()
	if _current().get("id", "") != id:
		_timeline._reset_wav_view()
	_rebuild()


func _clear_wav_inspector_wait() -> void:
	if not _wav_inspector_waiting:
		return
	_wav_inspector_waiting = false
	_wav_inspector_generation += 1
	_inspector.contents.process_mode = _wav_inspector_mode
	_inspector.contents.modulate.a = _wav_inspector_alpha


# PSDの兄弟は奥から手前へ、空き段に戻らず同じ順番で並べる。
static func _psd_next_layer(model: Dictionary) -> int:
	var next := Layers.max_layer(model) + 1
	while Layers.reserved(model, next):
		next += 1
	return next if Layers.valid_value(next) else 0


# レイヤーの配置はPSDの中心を舞台の中心に合わせ、グループでも同じ座標を使う。
func _stage_psd_layers(model: Dictionary, layers: Array, origin: Vector2) -> bool:
	var picture_ids := {}
	for layer: Dictionary in layers:
		var group := layer.has("children")
		var source := "" if group else ProjectSettings.localize_path(String(layer.source))
		var band := _new_track(Cuts.COMPOSITION if group else "portrait", source, model)
		band.name = String(layer.name) if not String(layer.name).is_empty() else "レイヤー %d" % (int(layer.index) + 1)
		band.layer = _psd_next_layer(model)
		if band.layer == 0:
			return false
		var opacity := float(layer.opacity) / 255.0 if bool(layer.visible) else 0.0
		if group:
			band.properties = {"x": Cuts.STAGE_SIZE.x * 0.5, "y": Cuts.STAGE_SIZE.y * 0.5, "scale": 1.0, "opacity": opacity}
			band.source_in = 0.0
			band.shot = {"duration": model.duration, "layer_order": "free", "tracks": []}
			if not _stage_psd_layers(band.shot, layer.children, origin):
				return false
		else:
			var rect: Rect2i = layer.rect
			# 一枚絵の立ち絵は絵の中央が基準点なので、レイヤーの四角の中央を X・Y にする。
			var pad := Vector2(maxi(1, rect.size.x), maxi(1, rect.size.y)) * 0.5
			var anchor := origin + Vector2(rect.position) + pad
			band.properties = {"x": anchor.x, "y": anchor.y, "scale": 1.0, "opacity": opacity}
			if layer.clipped:
				if not picture_ids.has(layer.clip_base):
					return false
				band.clip_base = picture_ids[layer.clip_base]
			picture_ids[layer.index] = band.id
		model.tracks.append(band)
	return true


# 場面のノードに触らず、変換途中で閉じたという通知だけを受け取る。
class MediaDropJob extends RefCounted:
	const TRACK_LIMIT_MESSAGE := "取り込み後の帯は%d本までです（動画の音声も含みます）。" % Cuts.COMPOSITION_MAX_TRACKS
	const FRAME_LIMIT_MESSAGE := "一度に取り込むコマの展開後の合計は%d MiBまでです。" % (MediaImport.MAX_RGBA_BYTES >> 20)
	var _mutex := Mutex.new()
	var _cancelled := false
	var _orphan_worker: Thread
	var wav_view := {}
	var wav_previous := {}

	# 変換中の1ファイルが戻ったら、残りの読み込みを取りやめる。
	func cancel() -> void:
		_mutex.lock()
		_cancelled = true
		_mutex.unlock()

	# エディター側の停止通知を共有する。
	func _is_cancelled() -> bool:
		_mutex.lock()
		var cancelled := _cancelled
		_mutex.unlock()
		return cancelled

	# 途中で失敗しても、それ以前に作った素材の回収先を返す。
	func read(paths: PackedStringArray, capacity: int, separate_audio := true) -> Dictionary:
		var entries: Array[Dictionary] = []
		var problem := ""
		var rgba_bytes := 0
		var audio_seconds := 0.0
		for path in paths:
			if _is_cancelled():
				break
			var entry := {"source": path}
			var extension := path.get_extension().to_lower()
			if extension in Canvas.IMAGE_EXTENSIONS:
				problem = Canvas.asset_problem("portrait", path)
			elif extension in Canvas.AUDIO_EXTENSIONS:
				var wave_once := {}
				if extension == "wav" and paths.size() == 1 and capacity > 0 and not wav_view.is_empty():
					wave_once = WavPrepared.new().prepare_single_read(path, wav_view, _is_cancelled)
					if _is_cancelled():
						break
				if extension == "wav" and wave_once.is_empty():
					var exceeds := WavPrepared.Reader.new().clearly_exceeds_drop_limit(path, audio_seconds,
						Canvas.NATIVE_AUDIO_MAX_SECONDS, _is_cancelled)
					if _is_cancelled():
						break
					if exceeds:
						problem = "一度に取り込める音声は合計10分までです。"
						break
				var seconds := Canvas.probe_audio_length(path, _is_cancelled) if wave_once.is_empty() else float(wave_once.seconds)
				if seconds <= 0.0:
					problem = Canvas.ExternalAudio.MISSING_PROBLEM if Canvas.missing_audio_decoder(path) \
						else "音声を開けませんでした　" + path.get_file()
					break
				audio_seconds += seconds
				if audio_seconds > Canvas.NATIVE_AUDIO_MAX_SECONDS:
					problem = "一度に取り込める音声は合計10分までです。"
					break
				entry.audio = path
				entry.audio_duration = seconds
				if paths.size() == 2 and extension == "wav" and not ProjectSettings.localize_path(path).begins_with("res://"):
					# 受理は既存の全チェックのまま。この空窓は仮の長さ照会だけを区分し、PCMを保持しない。
					var header := WavPrepared.Reader.new().read_peaks(path, 0, 0, 1)
					if _is_cancelled():
						break
					entry.direct_pcm16_for_batch_end = header.error == OK and header.header_bytes_read == 44 \
							and header.pcm_bytes_read == 0 and header.frame_count > 0 \
							and FileAccess.get_size(path) == 44 + 2 * header.channels * header.frame_count \
							and absf(float(header.frame_count) / header.sample_rate - seconds) < 0.001
				if not wave_once.is_empty():
					entry.wav_prepared = wave_once
			elif extension in PsdImport.EXTENSIONS:
				var layered := PsdImport.read(path, _is_cancelled)
				problem = String(layered.problem)
				if not problem.is_empty():
					break
				entry.psd = layered.layers
				entry.size = layered.size
				entry.folder = layered.folder
				entry.rgba_bytes = layered.rgba_bytes
				entry.track_count = layered.track_count
			else:
				entry.merge(MediaImport.read(path, _is_cancelled))
				problem = String(entry.problem)
			entries.append(entry)
			if not problem.is_empty():
				break
			rgba_bytes += int(entry.get("rgba_bytes", 0))
			if rgba_bytes > MediaImport.MAX_RGBA_BYTES:
				problem = FRAME_LIMIT_MESSAGE
				break
			capacity -= int(entry.get("track_count", 1)) + int(separate_audio and (entry.has("clip") or entry.has("video")) and not String(entry.get("audio", "")).is_empty())
			if capacity < 0:
				problem = TRACK_LIMIT_MESSAGE
				break
		if problem.is_empty() and not wav_view.is_empty() and entries.size() == 1 and not _is_cancelled():
			var entry: Dictionary = entries[0]
			var direct: String = String(entry.get("source", ""))
			# 既存分類・検査が済んだ、元ファイルのWAVだけ。変換物には追加しない。
			if direct == entry.get("audio", "") and not entry.has("clip") and not entry.has("video") and not entry.has("folder"):
				var ready: Dictionary = entry.get("wav_prepared", {})
				if ready.is_empty():
					ready = WavPrepared.new().prepare(direct, wav_view, {}, _is_cancelled)
				if not ready.is_empty() and absf(float(ready.seconds) - float(entry.audio_duration)) < 0.001:
					entry.wav_prepared = ready
					entry.wav_view = wav_view
		return {"entries": entries, "problem": problem}

	# 帯になる前に中止した変換物だけを削除する。
	static func discard(entries: Array[Dictionary]) -> void:
		for entry in entries:
			var folder := String(entry.get("folder", ""))
			if not folder.is_empty():
				if entry.has("psd"):
					PsdImport.discard(folder)
				else:
					MediaImport.discard(folder)

	# 編集面を閉じたあとの回収を引き受ける。アプリの終了時は待って片付ける。
	func reap(worker: Thread, tree: SceneTree) -> void:
		_orphan_worker = worker
		var root_window := tree.root
		root_window.tree_exiting.connect(_discard_after_exit, CONNECT_ONE_SHOT)
		while _orphan_worker != null and _orphan_worker.is_alive():
			var poll := tree.create_timer(0.05)
			# 待機中は編集面からの参照がなくなるため、タイマーが回収処理を保持する。
			poll.set_meta(&"media_drop_job", self)
			await poll.timeout
		if _orphan_worker != null:
			root_window.tree_exiting.disconnect(_discard_after_exit)
			_discard_after_exit()

	# スレッドを一度だけ回収し、帯から参照されない素材を削除する。
	func _discard_after_exit() -> void:
		var result: Dictionary = _orphan_worker.wait_to_finish()
		_orphan_worker = null
		discard(result.entries)


# 画面の読み取り順を一意にするため、一つの場面につき一つに絞る。
func _has_grayscale() -> bool:
	return shot.tracks.any(func(track: Dictionary) -> bool: return track.kind == Cuts.REGION_GRAYSCALE)


func _region_effect_count(kind: String) -> int:
	var groups := {}
	for track: Dictionary in shot.tracks:
		if track.kind == kind:
			groups[track.get("split_group", track.id)] = true
	return groups.size()


# 追加済みなら種類の一覧でその項目を無効にする。
func _update_kind_choice() -> void:
	for i in _kinds.item_count:
		if _kinds.get_item_metadata(i) == Cuts.REGION_GRAYSCALE:
			var used := _has_grayscale()
			_kinds.set_item_disabled(i, used)
			_kinds.get_popup().set_item_tooltip(i, "一つの場面に一つまで")
			if used and _kinds.selected == i:
				_kinds.select(0)
		elif REGION_EFFECTS.has(_kinds.get_item_metadata(i)):
			var kind: String = _kinds.get_item_metadata(i)
			var limit: int = REGION_EFFECTS[kind].limit
			var full := _region_effect_count(kind) >= limit
			_kinds.set_item_disabled(i, full)
			_kinds.get_popup().set_item_tooltip(i, "一つの場面に%d本まで" % limit)
			if full and _kinds.selected == i:
				_kinds.select(0)
		elif _kinds.get_item_metadata(i) == Cuts.COMPOSITION:
			var can_choose := not _available_compositions().is_empty()
			_kinds.set_item_disabled(i, not can_choose)
			_kinds.get_popup().set_item_tooltip(i, "同じ作品にある別の演出を選びます。")
			if not can_choose and _kinds.selected == i:
				_kinds.select(0)


func _id(prefix: String, model := {}) -> String:
	var n := 1
	var ids := {}
	var document := shot if model.is_empty() else model
	for track: Dictionary in document.tracks:
		ids[track.id] = true
		if track.has("split_group"):
			ids[track.split_group] = true
	while ids.has("%s_%d" % [prefix, n]):
		n += 1
	return "%s_%d" % [prefix, n]


# 検査からは帯のIDで探し、埋め込みの子を直せる親の設定欄を開く。
func focus_repair_track(path: Array) -> void:
	var target := Composition.track_at_path(shot, path)
	if target.is_empty():
		return
	var index := KeyTools.track_index(shot, path[0])
	var locked := Composition.locked_track_at_path(shot, path)
	if not locked.is_empty():
		_band_selection.clear()
		_key_selection.clear()
		select_track(-1)
		_select_display(0)
		_reveal_track(index)
		_timeline.reveal_time(float(shot.tracks[index].start))
		var note := "帯「%s」（%s）に鍵がかかっています。" % [track_title(locked), locked.id]
		if not is_same(locked, target):
			note = "使用箇所は帯「%s」（%s）です。%s" % [track_title(target), target.id, note]
		if is_same(locked, shot.tracks[index]):
			note += " 帯の行で鍵を外してから、問題の場所を開き直してください。"
		else:
			note += " 埋め込まれた子の帯の鍵は、この画面では操作できません。"
		_show_track_status(note)
		return
	_repair_track_path.assign(path)
	_settings_open = true
	select_track(index)
	_reveal_track(index)


func select_track(i: int, individual := false, explicit_bands := false) -> void:
	_select_track_with_timeline_sync(i, individual, explicit_bands, true)


func _select_track_with_timeline_sync(i: int, individual: bool, explicit_bands: bool,
		sync_timeline_now: bool, rebuild_inspector_now := true) -> void:
	if i >= 0 and i < shot.tracks.size() and shot.tracks[i].get("locked", false):
		return
	_layer_cursor = -1
	_duplicate_selection = false
	_ctrl_bands = explicit_bands
	_individual_bands = individual and i >= 0
	_lock_origin = ""
	_clear_preview_only()
	if not _repair_track_path.is_empty() and (i < 0 or i >= shot.tracks.size() or shot.tracks[i].id != _repair_track_path[0]):
		_repair_track_path.clear()
	_show_track_status("")
	var previous := selected
	var leaving := _current()
	var leaving_channel := channel
	var leaving_key := selected_key
	selected = i if i >= 0 and i < shot.tracks.size() else -1
	selected_key = -1
	var channels := _current_channels()
	channel = channels[0] if not channels.is_empty() else ""
	if rebuild_inspector_now and previous != selected:
		_inspector_cache.store(self, leaving, leaving_channel, leaving_key)
	if rebuild_inspector_now and (previous == selected or not _restore_inspector()):
		_rebuild()
	if previous != selected:
		_inspector.contents.scroll_vertical = 0
	if _color_panel.is_visible_in_tree() and _current().get("kind") == "text":
		# 再選択直後は行の位置とスクロール上限がまだ更新されていない。
		if not get_tree().process_frame.is_connected(_reveal_color_rows):
			get_tree().process_frame.connect(_reveal_color_rows, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	if sync_timeline_now:
		_sync_timeline()


# 選んだレイヤーを、互いの順番と選択中のIDを保ったまま移動する。
func _moving_layers() -> Array[int]:
	var indices: Array[int] = []
	var ids := _command_band_ids()
	for index in shot.tracks.size():
		var track: Dictionary = shot.tracks[index]
		if ids.has(track.id):
			indices.append(index)
	return indices


func _move_selected_track(direction: int) -> void:
	var indices := _moving_layers()
	if indices.is_empty():
		return
	var ids: Array = indices.map(func(i: int) -> String: return shot.tracks[i].id)
	var changes := {}
	for index in indices:
		var track: Dictionary = shot.tracks[index]
		var target := Layers.of(shot, track) + direction
		if target < Layers.LAYER_MIN or target > Layers.LAYER_HARD_MAX:
			_show_track_status("これより先の段はありません。")
			return
		if Layers.reserved(shot, target):
			_show_track_status("鍵のかかった段には移せません。")
			return
		if Layers.overlaps(shot, target, float(track.start), float(track.end), ids):
			if indices.size() == 1:
				# 移す先がふさがっていれば、段ごと入れ替える（重なり順を1つ変える操作として使える）。
				var from := Layers.of(shot, track)
				for member: Dictionary in shot.tracks:
					var layer := Layers.of(shot, member)
					if layer == from or layer == target:
						changes[member.id] = {"layer": target if layer == from else from}
				_commit_layer_changes(changes, "段を入れ替え", _reordered_layer.bind(from, target))
				return
			_show_track_status("移す先の段で、ほかの物と時間が重なります。")
			return
		changes[track.id] = {"layer": target}
	_commit_layer_changes(changes, "段を移す")



# 下見だけの設定。新しいIDに移し、元と複製先を別々に切り替えられるようにする。
func _inherit_layer_preview(copied_ids: Dictionary) -> void:
	for id: String in copied_ids:
		if _preview_hidden_ids.has(id):
			_preview_hidden_ids[copied_ids[id]] = true
		if _preview_muted_ids.has(id):
			_preview_muted_ids[copied_ids[id]] = true
	_canvas.set_preview_tracks(_preview_hidden_ids, _preview_muted_ids, _preview_solo_id)


# 履歴の移動前から存在する帯には、編集中に切り替えた現在の表示状態を優先する。
func _restore_returning_preview(view: Dictionary, position: int) -> void:
	var hidden: Array = view.get("hidden_ids", [])
	var muted: Array = view.get("muted_ids", [])
	if hidden.is_empty() and muted.is_empty() and _preview_hidden_ids.is_empty() and _preview_muted_ids.is_empty():
		return
	var existing := {}
	for track: Dictionary in shot.tracks:
		existing[track.id] = true
	# 途中で削除した帯と、新しく同じIDを割り当てた帯は別物として扱う。
	for step in range(mini(_history_position, position), maxi(_history_position, position) - 1):
		var continuous := {}
		for track: Dictionary in _history[step].after.tracks:
			if existing.has(track.id):
				continuous[track.id] = true
		existing = continuous
	for states: Dictionary in [_preview_hidden_ids, _preview_muted_ids]:
		for id: String in states.keys():
			if not existing.has(id):
				states.erase(id)
	for id: String in hidden:
		if not existing.has(id):
			_preview_hidden_ids[id] = true
	for id: String in muted:
		if not existing.has(id):
			_preview_muted_ids[id] = true
	_canvas.set_preview_tracks(_preview_hidden_ids, _preview_muted_ids, _preview_solo_id)


# 表示だけを切り替える。音声は消音、映像は非表示にし、作品や履歴には書き込まない。
func _remap_empty_preview(target: Callable) -> void:
	var moved := {}
	for layer: int in _empty_hidden:
		var number: int = target.call(layer)
		if Layers.valid_value(number):
			moved[number] = true
	_empty_hidden = moved


func _shift_empty_preview(first: int, amount: int, copy_previous := false) -> void:
	_remap_empty_preview(func(n: int) -> int:
		if n >= first:
			return n + amount
		return 0 if n >= first + amount else n)
	if copy_previous and _empty_hidden.has(first - 1):
		_empty_hidden[first] = true


func _toggle_layer_preview(layer: int, others: bool) -> void:
	var layers := Layers.layers_in_track_order(shot)
	if not others and not layers.has(layer):
		if not _empty_hidden.erase(layer):
			_empty_hidden[layer] = true
		_timeline.sync_rows()
		_timeline.refresh_height()
		_refresh_track_preview()
		return
	if others:
		_empty_hidden.erase(layer)
	var hide := false
	for i in layers.size():
		var own := layers[i] == layer
		if (others and own) or (not others and not own):
			continue
		var track: Dictionary = shot.tracks[i]
		var states := _preview_muted_ids if track.kind in Cuts.FilterObjects.AUDIO_KINDS else _preview_hidden_ids
		if not states.has(track.id):
			hide = true
			break
	for i in layers.size():
		var track: Dictionary = shot.tracks[i]
		var own := layers[i] == layer
		if not own and not others:
			continue
		var states := _preview_muted_ids if track.kind in Cuts.FilterObjects.AUDIO_KINDS else _preview_hidden_ids
		if hide and (not others or not own):
			states[track.id] = true
		else:
			states.erase(track.id)
		if track.id == _preview_solo_id and (others or hide):
			_preview_solo_id = ""
	_refresh_track_preview()


# ドラッグ中の描画と確定時で同じ並びを使う。
func _reordered_layer(layer: int, from: int, to: int) -> int:
	if layer == from:
		return to
	if from < layer and layer <= to:
		return layer - 1
	if to <= layer and layer < from:
		return layer + 1
	return layer


# 段 from の中身を段 to へ移し、間の段を1つずつずらす。
func _move_layer(from: int, to: int) -> void:
	if from == to:
		return
	var plan := _layer_reorder_plan(from, to)
	if plan.is_empty():
		_show_track_status("鍵のかかった段を動かせません。")
		return
	_commit_layer_changes(plan.changes, "段を並べ替え", _reordered_layer.bind(from, to))


# 間にある段も動くため、施錠は移動範囲全体で調べる。
func _layer_reorder_plan(from: int, to: int) -> Dictionary:
	if not Layers.valid_value(to):
		return {}
	for key in shot.get("layer_locks", {}):
		if _reordered_layer(int(key), from, to) != int(key):
			return {}
	var changes := {}
	var layers := Layers.layers_in_track_order(shot)
	for index in layers.size():
		var track: Dictionary = shot.tracks[index]
		var target := _reordered_layer(layers[index], from, to)
		if target != layers[index]:
			if track.get("locked", false):
				return {}
			changes[track.id] = {"layer": target}
	return {"changes": changes}


# 段の変更を試し、クリッピングを壊すときは選択も履歴も保つ。
func _commit_layer_changes(changes: Dictionary, label: String, remap := Callable()) -> void:
	if not _allow_clip_edit(changes):
		return
	var before := _edit_view()
	var primary: String = _current().get("id", "")
	if remap.is_valid():
		Layers.remap_names(shot, remap)
		_remap_empty_preview(remap)
	Layers.normalize(shot)
	for track: Dictionary in shot.tracks:
		if changes.has(track.id):
			track.layer = changes[track.id].layer
	Layers.sort(shot)
	selected = KeyTools.track_index(shot, primary) if not primary.is_empty() else -1
	_show_track_status("")
	_changed(label, before)


# 元の帯は置き換えず、仮の場面だけで移動・削除後の順序を検査する。
func _clip_edit_problem(changes: Dictionary, removed: Array, added: Array = []) -> String:
	if not changes.is_empty() and BandGroups.protected_group(shot, changes):
		return "鍵のかかった帯を含むグループは移動できません。"
	if not removed.is_empty():
		var deleting := {}
		for id: String in removed:
			deleting[id] = true
		if BandGroups.protected_group(shot, deleting, true):
			return "組の一部だけを外すには、先にグループを解除してください。"
	if not shot.tracks.any(func(track: Dictionary) -> bool: return track.has("clip_base")):
		return ""
	var model := shot.duplicate()
	model.tracks = []
	for track: Dictionary in shot.tracks:
		if track.id in removed:
			continue
		var staged := track.duplicate()
		staged.layer = Layers.of(shot, track)
		if changes.has(track.id):
			staged.merge(changes[track.id], true)
		model.tracks.append(staged)
	model.tracks.append_array(added)
	Layers.sort(model)
	return Cuts.clipping_problem(model)


# 段・帯の操作結果を既存の状態表示へ返す。
func _allow_clip_edit(changes: Dictionary, removed: Array = [], added: Array = []) -> bool:
	var problem := _clip_edit_problem(changes, removed, added)
	if not problem.is_empty():
		_show_track_status(problem)
	return problem.is_empty()



# ロックで選択を外した直後だけ、同じ帯を使って解除できる。
# 鍵が混在する段は施錠中として扱い、次の操作で段全体を解錠する。
func _layer_member(layer: int) -> int:
	var tracks: Array = shot.get("tracks", [])
	var first := -1
	for i in tracks.size():
		if Layers.of(shot, tracks[i]) != layer:
			continue
		if tracks[i].get("locked", false):
			return i
		if first < 0:
			first = i
	return first


func _layer_is_locked(layer: int) -> bool:
	if Layers.reserved(shot, layer):
		return true
	var member := _layer_member(layer)
	return member >= 0 and shot.tracks[member].get("locked", false)


func _layer_lock_target() -> int:
	if _layer_cursor > 0:
		return _layer_member(_layer_cursor)
	if not _current().is_empty():
		return _layer_member(Layers.of(shot, _current()))
	if _lock_origin.is_empty():
		return -1
	var index := KeyTools.track_index(shot, _lock_origin)
	return index if index >= 0 and shot.tracks[index].get("locked", false) else -1


func _layer_action(index: int, button: int, layer := -1) -> void:
	var members: Array = [index]
	if layer >= 1:
		members = range(shot.tracks.size()).filter(func(i: int) -> bool: return Layers.of(shot, shot.tracks[i]) == layer)
	if members.is_empty() and button == 3 and Layers.valid_value(layer):
		var before := _edit_view()
		var locks: Dictionary = shot.get_or_add("layer_locks", {})
		if not locks.erase(str(layer)):
			locks[str(layer)] = true
		if locks.is_empty():
			shot.erase("layer_locks")
		_changed(Terms.text("layer.lock"), before)
		_layer_panel.sync_target(true)
		return
	if members.is_empty() or index < 0:
		return
	var track: Dictionary = shot.tracks[index]
	var audio: bool = track.kind in Cuts.FilterObjects.AUDIO_KINDS
	if button == 3:
		var before := _edit_view()
		_clear_preview_only()
		var lock: bool = not track.get("locked", false)
		for i: int in members:
			var member: Dictionary = shot.tracks[i]
			member.locked = lock
			if lock:
				_band_selection.erase(member.id)
				for ref: Array in _key_selection.keys():
					if ref[0] == member.id:
						_key_selection.erase(ref)
			elif _lock_origin == member.id:
				_lock_origin = ""
		if lock and selected in members:
			# 設定欄だけを閉じ、施錠した段を除いた選択で編集を続ける。
			var origin: String = shot.tracks[selected].id
			select_track(-1, false, not _band_selection.is_empty())
			_lock_origin = origin
		_changed(Terms.text("layer.lock"), before)
	elif button == 1:
		var hide: bool = not _preview_hidden_ids.has(track.id)
		for i: int in members:
			var member: Dictionary = shot.tracks[i]
			if member.kind in Cuts.FilterObjects.AUDIO_KINDS:
				continue
			if hide:
				_preview_hidden_ids[member.id] = true
			else:
				_preview_hidden_ids.erase(member.id)
		_refresh_track_preview()
	elif button == 2 and audio:
		if not _preview_muted_ids.erase(track.id):
			_preview_muted_ids[track.id] = true
		_refresh_track_preview()
	elif button == 4 and track.kind == "audio":
		_preview_solo_id = "" if _preview_solo_id == track.id else track.id
		_refresh_track_preview()



func _open_layer_menu(index: int, layer := -1) -> void:
	if layer < 1:
		layer = Layers.of(shot, shot.tracks[index]) if index >= 0 else 1
	var popup := preload("cutscene_layer_menu.gd").build(self, index, layer)
	popup.popup_hide.connect(popup.queue_free)
	_panel_layout.popup_at_panel(popup, "timeline")



func _layer_menu_action(id: int, layer: int) -> void:
	var last := maxi(1, maxi(Layers.last_named(shot), Layers.max_layer(shot)))
	if id == 5 and Layers.reserved(shot, layer):
		return
	if id in [4, 5]:
		var affected := {}
		var deleted := {}
		for track: Dictionary in shot.tracks:
			var number := Layers.of(shot, track)
			if number >= layer:
				affected[track.id] = true
			if id == 5 and number == layer:
				deleted[track.id] = true
		if BandGroups.protected_group(shot, affected) or BandGroups.protected_group(shot, deleted, true):
			_show_track_status("組の鍵を外すか、グループを解除してから段を編集してください。")
			return
	match id:
		0: _move_layer(layer, maxi(1, layer - 1))
		1: _move_layer(layer, mini(Layers.LAYER_HARD_MAX, layer + 1))
		2: _move_layer(layer, 1)
		3: _move_layer(layer, last)
		4:
			if not Layers.can_shift_down(shot, layer):
				_show_track_status("最後の段（%d）まで使っているので、段を挿入できません。先に一番下の物を上の空いた段へ移してください。" % Layers.LAYER_HARD_MAX)
				return
			var before := _edit_view()
			Layers.normalize(shot)
			Layers.shift_from(shot, layer, 1)
			_shift_empty_preview(layer, 1)
			Layers.sort(shot)
			_changed("段を挿入", before)
		5:
			var members: Array = shot.tracks.filter(func(t: Dictionary) -> bool: return Layers.of(shot, t) == layer)
			if members.any(func(t: Dictionary) -> bool: return t.get("locked", false) or _feeds_particles(t.id) or Cuts.bone_emitter_uses(shot, t.id)):
				_show_track_status("鍵のかかった物や、ほかの物が使っている物があるので、この段は消せません。")
				return
			var removed := members.map(func(t: Dictionary) -> String: return t.id)
			if not _allow_clip_edit({}, removed):
				return
			var before := _edit_view()
			Layers.normalize(shot)
			shot.tracks = shot.tracks.filter(func(t: Dictionary) -> bool: return Layers.of(shot, t) != layer)
			Layers.shift_from(shot, layer + 1, -1)
			_shift_empty_preview(layer + 1, -1)
			Layers.sort(shot)
			_update_kind_choice()
			if not members.is_empty() or _layer_cursor != layer:
				select_track(-1)
			_changed("段を削除", before)



const ObjectCaption := preload("cutscene_object_caption.gd")


# 帯と一覧の自動名。内部IDや種別の接頭辞は付けず、参照候補の識別名は維持する。
func _object_label(track: Dictionary) -> String:
	var title := ObjectCaption.caption(track)
	if not title.is_empty():
		return title
	title = String(track.get("title", "")).get_slice("\n", 0).strip_edges()
	if not title.is_empty():
		return title
	if track.kind in Cuts.FilterObjects.KINDS:
		return track.filter_name
	if track.has("particle_output") and track.particle_output.camera:
		return ParticleOutput.CAMERA
	match track.kind:
		Cuts.COMPOSITION:
			if track.get("shot_ref") is Dictionary:
				return _composition_label(track)
			var scene := String(track.get("shot", {}).get("scene_name", "")).strip_edges()
			return scene if not scene.is_empty() else "シーン"
		Cuts.FRAME_CLIP:
			if track.has("model_object"):
				var file := String(track.model_object.file).get_file()
				return file if not file.is_empty() else "モデルファイル"
			if track.has("figure"):
				return track.figure.type
			if track.has("video") and not track.has("frame_clip"):
				var movie := String(track.video.file).get_file()
				return movie if not movie.is_empty() else _object_kind_name(track)
			return track.get("frame_clip", {}).get("name", _object_kind_name(track))
		"audio", "background", "portrait":
			var file := String(track.get("source", "")).get_file()
			if not file.is_empty():
				return file
			if track.has("clear_audio_buffer"):
				return _object_kind_name(track)
			return "音声ファイル" if track.kind == "audio" else "画像ファイル"
	return Cuts.KINDS[track.kind]


# 一覧には表示チェックがあるので、試聴状態の接頭辞は帯だけに付ける。
func _band_caption(track: Dictionary) -> String:
	var title := _object_label(track)
	var state := _preview_state(track)
	return title if state.is_empty() else "［%s］%s" % [state, title]


# 名前のない帯の改名欄は空にし、本文や内部IDを初期値にしない。
func _rename_object(track: Dictionary) -> void:
	if not _can_edit_target(track):
		return
	var dialog := ObjectCaption.new()
	dialog.open(self, track.get("name", ""), _apply_object_name.bind(shot, track))


# 開いていた帯と作品が同じ時だけ履歴を残す。
func _apply_object_name(title: String, owner_shot: Dictionary, track: Dictionary) -> void:
	if not is_same(owner_shot, shot) or not _can_edit_target(track) or title == track.get("name", ""):
		return
	if not shot.tracks.any(func(item: Dictionary) -> bool: return is_same(item, track)):
		return
	var before := _edit_view()
	if title.is_empty():
		track.erase("name")
	else:
		track.name = title
	_rebuild()
	_changed("オブジェクト名を変更", before)


# Layer2 などは見出し用の自動番号。入力欄には手動の段名だけを出す。
func _rename_layer(layer: int) -> void:
	if layer < 1 or _layer_is_locked(layer):
		return
	var dialog := ObjectCaption.new()
	var initial: String = shot.get("layer_names", {}).get(str(layer), "")
	dialog.open(self, initial, _apply_layer_name.bind(shot, layer), "レイヤー名を変更")


# 窓を開いた段を編集し、空欄で自動番号に戻す。
func _apply_layer_name(title: String, owner_shot: Dictionary, layer: int) -> void:
	if not is_same(owner_shot, shot) or _layer_is_locked(layer):
		return
	if title == shot.get("layer_names", {}).get(str(layer), ""):
		return
	var before := _edit_view()
	Layers.rename(shot, layer, title)
	_rebuild()
	_changed("レイヤー名を変更", before)


func _remove_track_at(index: int) -> void:
	if index < 0 or index >= shot.tracks.size():
		return
	var track: Dictionary = shot.tracks[index]
	if not BandGroups.group_of(track).is_empty():
		_show_track_status("この帯だけを外すには Ctrl+Shift+G でグループを解除してください。組全体は帯表示で Delete で削除できます。")
		return
	if track.get("locked", false) or _feeds_particles(track.id) or Cuts.bone_emitter_uses(shot, track.id):
		return
	if not _allow_clip_edit({}, [track.id]):
		return
	var before := _edit_view()
	shot.tracks.remove_at(index)
	_update_kind_choice()
	select_track(-1)
	select_track(mini(index, shot.tracks.size() - 1))
	_changed("トラックを削除", before)


# 元の場面辞書は開いている作品と共有したまま、分割した帯だけを保存する。
func _split_current_track(at := -1.0, point_preview := {}) -> void:
	var track := _current()
	if at < 0.0:
		if _track_split.disabled:
			return
		if BandSplit.active(self):
			_split_selected_bands(time, _command_band_ids(false), selected)
			return
		at = time
	if track.is_empty() or track.get("locked", false):
		return
	var source := shot
	if not point_preview.is_empty():
		source = shot.duplicate()
		source.tracks = shot.tracks.duplicate()
		source.tracks[selected] = point_preview
	var result := Cuts.split_track(source, selected, at, _id(String(track.kind)))
	var problem: String = result.problem
	if problem.is_empty():
		problem = Composition.replacement_problem(result.shot, _project, _origin)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var before := _edit_view()
	pause()
	shot.tracks = result.shot.tracks
	selected += 1
	selected_key = -1
	_show_track_status("")
	_update_kind_choice()
	_rebuild()
	_changed("トラックを分割", before)


# 分割後は元の焦点だけを残す。分割した場合はその右片に移る。
func _split_selected_bands(at: float, ids: Dictionary, focus: int) -> void:
	var result := BandSplit.plan(self, at, ids, focus)
	var problem: String = result.problem
	if problem.is_empty():
		problem = Composition.replacement_problem(result.shot, _project, _origin)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var before := _edit_view()
	pause()
	shot.tracks = result.shot.tracks
	_band_selection.clear()
	_key_selection.clear()
	if result.primary >= 0:
		_band_selection[shot.tracks[result.primary].id] = true
	select_track(result.primary, true)
	_layer_cursor = before.layer_cursor
	_update_kind_choice()
	_changed("トラックを分割", before)


# 再生位置より前または後を取り除く。残す帯のIDと、キー・コマの再生時刻は保つ。
func _trim_current_track(keep_after: bool) -> void:
	var track := _current()
	if track.is_empty() or (_trim_start.disabled if keep_after else _trim_end.disabled):
		return
	var result := Cuts.split_track(shot, selected, time, _id(String(track.kind)))
	var problem: String = result.problem
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var pieces: Array = result.shot.tracks
	var kept: Dictionary = pieces[selected + 1] if keep_after else pieces[selected]
	kept.id = track.id
	if not track.has("split_group"):
		kept.erase("split_group")
	var tracks: Array = shot.tracks.duplicate()
	tracks[selected] = kept
	var output := shot.duplicate()
	output.tracks = tracks
	problem = Cuts.validate(output)
	if problem.is_empty():
		problem = Composition.replacement_problem(output, _project, _origin)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var before := _edit_view()
	pause()
	shot.tracks = tracks
	selected_key = -1
	_show_track_status("")
	_rebuild()
	_changed("帯の開始を再生位置へ" if keep_after else "帯の終了を再生位置へ", before)


# シーク中はボタンの有効状態だけを更新し、編集欄を作り直さない。
func _sync_split_button() -> void:
	var track := _current()
	var reason := ""
	if track.is_empty():
		reason = "先に分割する帯を選んでください。"
	elif time < float(track.start) + TRACK_MIN_LENGTH - 0.000001 or time > float(track.end) - TRACK_MIN_LENGTH + 0.000001:
		reason = "再生位置を帯の中に置き、左右に0.01秒以上残してください。"
	var split_reason := reason
	if BandSplit.active(self):
		split_reason = "再生位置を選んだ帯の中に置いてください。" if BandSplit.targets(self, time, _command_band_ids(false)).is_empty() else ""
	_action_state(_track_split, split_reason, "選んだ帯を再生位置で前後に分けます。")
	if _reveal_band != null:
		_reveal_band.disabled = track.is_empty() or _display != 0
	var trim_reason := reason
	if trim_reason.is_empty() and track.get("locked", false):
		trim_reason = "鍵をかけた帯は切り詰められません。"
	elif trim_reason.is_empty() and track.kind not in ["text", Cuts.FRAME_CLIP]:
		trim_reason = "テキストとコマ送り素材（GIF・動画の映像など）を切り詰められます。"
	if trim_reason.begins_with("先に分割"):
		trim_reason = "先に切り詰める帯を選んでください。"
	_action_state(_trim_start, trim_reason, "選んだ帯の、再生位置より前を取り除きます（開始を再生位置にします）。")
	_action_state(_trim_end, trim_reason, "選んだ帯の、再生位置より後を取り除きます（終了を再生位置にします）。")


func _show_track_status(reason: String) -> void:
	if not reason.is_empty() and reason != _track_status.text:
		_edit_log.append_message(reason)
	_track_status.tooltip_text = reason
	_track_status.text = reason
	_track_status.visible = not reason.is_empty()


func _select_display(value: int) -> void:
	_display = value
	_track_picker.visible = value != 0
	_timeline_scroll.visible = value != 2
	_timeline_area.visible = value != 2
	_frame_table.visible = value == 2
	_sync_timeline()


func _sync_timeline() -> void:
	_preview_row.sync_sections(time)
	_timeline.clamp_view()
	var no_track := "先に移動する物を選んでください。"
	var layer := Layers.of(shot, _current()) if selected >= 0 else 0
	_action_state(_track_up, no_track if selected < 0 else "すでに一番上の段です。" if layer <= Layers.LAYER_MIN else "",
		"選んだ物を1つ上の段（奥）へ移します（Ctrl+↑）。")
	_action_state(_track_down, no_track if selected < 0 else "すでに一番下の段です。" if layer >= Layers.LAYER_HARD_MAX else "",
		"選んだ物を1つ下の段（手前）へ移します（Ctrl+↓）。")
	_sync_split_button()
	_timeline.sync_rows()
	_timeline.refresh_height()
	_timeline.sync_waveforms(shot.get("tracks", []))
	_timeline.queue_redraw()
	_prune_preview_tracks()
	_scenes.sync_rows()
	_objects.sync_rows()
	_layer_panel.sync_target()
	_status.sync_time()
	_sync_preview_controls()
	_sync_key_controls()
	if _display == 0:
		return
	_sync_track_picker()
	if _display == 2:
		_rebuild_frame_table()


# 帯一覧の操作では波形やキーの一覧を作り直さない。
func _sync_track_picker() -> void:
	_track_picker.clear()
	for track: Dictionary in shot.get("tracks", []):
		_track_picker.add_item(_preview_track_label(track))
	_track_picker.select(selected)


func _build_preview_controls(parent: Control) -> void:
	var divider := VSeparator.new()
	divider.custom_minimum_size.x = 8
	parent.add_child(divider)
	var title := Label.new()
	title.text = "下見"
	parent.add_child(title)
	_preview_mute = CheckButton.new()
	_preview_mute.name = "StoryPreviewMute"
	_preview_mute.text = "隠す"
	_preview_mute.disabled = true
	_preview_mute.toggled.connect(_set_track_preview_mute)
	parent.add_child(_preview_mute)
	_preview_child_mute = CheckButton.new()
	_preview_child_mute.name = "StoryPreviewChildMute"
	_preview_child_mute.text = "子の音を消音"
	_preview_child_mute.tooltip_text = "この配置の中の音だけを止めます。映像と子の時計はそのままです。"
	_preview_child_mute.hide()
	_preview_child_mute.toggled.connect(_set_preview_child_mute)
	parent.add_child(_preview_child_mute)
	_preview_solo = CheckButton.new()
	_preview_solo.name = "StoryPreviewSolo"
	_preview_solo.text = "単独試聴"
	_preview_solo.disabled = true
	_preview_solo.tooltip_text = "選んだ音だけを聞きます。外すと、それまでの消音に戻ります。"
	_preview_solo.toggled.connect(_set_track_preview_solo)
	parent.add_child(_preview_solo)
	_preview_reset = _button(parent, "すべて解除", _reset_track_preview)
	_preview_reset.name = "StoryPreviewReset"
	_preview_reset.disabled = true
	_preview_reset.tooltip_text = "下見の非表示・消音・単独試聴を解除します。保存する作品は変わりません。"


# 選んだ帯の種類と、保存しない設定を操作欄へ反映する。
func _sync_preview_controls() -> void:
	var track := _current() if not shot.is_empty() else {}
	var id := String(track.get("id", ""))
	var audio: bool = track.get("kind") == "audio"
	_preview_mute.text = "消音" if audio else "隠す"
	_action_state(_preview_mute, "先に帯を選んでください。" if id.is_empty() else "",
		"下見で選んだ音を止めます。" if audio else "下見で選んだ帯の映像を外します。")
	_preview_mute.set_pressed_no_signal(_preview_muted_ids.has(id) if audio else _preview_hidden_ids.has(id))
	var composition: bool = track.get("kind") == Cuts.COMPOSITION
	_preview_child_mute.visible = composition
	_preview_child_mute.set_pressed_no_signal(composition and _preview_muted_ids.has(id))
	_action_state(_preview_solo, "音の帯を選ぶと使えます。" if not audio else "",
		"選んだ音だけを聞きます。外すと、それまでの消音に戻ります。")
	_preview_solo.set_pressed_no_signal(audio and _preview_solo_id == id)
	var unchanged := _empty_hidden.is_empty() and _preview_hidden_ids.is_empty() and _preview_muted_ids.is_empty() and _preview_solo_id.is_empty()
	_action_state(_preview_reset, "解除する下見設定がありません。" if unchanged else "",
		"下見の非表示・消音・単独試聴を解除します。保存する作品は変わりません。")


func _set_track_preview_mute(on: bool) -> void:
	var track := _current()
	if track.is_empty():
		return
	var entries := _preview_muted_ids if track.kind in Cuts.FilterObjects.AUDIO_KINDS else _preview_hidden_ids
	if on:
		entries[track.id] = true
	else:
		entries.erase(track.id)
	_refresh_track_preview()


func _set_preview_child_mute(on: bool) -> void:
	var track := _current()
	if track.get("kind") != Cuts.COMPOSITION:
		return
	if on:
		_preview_muted_ids[track.id] = true
	else:
		_preview_muted_ids.erase(track.id)
	_refresh_track_preview()


func _set_track_preview_solo(on: bool) -> void:
	var track := _current()
	if track.get("kind") != "audio":
		return
	_preview_solo_id = String(track.id) if on else ""
	_refresh_track_preview()


# 削除された帯の設定を、同じIDで後から足した帯へ引き継がない。
func _prune_preview_tracks() -> void:
	# 空き段に初めて帯を置いたら、以後は通常の帯単位の下見として扱う。
	if not _empty_hidden.is_empty():
		var occupied := {}
		for track: Dictionary in shot.get("tracks", []):
			var layer := Layers.of(shot, track)
			if _empty_hidden.has(layer):
				var states := _preview_muted_ids if track.kind in Cuts.FilterObjects.AUDIO_KINDS else _preview_hidden_ids
				states[track.id] = true
				occupied[layer] = true
		for layer in occupied:
			_empty_hidden.erase(layer)
		if not occupied.is_empty():
			_canvas.set_preview_tracks(_preview_hidden_ids, _preview_muted_ids, _preview_solo_id)
	if _movement_groups.is_empty() and _heading_flags.is_empty() and _anchor_locks.is_empty() and _preview_hidden_ids.is_empty() and _preview_muted_ids.is_empty() and _preview_solo_id.is_empty():
		return
	var kinds := {}
	for track: Dictionary in shot.get("tracks", []):
		kinds[track.id] = track.kind
	for id: String in _movement_groups.keys():
		if not kinds.has(id):
			_movement_groups.erase(id)
	for id: String in _heading_flags.keys():
		if not _has_preview_anchor(kinds.get(id, "")):
			_heading_flags.erase(id)
	for id: String in _anchor_locks.keys():
		if not _has_preview_anchor(kinds.get(id, "")):
			_anchor_locks.erase(id)
	var changed := false
	for id: String in _preview_hidden_ids.keys():
		if not kinds.has(id) or kinds[id] in Cuts.FilterObjects.AUDIO_KINDS:
			changed = _preview_hidden_ids.erase(id) or changed
	for id: String in _preview_muted_ids.keys():
		var kind: String = kinds.get(id, "")
		if kind != Cuts.COMPOSITION and kind not in Cuts.FilterObjects.AUDIO_KINDS:
			changed = _preview_muted_ids.erase(id) or changed
	if not _preview_solo_id.is_empty() and kinds.get(_preview_solo_id) != "audio":
		_preview_solo_id = ""
		changed = true
	if changed:
		_canvas.set_preview_tracks(_preview_hidden_ids, _preview_muted_ids, _preview_solo_id)


# 下見の設定から、現在の映像と再生中の音だけを更新する。
func _refresh_track_preview() -> void:
	_objects.queue_redraw()
	_canvas.set_preview_tracks(_preview_hidden_ids, _preview_muted_ids, _preview_solo_id)
	_sync_preview_controls()
	if _display != 0:
		_sync_track_picker()
	# 表示と試聴だけを更新し、クリック待ち中の経過と動きを保つ。
	_render_time()


func _reset_track_preview() -> void:
	if _preview_reset == null or _preview_reset.disabled:
		return
	_empty_hidden.clear()
	_preview_hidden_ids.clear()
	_preview_muted_ids.clear()
	_preview_solo_id = ""
	_refresh_track_preview()


func _preview_state(track: Dictionary) -> String:
	if track.kind not in Cuts.FilterObjects.AUDIO_KINDS:
		var hidden := "非表示" if _preview_hidden_ids.has(track.id) else ""
		if track.kind == Cuts.COMPOSITION and _preview_muted_ids.has(track.id):
			return "子の消音" if hidden.is_empty() else hidden + "・子の消音"
		return hidden
	if _preview_solo_id == track.id:
		return "単独"
	if _preview_muted_ids.has(track.id):
		return "消音"
	return "試聴外" if not _preview_solo_id.is_empty() else ""


func _preview_track_label(track: Dictionary) -> String:
	var state := _preview_state(track)
	if not state.is_empty():
		return "［%s］%s" % [state, track_title(track)]
	if track.kind == Cuts.FRAME_CLIP:
		return "コマ · " + track_title(track)
	var kind: String = Cuts.AUDIO_GROUPS.get(track.get("audio_group", ""), Cuts.KINDS[track.kind])
	return kind + " · " + track_title(track)


func _has_media_settings(track: Dictionary) -> bool:
	if track.get("kind") in Cuts.FilterObjects.KINDS:
		return true
	return track.has("particle_output") or track.has("clear_audio_buffer") or track.has("figure") or track.has("video") or track.has("model_object") or track.has("frame_source")


func _object_kind_name(track: Dictionary) -> String:
	if track.kind in Cuts.FilterObjects.KINDS:
		return track.filter_name
	if track.has("particle_output"):
		return ParticleOutput.title(track)
	if track.has("clear_audio_buffer"):
		return "オーディオバッファ"
	if track.has("frame_source"):
		return Cuts.FRAME_SOURCE_NAMES.get(track.frame_source.type, Custom.Fields.NAMES.get(track.frame_source.type, ""))
	if track.has("model_object"):
		return "モデルファイル"
	if track.has("figure"):
		return "図形"
	return "動画ファイル" if track.has("video") else Cuts.KINDS[track.kind]


func _property_title(prop: String, kind: String, track := {}) -> String:
	if Custom.Fields.NUMBERS.has(prop):
		return Custom.Fields.NUMBERS[prop][0]
	if track.has("frame_source") and Custom.Fields.COLORS.get(track.frame_source.type, {}).has(prop):
		return Custom.Fields.COLORS[track.frame_source.type][prop][0]
	if Cuts.FilterObjects.Fields.NUMBERS.has(prop):
		return Cuts.FilterObjects.Fields.NUMBERS[prop][0]
	if Cuts.ScreenEffects.FIELDS.has(prop):
		return Cuts.ScreenEffects.FIELDS[prop][0]
	if Cuts.FIGURE_FIELDS.has(prop):
		return Cuts.FIGURE_FIELDS[prop][0]
	if track.has("figure") and prop == "color":
		return "色"
	if kind == "portrait":
		var parameter := Cuts.expression_parameter(track, prop)
		if not parameter.is_empty():
			var label := "動き" if Cuts.is_expression_motion_channel(prop) else "位置（%）"
			return "%s・%s" % [parameter.name, label]
	if REGION_EFFECTS.has(kind):
		return REGION_EFFECTS[kind].fields[prop][0]
	if kind == Cuts.COMPOSITION and Cuts.COMPOSITION_FIELDS.has(prop):
		return Cuts.COMPOSITION_FIELDS[prop][0]
	if kind == Cuts.GROUP_CONTROL and Cuts.GROUP_FIELDS.has(prop):
		return Cuts.GROUP_FIELDS[prop][0]
	if not Cuts.ObjectControl.field(kind, prop).is_empty():
		return Cuts.ObjectControl.field(kind, prop)[0]
	if kind == Cuts.CAMERA_CONTROL and Cuts.CameraControl.FIELDS.has(prop):
		return Cuts.CameraControl.FIELDS[prop][0]
	if kind == "text":
		if Cuts.TEXT_FIELDS.has(prop):
			return Cuts.TEXT_FIELDS[prop][0]
		if prop == "text":
			return "本文"
		if prop == "color":
			return "文字の色"
	if kind == "message_window":
		if Cuts.WINDOW_FIELDS.has(prop):
			return Cuts.WINDOW_FIELDS[prop][0]
		if prop == "color":
			return "窓の色"
		if prop == "border_color":
			return "枠の色"
	return PROPS.get(prop, prop)


func _current_channels() -> Array:
	var track := _current()
	return [] if track.is_empty() else _without_clip_effects(track, Cuts.channels_for(track)).keys()


func _pick_timeline_key(prop: String, seconds: float, over_time: bool, add := false) -> bool:
	var track := _current()
	if track.is_empty() or track.get("locked", false) or not _current_channels().has(prop):
		return false
	channel = prop
	selected_key = -1
	if over_time:
		var keys: Array = track.get("keys", {}).get(prop, [])
		var origin := Cuts.key_origin(track)
		var closest := 6.0
		for i in keys.size():
			var at := origin + float(keys[i][0])
			var distance := absf(_timeline.pixel(at) - _timeline.pixel(seconds))
			if _time_in_track(track, at) and distance < closest:
				closest = distance
				selected_key = i
		if selected_key >= 0:
			_select_key_ref([track.id, prop, float(keys[selected_key][0])], add)
			return true
	_rebuild()
	_timeline.queue_redraw()
	return false


func _build_key_controls(quick: Control, parent: Control) -> void:
	quick.add_child(VSeparator.new())
	_toolbar_add_key = _button(quick, "＋ キー", _add_toolbar_key)
	_toolbar_add_key.name = &"StoryToolbarAddKey"
	_key_copy = _button(quick, "コピー", _copy_keys)
	_key_copy.name = &"StoryKeyCopy"
	_key_paste = _button(quick, "貼る", _paste_keys.bind(false))
	_key_paste.name = &"StoryKeyPaste"
	var content := _toolbar_popup(quick, "StoryKeyOptions", "キー操作…", "選んだキーや帯の移動、伸縮、貼り先を指定します。")
	var bar := HBoxContainer.new()
	content.add_child(bar)
	_key_count = Label.new()
	bar.add_child(_key_count)
	var clear := _button(bar, "選択を解除", func():
		_clear_preview_only()
		_key_selection.clear()
		_band_selection.clear()
		_duplicate_selection = false
		_ctrl_bands = false
		_key_status.hide()
		_sync_timeline()
		_sync_object_guide(_current()))
	clear.name = &"StoryClearMultiSelection"
	clear.tooltip_text = "キーと帯の複数選択を解除します。"
	bar = HBoxContainer.new()
	content.add_child(bar)
	_key_shift = _add_time_pair(bar, 0.0, -600.0, 600.0, func(_value: float): pass, 0.001, &"StoryKeyShift")
	_key_shift.custom_minimum_size.x = 95
	_key_move = _button(bar, "キーを移動", _retime_selected_keys.bind(false))
	_key_move.name = &"StoryKeyMove"
	_key_move.tooltip_text = "選んだキーを左の秒数だけ移動します。負の数で手前へ。"
	bar = HBoxContainer.new()
	content.add_child(bar)
	_key_scale = _number_input(2.0, 0.001, 100.0, func(_value: float): pass, 0.001)
	_key_scale.name = &"StoryKeyScale"
	_key_scale.suffix = "倍"
	_key_scale.custom_minimum_size.x = 85
	bar.add_child(_key_scale)
	_key_stretch = _button(bar, "キーを伸縮", _retime_selected_keys.bind(true))
	_key_stretch.name = &"StoryKeyStretch"
	_key_stretch.tooltip_text = "先頭のキーを固定し、選んだキーの間隔を左の倍率にします。"
	_key_band_stretch = _button(bar, "帯を伸縮", _stretch_selected_bands)
	_key_band_stretch.name = &"StoryTrackStretch"
	_key_band_stretch.tooltip_text = "帯の名前をCtrl＋クリックで複数選択。最初の帯を支点に、開始・終了とキーを伸縮します。音源は等速です。"
	_key_paste_here = _button(content, "選んでいる項目に貼る", _paste_keys.bind(true))
	_key_paste_here.name = &"StoryKeyPasteHere"
	_key_paste_here.tooltip_text = "意味と単位の合う一列のキーを、選んでいる項目に貼ります。"
	_key_status = Label.new()
	_key_status.name = &"StoryKeyStatus"
	_key_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_key_status.hide()
	parent.add_child(_key_status)


func _sync_key_controls() -> void:
	if _key_count == null:
		return
	for ref: Array in _key_selection.keys():
		var index := KeyTools.track_index(shot, ref[0])
		if index < 0:
			_key_selection.erase(ref)
			continue
		var track: Dictionary = shot.tracks[index]
		var at := Cuts.key_origin(track) + float(ref[2])
		if not Cuts.channels_for(track).has(ref[1]) or KeyTools.key_index(track, ref[1], ref[2]) < 0 \
				or not _time_in_track(track, at):
			_key_selection.erase(ref)
	for id: String in _band_selection.keys():
		if KeyTools.track_index(shot, id) < 0:
			_band_selection.erase(id)
	if _inspector != null and _current().is_empty():
		_inspector.refresh()
	for note: Label in _fields.find_children("StoryMotionMultiNote", "Label", true, false) if _fields != null else []:
		_sync_motion_multi_note(note)
	_key_count.text = "キー %d 件・帯 %d 本" % [_key_selection.size(), _band_selection.size()]
	_action_state(_key_band_stretch, "先に伸縮する帯を選んでください。" if _band_selection.is_empty() else "",
		"最初の帯を支点に、開始・終了とキーを伸縮します。音源は等速です。")
	var empty_keys := "先にタイムラインでキーを選んでください。" if _key_selection.is_empty() else ""
	_action_state(_key_move, empty_keys, "選んだキーを左の秒数だけ移動します。負の数で手前へ。")
	_action_state(_key_stretch, "伸縮するキーを2つ以上選んでください。" if _key_selection.size() < 2 else "",
		"先頭のキーを固定し、選んだキーの間隔を左の倍率にします。")
	_action_state(_key_copy, empty_keys, "Ctrl+C。選んだキーの値、補間、時間間隔をコピーします。")
	var empty_clipboard := "先にキーをコピーしてください。" if _key_clipboard.is_empty() else ""
	_action_state(_key_paste, empty_clipboard, "Ctrl+V。元の帯・項目へ、先頭のキーを再生位置に合わせて貼ります。別の場面では、選んでいる項目へ貼ります。")
	var reason := empty_clipboard
	if reason.is_empty() and (_current().is_empty() or channel.is_empty()):
		reason = "先に貼り付ける帯と項目を選んでください。"
	_action_state(_key_paste_here, reason, "意味と単位の合う一列のキーを、選んでいる項目に貼ります。")
	_sync_timeline_transport()


# 条件を満たした操作は従来の項目別の追加処理を通す。
func _add_toolbar_key() -> void:
	if not _toolbar_add_key.disabled and not _current().get("locked", false):
		_insert_keys([channel])


func _select_band(index: int, add: bool, individual := false, sync_timeline_now := true, rebuild_inspector_now := true) -> void:
	_key_selection.clear()
	if shot.tracks[index].get("locked", false):
		return
	var id: String = shot.tracks[index].id
	if not add:
		_band_selection.clear()
	if _band_selection.has(id):
		_band_selection.erase(id)
		index = -1 if _band_selection.is_empty() else KeyTools.track_index(shot, _band_selection.keys().back())
	else:
		_band_selection[id] = true
	_band_selection = BandGroups.selectable(shot, _band_selection, not individual)
	_key_status.hide()
	_select_track_with_timeline_sync(index, individual, false, sync_timeline_now, rebuild_inspector_now)


func _select_key_ref(ref: Array, add: bool) -> void:
	_key_status.hide()
	if not add:
		_key_selection.clear()
	if _key_selection.has(ref):
		_key_selection.erase(ref)
	else:
		_key_selection[ref] = true
	_show_primary_key(ref)
	_sync_key_controls()
	if _display == 2:
		_highlight_frame_rows()


func _show_primary_key(ref: Array) -> void:
	var index := KeyTools.track_index(shot, ref[0])
	if index < 0:
		return
	_clear_preview_only()
	_layer_cursor = -1
	selected = index
	channel = ref[1]
	selected_key = KeyTools.key_index(_current(), channel, ref[2])
	_rebuild()
	seek(Cuts.key_origin(_current()) + float(ref[2]))


func _select_key_range(a: float, b: float, add: bool) -> void:
	_key_status.hide()
	if not add:
		_key_selection.clear()
	var from := minf(a, b) - KeyTools.TIME_EPSILON
	var to := maxf(a, b) + KeyTools.TIME_EPSILON
	for track: Dictionary in shot.tracks:
		if track.get("locked", false):
			continue
		var origin := Cuts.key_origin(track)
		for prop: String in Cuts.channels_for(track):
			for key: Array in track.get("keys", {}).get(prop, []):
				var at := origin + float(key[0])
				if at >= from and at <= to and _time_in_track(track, at):
					_key_selection[[track.id, prop, float(key[0])]] = true
	_sync_key_controls()
	_timeline.queue_redraw()


# 設定を変えただけでは、直前に個別選択した帯の操作対象を広げない。
# 鍵のある組は全員を検査対象に戻し、従来の移動・編集禁止を維持する。
func _band_targets(track: Dictionary, clicking: bool, include_ctrl_drag := true) -> Dictionary:
	var individual := not _timeline.select_group_on_click if clicking else _band_selection.has(track.id)
	var keep := _band_selection.has(track.id) and (not clicking or not individual or _individual_bands)
	var ids: Dictionary = _band_selection if keep else {track.id: true}
	# Ctrlで選んだ帯は、選択外の帯をつかんだときも一緒に動く。
	# 押しただけ、またはEscで中止した段階では選択状態を変更しない。
	if include_ctrl_drag and clicking and _ctrl_bands and not _band_selection.has(track.id):
		ids.merge(_band_selection)
	if individual and not BandGroups.protected_group(shot, ids):
		return ids
	return BandGroups.expand(shot, ids)


# 単独の帯を変更する操作にも、同じ組の施錠を適用する。
func _can_edit_target(track: Dictionary) -> bool:
	if track.is_empty() or track.get("locked", false):
		return false
	return BandGroups.group_of(track).is_empty() or not BandGroups.protected_group(shot, {track.id:true})


# Ctrlで選び始めた帯を編集メニューの基準にする。右の設定欄は開かない。
func _command_track() -> Dictionary:
	var target := _current()
	if _ctrl_bands:
		target = {}
		for id: String in _band_selection:
			var index := KeyTools.track_index(shot, id)
			if index >= 0:
				target = shot.tracks[index]
				break
	return target if _can_edit_target(target) else {}


# 明示した帯がある場合は設定欄の有無にかかわらず、その集合だけを扱う。
func _command_band_ids(show_warning := true) -> Dictionary:
	var ids := _band_selection
	if not _ctrl_bands:
		var track := _current()
		if track.is_empty() or track.get("locked", false):
			return {}
		ids = _band_targets(track, false)
	if ids.is_empty():
		return {}
	if BandGroups.protected_group(shot, ids):
		ids = BandGroups.expand(shot, ids)
	for member: Dictionary in shot.tracks:
		if ids.has(member.id) and member.get("locked", false):
			if show_warning:
				_show_track_status("組に鍵のかかった帯があります。鍵を外してから操作してください。")
			return {}
	return ids


# 再選択しても同時に動くようにする。組の変更だけを一回の履歴に残す。
func _group_bands(release: bool) -> void:
	var ids := _command_band_ids()
	if ids.is_empty():
		return
	if not release and ids.size() < 2:
		_show_track_status("グループ化する帯を2本以上選んでください。")
		return
	var members: Array = shot.tracks.filter(func(t: Dictionary) -> bool: return ids.has(t.id))
	var first := BandGroups.group_of(members[0])
	if release and not members.any(func(t: Dictionary) -> bool: return t.has("band_group")):
		return
	if not release and not first.is_empty() and members.all(func(t: Dictionary) -> bool:
			return BandGroups.group_of(t) == first):
		return
	var before := _edit_view()
	var name := "" if release else BandGroups.fresh(shot, 1)[0]
	for member: Dictionary in members:
		if release:
			member.erase("band_group")
		else:
			member.band_group = name
	if release:
		var keep: String = _command_track().id
		_band_selection = {keep: true}
	else:
		_band_selection = ids
	var label := "グループ解除" if release else "グループ化"
	_changed(label, before)
	_show_track_status("%s（%d 本）" % [label, ids.size()])


func _copy_bands() -> void:
	var bands := BandClipboard.capture(shot, _command_band_ids())
	if not bands.is_empty():
		_store_bands(bands)
		_show_track_status("帯を %d 本コピーしました。" % bands.size())


func _clipboard_scene() -> Dictionary:
	if _navigation.parents.is_empty() or _origin.is_empty():
		return _origin.duplicate()
	var location := _origin.duplicate()
	location.path = _navigation.parents.map(func(parent: Dictionary): return parent.id)
	return location


func _store_bands(bands: Array[Dictionary]) -> void:
	_band_source = shot
	_band_origin = _clipboard_scene()
	_band_clipboard = bands
	_effect_clipboard.clear()
	_last_copy_was_bands = true


# 参照の残る土台などを取り除けないときは、元のコピーも選択も維持する。
func _remove_bands(cut: bool, shifted: Array = []) -> void:
	var ids := _command_band_ids()
	if ids.is_empty():
		return
	var draft := shot.duplicate()
	var source: Array = shot.tracks if shifted.is_empty() else shifted
	draft.tracks = source.filter(func(t: Dictionary) -> bool:
		return not ids.has(t.id) or t.get("locked", false))
	if shot.tracks.size() - draft.tracks.size() != ids.size():
		_show_track_status("鍵のかかっていない帯を選び直してください。")
		return
	# 骨の設定は形式だけでなく、残る粒子から取り除く立ち絵への参照も調べる。
	for remaining: Dictionary in draft.tracks:
		if remaining.has("bone_emitter") and ids.has(remaining.bone_emitter.portrait):
			_show_track_status("立ち絵を使っている粒子「%s」も一緒に選んでください。" % track_title(remaining))
			return
	var problem := Cuts.validate(draft)
	if problem.is_empty():
		problem = Composition.replacement_problem(draft, _project, _origin)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var before := _edit_view()
	pause()
	if cut:
		_store_bands(BandClipboard.capture(shot, ids))
	var keep_id: String = _current().get("id", "") if _ctrl_bands else ""
	shot.tracks = draft.tracks
	_band_selection = {}
	_update_kind_choice()
	select_track(KeyTools.track_index(shot, keep_id) if not keep_id.is_empty() else -1)
	_changed("帯を切り取り" if cut else "帯を削除", before, true)


# Ctrl+Dは再生位置、カーソル段、クリップボードを動かさない。
func _duplicate_bands() -> void:
	var ids := _command_band_ids()
	if ids.is_empty():
		return
	var result := BandClipboard.duplicate_bands(shot, ids, _command_track().id, _duplicate_selection)
	_insert_bands(result, "帯を複製")


# 右クリック位置に合わせても、次の貼り付け用の段番号は変えない。
func _paste_at_layer(layer: int, at: float) -> void:
	if _last_copy_was_bands:
		_paste_bands_at(layer, at)


func _paste_bands_at(layer: int, at: float) -> void:
	if _band_clipboard.is_empty():
		return
	var copies := _band_clipboard.duplicate(true)
	var offset := layer - int(copies[0].layer) if layer > 0 else 0
	for band: Dictionary in copies:
		band.layer += offset
		if not Layers.valid_value(band.layer):
			_show_track_status("ここには貼り付けられません。")
			return
	var same := is_same(shot, _band_source) if _origin.is_empty() else _clipboard_scene() == _band_origin
	_insert_bands(BandClipboard.paste(shot, copies, at, same, layer > 0), "帯を貼り付け")


func _paste_bands() -> void:
	_paste_bands_at(_paste_layer(), time)


func _paste_layer() -> int:
	if _layer_cursor > 0:
		return _layer_cursor
	return -1 if _current().is_empty() else Layers.of(shot, _current())


func _insert_bands(result: Dictionary, label: String) -> void:
	var problem: String = result.problem
	if problem.is_empty():
		problem = Composition.replacement_problem(result.shot, _project, _origin)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var before := _edit_view()
	pause()
	shot.duration = result.shot.duration
	shot.tracks = result.shot.tracks
	_key_selection.clear()
	_band_selection = result.ids
	_update_kind_choice()
	var cursor := _layer_cursor
	select_track(KeyTools.track_index(shot, result.get("primary", result.ids.keys()[0])))
	if result.has("at"):
		seek(result.at)
	else:
		_duplicate_selection = true
		_layer_cursor = cursor
	_changed(label, before, true)
	if _duplicate_selection:
		reveal_selected_band()
	else:
		_timeline.reveal_time(time)
	_show_track_status("%s（%d 本）" % [label, result.ids.size()])


func _copy_keys() -> void:
	_effect_clipboard.clear()
	_last_copy_was_bands = false
	_key_clipboard = KeyTools.capture(shot, _key_selection.keys())
	# 帯のIDは場面の中でしか重ならないので、どの場面からコピーしたかも覚える（#1228）。
	_key_clipboard_shot = shot
	_key_clipboard_origin = _clipboard_scene()
	_key_feedback("キーを %d 件コピーしました。" % _key_clipboard.size()
		if not _key_clipboard.is_empty() else "先にキーを選んでください。")
	_sync_key_controls()


# いま開いている場面が、キーをコピーした場面と同じかを返す。
func _key_clipboard_from_current_shot() -> bool:
	if not _origin.is_empty() or not _key_clipboard_origin.is_empty():
		return _clipboard_scene() == _key_clipboard_origin
	return is_same(shot, _key_clipboard_shot)


func _paste_keys(current_channel: bool) -> void:
	var destination := []
	# 別の場面では、同じIDの帯を元の帯と見なさない。選んでいる項目へ貼るか、貼らずに案内する（#1228）。
	if not current_channel and not _key_clipboard.is_empty() and not _key_clipboard_from_current_shot():
		var single_lane := true
		for entry: Dictionary in _key_clipboard:
			if entry.ref.slice(0, 2) != _key_clipboard[0].ref.slice(0, 2):
				single_lane = false
		if not single_lane or _current().is_empty() or channel.is_empty():
			_key_feedback("コピーした場面とは別の場面です。貼り付ける帯と項目を選び、［選んでいる項目に貼る］を使ってください。")
			return
		current_channel = true
	if current_channel:
		for entry: Dictionary in _key_clipboard:
			if entry.ref.slice(0, 2) != _key_clipboard[0].ref.slice(0, 2):
				_key_feedback("別の項目へは、一つの項目から選んだキーを貼り付けられます。")
				return
		var track := _current()
		if track.is_empty() or channel.is_empty():
			return
		destination = [track.id, channel]
	_apply_key_edit(KeyTools.transform(shot, _key_clipboard, time, 1.0, false, destination), "キーを貼り付け")


func _retime_selected_keys(stretch: bool) -> void:
	var entries := KeyTools.capture(shot, _key_selection.keys())
	var offset := 0.0 if stretch else _time_value(_key_shift)
	var factor := _key_scale.value if stretch else 1.0
	if offset == 0.0 and factor == 1.0:
		return
	_apply_key_edit(KeyTools.transform(shot, entries, KeyTools.first_time(entries) + offset, factor, true),
		"キーを伸縮" if stretch else "キーを移動")


func _stretch_selected_bands() -> void:
	var factor := _key_scale.value
	if factor == 1.0:
		return
	if BandGroups.protected_group(shot, _band_selection):
		_show_track_status("鍵のかかった帯を含むグループは伸縮できません。")
		return
	var result := KeyTools.stretch_bands(shot, _band_selection.keys(), factor)
	if result.problem.is_empty():
		var refs := []
		for ref: Array in _key_selection:
			if not _band_selection.has(ref[0]):
				refs.append(ref)
				continue
			var index := KeyTools.track_index(shot, ref[0])
			var key := KeyTools.key_index(shot.tracks[index], ref[1], ref[2])
			var offset := float(result.shot.tracks[index].keys[ref[1]][key][0])
			refs.append([ref[0], ref[1], offset])
		result.selection = refs
	_apply_key_edit(result, "帯を伸縮")


func _apply_key_edit(result: Dictionary, label: String) -> void:
	if not result.problem.is_empty():
		_key_feedback(result.problem)
		return
	if shot == result.shot:
		return
	for index in shot.tracks.size():
		if shot.tracks[index].get("locked", false) and shot.tracks[index] != result.shot.tracks[index]:
			_key_feedback("鍵をかけたレイヤーのキーは変更できません。")
			return
	_finish_current_gesture()
	pause()
	var before := _edit_view()
	shot.tracks = result.shot.tracks
	_key_selection.clear()
	for ref: Array in result.selection:
		_key_selection[ref] = true
	_key_status.hide()
	if result.selection.is_empty():
		_rebuild()
	else:
		_show_primary_key(result.selection[0])
	_changed(label, before)


func _key_feedback(text: String) -> void:
	_key_status.text = text
	_key_status.show()


func _rebuild_frame_table() -> void:
	_frame_table.set_block_signals(true)
	_frame_table.clear()
	var root := _frame_table.create_item()
	var track := _current()
	if track.is_empty():
		_frame_table.set_block_signals(false)
		return
	var entries: Array = []
	var key_map: Dictionary = track.get("keys", {})
	var origin := Cuts.key_origin(track)
	for prop: String in _current_channels():
		var keys: Array = key_map.get(prop, [])
		for i in keys.size():
			var at := origin + float(keys[i][0])
			if _time_in_track(track, at):
				entries.append([at, prop, i])
	entries.sort_custom(func(a: Array, b: Array): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry: Array in entries:
		var item := _frame_table.create_item(root)
		var key: Array = key_map[entry[1]][entry[2]]
		item.set_text(0, "%.3f" % entry[0])
		item.set_text(1, _property_title(entry[1], track.kind, track))
		item.set_text(2, str(_position_value_for_listing(track, entry[1], key[1])))
		item.set_text(3, Terms.text("motion." + String(key[2] if key.size() > 2 else "linear")))
		item.set_metadata(0, entry)
		if channel == entry[1] and selected_key == entry[2]:
			item.select(0)
	_frame_table.set_block_signals(false)
	_highlight_frame_rows()


func _select_frame_row() -> void:
	var item := _frame_table.get_selected()
	if item == null:
		return
	_select_key_ref(_frame_ref(item), false)


func _frame_ref(item: TreeItem) -> Array:
	var entry: Array = item.get_metadata(0)
	var track := _current()
	return [track.id, entry[1], float(track.keys[entry[1]][entry[2]][0])]


func _frame_table_click(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT \
			or not event.is_command_or_control_pressed():
		return
	var item := _frame_table.get_item_at_position(event.position)
	if item != null:
		_frame_table.accept_event()
		_select_key_ref(_frame_ref(item), true)


func _highlight_frame_rows() -> void:
	var root := _frame_table.get_root()
	if root == null:
		return
	var item := root.get_first_child()
	while item != null:
		var highlight := Color("#675033") if _key_selection.has(_frame_ref(item)) else Color(0.0, 0.0, 0.0, 0.0)
		for column in _frame_table.columns:
			item.set_custom_bg_color(column, highlight)
		item = item.get_next()


func _current() -> Dictionary:
	return shot.tracks[selected] if selected >= 0 and selected < shot.tracks.size() else {}


func _rebuild() -> void:
	if _wav_inspector_waiting:
		return
	_inspector.clear_selection()
	_rebuild_fields()
	_inspector.collect_aux_fields()
	if not shot.is_empty():
		var first_mix := _fields.get_child_count()
		_build_audio_mix()
		if _has_media_settings(_current()) or _current().get("kind") in ["text", Cuts.CAMERA_CONTROL, Cuts.GROUP_CONTROL, Cuts.AUDIO_GROUP_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.IMAGE_COMPOSITE]:
			for field: Control in _fields.get_children().slice(first_mix):
				_inspector.aux_fields.append(field)
	_inspector.refresh()
	if _color_panel.is_visible_in_tree() and channel in ["color", "outline_color"]:
		_reveal_color_rows.call_deferred()
	# 作り直した設定欄は、今の作品から作ったばかりなので取っておける。
	_inspector_cache.live_dirty = false


func _input(event: InputEvent) -> void:
	# マウスを動かしているだけでも、次のクリックが近い。作り置きの最中にクリックが重ならないように数える。
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventMouseMotion:
		_last_input_msec = Time.get_ticks_msec()


# 手が空いているときに、まだ作り置きの無い帯の設定欄を1本作って隠しておく。
# 今の設定欄はいったん隠して、作り終えたらそのまま戻す（見た目は変わらない）。
func _prepare_inspector() -> void:
	if not is_visible_in_tree() or shot.is_empty() or _playing or Input.get_mouse_button_mask() != 0:
		return
	if Time.get_ticks_msec() - _last_input_msec < int(INSPECTOR_PREPARE_IDLE * 1000.0):
		return
	if _ctrl_bands or _band_selection.size() > 1 or _wav_inspector_waiting or not _group_view.is_empty():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (_inspector.is_ancestor_of(focus) or focus is LineEdit or focus is TextEdit):
		return
	var target := _inspector_cache.next_to_prepare(self)
	if target < 0:
		return
	var keep := selected
	var keep_channel := channel
	var keep_key := selected_key
	var keep_source: String = _inspector.source_id
	var keep_folded: Dictionary = _inspector.folded.duplicate()
	var keep_scroll: int = _inspector.contents.scroll_vertical
	var keep_dirty: bool = _inspector_cache.live_dirty
	if keep >= 0:
		_inspector_cache.store(self, _current(), channel, selected_key, true)
		if not _inspector_cache.ready_for(self, _current(), true):
			# 今の設定欄を取っておけない状態なら、作り置きはしない。
			return
	_preparing_inspector = true
	_prepared_colors = []
	selected = target
	selected_key = -1
	var channels := _current_channels()
	channel = channels[0] if not channels.is_empty() else ""
	_rebuild()
	_inspector_cache.store(self, _current(), channel, selected_key)
	selected = keep
	channel = keep_channel
	selected_key = keep_key
	var restored := keep >= 0 and _restore_inspector(true)
	_preparing_inspector = false
	_prepared_colors = []
	if restored:
		_inspector_cache.live_dirty = keep_dirty
	else:
		# 戻せなければ今の帯を作り直す。別窓も新しい欄につなぎ直すので、作り置き中の扱いは外してから。
		_rebuild()
	_inspector.source_id = keep_source
	_inspector.folded = keep_folded
	_inspector.refresh()
	_inspector.contents.scroll_vertical = keep_scroll


# 選んだ帯の作り置きの設定欄を戻し、今の時刻の値に合わせる。戻せなければ false（作り直す）。
func _restore_inspector(allow_dirty := false) -> bool:
	if not _inspector_cache.restore(self, _current(), allow_dirty):
		return false
	_inspector.refresh()
	_inspector.sync_time()
	_sync_property_rows()
	if _current().get("kind") == "audio":
		_refresh_audio_source_end()
	_sync_preview_bounds()
	if _color_panel.is_visible_in_tree() and channel in ["color", "outline_color"]:
		_reveal_color_rows.call_deferred()
	return true


# 既定の書体に日本語の字形を足す。英数字の見た目は今のまま。
# 足さないと、日本語の欄や名前を作るたびに OS へ代わりの書体を問い合わせ、帯の選択で設定欄を作り直すたびに一瞬止まる。
func _use_japanese_fallback() -> void:
	var base := get_theme_default_font()
	if theme == null:
		theme = Theme.new()
	else:
		# ほかの物と共有の Theme かもしれないので、写しを書き換える。
		theme = theme.duplicate()
		if theme.has_default_font():
			base = theme.default_font
	theme.default_font = preload("cutscene_ui_font.gd").with_japanese(base)


# 選択帯の種類に応じた入力欄を組み立てる。
func _rebuild_fields() -> void:
	_trim_inspector_track = {}
	_trim_inspector_fields = {}
	var track := _current()
	_release_detail_panels(track.get("kind") == "text" and not track.get("locked", false))
	_property_details_dirty = false
	_property_rows.clear()
	_property_details = null
	_audio_source_end_info = null
	_audio_source_end_jump = null
	_motion_edit_button = null
	_camera_key_field = null
	_particle_collision.clear_panel()
	_emission_inputs.clear()
	_mask_notice = null
	_mask_file_problem = ""
	_mask_jump = null
	_mask_inputs.clear()
	_mask_base_field = null
	_mask_key_field = null
	_mask_key_picker = null
	_region_notice = null
	_region_jump = null
	_region_inputs.clear()
	for c in _fields.get_children():
		_fields.remove_child(c)
		c.queue_free()
	if track.get("locked", false):
		selected = -1
		selected_key = -1
		channel = ""
		track = {}
	if track.is_empty():
		_length_field()
		_sync_preview_bounds()
		return
	_trim_inspector_track = track
	var kind_name: String = _object_kind_name(track)
	var heading := _inspector.begin(track, kind_name)
	# 単独の効果帯は効果名の行にプリセット・更新・ロック・表示だけが並ぶ。
	if track.kind in Cuts.FilterObjects.EFFECT_KINDS:
		for icon: Control in _inspector.switches.values():
			icon.hide()
	if track.kind in Cuts.FilterObjects.KINDS or track.kind == Cuts.AUDIO_GROUP_CONTROL or track.get("frame_source", {}).get("type") == Cuts.ScreenEffects.PARTIAL:
		heading.text = kind_name
	if _clip_participant(track):
		heading.tooltip_text = "クリッピングで使う帯は通常合成です。マスク・輪郭・残像は使えません。"
		heading.mouse_filter = Control.MOUSE_FILTER_PASS
	var schema := _without_clip_effects(track, Cuts.settings_for(track))
	if track.has("particle_output"):
		heading.text = "図形 [" + kind_name + "]"
		ParticleOutput.build(self, track)
		_inspector.aux_start = _fields.get_child_count()
	else:
		_build_property_rows(track, schema)
	schema = _without_clip_effects(track, Cuts.channels_for(track))
	if track.kind == "camera":
		_build_camera_path_controls()
	if track.kind == Cuts.PARTICLE:
		_particle_lifetime_controls(track)
	if track.kind == "background":
		var follow := _number("カメラ移動への追従（％）", float(track.get("pan_follow", 1.0)) * 100.0,
			0.0, Cuts.BACKGROUND_PAN_FOLLOW_MAX * 100.0, func(value: float):
				var before := _edit_view()
				track.pan_follow = value / 100.0
				_changed("背景のカメラ追従を変更", before), 1.0)
		follow.name = &"StoryBackgroundPanFollow"
		follow.tooltip_text = "0％は移動しない、100％は通常の移動。遠景は小さく、手前は大きくします。拡大と揺れは共通です。"
	var first_input := _fields.get_child_count()
	if track.has("clear_audio_buffer"):
		var clear := preload("cutscene_text_style.gd").TextOption.new()
		clear.name = &"StoryAudioBufferClear"
		clear.text = "オーディオバッファをクリア"
		clear.tooltip_text = "取り込んだ後に音声バッファをクリアします"
		clear.button_pressed = track.clear_audio_buffer
		clear.toggled.connect(func(enabled: bool):
			if not is_same(_current(), track) or track.get("locked", false) or track.clear_audio_buffer == enabled:
				return
			var before := _edit_view()
			track.clear_audio_buffer = enabled
			_changed("オーディオバッファのクリア設定を変更", before))
		_fields.add_child(clear)
	elif track.has("figure"):
		var rounded := preload("cutscene_text_style.gd").TextOption.new()
		rounded.name = &"StoryFigureRounded"
		rounded.text = "角を丸くする"
		rounded.button_pressed = track.figure.rounded
		rounded.toggled.connect(func(enabled: bool):
			var before := _edit_view()
			track.figure.rounded = enabled
			_changed("図形の角を変更", before))
		_fields.add_child(rounded)
	elif track.has("frame_source"):
		if Cuts.ScreenEffects.PROPS.has(track.frame_source.type):
			Cuts.ScreenEffects.build(self, track)
		else:
			preload("cutscene_frame_source.gd").build(self, track)
	elif track.has("model_object"):
		preload("cutscene_model_object.gd").build(self, track)
	elif track.has("video"):
		VideoObject.build(self,track)
	elif track.kind == "text":
		_text_settings(track)
	elif track.kind == "message_window":
		_window_settings(track)
	elif track.kind == Choice.KIND:
		_choice_settings(track)
	if first_input < _fields.get_child_count():
		if not _inspector.groups.has("object"):
			_inspector.section(_fields, kind_name, "object")
			_fields.move_child(_inspector.groups.object.button, first_input)
			first_input += 1
		for child: Control in _fields.get_children().slice(first_input):
			if child.visible:
				_inspector.register_item("object", child)
	if track.has("attached_effects"):
		preload("cutscene_attached_effect_rows.gd").build(self, track)
	if _inspector.aux_start < 0 and (_has_media_settings(track) or track.kind in ["text", Cuts.CAMERA_CONTROL, Cuts.GROUP_CONTROL, Cuts.AUDIO_GROUP_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.IMAGE_COMPOSITE]):
		_inspector.aux_start = _fields.get_child_count()
	_button(_fields, ("▾" if _settings_open else "▸") + " 素材と時間", func():
		_settings_open = not _settings_open
		_rebuild())
	if _settings_open:
		_track_settings(track)
	if track.kind == "portrait":
		FaceKeys.add_button(self, track)
		LipSync.add_button(self, track)
		_expression_parameter_settings(track)
	var names := {}
	if schema.is_empty():
		channel = ""
		selected_key = -1
		_sync_preview_bounds()
		return
	if not schema.has(channel):
		channel = schema.keys()[0]
		selected_key = -1
	for id: String in schema:
		names[id] = _property_title(id, track.kind, track)
	_property_details = _label("キーの詳しい設定")
	var channel_picker := _pick("項目", names, channel, func(id: String):
		channel = id
		selected_key = -1
		_rebuild()
		_timeline.queue_redraw())
	if track.kind == "audio":
		channel_picker.name = &"StoryAudioChannel"
	elif track.kind == "text":
		channel_picker.name = &"StoryTextChannel"
	elif track.kind == "portrait":
		channel_picker.name = &"StoryPortraitChannel"
		channel_picker.fit_to_longest_item = false
		channel_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var ids := names.keys()
		for i in ids.size():
			channel_picker.set_item_metadata(i, ids[i])
	# 古い帯では設定が省略される。実際に入力したときだけ帯に書き戻す。
	var prop := channel
	var base = _base_value(track, prop, schema[prop])
	_value(_row_title(prop, track), base, func(v: Variant):
		if Cuts.MASK_CHANNELS.has(prop):
			_set_mask_base(v, track, prop)
		else:
			var properties: Dictionary = track.get("properties", {})
			properties[prop] = v
			track.properties = properties
			_changed("項目の基本値を変更"))
	var keys: Array = track.get("keys", {}).get(channel, [])
	var origin := Cuts.key_origin(track)
	var available := {}
	for i in keys.size():
		var at := origin + float(keys[i][0])
		if _time_in_track(track, at):
			var shown: Variant = _position_value_for_listing(track, prop, keys[i][1])
			available[str(i)] = _text_key_label(at, prop, shown) if track.kind == "text" \
				else "%.2f 秒　%s" % [at, str(shown)]
	if selected_key >= 0 and not available.has(str(selected_key)):
		selected_key = -1
	if available.size() < keys.size():
		_label("帯の外のキーは端の動きを保つために残ります。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var key_picker := _pick("キー", available, str(selected_key), func(id: String):
		selected_key = int(id)
		seek(Cuts.key_origin(track) + float(keys[selected_key][0]))
		_rebuild())
	key_picker.name = &"StoryKeyList"
	if Cuts.MASK_CHANNELS.has(prop):
		_mask_key_picker = key_picker
	elif track.kind == "text":
		key_picker.name = &"StoryTextKeyList"
	_button(_fields, "再生位置にキーを足す", _insert_keys.bind([channel])).name = &"StoryAddChannelKey"
	_button(_fields, "全項目にキーを足す", _insert_keys.bind(schema.keys()))
	if selected_key >= 0 and selected_key < keys.size():
		var key: Array = keys[selected_key]
		var first := float(track.start) - origin
		var last := float(track.end) - origin
		if selected_key > 0:
			first = maxf(first, float(keys[selected_key - 1][0]) + 0.01)
		if selected_key + 1 < keys.size():
			last = minf(last, float(keys[selected_key + 1][0]) - 0.01)
		if first <= last:
			_number_with_frames("キーの時刻", float(key[0]) + origin, first + origin, last + origin, func(v: float):
				var before := _edit_view()
				var current_origin := Cuts.key_origin(track)
				key[0] = clampf(v - current_origin, first, last)
				seek(current_origin + float(key[0]))
				_changed("キーの時刻を変更", before), 0.01, &"StoryKeyTime")
		_value("キーの値", key[1], func(v: Variant):
			key[1] = v
			var shown: Variant = _position_value_for_listing(track, prop, v)
			if track.kind == "text":
				key_picker.set_item_text(key_picker.selected, _text_key_label(Cuts.key_origin(track) + float(key[0]), prop, shown))
			elif _position_panel_origin(track, prop) != 0.0:
				key_picker.set_item_text(key_picker.selected, "%.2f 秒　%s" % [Cuts.key_origin(track) + float(key[0]), str(shown)])
			elif channel == "pan":
				key_picker.set_item_text(key_picker.selected, "%.2f 秒　%+.1f" % [Cuts.key_origin(track) + float(key[0]), v])
			elif channel in ["strength", "silhouette"] or Cuts.is_expression_progress_channel(channel):
				key_picker.set_item_text(key_picker.selected, "%.2f 秒　%.2f%%" % [Cuts.key_origin(track) + float(key[0]), v])
			_changed("キーの値を変更"))
		if not Cuts.is_discrete_channel(channel, base):
			_motion_fields(key, selected_key == keys.size() - 1, Cuts.is_color_channel(channel))
		var remove_key := _button(_fields, "このキーを消す", _remove_channel_key.bind(selected_key))
		remove_key.tooltip_text = "選んだキーを消します。"
	var remove_track := _button(_fields, "このトラックを外す", _remove_track_at.bind(selected))
	remove_track.name = "StoryTrackRemove"
	var clip_problem := _clip_edit_problem({}, [track.id]) if _clip_participant(track) else ""
	remove_track.disabled = _feeds_particles(track.id) or Cuts.bone_emitter_uses(shot, track.id) or not clip_problem.is_empty()
	if Cuts.bone_emitter_uses(shot, track.id):
		remove_track.tooltip_text = "この立ち絵を外す前に、使っている粒子帯で骨の指定を解除してください。"
	elif not clip_problem.is_empty():
		remove_track.tooltip_text = clip_problem
	elif Cuts.gpu_link_uses(shot, track.id):
		remove_track.tooltip_text = "この帯を外す前に、使っているGPU粒子の帯で発生源・付いていく先を外してください。"
	elif remove_track.disabled:
		remove_track.tooltip_text = "元の帯を外す前に、参照している子の粒子帯で連鎖を解除してください。"
	_sync_preview_bounds()


# 座標と変形の項目名を数値行と詳細欄で揃える。
func _row_title(prop: String, track: Dictionary) -> String:
	if prop != "opacity" and Cuts.STANDARD_DRAW_FIELDS.has(prop):
		return Cuts.STANDARD_DRAW_FIELDS[prop][0]
	return _property_title(prop, track.kind, track)


func _figure_type_row(rows: Control, track: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var caption := preload("cutscene_number_caption.gd").new()
	caption.text = "図形の種類"
	caption.key.visible = false
	row.add_child(caption)
	var picker := OptionButton.new()
	picker.name = &"StoryFigureType"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	picker.add_theme_font_size_override("font_size", 13)
	picker.add_theme_color_override("font_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var face := caption.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		face.content_margin_left = 3
		picker.add_theme_stylebox_override(state, face)
	caption.pressed.connect(func(): picker.show_popup())
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for shape: String in Cuts.FIGURE_TYPES:
		picker.add_item(shape)
	picker.select(Cuts.FIGURE_TYPES.find(track.figure.type))
	picker.item_selected.connect(func(index: int):
		var before := _edit_view()
		track.figure.type = Cuts.FIGURE_TYPES[index]
		_changed("図形の種類を変更", before))
	row.add_child(picker)
	row.add_child(Control.new())
	rows.add_child(row)
	_inspector.register_item("object", row)


# 項目と数値を横に並べ、キーの状態は時計の印で示す。
func _build_property_rows(track: Dictionary, schema: Dictionary) -> void:
	var filter_rows: Array = Cuts.FilterObjects.Fields.ROWS.get(track.get("filter_name", ""), [])
	if schema.is_empty() and filter_rows.is_empty():
		return
	var no_key: Array = Cuts.no_key_channels(track.kind)
	var movable := Cuts.channels_for(track)
	if track.get("filter_name", "") in Cuts.AudioEffects.FIXED_TITLES:
		no_key = no_key + filter_rows
	# 文字列の設定は、専用の欄（本文・色・画像など）で編集する。
	var dedicated: Array = ["text", "align", "name_plate_color"] if track.kind == "text" \
		else (["color", "border_color", "image"] if track.kind == "message_window" else [])
	var rows := VBoxContainer.new()
	rows.name = &"StoryPropertyRows"
	rows.add_theme_constant_override("separation", 2)
	_fields.add_child(rows)
	var ordered: Array = Cuts.STANDARD_DRAW_ORDER.filter(func(prop: String) -> bool:
		return schema.has(prop))
	if track.kind == "text":
		for prop: String in _inspector.TEXT_ROWS:
			if schema.has(prop):
				ordered.append(prop)
	for prop: String in schema:
		if not ordered.has(prop):
			ordered.append(prop)
	var source: String = track.get("frame_source", {}).get("type", "")
	if Custom.Fields.NAMES.has(source):
		# 先に標準描画、その後は色、選択肢、数値を実機の保存順で並べる。
		ordered = ordered.filter(func(key: String) -> bool: return Cuts.STANDARD_DRAW_ORDER.has(key))
		ordered.append_array(Custom.Fields.ORDER[source])
	if track.kind == Cuts.GROUP_CONTROL:
		ordered = Cuts.GROUP_FIELDS.keys()
	if not filter_rows.is_empty():
		ordered = filter_rows
	for prop: String in ordered:
		if prop in dedicated:
			continue
		var group := "drawing" if prop in Cuts.STANDARD_DRAW_ORDER and track.kind not in [Cuts.CAMERA_CONTROL, Cuts.GROUP_CONTROL] else "object"
		if track.has("clear_audio_buffer") or (prop in ["volume", "pan"] and Cuts.video_has_audio(track)):
			group = "playback"
		if not _inspector.groups.has(group):
			var heading := "描画" if group == "drawing" else _object_kind_name(track)
			_inspector.section(rows, "音声再生" if group == "playback" else heading, group)
			if track.kind in Cuts.FilterObjects.EFFECT_KINDS:
				_inspector.groups[group].button.hide()
			if group == "object" and track.has("figure"):
				_figure_type_row(rows, track)
		if track.get("filter_options", {}).has(prop):
			preload("cutscene_filter_options.gd").add_option(self, rows, track, prop)
			continue
		if Custom.Fields.OPTIONS.get(source, {}).has(prop):
			Custom.add_option(self, rows, track, prop)
			continue
		var title := Cuts.row_caption(track.kind, prop, _row_title(prop, track))
		if _percent_audio(track) and prop == "pan":
			title = "左右"
		var row := HBoxContainer.new()
		if track.kind == Cuts.GROUP_CONTROL and prop == "opacity":
			row.set_meta(&"story_aux", true)
		if track.has("video") and group == "object":
			row.set_meta(&"story_aux",true)
		if track.kind == "text" and group == "object":
			if _inspector.TEXT_ROWS.has(prop):
				title = _inspector.TEXT_ROWS[prop]
			elif not Cuts.MASK_CHANNELS.has(prop):
				row.set_meta(&"story_aux", true)
		var value = _property_at(track, prop, schema[prop], _property_sample_time(track))
		var numeric := value is float or value is int
		row.add_theme_constant_override("separation", 6)
		rows.add_child(row)
		_inspector.register_item(group, row)
		row.add_child(Control.new())
		var label := preload("cutscene_number_caption.gd").new()
		label.text = title
		label.name = "StoryPropertyLabel_" + prop
		if numeric and prop not in no_key and movable.has(prop):
			label.tooltip_text = title + "の移動方法"
			label.pressed.connect(_open_movement_menu.bind(prop))
		else:
			label.tooltip_text = title + "の詳しいキー設定へ"
			label.pressed.connect(_open_property_details.bind(prop))
		row.add_child(label)
		var input: Control
		if numeric:
			var slider := PropertySlider.new()
			slider.inspector_row = true
			slider.dash_at_zero = track.kind == "text" and prop == "reveal_speed"
			if Cuts.FilterObjects.Fields.NUMBERS.has(prop):
				slider.digits = step_decimals(Cuts.FilterObjects.Fields.NUMBERS[prop][3])
			if Custom.Fields.NUMBERS.has(prop):
				slider.digits = step_decimals(Custom.Fields.NUMBERS[prop][3])
				if source == "custom_wave" and Custom.WAVE_HINTS.has(title):
					label.tooltip_text = Custom.WAVE_HINTS[title]
			if Cuts.ScreenEffects.FIELDS.has(prop):
				slider.digits = step_decimals(Cuts.ScreenEffects.FIELDS[prop][3])
				if prop == "partial_blur":
					label.tooltip_text = "マスクをぼかして境界を滑らかにします"
			if prop in ["figure_size", "figure_line", "layers", "target_layer", "focus_layer"] or (track.kind == Cuts.TIME_CONTROL_OBJECT and prop in ["frame_drop", "repeat"]):
				slider.digits = 0
			var shown := _panel_value(track, prop, float(value))
			var limits := _panel_limits(track, prop, float(value))
			var range_px := _property_slider_range(track, prop, limits, shown)
			slider.min_value = range_px[0]
			slider.max_value = range_px[1]
			slider.allow_lesser = range_px[0] > limits[0]
			slider.allow_greater = range_px[1] < limits[1]
			slider.step = limits[2]
			slider.value = shown
			slider.value_changed.connect(_edit_property_row.bind(String(track.id), prop))
			# 子の横棒が入力を受けるため、横棒の最初の値より前に履歴を開く。
			slider.bar.gui_input.connect(_pointer_edit_input.bind(slider))
			_watch_spin_edit(slider)
			input = slider
		elif Cuts.is_color_channel(prop) and value is String:
			label.add_color_icon(_open_selected_color.bind(prop))
			var color_row := ColorRow.new()
			var menu := color_row.presets.get_popup()
			color_row.presets.about_to_popup.connect(_prepare_color_presets.bind(menu, prop))
			menu.id_pressed.connect(_use_color_preset.bind(menu, prop))
			color_row.code_button.pressed.connect(_open_row_color.bind(prop, false, true))
			color_row.dropper.pressed.connect(_open_row_color.bind(prop, true))
			input = color_row
			_color_panel.add_color_target(_row_title(prop, track), prop)
			input.pressed.connect(_open_row_color.bind(prop))
		else:
			var display := Button.new()
			display.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			display.clip_text = true
			display.pressed.connect(_open_property_details.bind(prop))
			input = display
		input.name = "StoryPropertyValue_" + prop
		input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		input.custom_minimum_size.x = 122.0
		row.add_child(input)
		row.add_child(Control.new())
		var key := label.key
		key.name = "StoryPropertyKey_" + prop
		key.pressed.connect(_add_property_row_key.bind(prop))
		key.visible = prop not in no_key
		_property_rows[prop] = {"input": input, "key": key, "caption": label}
		if track.kind == "text" and prop in ["x", "y"] and input is PropertySlider:
			input.get_line_edit().gui_input.connect(_fixed_xy_tab.bind(input, String(track.id), prop))
		if track.kind == "text" and prop == "reveal_speed":
			preload("cutscene_text_face.gd").add_row(self, rows, track)
		if track.kind == "text" and prop == "outline_color":
			preload("cutscene_text_style.gd").add_row(self, rows, track)
		# 標準描画の最後（透明度の次）に合成モード。
		if prop == "opacity" and Cuts.STANDARD_DRAW_KINDS.has(track.kind):
			_layer_blend_setting(track, Cuts.PARTICLE_BLENDS if track.kind == Cuts.PARTICLE else Cuts.LAYER_BLENDS, rows)
	_sync_property_rows()


# X/Y だけは固定値の直接入力から隣の直接入力に移れる。
	if track.get("filter_name", "") in Cuts.AudioEffects.FIXED_TITLES:
		rows.add_child(Cuts.AudioEffects.note(track.filter_name))

func _fixed_xy_tab(event: InputEvent, source: PropertySlider, id: String, prop: String) -> void:
	if not event is InputEventKey or event.keycode != KEY_TAB or not event.pressed or event.echo \
			or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	var peer := ""
	if prop == "x" and not event.shift_pressed:
		peer = "y"
	elif prop == "y" and event.shift_pressed:
		peer = "x"
	if peer.is_empty() or _fixed_xy_tab_field(id, prop) != source or _fixed_xy_tab_field(id, peer) == null:
		return
	var edit := source.get_line_edit()
	if not source.editing or not edit.has_focus() or edit.get_menu().visible:
		return
	edit.accept_event()
	var board_window := get_window()
	var current_shot := shot
	var at := time
	# 既存の確定・履歴処理を通し、詳細欄の再構築が済んでから取得し直す。
	edit.release_focus()
	if board_window.gui_get_focus_owner() == null:
		_focus_fixed_xy_tab.call_deferred(current_shot, id, prop, peer, at, board_window)


func _focus_fixed_xy_tab(current_shot: Dictionary, id: String, prop: String, peer: String,
		at: float, board_window: Window) -> void:
	if not is_instance_valid(board_window) or get_window() != board_window \
			or not is_same(current_shot, shot) or not is_equal_approx(time, at) \
			or board_window.gui_get_focus_owner() != null or _fixed_xy_tab_field(id, prop) == null:
		return
	var field := _fixed_xy_tab_field(id, peer)
	if field != null:
		field.get_line_edit().grab_focus()


func _fixed_xy_tab_field(id: String, prop: String) -> PropertySlider:
	var track := _current()
	if track.get("id") != id or track.get("kind") != "text" or _band_selection.size() > 1 \
			or not _can_edit_target(track) or not BandGroups.group_of(track).is_empty() \
			or _layer_is_locked(int(track.get("layer", 0))) \
			or not track.get("keys", {}).get(prop, []).is_empty():
		return null
	var field := _property_rows.get(prop, {}).get("input") as PropertySlider
	if not is_instance_valid(field) or field.is_queued_for_deletion() or field.endpoint or field.pair_active \
			or not field.editable or not field.is_visible_in_tree() or field.get_window() != get_window():
		return null
	return field


# 数値欄は既存の入力範囲を使い、読み込んだ値を表示の都合で丸めない。
func _property_row_range(track: Dictionary, prop: String, value: float) -> Array[float]:
	if Cuts.FilterObjects.Fields.NUMBERS.has(prop):
		var settings: Array = Cuts.FilterObjects.Fields.NUMBERS[prop]
		return [settings[1], settings[2], settings[3]]
	if Cuts.ScreenEffects.FIELDS.has(prop) or Custom.Fields.NUMBERS.has(prop):
		var spec: Array = Cuts.ScreenEffects.FIELDS.get(prop, Custom.Fields.NUMBERS.get(prop))
		return [spec[1], spec[2], spec[3]]
	if Cuts.FIGURE_FIELDS.has(prop):
		var field: Array = Cuts.FIGURE_FIELDS[prop]
		return [field[1], field[2], field[3]]
	var bounds: Array[float] = [-10000.0, 10000.0, 0.01]
	var kind: String = track.kind
	if REGION_EFFECTS.has(kind):
		var spec: Array = REGION_EFFECTS[kind].fields[prop]
		bounds = [float(spec[1]), float(spec[2]), float(spec[3])]
	elif prop == "opacity":
		bounds = [0.0, 1.0, 0.01]
	elif not Cuts.standard_limits(kind, prop).is_empty():
		bounds = Cuts.standard_limits(kind, prop)
	elif Cuts.MASK_CHANNELS.has(prop):
		var spec: Vector2 = Cuts.MASK_CHANNELS[prop]
		bounds = [spec.x, spec.y, 0.01]
	elif kind == "text" and Cuts.TEXT_FIELDS.has(prop):
		var spec: Array = Cuts.TEXT_FIELDS[prop]
		bounds = [float(spec[1]), float(spec[2]), float(spec[3])]
	elif kind == "message_window" and Cuts.WINDOW_FIELDS.has(prop):
		var spec: Array = Cuts.WINDOW_FIELDS[prop]
		bounds = [float(spec[1]), float(spec[2]), float(spec[3])]
	elif kind == Cuts.COMPOSITION and Cuts.COMPOSITION_FIELDS.has(prop):
		var spec: Array = Cuts.COMPOSITION_FIELDS[prop]
		bounds = [float(spec[1]), float(spec[2]), float(spec[3])]
	elif kind == Cuts.GROUP_CONTROL and Cuts.GROUP_FIELDS.has(prop):
		var spec: Array = Cuts.GROUP_FIELDS[prop]
		bounds = [float(spec[1]), float(spec[2]), float(spec[3])]
		if prop == "rotation":
			bounds = [-3600.0, 3600.0, 0.01]
	elif not Cuts.ObjectControl.field(kind, prop).is_empty():
		var spec: Array = Cuts.ObjectControl.field(kind, prop)
		bounds = [float(spec[1]), float(spec[2]), float(spec[3])]
	elif kind == Cuts.CAMERA_CONTROL and Cuts.CameraControl.FIELDS.has(prop):
		var spec: Array = Cuts.CameraControl.FIELDS[prop]
		bounds = [float(spec[1]), float(Cuts.CameraControl.PANEL_MAX.get(prop, spec[2])), float(spec[3])]
	elif kind == "camera" and prop == "zoom":
		bounds = [Cuts.CAMERA_ZOOM_MIN, Cuts.CAMERA_ZOOM_MAX, 0.001]
	elif kind == "audio" and prop == "pan":
		bounds = [-Cuts.AUDIO_PAN_LIMIT, Cuts.AUDIO_PAN_LIMIT, 0.1]
	elif Cuts.is_expression_progress_channel(prop) or prop in ["silhouette", "strength"]:
		bounds = [0.0, 100.0, 0.1]
	elif prop == "figure_outline_size":
		bounds = [0.0, Cuts.FIGURE_OUTLINE_MAX, 0.01]
	elif prop == "size":
		bounds = [Cuts.PARTICLE_SIZE.x, Cuts.PARTICLE_SIZE.y, 0.01]
	bounds[0] = minf(bounds[0], value)
	bounds[1] = maxf(bounds[1], value)
	return bounds


# 保存と実際の下見を変えず、絶対位置の編集欄だけを舞台中央基準にする。
func _position_panel_origin(track: Dictionary, prop: String) -> float:
	if prop not in ["x", "y"]:
		return 0.0
	var kind: String = track.get("kind", "")
	if kind not in ["portrait", "text"] and not (kind == Cuts.FRAME_CLIP and track.has("figure") \
			and not track.has("frame_source")):
		return 0.0
	return (Cuts.STAGE_SIZE.x if prop == "x" else Cuts.STAGE_SIZE.y) * 0.5


func _position_value_for_listing(track: Dictionary, prop: String, stored: Variant) -> Variant:
	if _position_panel_origin(track, prop) != 0.0 and (stored is float or stored is int):
		return _panel_value(track, prop, float(stored))
	return stored


# 音量を百分率で、左右を -100〜100 で見せる音の物（オーディオバッファと、音声付きの動画ファイルの標準再生）。
func _percent_audio(track: Dictionary) -> bool:
	return track.has("clear_audio_buffer") or Cuts.video_has_audio(track)


# 音声バッファと動画の音だけ音量を百分率で表示する。
func _panel_value(track: Dictionary, prop: String, stored: float) -> float:
	if _percent_audio(track) and prop == "volume":
		return stored * 100.0
	return Cuts.shown_value(track.kind, prop, stored) - _position_panel_origin(track, prop)


# 音量の欄は百分率、既存の音声プロパティは倍率。
func _panel_limits(track: Dictionary, prop: String, stored: float) -> Array[float]:
	if _percent_audio(track) and prop == "volume":
		return [0.0, 1000.0, 0.01]
	if _percent_audio(track) and prop == "pan":
		return [-Cuts.AUDIO_PAN_LIMIT, Cuts.AUDIO_PAN_LIMIT, 0.01]
	var limits := Cuts.shown_limits(track.kind, prop, _property_row_range(track, prop, stored))
	var origin := _position_panel_origin(track, prop)
	limits[0] -= origin
	limits[1] -= origin
	# 画面効果とカスタムオブジェクトの標準描画では、この2項目を小数3桁で保存する。
	var source: String = track.get("frame_source", {}).get("type", "")
	if prop in ["scale", "aspect"] and (source in [Cuts.ScreenEffects.SCAN, Cuts.ScreenEffects.EDGE] or Custom.Fields.NAMES.has(source)):
		limits[2] = 0.001
	return limits


# よく使う範囲を横棒に収め、範囲外の値は従来どおり文字から指定できる。
func _property_slider_range(track: Dictionary, prop: String, limits: Array[float], value: float) -> Array[float]:
	var usual := Vector2(limits[0], limits[1])
	match prop:
		"x": usual = Vector2(-960, 2880)
		"y": usual = Vector2(-540, 1620)
		"text_size": usual = Vector2(1, 256)
		"letter_spacing", "line_spacing": usual = Vector2(-100, 100)
		"scale", "layers": usual = Vector2(0, 1000)
		"custom_wave_res_x", "custom_wave_res_y", "custom_wave_gap_x", "custom_wave_gap_y":
			usual = Vector2(0, 256)
		"rotation", "rotation_x", "rotation_y": usual = Vector2(-180, 180)
	usual -= Vector2.ONE * _position_panel_origin(track, prop)
	return [maxf(limits[0], minf(usual.x, value)), minf(limits[1], maxf(usual.y, value))]


func _property_sample_time(track: Dictionary) -> float:
	return clampf(time, float(track.start), float(track.end)) - Cuts.key_origin(track)


# 下見と同じ補間で今の値を読み、キー作成にも同じ値を使う。
func _property_at(track: Dictionary, prop: String, fallback: Variant, at: float) -> Variant:
	var base = _base_value(track, prop, fallback)
	var keys: Array = track.get("keys", {}).get(prop, [])
	if keys.is_empty():
		return base
	if Cuts.is_discrete_channel(prop, base):
		var previous := Cuts.step_key(keys, at)
		return base if previous.is_empty() else previous[1]
	var value = Motion.sample(keys, at, track.get("split_group", track.id), track.keys, prop, track)
	return "#" + value.to_html() if value is Color else value


# 数値キーの区間を選ぶ。中間点ちょうどでは右側の区間、最後は最終区間。
func _sync_interval(slider: PropertySlider, track: Dictionary, prop: String, keys: Array, at: float, within: bool) -> void:
	var paired := keys.size() >= 2 and not Cuts.is_discrete_channel(prop, keys[0][1])
	slider.show_pair(paired)
	if not paired:
		return
	var left := MovementMenu.interval(keys, _pinned_key_time(track, at))
	for side in 2:
		var point: Array = keys[left + side]
		var field: PropertySlider
		if slider.pair.get_child_count() <= side:
			field = PropertySlider.new()
			field.inspector_row = true
			field.endpoint = true
			field.digits = slider.digits
			field.coordinate = prop in ["x", "y"]
			field.name = ("StoryIntervalStart_" if side == 0 else "StoryIntervalEnd_") + prop
			field.bar.gui_input.connect(_pointer_edit_input.bind(field))
			_watch_spin_edit(field)
			slider.pair.add_child(field)
			field.released.connect(_sync_property_rows, CONNECT_DEFERRED)
			field.get_line_edit().focus_exited.connect(_sync_property_rows, CONNECT_DEFERRED)
			field.value_changed.connect(_edit_interval.bind(String(track.id), prop, field))
		else:
			field = slider.pair.get_child(side)
		# 入力途中に再生位置が動いても別のキーに書かない。
		if field.held or field.editing:
			continue
		var v := _panel_value(track, prop, float(point[1]))
		if field.key_time == float(point[0]) and field.editable == within and absf(field.value - v) < 0.000001:
			continue
		if field.key_time != float(point[0]):
			field.initial = v
		field.key_time = float(point[0])
		var limits := _panel_limits(track, prop, float(point[1]))
		field.set_block_signals(true)
		field.min_value = limits[0]
		field.max_value = limits[1]
		field.step = limits[2]
		field.set_value_no_signal(v)
		field.set_block_signals(false)
		field.editable = within
		field.modulate.a = 1.0 if within else 0.55
		field.bar.tooltip_text = ("%s　%.3f秒" % ["開始値" if side == 0 else "終了値", field.key_time])
		field.bar.queue_redraw()


# 下見で区間の枠をつかんだ後は、再生位置が変わるまで、その中間点から始まる区間を設定欄に出す（AviUtl2 の実機）。
func _pinned_key_time(track: Dictionary, at: float) -> float:
	if _object_guide == null:
		return at
	var pin: Dictionary = _object_guide.section_pin
	if pin.get("id", "") != track.get("id") or not is_equal_approx(float(pin.get("playhead", -1.0)), time):
		return at
	return float(pin.time)


func _sync_preview_section_pin() -> void:
	_sync_property_rows()
	_object_guide.queue_redraw()


# 表示時に既存値まで広げた範囲を、新たな入力の上限には使わない。
func _panel_input(track: Dictionary, prop: String, value: float) -> float:
	if _percent_audio(track) and prop == "volume":
		return clampf(value, 0.0, 1000.0) / 100.0
	var stored := Cuts.stored_value(track.kind, prop, value) + _position_panel_origin(track, prop)
	if track.kind == Cuts.GROUP_CONTROL and prop == "rotation":
		return clampf(stored, -3600.0, 3600.0)
	if track.kind == Cuts.CAMERA_CONTROL and Cuts.CameraControl.PANEL_MAX.has(prop):
		return minf(stored, Cuts.CameraControl.PANEL_MAX[prop])
	return stored


# 再生位置や自動キーを動かさず、押した端点の数値だけを入れ替える。
func _edit_interval(value: float, id: String, prop: String, field: PropertySlider) -> void:
	var track := _current()
	if track.get("id") != id or not _property_rows.has(prop) or field.get_parent() != _property_rows[prop].input.pair:
		return
	var keys: Array = track.get("keys", {}).get(prop, [])
	var index := _camera_key_at(keys, field.key_time)
	if keys.size() < 2 or index < 0 or not _time_in_track(track, time):
		_sync_property_rows()
		return
	var shown := value
	value = _panel_input(track, prop, value)
	if float(keys[index][1]) == value and _selected_number_targets(track, prop).is_empty():
		return
	var before := _edit_view() if _group_view.is_empty() else _group_view
	keys[index][1] = value
	var others := _write_selected_endpoints(track, prop, field.get_index(), shown)
	_changed("選んだ帯の区間の値をまとめて調整" if others > 0 else "区間の値を調整", before)
	if prop == channel:
		if prop == "x" and track.kind == Cuts.FRAME_CLIP and track.has("figure") \
				and not track.has("frame_source") and not field.held:
			var side := field.get_index()
			var edited_first := index - side
			if side in [0, 1] and edited_first == MovementMenu.interval(keys, _key_time(track)):
				var first: Array = keys[edited_first]
				if first.size() <= 2 or String(first[2]) == "linear":
					# 同じ区間内で隣の数値を押したときだけ、入力中の行を残す。
					var paired: PropertySlider = _property_rows[prop].input
					_refresh_x_interval_details.call_deferred(id, paired.get_instance_id())
					return
		_property_details_dirty = true
		if _group_view.is_empty():
			if prop == "x" and track.kind == "text" and not field.held and not _playing \
					and _band_selection.size() <= 1 and BandGroups.group_of(track).is_empty():
				var text_side := field.get_index()
				var text_first := index - text_side
				if text_side in [0, 1] and text_first >= 0 and text_first == MovementMenu.interval(keys, _key_time(track)):
					var start_key: Array = keys[text_first]
					if start_key.size() <= 2 or String(start_key[2]) == "linear":
						var text_row: PropertySlider = _property_rows[prop].input
						_refresh_after_text_fold_press.call_deferred(id, time, text_row.get_instance_id())
						return
			_refresh_property_details.call_deferred()


# 区間の端の一括変更：選んだ同じ種類の帯の、再生位置の区間の同じ端（side 0=始まり、1=終わり）へ書く。
# 区間（キー2個以上）が無い帯や、再生位置が帯の外の帯は変えずに本数を知らせる。
func _write_selected_endpoints(current: Dictionary, prop: String, side: int, shown: float) -> int:
	var written := 0
	var skipped := 0
	for track: Dictionary in _selected_number_targets(current, prop):
		var keys: Array = track.get("keys", {}).get(prop, [])
		if keys.size() < 2 or Cuts.is_discrete_channel(prop, keys[0][1]) or not _time_in_track(track, time):
			skipped += 1
			continue
		var at := _key_time(track)
		var point: Array = keys[MovementMenu.interval(keys, at) + side]
		var limits := _panel_limits(track, prop, float(point[1]))
		point[1] = _panel_input(track, prop, clampf(shown, limits[0], limits[1]))
		written += 1
	if skipped > 0:
		_show_track_status("選んだ帯のうち %d 本は、再生位置に区間が無いため変えていません。" % skipped)
	return written


# 確定時に同じ見出しが押された場合、そのボタンの通常解放の後で作り直す。
func _refresh_after_text_fold_press(id: String, at: float, row_id: int) -> void:
	if not _property_details_dirty or not _group_view.is_empty():
		return
	var row := instance_from_id(row_id) as PropertySlider
	if row != null and row.is_inside_tree() and not _playing and time == at and _current().get("id") == id \
			and channel == "x" and _property_rows.get("x", {}).get("input") == row \
			and _inspector.hold_text_fold_pointer(id):
		var again := _refresh_after_text_fold_press.bind(id, at, row_id)
		var tree := get_tree()
		if tree != null and not tree.process_frame.is_connected(again):
			tree.process_frame.connect(again, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		return
	_refresh_property_details()


# 直線移動Xの入力でだけ、同じ行の端点から焦点が抜けるまで詳細欄の再構築を待つ。
func _refresh_x_interval_details(id: String, row_id: int) -> void:
	var row := instance_from_id(row_id) as PropertySlider
	if row == null or not row.is_inside_tree() or row.pair == null or channel != "x" \
			or _current().get("id") != id or _property_rows.get("x", {}).get("input") != row:
		return
	var focus := row.get_viewport().gui_get_focus_owner()
	if focus != null:
		for endpoint: Node in row.pair.get_children():
			if endpoint is PropertySlider and endpoint.editable and endpoint.get_line_edit() == focus:
				var again := _refresh_x_interval_details.bind(id, row_id)
				if not focus.focus_exited.is_connected(again):
					focus.focus_exited.connect(again, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
				return
	_property_details_dirty = true
	_refresh_property_details()


# 再生位置や直接操作からの変化を、変更通知を出さずに右欄へ写す。
func _sync_property_rows() -> void:
	if _property_rows.is_empty():
		return
	var track := _current()
	if track.is_empty():
		return
	var schema: Dictionary = Cuts.settings_for(track)
	var within := _time_in_track(track, time)
	var at := _key_time(track)
	var sample_at := _property_sample_time(track)
	for prop: String in _property_rows:
		if not schema.has(prop):
			continue
		var entry: Dictionary = _property_rows[prop]
		var keys: Array = track.get("keys", {}).get(prop, [])
		var index := _camera_key_at(keys, at) if within else -1
		var value = _property_at(track, prop, schema[prop], sample_at)
		entry.caption.sync_clock(not keys.is_empty(), index >= 0)
		entry.key.disabled = not within
		entry.key.tooltip_text = "この時刻にキーあり・選択" if index >= 0 else (("キーあり・" if not keys.is_empty() else "") + "今の時刻にキーを足す" if within else "帯の内側でキーを追加できます。")
		if entry.input is PropertySlider:
			var slider: PropertySlider = entry.input
			var stored := float(value)
			value = _panel_value(track, prop, stored)
			if slider.value != float(value):
				var limits := _panel_limits(track, prop, stored)
				slider.set_block_signals(true)
				if not slider.held:
					var range_px := _property_slider_range(track, prop, limits, float(value))
					slider.min_value = range_px[0]
					slider.max_value = range_px[1]
					slider.allow_lesser = range_px[0] > limits[0]
					slider.allow_greater = range_px[1] < limits[1]
				slider.set_value_no_signal(float(value))
				slider.set_block_signals(false)
				slider.bar.queue_redraw()
			slider.editable = keys.is_empty() or (within and (index >= 0 or _object_auto_key))
			_sync_interval(slider, track, prop, keys, at, within)
			slider.modulate.a = 1.0 if slider.editable or (slider.pair != null and slider.pair.visible) else 0.55
			slider.bar.tooltip_text = ("ドラッグで調整、数値をクリックして入力。今の値を編集します。"
				if slider.editable else "帯の中に移動して、キーを選ぶか自動キーを有効にしてください。")
			if slider.editable and track.kind == "text" and prop == "reveal_speed":
				slider.bar.tooltip_text = ("1秒間に表示する文字数です。\n"
					+ "未指定（---）なら文字送りはありません。\n" + slider.bar.tooltip_text)
		elif entry.input is ColorRow:
			entry.input.show_value(str(value))
		else:
			var text := str(value)
			if prop == "facing":
				text = {"near": "手前", "far": "奥"}.get(text, text)
			entry.input.text = "（未設定）" if text.is_empty() else text.get_slice("\n", 0)
			entry.input.tooltip_text = text + "\nクリックして詳しい設定へ"


# 同じ種類の選択物を先に照合し、時刻の違うキーへの部分的な書き込みを防ぐ。
func _selected_color_keys(prop: String) -> Dictionary:
	var current := _current()
	var targets := {}
	if not _can_edit_target(current) or not _band_selection.has(current.id):
		return targets
	for track: Dictionary in shot.tracks:
		if not _band_selection.has(track.id) or track.kind != current.kind or not _can_edit_target(track):
			continue
		if not _without_clip_effects(track, Cuts.settings_for(track)).has(prop):
			continue
		var keys: Array = track.get("keys", {}).get(prop, [])
		var index := _camera_key_at(keys, _key_time(track))
		if not keys.is_empty() and (not _time_in_track(track, time) or index < 0):
			return {}
		targets[track.id] = index
	return targets


func _open_selected_color(prop: String) -> void:
	var current := _current()
	if not _band_selection.has(current.id) or _band_selection.size() < 2:
		_open_row_color(prop)
		return
	if not _can_edit_target(current):
		_color_panel.bind_source(null, "施錠された帯の色は変更できません")
		return
	var targets := _selected_color_keys(prop)
	if targets.is_empty():
		_color_panel.bind_source(null, "編集するキーを選択してください")
		_show_track_status("色をまとめて変更するには、キーがある各帯のキー位置を揃えてください。")
		return
	_open_row_color(prop)
	# 施錠帯を除いて1件でも、開いた時の一括編集先として確定時に再照合する。
	var narrowed: bool = targets.size() == 1 and shot.tracks.any(func(track: Dictionary) -> bool:
		return _band_selection.has(track.id) and track.kind == current.kind and not track.get("locked", false) \
			and not _can_edit_target(track) and _without_clip_effects(track, Cuts.settings_for(track)).has(prop))
	if (targets.size() > 1 or narrowed) and is_instance_valid(_color_panel.source):
		_color_panel.set_color_group(targets)


# 色設定の一操作につき作品と下見の更新は一度だけ行う。
func _change_selected_color(prop: String, targets: Dictionary, value: Color, part: String) -> bool:
	if targets != _selected_color_keys(prop):
		_show_track_status("選択かキー位置が変わりました。色設定のアイコンを押し直してください。")
		return false
	var changed := false
	for track: Dictionary in shot.tracks:
		if not targets.has(track.id):
			continue
		var index: int = targets[track.id]
		var old: String = track.keys[prop][index][1] if index >= 0 else _base_value(track, prop, Cuts.settings_for(track)[prop])
		var previous := Color(old)
		var next := value
		if part == "rgb":
			next.a = previous.a
		elif part == "alpha":
			next = Color(previous, value.a)
		if next.to_html() == previous.to_html():
			continue
		if index >= 0:
			track.keys[prop][index][1] = "#" + next.to_html()
		else:
			track.get_or_add("properties", {})[prop] = "#" + next.to_html()
		changed = true
	if changed:
		_changed("選択した色をまとめて変更")
	return true


func _preset_target(prop: String) -> Array:
	return [_current().get("id"), selected_key, time, _band_selection.duplicate(), _key_selection.duplicate(), _property_rows.get(prop, {}).get("input")]


func _prepare_color_presets(menu: PopupMenu, prop: String) -> void:
	menu.set_meta("target", _preset_target(prop))
	_color_panel.palettes.fill_presets(menu)


# 名前から選んだ色も、色見本と同じ時刻の編集先にだけ反映する。
func _use_color_preset(index: int, menu: PopupMenu, prop: String) -> void:
	var value: Variant = _color_panel.palettes.preset_color(menu, index)
	if menu.get_meta("target", []) != _preset_target(prop) or not value is Color:
		return
	_open_row_color(prop)
	if is_instance_valid(_color_panel.source):
		_color_panel.picker._apply(Color(value, _color_panel.source.color.a), false, "rgb", true)


# 色設定が下に開いても、文字色と影・縁色を切り替えられる位置に保つ。
func _reveal_color_rows() -> void:
	if not _color_panel.is_visible_in_tree() or _current().get("kind") != "text":
		return
	var scroll := _inspector.contents
	for prop: String in ["outline_color", "color"]:
		if not _property_rows.has(prop):
			continue
		var row: Control = _property_rows[prop].input
		if row.is_visible_in_tree() and scroll.is_ancestor_of(row):
			scroll.ensure_control_visible(row)


# 補間中の見本に対して基準値や別のキーを書き換えない。
func _open_row_color(prop: String, sample := false, edit_code := false) -> void:
	var track := _current()
	var keys: Array = track.get("keys", {}).get(prop, [])
	if not keys.is_empty() and (not _time_in_track(track, time) or _camera_key_at(keys, _key_time(track)) < 0):
		_color_panel.bind_source(null, "編集するキーを選択してください")
		_show_track_status("色を変える位置のキーを選択するか、時計ボタンでキーを追加してください。")
		return
	_open_property_details(prop, false)
	if edit_code:
		var row: ColorRow = _property_rows[prop].input
		row.edit_code.call_deferred(_commit_color_code.bind(prop, row, _color_panel.source, selected_key))
		return
	if sample:
		_color_panel.start_sampling()
		return
	var group := _panel_layout._group_of("color")
	if not group.is_empty():
		group.active = "color"
	if not _color_panel.is_visible_in_tree():
		_panel_layout._set_open("color", true)
	_reveal_color_rows.call_deferred()


# 入力開始時の行とキーが現在も編集対象のときだけ適用する。
func _commit_color_code(value: Color, prop: String, row: ColorRow, source: ColorPickerButton, index: int) -> void:
	if not _property_rows.has(prop) or _property_rows[prop].input != row or _color_panel.source != source:
		return
	var track := _current()
	var keys: Array = track.get("keys", {}).get(prop, [])
	if not keys.is_empty() and (index < 0 or not _time_in_track(track, time) or _camera_key_at(keys, _key_time(track)) != index):
		return
	source.color = value
	source.color_changed.emit(value)


func _open_movement_menu(prop: String) -> void:
	if shot.is_empty() or _current().get("locked", false) or not _current_channels().has(prop):
		return
	var caption: Control = _property_rows[prop].caption
	var window := caption.get_window()
	var area := caption.get_global_rect()
	var point := window.get_mouse_position()
	if not area.has_point(point):
		point = area.get_center()
	var details := Input.is_key_pressed(KEY_ALT)
	_open_property_details(prop, details)
	if not details:
		var menu := MovementMenu.new()
		menu.setup(self, prop)
		menu.popup_hide.connect(menu.queue_free)
		window.add_child(menu)
		menu.position = Vector2i(point if window.gui_embed_subwindows else window.get_screen_transform() * point)
		menu.popup()
		window.set_input_as_handled()


func _open_property_details(prop: String, scroll_to_details := true) -> void:
	var track := _current()
	if not _without_clip_effects(track, Cuts.settings_for(track)).has(prop):
		return
	_finish_current_gesture()
	channel = prop
	selected_key = _camera_key_at(track.get("keys", {}).get(prop, []), _key_time(track)) if _time_in_track(track, time) else -1
	_rebuild()
	_timeline.queue_redraw()
	if scroll_to_details:
		_show_property_details.call_deferred()


func _show_property_details() -> void:
	var scroll := _inspector.contents
	if is_instance_valid(_property_details) and scroll.is_ancestor_of(_property_details):
		if _property_details in _inspector.aux_fields and not _property_details.visible:
			_show_aux_bars(true)
		scroll.ensure_control_visible(_property_details)


func _add_property_row_key(prop: String) -> void:
	var track := _current()
	if track.is_empty() or not _time_in_track(track, time) or not _current_channels().has(prop):
		return
	_finish_current_gesture()
	channel = prop
	var keys: Array = track.get("keys", {}).get(prop, [])
	var index := _camera_key_at(keys, _key_time(track))
	if index >= 0:
		selected_key = index
		_rebuild()
		_sync_timeline()
	else:
		_insert_keys([prop])


# 設定欄の数値で、基本の値、現在のキー、自動キーを調整する（下見の直接操作は区間の値を変える別の決まり）。
func _can_write_number(track: Dictionary, keys: Array, index: int) -> bool:
	return keys.is_empty() or (_time_in_track(track, time) and (index >= 0 or _object_auto_key))


func _edit_property_row(value: float, id: String, prop: String) -> void:
	var track := _current()
	if track.get("id") != id or not _property_rows.has(prop):
		return
	var keys: Array = track.get("keys", {}).get(prop, [])
	var at := _key_time(track)
	var index := _camera_key_at(keys, at)
	if not _can_write_number(track, keys, index):
		_sync_property_rows()
		return
	var schema: Dictionary = Cuts.settings_for(track)
	var sampled: float = _property_at(track, prop, schema[prop], _property_sample_time(track))
	var limits := _property_row_range(track, prop, sampled)
	var before := _edit_view() if _group_view.is_empty() else _group_view
	var shown := value
	value = _panel_input(track, prop, value)
	# 図形で隠すのエッジ高さは初期値だけ1.0。入力後は実機保存の上限に合わせる。
	if prop in ["filter_39_08", "filter_40_08"]:
		value = minf(value, 0.3)
	_write_playhead_number(track, prop, clampf(value, limits[0], limits[1]), at, keys, index)
	# 複数の帯を選んでいれば、同じ種類の帯にも同じ値を書く（AviUtl2 の説明書どおり。履歴は1回）。
	var others := _write_selected_numbers(track, prop, shown)
	_changed("選んだ帯の値をまとめて調整" if others > 0 else "項目の値を調整", before)
	if prop == channel:
		_property_details_dirty = true
		if _group_view.is_empty():
			_refresh_property_details.call_deferred()


# 複数選択の一括変更で書く相手：選んだ帯のうち、今の帯と同じ種類で、同じ項目を持ち、施錠・保護されていない帯。
func _selected_number_targets(current: Dictionary, prop: String) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	if _band_selection.size() < 2 or not _band_selection.has(current.get("id", "")):
		return targets
	for track: Dictionary in shot.tracks:
		if track.id == current.id or not _band_selection.has(track.id) or track.kind != current.kind \
				or not _can_edit_target(track):
			continue
		# 音声バッファと普通の音声は種類が同じでも音量の単位が違う（百分率と倍率）ので、混ぜない。
		if track.has("clear_audio_buffer") != current.has("clear_audio_buffer"):
			continue
		if not _without_clip_effects(track, Cuts.settings_for(track)).has(prop):
			continue
		if Cuts.MASK_CHANNELS.has(prop) and not track.get("mask") is Dictionary:
			continue
		targets.append(track)
	return targets


# 設定欄に入れた数（表示の値）を、ほかの選んだ帯にもそれぞれの再生位置のキーへ書く。書いた本数を返す。
# キーがあって再生位置にキーが無い帯は、今の帯と同じ決まり（自動キーが入なら足す、切なら書かない）に従う。
func _write_selected_numbers(current: Dictionary, prop: String, shown: float) -> int:
	var written := 0
	var skipped := 0
	for track: Dictionary in _selected_number_targets(current, prop):
		var keys: Array = track.get("keys", {}).get(prop, [])
		var at := _key_time(track)
		var index := _camera_key_at(keys, at)
		if not _can_write_number(track, keys, index):
			skipped += 1
			continue
		var schema: Dictionary = Cuts.settings_for(track)
		var sampled: float = _property_at(track, prop, schema[prop], _property_sample_time(track))
		var limits := _property_row_range(track, prop, sampled)
		var value := _panel_input(track, prop, shown)
		if prop in ["filter_39_08", "filter_40_08"]:
			value = minf(value, 0.3)
		value = clampf(value, limits[0], limits[1])
		if keys.is_empty() and Cuts.MASK_CHANNELS.has(prop):
			track.mask[prop.trim_prefix("mask_")] = value
		else:
			_write_playhead_number(track, prop, value, at, keys, index)
		written += 1
	if skipped > 0:
		_show_track_status("選んだ帯のうち %d 本は、再生位置が帯の外か、再生位置にキーが無いため変えていません。" % skipped)
	return written


# 入力を終えたら詳細欄も同じキーに追従させる。
func _refresh_property_details() -> void:
	if _property_details_dirty and _group_view.is_empty():
		_rebuild()


# 空のキー配列は基準値を使う。キーは時刻と補間を保ったまま、値だけ差し替える。
func _write_playhead_number(track: Dictionary, prop: String, value: float, at: float, keys: Array, index: int) -> void:
	if keys.is_empty():
		if Cuts.MASK_CHANNELS.has(prop):
			track.mask[prop.trim_prefix("mask_")] = value
			_sync_mask_inputs(track)
		else:
			var properties: Dictionary = track.get_or_add("properties", {})
			properties[prop] = value
		return
	var key_index := index
	if key_index >= 0:
		keys[key_index][1] = value
	else:
		keys.append([at, value, "step" if Cuts.is_discrete_channel(prop, value) else "linear"])
		keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		key_index = _camera_key_at(keys, at)
	if track.id == _current().get("id") and prop == channel:
		selected_key = key_index
		_key_selection.clear()
		_key_selection[[track.id, channel, float(keys[key_index][0])]] = true


# #660：移動方法と曲線を、選んでいるほかのキーにも写す。設定できないキーは飛ばして件数を知らせる。
func _copy_method_to_selection(key: Array, source: Array) -> void:
	if _key_selection.size() < 2 or not _key_selection.has(source):
		return
	var method := String(key[2])
	var skipped := 0
	for ref: Array in _key_selection:
		var index := KeyTools.track_index(shot, ref[0])
		if index < 0:
			continue
		var track: Dictionary = shot.tracks[index]
		var lane: Array = track.get("keys", {}).get(ref[1], [])
		var at := KeyTools.key_index(track, ref[1], ref[2])
		if at < 0 or is_same(lane[at], key):
			continue
		var other: Array = lane[at]
		# 最後のキーは続いて動く方法だけ。色と切り替え式の項目にも使えない方法がある。
		if not _can_edit_target(track) or (at == lane.size() - 1 and method not in Motion.ENDLESS) \
				or (other[1] is String and method in Motion.ENDLESS) \
				or (Cuts.is_discrete_channel(ref[1], other[1]) and method != "step"):
			skipped += 1
			continue
		other.resize(key.size())
		other[2] = method
		if key.size() > 3:
			other[3] = key[3].duplicate(true) if key[3] != null else null
	_show_track_status("" if skipped == 0 else "選んだキーのうち %d 件は、この移動方法を使えないか、施錠されているため変えていません。" % skipped)


func _sync_motion_multi_note(note: Label) -> void:
	var multiple: bool = _key_selection.size() > 1 and _key_selection.has(note.get_meta(&"ref"))
	note.visible = multiple
	note.text = "選んでいるキー %d 件に、同じ移動方法を設定します。" % _key_selection.size()


func _motion_fields(key: Array, last: bool, color: bool) -> void:
	var method := String(key[2]) if key.size() > 2 else "linear"
	var picker := OptionButton.new()
	picker.name = &"StoryMotionMethod"
	_label("移動方法")
	_fields.add_child(picker)
	for id: String in Motion.METHODS:
		var term := "motion." + id
		picker.add_item(Terms.text(term))
		var index := picker.item_count - 1
		picker.set_item_metadata(index, id)
		var unavailable := (last and id not in Motion.ENDLESS) or (color and id in Motion.ENDLESS)
		picker.set_item_disabled(index, unavailable)
		picker.set_item_tooltip(index, "最後の中間点では、続いて動く移動方法だけ選べます。" if last and id not in Motion.ENDLESS else Terms.other_text(term))
	picker.select(Motion.METHODS.find(method))
	var ref := [_current().get("id", ""), channel, float(key[0])]
	# 範囲選択は設定欄を作り直さないので、案内は別に更新し、写す相手は操作した時点で調べる。
	var note := Label.new()
	note.name = &"StoryMotionMultiNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.set_meta(&"ref", ref)
	_fields.add_child(note)
	_sync_motion_multi_note(note)
	picker.item_selected.connect(func(index: int):
		var next: String = Motion.METHODS[index]
		var before := _edit_view()
		MovementMenu.set_method(key, next)
		_copy_method_to_selection(key, ref)
		_rebuild()
		_changed("移動方法を変更", before))
	if method in Motion.ENDLESS:
		_motion_numbers(key[3], method, last)
	elif method == "rotate":
		_motion_number(key[3], "degrees", "回転角（度）", Motion.ROTATE_DEGREES, -100000.0, 100000.0)
	elif not last and method in ["in", "out", "inout", "curve"]:
		var ease := Ease.new()
		_fields.add_child(ease)
		for field: SpinBox in ease.find_children("*", "SpinBox", true, false):
			_watch_spin_edit(field)
		ease.set_segment(method, key[3] if method == "curve" else [])
		ease.edit_started.connect(_begin_edit_group)
		ease.edit_finished.connect(_finish_edit_group)
		ease.changed.connect(func(kind: String, handles: Array):
			key.resize(4 if kind == "curve" else 3)
			key[2] = kind
			if kind == "curve":
				key[3] = handles
			picker.select(Motion.METHODS.find(kind))
			_copy_method_to_selection(key, ref)
			_changed("キーの曲線を変更"))
		_curve_panel.bind_source(ease, _row_title(channel, _current()))
	if not last and method in Motion.TIMED:
		_curve_panel.bind_curve(channel, _row_title(channel, _current()))


func _motion_numbers(settings: Dictionary, method: String, last: bool) -> void:
	if method == "rate":
		_motion_number(settings, "rate", "変化量", 0.0, -100000.0, 100000.0)
		var units := OptionButton.new()
		var choices := ["second", "frame"]
		for id: String in choices:
			units.add_item(Terms.text("unit." + id))
		units.select(choices.find(settings.unit))
		_fields.add_child(units)
		units.item_selected.connect(func(index: int):
			var before := _edit_view()
			settings.unit = choices[index]
			_changed("時間の単位を変更", before))
	if method == "random":
		_motion_number(settings, "interval", "間隔（秒）", 0.1, 0.01, 10.0)
		_motion_number(settings, "seed", "種", 7.0, 0.0, 2147483647.0, 1.0)
	if method == "repeat":
		_motion_number(settings, "period", "周期（秒）", 1.0, 0.02, 60.0)
	if last and method != "rate":
		_motion_number(settings, "range", "幅", 0.0, 0.0, 100000.0)


func _motion_number(settings: Dictionary, id: String, label: String, fallback: float,
		low: float, high: float, step := 0.01) -> void:
	var field := _number(label, float(settings.get(id, fallback)), low, high, func(value: float):
		var before := _edit_view()
		settings[id] = int(value) if id == "seed" else value
		_changed(label + "を変更", before), step)
	field.name = "StoryMotion_" + id


# 長い本文や改行を含むキーでも、時刻と先頭の文字を一覧に収める。
func _text_key_label(at: float, prop: String, value: Variant) -> String:
	var text := str(value)
	if prop == "reveal_speed":
		text = "全文" if float(value) == 0.0 else "%s 文字/秒" % String.num(float(value), 1)
	return "%.2f 秒　%s" % [at, text]


func _insert_keys(props: Array) -> void:
	var before := _edit_view()
	var track := _current()
	var schema := _without_clip_effects(track, Cuts.channels_for(track))
	var t := _key_time(track)
	var key_map: Dictionary = track.get("keys", {})
	for prop: String in props:
		if not schema.has(prop):
			continue
		var keys: Array = key_map.get(prop, [])
		var index := -1
		for i in keys.size():
			if is_equal_approx(float(keys[i][0]), t):
				index = i
				break
		if index == -1:
			var value = _property_at(track, prop, schema[prop], t)
			var discrete := Cuts.is_discrete_channel(prop, value)
			var key := [t, value, "step" if discrete else "linear"]
			keys.append(key)
			keys.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
			key_map[prop] = keys
			track.keys = key_map
			index = keys.find(key)
		if prop == channel:
			selected_key = index
	_rebuild()
	_changed("キーを追加", before)


# 右パネルとタイムラインで、同じキー削除と履歴を使う。
func _remove_channel_key(index: int) -> void:
	var track := _current()
	if track.is_empty() or track.get("locked", false):
		return
	var keys: Array = track.get("keys", {}).get(channel, [])
	if index < 0 or index >= keys.size():
		return
	var before := _edit_view()
	keys.remove_at(index)
	selected_key = -1
	_rebuild()
	_changed("キーを削除", before)


func _length_field() -> void:
	var holder: Array[SpinBox] = []
	holder.append(_number_with_frames("演出の長さ", shot.duration, 0.1, 600.0, func(value: float):
		_set_shot_duration(value, holder[0]), 0.01, &"StoryShotLength"))
	var field := holder[0]
	var notice := _label("")
	notice.name = &"StoryShotLengthNotice"
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.hide()
	var reveal := _button(_fields, "原因の位置へ移る", _reveal_shot_length_limit.bind(field))
	reveal.name = &"StoryShotLengthReveal"
	reveal.tooltip_text = "長さを決めている帯や目印の時刻へ移ります。帯の表示や鍵は変えません。"
	reveal.hide()
	field.set_meta(&"shot_length_advice", [notice, reveal])
	field.visibility_changed.connect(_sync_shot_length_advice.bind(field))


# メモ専用の目印は場面の外にあってよい。作品を保つ最短値は従来どおり。
func _shortest_shot_duration() -> float:
	var required := 0.1
	for track: Dictionary in shot.tracks:
		required = maxf(required, float(track.end))
	for marker: Dictionary in _markers():
		if marker.get("kind") != Clock.KIND_MEMO:
			required = maxf(required, float(marker.time))
	return required


# 帯や目印を消さず、保たれた尺を秒とフレームの欄へ戻す。
func _set_shot_duration(value: float, field: SpinBox) -> void:
	var required := _shortest_shot_duration()
	shot.duration = maxf(required, value)
	field.set_meta(&"shot_length_request", value)
	_update_shot_length_advice(field, value, required)
	field.set_value_no_signal(shot.duration)
	_sync_frames(field)
	_refresh_markers()
	_changed("演出の長さを変更")


# 最終時刻に並ぶものだけを原因にする。鍵と下見の表示設定には依存しない。
func _shot_length_blockers(at: float) -> Dictionary:
	var bands: Array[int] = []
	var markers: Array[int] = []
	for index in shot.tracks.size():
		if absf(float(shot.tracks[index].end) - at) < 0.000001:
			bands.append(index)
	var all_markers := _markers()
	for index in all_markers.size():
		var marker: Dictionary = all_markers[index]
		if marker.get("kind") != Clock.KIND_MEMO and absf(float(marker.time) - at) < 0.000001:
			markers.append(index)
	return {"bands": bands, "markers": markers}


func _update_shot_length_advice(field: SpinBox, requested: float, required: float) -> void:
	var notice: Label = field.get_meta(&"shot_length_advice")[0]
	notice.text = ""
	if requested < required:
		var blockers := _shot_length_blockers(required)
		var at := "%.2f" % required if is_zero_approx(required - snappedf(required, 0.01)) else "%.3f" % required
		var bands := PackedStringArray()
		var stops := PackedStringArray()
		var labels := PackedStringArray()
		for index: int in blockers.bands:
			bands.append("「%s」" % track_title(shot.tracks[index]))
		for index: int in blockers.markers:
			var marker: Dictionary = _markers()[index]
			var title := "『%s』" % String(marker.get("name", ""))
			if marker.get("kind") == Clock.KIND_STOP:
				stops.append(title)
			else:
				labels.append(title)
		var parts := PackedStringArray()
		if not bands.is_empty():
			parts.append("帯%sが%s秒まで" % [_shot_length_names(bands), at])
		if not stops.is_empty():
			parts.append("クリック待ち%sが%s秒に" % [_shot_length_names(stops), at])
		if not labels.is_empty():
			parts.append("再生を止めない目印%sが%s秒に" % [_shot_length_names(labels), at])
		if not parts.is_empty():
			notice.text = "%.2f秒にはできません。%sあるため、%s秒より短くできません。" % [
				requested, "、".join(parts), at]
	_sync_shot_length_advice(field)


func _shot_length_names(names: PackedStringArray) -> String:
	return "・".join(names) if names.size() <= 3 else "%s ほか%d件" % [
		"・".join(names.slice(0, 3)), names.size() - 3]


func _sync_shot_length_advice(field: SpinBox) -> void:
	var controls: Array = field.get_meta(&"shot_length_advice")
	var notice: Label = controls[0]
	var reveal: Button = controls[1]
	notice.visible = field.is_visible_in_tree() and not notice.text.is_empty()
	reveal.visible = notice.visible


# 既存の帯・目印の移動処理を呼ぶ。編集や履歴ではなく表示位置だけを変える。
func _reveal_shot_length_limit(field: SpinBox) -> void:
	var required := _shortest_shot_duration()
	var requested := float(field.get_meta(&"shot_length_request", required))
	_update_shot_length_advice(field, requested, required)
	if requested >= required:
		return
	var blockers := _shot_length_blockers(required)
	if blockers.bands.is_empty() and blockers.markers.is_empty():
		return
	if _display != 0:
		var mode := find_child("StoryTimelineDisplay", true, false) as OptionButton
		if mode != null:
			mode.select(0)
		_select_display(0)
	if blockers.markers.is_empty():
		pause()
		seek(required)
	else:
		_select_marker(int(blockers.markers[0]))
	if not blockers.bands.is_empty():
		_reveal_track(int(blockers.bands[0]))
	_timeline.reveal_time(required)
	_timeline.queue_redraw()


func _refresh_term_style() -> void:
	_marker_kind.set_item_text(0, Terms.text("marker.label"))
	_marker_kind.set_item_text(1, Terms.text("marker.stop"))
	_rebuild()
	_sync_timeline()


# 子粒の動きは、連鎖を始めた発生器の設定にそろえる。
func _wait_clock_owner(track: Dictionary) -> Dictionary:
	var owner := track
	for _step in Cuts.Followups.MAX_DEPTH:
		if not owner.has("followup"):
			break
		var parent := KeyTools.track_index(shot, owner.followup.parent)
		if parent < 0:
			break
		owner = shot.tracks[parent]
	return owner


func _track_settings(track: Dictionary) -> void:
	_length_field()
	var run := CheckBox.new()
	run.name = &"StoryRunDuringWait"
	run.text = Terms.text("track.run_during_wait")
	run.tooltip_text = "炎のゆらめきや回る飾りなど、クリック待ちで止まっている間も動かしたい物に付けます。"
	var owner := _wait_clock_owner(track)
	run.button_pressed = owner.get("run_during_wait", false)
	if track.has("followup"):
		run.disabled = true
		run.tooltip_text = "子粒は最初の発生器の設定に従います。待ち中の動きは「%s」で設定します。" % owner.get("title", owner.id)
	_fields.add_child(run)
	run.toggled.connect(func(value: bool):
		var before := _edit_view()
		track.run_during_wait = value
		_changed(run.text, before))
	_text("トラック名", String(track.get("name", track.get("title", "" if track.kind == Cuts.COMPOSITION else track.id))), func(v: String):
		track["name" if track.has("name") else "title"] = v
		_changed("トラック名を変更"))
	var limits := _track_timing_limits(track)
	var fields := {}
	var step := 0.001 if track.has("split_group") else 0.01
	fields.start = _number_with_frames("開始", track.start, limits.start_min, limits.start_max, func(v: float):
		_set_track_edge(track, "start", v, fields), step, &"StoryTrackStart")
	fields.end = _number_with_frames("終了", track.end, limits.end_min, limits.end_max, func(v: float):
		_set_track_edge(track, "end", v, fields), step, &"StoryTrackEnd")
	_trim_inspector_fields = fields
	if track.has("split_group"):
		_label("分割した帯は、同じ元の帯から分けた区間と重ならない位置に置けます。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if track.kind in ["background", "portrait", "audio"] and not track.has("clear_audio_buffer"):
		_text("素材ファイル", String(track.get("source", "")), func(v: String):
			track.source = v
			_changed("素材ファイルを変更"))
		_button(_fields, "素材を選ぶ…", _choose_asset.bind(track))
		if track.kind == "portrait":
			if ReloadPng.external_png(String(track.get("source", ""))):
				var notice := Label.new()
				notice.name = &"StoryReloadPortraitPngStatus"
				notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				var reload := _button(_fields, "同じPNGを読み直す", func() -> void:
					if _playing or not is_same(_current(), track):
						notice.text = "下見を停止し、この立ち絵を選んでください。"
						return
					notice.text = ReloadPng.refresh(_canvas, track)
					if notice.text.is_empty():
						_histogram.accept_reloaded_portrait_png(track, _canvas._textures.get(String(track.source)))
						_sync_object_guide(track)
						notice.text = "下見のPNGを読み直しました。")
				reload.name = &"StoryReloadPortraitPng"
				reload.tooltip_text = "外部のPNGを同じ名前で描き直したときに、停止中の作者下見だけを更新します。"
				_fields.add_child(notice)
	if track.kind == "audio" and not track.has("clear_audio_buffer"):
		_source_offset_field(track, "元の音の何秒から使うか", &"StoryAudioSourceIn")
		if Canvas.audio_loop_supported(track):
			var repeat := CheckBox.new()
			repeat.name = &"StoryAudioLoopToEnd"
			repeat.text = "帯の終わりまで繰り返す"
			repeat.tooltip_text = "指定した開始位置から音源の終わりまでを繰り返します。台詞やクリック待ちの動きは変えません。"
			repeat.set_pressed_no_signal(track.get("audio_loop", false) is bool and track.get("audio_loop", false))
			_fields.add_child(repeat)
			repeat.toggled.connect(_set_audio_loop.bind(track))
		_build_audio_source_end()
		_audio_group_picker(track)
		_label("PCM 8/16ビット WAV は帯に波形を表示します。ほかの対応形式は再生できます。")
	if track.kind == "portrait":
		_motion_edit_button = _button(_fields, "現在の姿勢をボーン編集…", _open_scene_motion)
		_motion_edit_button.name = &"StoryEditMotion"
		_portrait_frame_settings(track)
		preload("cutscene_troop.gd").add_settings(self, track)
	elif track.kind == Cuts.FRAME_CLIP and not _has_media_settings(track):
		_frame_clip_settings(track)
	elif track.kind == Cuts.REGION_GRAYSCALE:
		_grayscale_settings(track)
	elif REGION_EFFECTS.has(track.kind):
		_region_effect_settings(track)
	elif track.kind == Cuts.GPU_PARTICLE:
		_gpu_particle_settings(track)
	elif track.kind == Cuts.PARTICLE:
		if not track.has("bone_emitter"):
			var followup := preload("cutscene_particle_followup_editor.gd").new()
			_fields.add_child(followup)
			followup.build(shot, track, _apply_particle_followup.bind(track))
		if not track.has("followup"):
			if not track.has("bone_emitter"):
				_particle_space_settings(track)
			if track.get("space", "camera") == "camera":
				_bone_emitter_settings(track)
		_particle_settings(track.emitter, track.has("followup"))
	elif track.kind == Cuts.CAMERA_SHAKE:
		_camera_shake_settings(track)
	elif track.kind == Cuts.COMPOSITION:
		_composition_settings(track)
	if (track.kind == "portrait" or track.kind == Cuts.COMPOSITION) and not _clip_participant(track):
		_trail_settings(track)
		_mask_settings(track)
	if track.kind == "text":
		var hint := _label("位置は舞台の左上が起点です。行幅0は手動改行のみ、文字送り0は全文表示です。")
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# テキストの物の設定（本文・話し手・声・表情・揃え・名前の板）。キーは打てない。
# 選択を変える前に、別窓の古い入力対象と履歴を手放す。
func _release_detail_panels(rebind_text := false) -> void:
	# 本文から本文へは新しい欄に直接つなぎ替え、一時的に空の本文を流さない。
	if not rebind_text:
		_text_panel.bind_source(null)
	_color_panel.clear_color_targets()
	for panel: Control in [_color_panel, _curve_panel]:
		panel.bind_source(null)


func _text_settings(track: Dictionary) -> void:
	var properties: Dictionary = track.get("properties", {})
	_label("本文").set_meta(&"story_aux", true)
	var body := TextEdit.new()
	body.name = &"TextBody"
	body.custom_minimum_size.y = 94
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.text = String(properties.get("text", ""))
	body.text_changed.connect(_edit_text_body.bind(body, track))
	preload("cutscene_text_style.gd").add_body(self, body)
	_text_panel.bind_source(body)
	preload("cutscene_text_style.gd").add_options(self, track)
	var extra := _fields.get_child_count()
	_text("話し手", String(track.get("speaker", "")), _edit_track_string.bind(track, "speaker", "話し手")).name = &"TextSpeaker"
	_text("声（音声ファイル）", String(track.get("voice", "")), _edit_track_string.bind(track, "voice", "声")).name = &"TextVoice"
	_button(_fields, "台詞をまとめて入力…", _text_paste_dialog.bind(track)).name = &"TextLinesPaste"
	_color_input("名前の板の色（左揃えのとき）", String(properties.get("name_plate_color", "#00000000")), _edit_text_plate.bind(track)).name = &"TextNamePlate"
	var faces: Dictionary = track.get("expressions", {})
	var has_still_png := false
	for other: Dictionary in shot.get("tracks", []):
		if other.kind != "portrait":
			continue
		var row := _text("表情：" + track_title(other), String(faces.get(other.id, "")), _edit_text_expression.bind(track, String(other.id)))
		row.name = "TextExpression_" + String(other.id)
		row.placeholder_text = "空なら変えない"
		has_still_png = has_still_png or String(other.get("source", "")).get_extension().to_lower() == "png"
	if has_still_png:
		var hint := _label("静止PNGの絵は「表情」欄では変わりません。立ち絵の帯を「分割」し、変える区間を選びます。「素材と時間」を開いて「素材を選ぶ…」で差分PNGを選びます。")
		hint.name = &"TextStillPngExpressionHint"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preload("cutscene_line_motion.gd").add_settings(self, track)
	var align := _pick("台詞の揃え", Cuts.TEXT_ALIGNS, String(properties.get("align", "center")), _edit_text_align.bind(track))
	align.name = &"TextAlign"
	for child: Control in _fields.get_children().slice(extra):
		child.set_meta(&"story_aux", true)


func _edit_text_body(body: TextEdit, track: Dictionary) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	properties.text = body.text
	_changed("テキストの本文を変更")


func _edit_track_string(value: String, track: Dictionary, field: String, title: String) -> void:
	if value.is_empty():
		track.erase(field)
	else:
		track[field] = value
	_changed(title + "を変更")


func _edit_text_align(id: String, track: Dictionary) -> void:
	var before := _edit_view()
	var properties: Dictionary = track.get_or_add("properties", {})
	properties.align = id
	if track.has("text_style"):
		track.text_style.erase("anchor")
	_changed("テキストの揃えを変更", before)


func _edit_text_plate(value: String, track: Dictionary) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	properties.name_plate_color = value
	_changed("名前の板の色を変更")


func _edit_text_expression(value: String, track: Dictionary, portrait: String) -> void:
	var faces: Dictionary = track.get_or_add("expressions", {})
	if value.is_empty():
		faces.erase(portrait)
		if faces.is_empty():
			track.erase("expressions")
	else:
		faces[portrait] = value
	_changed("テキストが替える表情を変更")


# 作品に保存せず、この編集画面の同じ作品にだけ残す。
const WINDOW_STYLE_FIELDS := ["x", "y", "width", "height", "radius", "opacity", "color", "border_color", "image", "slice"]
var _window_style_owner: Dictionary = {}
var _window_style_clipboard: Dictionary = {}


func _window_style_reason(track: Dictionary) -> String:
	if _project.is_empty() or _origin.is_empty() or not _navigation.parents.is_empty():
		return "同じ作品の通常の場面で、窓の帯を選んでください。"
	if track.get("kind") != "message_window" or not is_same(track, _current()) or not _can_edit_target(track):
		return "編集できる窓の帯を選んでください。"
	if _playing:
		return "下見を停止してから窓の見た目を操作してください。"
	var keys: Dictionary = track.get("keys", {})
	var curves: Dictionary = track.get("time_curves", {})
	for name: String in WINDOW_STYLE_FIELDS:
		if not keys.get(name, []).is_empty() or curves.has(name):
			return "見た目に動きのある窓はコピー・貼り付けできません。"
	return ""


func _window_style_values(track: Dictionary) -> Dictionary:
	var selected_style: Dictionary = {}
	var properties: Dictionary = track.get("properties", {})
	for name: String in WINDOW_STYLE_FIELDS:
		selected_style[name] = properties.get(name, Cuts.CHANNELS.message_window[name])
	return selected_style


func _window_style_paste_reason(track: Dictionary) -> String:
	var reason := _window_style_reason(track)
	if not reason.is_empty():
		return reason
	if _window_style_clipboard.is_empty() or not is_same(_project, _window_style_owner):
		return "同じ作品で先に窓の見た目をコピーしてください。"
	if _window_style_values(track) == _window_style_clipboard:
		return "この窓はコピーした窓と同じ見た目です。"
	return ""


func _copy_window_style(track: Dictionary) -> void:
	var reason := _window_style_reason(track)
	if not reason.is_empty():
		_show_track_status(reason)
		return
	_window_style_owner = _project
	_window_style_clipboard = _window_style_values(track)
	_show_track_status("窓の見た目だけをコピーしました。台詞・声・待ち・尺は含みません。")
	_rebuild.call_deferred()


func _paste_window_style(track: Dictionary) -> void:
	var reason := _window_style_paste_reason(track)
	if not reason.is_empty():
		_show_track_status(reason)
		return
	var before := _edit_view()
	var effective := _window_style_values(track)
	var properties: Dictionary = track.get_or_add("properties", {})
	for name: String in WINDOW_STYLE_FIELDS:
		if effective[name] != _window_style_clipboard[name]:
			properties[name] = _window_style_clipboard[name]
	_changed("窓の見た目を貼り付け", before)
	_rebuild.call_deferred()
	_show_track_status("選んだ窓に見た目だけを貼り付けました。")


# 窓の物の設定（色・枠の色・画像）。大きさと位置は右の欄の数値で変える。
func _window_settings(track: Dictionary) -> void:
	var properties: Dictionary = track.get("properties", {})
	_color_input("窓の色", String(properties.get("color", Cuts.CHANNELS.message_window.color)), _edit_window_value.bind(track, "color")).name = &"WindowColor"
	_color_input("枠の色", String(properties.get("border_color", Cuts.CHANNELS.message_window.border_color)), _edit_window_value.bind(track, "border_color")).name = &"WindowBorderColor"
	_text("窓の画像（空なら色の箱）", String(properties.get("image", "")), _edit_window_value.bind(track, "image")).name = &"WindowImage"
	var copy := _button(_fields, "窓の見た目をコピー", _copy_window_style.bind(track))
	copy.name = &"StoryWindowStyleCopy"
	_action_state(copy, _window_style_reason(track), "台詞・話者・声・待ち・文字送り・尺はコピーしません。")
	var paste := _button(_fields, "この窓に見た目を貼り付け", _paste_window_style.bind(track))
	paste.name = &"StoryWindowStylePaste"
	_action_state(paste, _window_style_paste_reason(track), "貼り付け先：%s。台詞や声はそのままです。" % track_title(track))


# ---- 選択画面の帯（choice）の右パネル ----
var _choice_item := 0


func _choice_settings(track: Dictionary) -> void:
	var properties: Dictionary = track.get("properties", {})
	var items: Array = track.get("items", [])
	if items.is_empty():
		return
	_choice_item = clampi(_choice_item, 0, items.size() - 1)
	_pick("プリセット（見本の置き方）", _choice_preset_titles(), String(properties.get("preset", "vertical_list")), _set_choice_preset.bind(track)).name = &"ChoicePreset"
	_button(_fields, "この形に並べ直す", _arrange_choice.bind(track)).name = &"ChoiceArrange"
	_label("見出し")
	_text("見出しの文", String(properties.get("title", "")), _set_choice_property.bind(track, ["title"], "見出しの文")).name = &"ChoiceTitle"
	_number("見出しの横位置", float(properties.get("title_x", 960.0)), -10000.0, 10000.0, _set_choice_property.bind(track, ["title_x"], "見出しの位置"), 1.0).name = &"ChoiceTitleX"
	_number("見出しの縦位置", float(properties.get("title_y", 300.0)), -10000.0, 10000.0, _set_choice_property.bind(track, ["title_y"], "見出しの位置"), 1.0).name = &"ChoiceTitleY"
	_number("見出しの大きさ", float(properties.get("title_size", 40.0)), 1.0, Choice.SIZE_MAX, _set_choice_property.bind(track, ["title_size"], "見出しの大きさ"), 1.0).name = &"ChoiceTitleSize"
	_number("項目の文字の大きさ", float(properties.get("font_size", 32.0)), 1.0, Choice.SIZE_MAX, _set_choice_property.bind(track, ["font_size"], "文字の大きさ"), 1.0).name = &"ChoiceFontSize"
	_color_input("文字の色", String(properties.get("text_color", "#ffffffff")), _set_choice_property.bind(track, ["text_color"], "文字の色")).name = &"ChoiceTextColor"
	_label("項目（%d / %d）" % [items.size(), Choice.ITEM_MAX])
	var list := HBoxContainer.new()
	_fields.add_child(list)
	for i in items.size():
		var pick := _button(list, str(i + 1), _select_choice_item.bind(i))
		pick.name = "ChoiceItem_%d" % i
		pick.tooltip_text = String(items[i].get("label", ""))
		pick.disabled = i == _choice_item
	var tools := HBoxContainer.new()
	_fields.add_child(tools)
	_button(tools, "追加", _add_choice_item.bind(track, false)).name = &"ChoiceItemAdd"
	_button(tools, "複製", _add_choice_item.bind(track, true)).name = &"ChoiceItemDuplicate"
	_button(tools, "削除", _remove_choice_item.bind(track)).name = &"ChoiceItemRemove"
	_button(tools, "上へ", _move_choice_item.bind(track, -1)).name = &"ChoiceItemUp"
	_button(tools, "下へ", _move_choice_item.bind(track, 1)).name = &"ChoiceItemDown"
	var item: Dictionary = items[_choice_item]
	var index := _choice_item
	_text("文字", String(item.get("label", "")), _set_choice_item.bind(track, index, ["label"], "項目の文字")).name = &"ChoiceItemLabel"
	var value_field := _text("値（結果として残る文字）", String(item.get("value", "")), _set_choice_item.bind(track, index, ["value"], "項目の値"))
	value_field.name = &"ChoiceItemValue"
	var targets := {"": "（止まった所から続ける）"}
	for name_text: String in Choice.label_names(shot.get("markers", [])):
		targets[name_text] = name_text
	var goto := String(item.get("goto", ""))
	if not targets.has(goto):
		targets[goto] = goto + "（無い目印）"
	_pick("行き先（目印）", targets, goto, _set_choice_item.bind(track, index, ["goto"], "項目の行き先")).name = &"ChoiceItemGoto"
	_text("絵（PNG、空なら無し）", String(item.get("image", "")), _set_choice_item.bind(track, index, ["image"], "項目の絵")).name = &"ChoiceItemImage"
	var plate: Dictionary = Choice.PLATE_DEFAULT.merged(item.get("plate", {}), true)
	_number("板の幅（0で無し）", float(plate.width), 0.0, Choice.PLATE_MAX, _set_choice_item.bind(track, index, ["plate", "width"], "板の幅"), 1.0).name = &"ChoicePlateWidth"
	_number("板の高さ", float(plate.height), 0.0, Choice.PLATE_MAX, _set_choice_item.bind(track, index, ["plate", "height"], "板の高さ"), 1.0).name = &"ChoicePlateHeight"
	_color_input("板の色", String(plate.color), _set_choice_item.bind(track, index, ["plate", "color"], "板の色")).name = &"ChoicePlateColor"
	_choice_looks_tab(track, index, item)
	_text("説明（説明の窓に出す文）", String(item.get("description", "")), _set_choice_item.bind(track, index, ["description"], "項目の説明")).name = &"ChoiceItemDescription"
	_number("最初のカーソル（0から）", float(properties.get("default_index", 0)), 0.0, float(items.size() - 1), _set_choice_property.bind(track, ["default_index"], "最初のカーソル"), 1.0).name = &"ChoiceDefaultIndex"
	var name_field := _text("結果の名前（空なら帯のID）", String(properties.get("result_name", "")), _set_choice_property.bind(track, ["result_name"], "結果の名前"))
	name_field.name = &"ChoiceResultName"
	ChoiceCondition.add_copy_button(value_field, name_field, _show_track_status)


var _choice_look_name := "normal"
const CHOICE_EASING_TITLES := {"linear": "一定の速さ", "in": "ゆっくり始める", "out": "ゆっくり止める", "inout": "両端をゆっくり", "step": "最後に一度で"}


# 項目の見た目のタブ（ふつう・カーソル・選んだ）。位置・大きさ・角度・透明度・色と、
# その見た目へ変わる時の補間と時間（秒とフレーム）。
func _choice_looks_tab(track: Dictionary, index: int, item: Dictionary) -> void:
	_label("見た目")
	var tabs := HBoxContainer.new()
	_fields.add_child(tabs)
	for name: String in Choice.LOOK_NAMES:
		var tab := _button(tabs, String(Choice.LOOK_TITLES[name]), _select_choice_look.bind(name))
		tab.name = "ChoiceLookTab_" + name
		tab.toggle_mode = false
		tab.disabled = name == _choice_look_name
	var name := _choice_look_name
	var look: Dictionary = Choice.LOOK_DEFAULTS[name].merged(item.get("looks", {}).get(name, {}), true)
	var base := ["looks", name]
	_number("位置・横", float(look.x), -10000.0, 10000.0, _set_choice_item.bind(track, index, base + ["x"], "項目の位置"), 1.0).name = &"ChoiceLookX"
	_number("位置・縦", float(look.y), -10000.0, 10000.0, _set_choice_item.bind(track, index, base + ["y"], "項目の位置"), 1.0).name = &"ChoiceLookY"
	_number("大きさ（倍）", float(look.scale), Choice.SCALE_RANGE.x, Choice.SCALE_RANGE.y, _set_choice_item.bind(track, index, base + ["scale"], "項目の大きさ"), 0.01).name = &"ChoiceLookScale"
	_number("角度（度）", float(look.rotation), -10000.0, 10000.0, _set_choice_item.bind(track, index, base + ["rotation"], "項目の角度"), 1.0).name = &"ChoiceLookRotation"
	_number("透明度（0〜1）", float(look.opacity), 0.0, 1.0, _set_choice_item.bind(track, index, base + ["opacity"], "項目の透明度"), 0.01).name = &"ChoiceLookOpacity"
	_color_input("色（かけ合わせる）", String(look.color), _set_choice_item.bind(track, index, base + ["color"], "項目の色")).name = &"ChoiceLookColor"
	_label("この見た目へ変わる時")
	_pick("補間", CHOICE_EASING_TITLES, String(look.easing), _set_choice_item.bind(track, index, base + ["easing"], "項目の補間")).name = &"ChoiceLookEasing"
	_number_with_frames("時間（秒とフレーム）", float(look.duration), 0.0, Choice.DURATION_MAX,
		_set_choice_item.bind(track, index, base + ["duration"], "項目の時間"), 0.01, &"ChoiceLookDuration")


func _select_choice_look(name: String) -> void:
	_choice_look_name = name
	_rebuild()


func _choice_preset_titles() -> Dictionary:
	var titles := {}
	for name: String in Choice.PRESETS:
		titles[name] = String(ChoicePresets.TITLES.get(name, name))
	return titles


# 選ぶだけでは並べ直さない（名前を残すだけ）。並べ直しは「この形に並べ直す」。
func _set_choice_preset(name: String, track: Dictionary) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	properties.preset = name
	_changed("プリセットを選択")


func _arrange_choice(track: Dictionary) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	var name := String(properties.get("preset", "vertical_list"))
	var bad := ChoicePresets.problem(track, name)
	if not bad.is_empty():
		_show_track_status(bad)
		return
	var before := _edit_view()
	ChoicePresets.apply(track, name)
	_choice_item = clampi(_choice_item, 0, track.items.size() - 1)
	_changed("プリセットで並べ直し", before)
	_rebuild()


func _choice_leaf(root: Dictionary, path: Array) -> Dictionary:
	var node := root
	for step in range(path.size() - 1):
		node = node.get_or_add(path[step], {})
	return node


func _set_choice_property(value: Variant, track: Dictionary, path: Array, title: String) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	_choice_leaf(properties, path)[path[path.size() - 1]] = value
	_changed(title + "を変更")


func _set_choice_item(value: Variant, track: Dictionary, index: int, path: Array, title: String) -> void:
	var items: Array = track.get("items", [])
	if index < 0 or index >= items.size():
		return
	_choice_leaf(items[index], path)[path[path.size() - 1]] = value
	_changed(title + "を変更")
	if path[0] == "goto":
		_rebuild()


func _select_choice_item(index: int) -> void:
	_choice_item = index
	_rebuild()


func _new_choice_id(items: Array) -> String:
	var used := {}
	for entry: Dictionary in items:
		used[String(entry.get("id", ""))] = true
		used[String(entry.get("value", ""))] = true
	var n := 1
	while used.has("item_%d" % n):
		n += 1
	return "item_%d" % n


func _add_choice_item(track: Dictionary, copy: bool) -> void:
	var items: Array = track.get("items", [])
	if items.size() >= Choice.ITEM_MAX:
		_show_track_status("項目は%d個までです。" % Choice.ITEM_MAX)
		return
	var id := _new_choice_id(items)
	var added: Dictionary
	if copy:
		added = items[_choice_item].duplicate(true)
		added.id = id
		added.value = id
		added.label = String(added.get("label", "")) + "（複製）"
	else:
		added = Choice.default_item(items.size(), items.size() + 1, id, "項目%d" % (items.size() + 1))
	items.insert(_choice_item + 1, added)
	_choice_item += 1
	_fix_choice_indexes(track)
	_changed("項目を追加")
	_rebuild()


func _remove_choice_item(track: Dictionary) -> void:
	var items: Array = track.get("items", [])
	if items.size() <= 1:
		_show_track_status("項目は1個以上必要です。")
		return
	items.remove_at(_choice_item)
	_choice_item = clampi(_choice_item, 0, items.size() - 1)
	_fix_choice_indexes(track)
	_changed("項目を削除")
	_rebuild()


func _move_choice_item(track: Dictionary, step: int) -> void:
	var items: Array = track.get("items", [])
	var target := _choice_item + step
	if target < 0 or target >= items.size():
		return
	var moved: Variant = items[_choice_item]
	items[_choice_item] = items[target]
	items[target] = moved
	_choice_item = target
	_changed("項目の順を変更")
	_rebuild()


# 項目の数が変わったあとも、既定のカーソルと下見の選択が範囲内に収まるようにする。
func _fix_choice_indexes(track: Dictionary) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	var last: int = track.items.size() - 1
	for key: String in ["default_index", "preview_pick"]:
		if properties.has(key):
			properties[key] = clampi(int(properties[key]), 0, last)


func _edit_window_value(value: String, track: Dictionary, field: String) -> void:
	var properties: Dictionary = track.get_or_add("properties", {})
	properties[field] = value
	_changed("窓の設定を変更")


# 台詞のまとめ入力：1行ずつのテキストを選んだテキストと同じ段に時間順で並べる（#nowait は <p> なし）。
func _text_paste_dialog(track: Dictionary) -> void:
	if track.get("locked", false):
		return
	var dialog := AcceptDialog.new()
	dialog.name = &"TextPasteDialog"
	dialog.title = "台詞をまとめて入力"
	dialog.ok_button_text = "適用"
	dialog.dialog_hide_on_ok = false
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	var form := VBoxContainer.new()
	dialog.add_child(form)
	var help := Label.new()
	help.text = "行頭の @話し手 で話し手を切り替えます。動き素材にある表情は @話し手:表情 で指定します。同じ名前の立ち絵が複数あると、表情は指定できません。静止PNGは立ち絵の帯を分割し、変える区間を選んで「素材と時間」を開き、「素材を選ぶ…」で差分PNGを選びます。\nその後は1行に1台詞です。末尾に #voice=ファイル、#nowait（クリックを待たない）を指定できます。選んだテキストの後ろに時間順で並べます。収まらない場合は演出を伸ばします。"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 幅を決めないと初回の高さが幅0で測られ、「適用」が画面の外へ出る。
	help.custom_minimum_size.x = 640
	form.add_child(help)
	var text := TextEdit.new()
	text.name = &"TextPasteText"
	text.custom_minimum_size.y = 260
	form.add_child(text)
	var replace := CheckBox.new()
	replace.name = &"TextPasteReplace"
	replace.text = "選んでいるテキストを置き換える"
	form.add_child(replace)
	var window := CheckBox.new()
	window.name = &"TextPasteWindow"
	window.text = "窓が無ければ置く"
	window.button_pressed = true
	form.add_child(window)
	var error := Label.new()
	error.name = &"TextPasteError"
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error.add_theme_color_override("font_color", Color("#ffbdb1"))
	form.add_child(error)
	dialog.confirmed.connect(_apply_text_paste.bind(track, dialog, text, replace, window, error))
	dialog.popup_centered(Vector2i(660, 495))
	text.grab_focus()


func _apply_text_paste(track: Dictionary, dialog: AcceptDialog, text: TextEdit, replace: CheckBox, window: CheckBox, error: Label) -> void:
	var names := {}
	for actor: Dictionary in shot.tracks:
		if actor.kind == "portrait":
			var title := track_title(actor)
			names[title] = "" if names.has(title) else actor.id
	var parsed := Cuts.Message.parse_script(text.text, names)
	if not parsed.problem.is_empty():
		error.text = parsed.problem
		return
	var layer := Layers.of(shot, track)
	var first := float(track.start) if replace.button_pressed else float(track.end)
	var speed: float = Cuts.Message.LINE_DEFAULTS.reveal_speed
	var placed: Array[Dictionary] = []
	var at := first
	for row: Dictionary in parsed.rows:
		var body := Cuts.Message.script_body(row.text, row.wait)
		var finish := at + Cuts.Message.read_length(body, speed)
		var item := {"id": "", "kind": "text", "layer": layer, "start": at, "end": finish, "source": "",
			"properties": Cuts.Message.LINE_DEFAULTS.merged({"text": body}), "keys": {}}
		if not String(row.speaker).is_empty():
			item.speaker = row.speaker
		if not String(row.voice).is_empty():
			item.voice = row.voice
		if not row.expressions.is_empty():
			item.expressions = row.expressions
		placed.append(item)
		at = finish
	if at > 600.0:
		error.text = "演出は600秒までです。"
		return
	var skip := [String(track.id)] if replace.button_pressed else []
	if Layers.overlaps(shot, layer, first, at, skip):
		error.text = "同じ段の後ろに別の物があります。置き場所を空けるか、ほかの段のテキストを選んでください。"
		return
	var before := _edit_view()
	# 窓が足りない分だけ補う。全部覆われていれば足さず、続きなら窓の終わりを延ばし、そうでなければ新しい窓を置く。
	var stretch: Dictionary = {}
	var needs_window: bool = window.button_pressed
	if needs_window:
		var covered := first
		var windows: Array = shot.tracks.filter(func(other: Dictionary) -> bool: return other.kind == "message_window")
		windows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.start) < float(b.start))
		for other: Dictionary in windows:
			if float(other.start) <= covered + 0.000001 and float(other.end) > covered - 0.000001:
				covered = maxf(covered, float(other.end))
				if covered < at - 0.000001:
					stretch = other
		if covered >= at - 0.000001:
			needs_window = false
			stretch = {}
		elif not stretch.is_empty() and Layers.overlaps(shot, Layers.of(shot, stretch), float(stretch.end), at, [String(stretch.id)]):
			stretch = {}
		if not stretch.is_empty():
			needs_window = false
	if needs_window and not Layers.can_shift_down(shot, layer):
		needs_window = false
	var changes := {}
	var added: Array = placed.duplicate()
	if needs_window:
		for member: Dictionary in shot.tracks:
			var previous := Layers.of(shot, member)
			if previous >= layer:
				changes[member.id] = {"layer": previous + 1}
		for item: Dictionary in placed:
			item.layer = layer + 1
		added.append({"id": "", "kind": "message_window", "layer": layer})
	if not stretch.is_empty() and BandGroups.protected_group(shot, {stretch.id: true}):
		error.text = "鍵のかかった帯を含むグループの窓は延長できません。"
		return
	var clip_problem := _clip_edit_problem(changes, skip, added)
	if not clip_problem.is_empty():
		error.text = clip_problem
		return
	Layers.normalize(shot)
	if replace.button_pressed:
		shot.tracks.erase(track)
	if not stretch.is_empty():
		stretch.end = at
	if needs_window:
		Layers.shift_from(shot, layer, 1)
		_shift_empty_preview(layer, 1)
		var box := {"id": _id("message_window"), "kind": "message_window", "layer": layer, "start": first, "end": at,
			"source": "", "properties": Cuts.Message.WINDOW_DEFAULTS.duplicate(), "keys": {}}
		shot.tracks.append(box)
	for item: Dictionary in placed:
		item.id = _id("text")
		shot.tracks.append(item)
	Layers.sort(shot)
	shot.duration = maxf(float(shot.duration), at)
	_rebuild()
	select_track(shot.tracks.find(placed[0]))
	_changed("台詞をまとめて入力", before, true)
	seek(first)
	dialog.queue_free()


# 立ち絵の表情項目を並べ、対応する動きと位置の編集へ移る。
func _expression_parameter_settings(track: Dictionary) -> void:
	var toggle := _button(_fields, ("▾" if _expression_parameters_open else "▸") + " 名前付きの表情", func():
		_expression_parameters_open = not _expression_parameters_open
		_rebuild())
	toggle.name = &"StoryExpressionParameters"
	if not _expression_parameters_open:
		return
	var parameters: Array = track.get("expression_parameters", [])
	for parameter: Dictionary in parameters:
		var id: String = parameter.id
		var row := HBoxContainer.new()
		_fields.add_child(row)
		var field := LineEdit.new()
		field.name = "StoryExpressionParameterName_" + id
		field.text = parameter.name
		field.max_length = Cuts.EXPRESSION_PARAMETER_NAME_MAX
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.custom_minimum_size.x = 90
		field.tooltip_text = "タイムラインの項目名です。Enter または欄を離れると確定します。"
		row.add_child(field)
		field.text_submitted.connect(func(_value: String): _rename_expression_parameter(track, parameter, field))
		field.focus_exited.connect(_rename_expression_parameter.bind(track, parameter, field))
		var motion := _button(row, "動き", _select_expression_channel.bind(Cuts.expression_motion_channel(id)))
		motion.name = "StoryExpressionParameterMotion_" + id
		motion.tooltip_text = "この表情に使う、ボーン素材の動きを選びます。"
		var progress := _button(row, "位置", _select_expression_channel.bind(Cuts.expression_progress_channel(id)))
		progress.name = "StoryExpressionParameterProgress_" + id
		progress.tooltip_text = "動きのどの位置を使うかを 0〜100％ で指定します。"
		var remove := _button(row, "削除", _remove_expression_parameter.bind(track, id))
		remove.name = "StoryExpressionParameterRemove_" + id
		remove.tooltip_text = "この表情と、動き・位置のキーを消します。元に戻せます。"
	var actions := HBoxContainer.new()
	_fields.add_child(actions)
	var add := _button(actions, "＋ 表情項目", _add_expression_parameter.bind(track))
	add.name = &"StoryExpressionParameterAdd"
	_action_state(add, "一つの立ち絵に %d 項目までです。" % Cuts.EXPRESSION_PARAMETERS_MAX
		if parameters.size() >= Cuts.EXPRESSION_PARAMETERS_MAX else "", "眉や頬など、個別に動かす項目を作ります。")
	var copy := _button(actions, "項目をコピー", _copy_expression_parameters.bind(track))
	copy.name = &"StoryExpressionParameterCopy"
	_action_state(copy, "先に表情項目を作ってください。" if parameters.is_empty() else "",
		"同じボーン素材の別の立ち絵で使うため、名前と基本値をコピーします。")
	var paste := _button(actions, "取り込む", _paste_expression_parameters.bind(track))
	paste.name = &"StoryExpressionParameterPaste"
	_action_state(paste, _expression_paste_problem(track), "名前と基本値を取り込みます。時間上のキーは含みません。")


# 名前を変えても、項目の ID とそれに属するキーは残す。
func _rename_expression_parameter(track: Dictionary, parameter: Dictionary, field: LineEdit) -> void:
	if not field.is_inside_tree() or not is_same(_current(), track):
		return
	var name_text := field.text.strip_edges()
	if name_text.is_empty() or _expression_name_taken(track.get("expression_parameters", []), name_text, parameter.id):
		field.text = parameter.name
		_show_track_status("空欄や、同じ立ち絵ですでに使われている名前は使えません。")
		return
	field.text = name_text
	if parameter.name == name_text:
		return
	var before := _edit_view()
	parameter.name = name_text
	var picker := _fields.find_child("StoryPortraitChannel", true, false) as OptionButton
	if picker != null:
		for i in picker.item_count:
			var id: String = picker.get_item_metadata(i)
			picker.set_item_text(i, _property_title(id, track.kind, track))
	_show_track_status("")
	_changed("表情項目の名前を変更", before)


# 名前は文字の大文字・小文字を区別せず、一つの立ち絵の中で重ねない。
func _expression_name_taken(parameters: Array, name_text: String, except_id := "") -> bool:
	for parameter: Dictionary in parameters:
		if parameter.id != except_id and String(parameter.name).nocasecmp_to(name_text) == 0:
			return true
	return false


# 追加後は、その表情に使う動きをすぐ選べる。
func _add_expression_parameter(track: Dictionary) -> void:
	var parameters: Array = track.get("expression_parameters", [])
	if parameters.size() >= Cuts.EXPRESSION_PARAMETERS_MAX:
		return
	var before := _edit_view()
	var ids := {}
	for parameter: Dictionary in parameters:
		ids[parameter.id] = true
	_expression_parameter_serial += 1
	while ids.has("axis_%d" % _expression_parameter_serial):
		_expression_parameter_serial += 1
	var id := "axis_%d" % _expression_parameter_serial
	var number := parameters.size() + 1
	while _expression_name_taken(parameters, "表情 %d" % number):
		number += 1
	parameters.append({"id": id, "name": "表情 %d" % number})
	track.expression_parameters = parameters
	_select_expression_channel(Cuts.expression_motion_channel(id))
	_changed("表情項目を追加", before)


# 対応する基本値とキーも消して、存在しない項目を帯に残さない。
func _remove_expression_parameter(track: Dictionary, id: String) -> void:
	var before := _edit_view()
	var parameters: Array = track.expression_parameters.filter(func(parameter: Dictionary): return parameter.id != id)
	for prop in [Cuts.expression_motion_channel(id), Cuts.expression_progress_channel(id)]:
		track.get("properties", {}).erase(prop)
		track.get("keys", {}).erase(prop)
	if parameters.is_empty():
		track.erase("expression_parameters")
	else:
		track.expression_parameters = parameters
	_rebuild()
	_changed("表情項目を削除", before)


# 同じ帯の中で、動きまたは位置の項目を選ぶ。
func _select_expression_channel(prop: String) -> void:
	channel = prop
	selected_key = -1
	_rebuild()
	_sync_timeline()


# コピーはこの編集画面の中だけに保持し、元の帯の時間とキーは持ち込まない。
func _copy_expression_parameters(track: Dictionary) -> void:
	var base: Dictionary = track.get("properties", {})
	var values := {}
	for parameter: Dictionary in track.expression_parameters:
		for prop in [Cuts.expression_motion_channel(parameter.id), Cuts.expression_progress_channel(parameter.id)]:
			if base.has(prop):
				values[prop] = base[prop]
	_expression_parameter_clipboard = {"source": _expression_rig_source(track),
		"parameters": track.expression_parameters.duplicate(true), "values": values}
	_rebuild()
	_show_track_status("表情項目をコピーしました。")


# 素材の参照先が同じ立ち絵だけに取り込める。
func _expression_rig_source(track: Dictionary) -> String:
	var source := String(track.get("source", ""))
	return Rig.image_path(Canvas.SOURCE_BASE, source).simplify_path() if source.get_extension().to_lower() == "json" else ""


func _expression_paste_problem(track: Dictionary) -> String:
	if _expression_parameter_clipboard.is_empty():
		return "先に元の立ち絵で表情項目をコピーしてください。"
	if not track.get("expression_parameters", []).is_empty():
		return "表情項目のない立ち絵を選んでください。"
	var source := _expression_rig_source(track)
	if source.is_empty() or source != _expression_parameter_clipboard.source:
		return "同じボーン素材を使う立ち絵へ取り込めます。"
	return ""


# 取り込んだ設定は一回の操作で元に戻せる。
func _paste_expression_parameters(track: Dictionary) -> void:
	if not _expression_paste_problem(track).is_empty():
		return
	var before := _edit_view()
	track.expression_parameters = _expression_parameter_clipboard.parameters.duplicate(true)
	var base: Dictionary = track.get("properties", {})
	base.merge(_expression_parameter_clipboard.values, true)
	track.properties = base
	_select_expression_channel(Cuts.expression_motion_channel(track.expression_parameters[0].id))
	_changed("表情項目を取り込む", before)


# 共有素材を選んだ時点のタイミングと、名前付き区間を帯に保存する。
func _frame_clip_settings(track: Dictionary) -> void:
	var clip: Dictionary = track.get("frame_clip", {})
	_label("コマ送り素材")
	var materials := OptionButton.new()
	materials.name = &"StoryFrameClipAsset"
	materials.fit_to_longest_item = false
	materials.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	materials.add_item("素材を選ぶ…" if clip.is_empty() else "使用中　" + String(clip.name))
	materials.set_item_disabled(0, true)
	var choices := FrameClip.choices(frame_library_root)
	for item: Dictionary in choices:
		materials.add_item("%s（%s）" % [item.name, item.world])
		materials.set_item_metadata(materials.item_count - 1, [item.world, item.id])
	materials.select(0)
	materials.item_selected.connect(func(index: int):
		if index <= 0:
			return
		var before := _edit_view()
		var replacement := choices[index - 1]
		if not replacement.tags.has(track.get("frame_tag", "")):
			track.erase("frame_tag")
		track.frame_clip = replacement
		_changed("コマ送り素材を選択", before, true)
		_rebuild())
	_fields.add_child(materials)
	if clip.is_empty():
		if choices.is_empty():
			_label("「素材」か「物を作る」でコマ送りを登録してから選べます。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var ranges := {"": "全体"}
	for tag: String in clip.get("tags", {}):
		ranges[tag] = tag
	var range_box := _pick("繰り返す区間", ranges, track.get("frame_tag", ""), func(tag: String):
		var before := _edit_view()
		track.frame_tag = tag
		_changed("コマ送りの区間を変更", before))
	range_box.name = &"StoryFrameClipTag"
	var tags := ranges.keys()
	for index in tags.size():
		range_box.set_item_metadata(index, tags[index])
	var status := _label("%dコマ　足元を基準に配置" % clip.frames)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for frame: Dictionary in clip.images:
		if not FrameClip.png_header(Rig.image_path(Canvas.SOURCE_BASE, frame.source)):
			status.text = "場面「%s」／帯「%s」／素材「%s」の画像を開けません  %s" % [
				_frame_clip_scene_name(), track_title(track), clip.name, frame.source.get_file()]
			break


func _frame_clip_scene_name() -> String:
	for event: Dictionary in _project.get("events", []):
		if event.get("id") == _origin.get("event", ""):
			for node: Dictionary in event.nodes:
				if node.get("id") == _origin.get("node", ""):
					return node.get("title", node.id)
	return "編集中の場面"


# 現在の帯の本体から姿勢を取り、残像は編集に渡さない。
func _open_scene_motion() -> void:
	_finish_current_gesture()
	pause()
	var track := _current()
	var frame := {}
	for portrait: Dictionary in Cuts.sample(shot, time, false).portraits:
		if portrait.id == track.get("id", ""):
			frame = portrait
			break
	if frame.is_empty():
		_show_track_status("帯の中へ再生位置を移してください")
		return
	var path := Rig.image_path(Canvas.SOURCE_BASE, frame.source)
	var window := Window.new()
	window.name = &"StoryMotionEditorWindow"
	window.title = "立ち絵の動きを編集"
	window.transient = true
	window.exclusive = true
	window.min_size = Vector2i(1040, 580)
	window.visible = false
	window.force_native = true
	add_child(window)
	var maker = load(MOTION_MAKER_PATH).new()
	maker.name = &"StoryMotionEditorMaker"
	window.add_child(maker)
	maker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not maker.open_scene_motion(path, frame.pose, frame.pose.get("clip_offset", frame.offset)):
		window.queue_free()
		_show_track_status("動きの素材を開けませんでした  " + path.get_file())
		return
	window.close_requested.connect(maker.request_scene_return)
	maker.scene_return_requested.connect(_close_scene_motion.bind(window))
	maker.scene_copy_saved.connect(_apply_scene_motion_copy.bind(window, shot, track.id, track.source))
	_show_track_status("")
	window.popup_centered_ratio(0.92)


func _close_scene_motion(window: Window) -> void:
	window.hide()
	window.queue_free()


# 別名の素材へ選択帯だけを差し替え、演出側の履歴に一度だけ記録する。
func _apply_scene_motion_copy(path: String, window: Window, opened_shot: Dictionary,
		track_id: String, old_source: String) -> void:
	_close_scene_motion(window)
	var track := _current()
	if not is_same(shot, opened_shot) or track.get("id") != track_id or track.get("source") != old_source:
		_show_track_status("動きは保存しました。元の帯が切り替わったため、素材ファイルから選んでください")
		return
	var before := _edit_view()
	track.source = ProjectSettings.localize_path(path)
	_rebuild()
	_changed("立ち絵の動きを別名素材に差し替え", before, true)


# 過去の姿勢の間隔と濃さは、現在の立ち絵や子画面の値から独立して保存する。
func _trail_settings(track: Dictionary) -> void:
	var options: Dictionary = track.get("trail", Cuts.TRAIL_DEFAULT)
	_label("残像")
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var title := "0本で無効。古い姿勢ほど薄くなります（1場面で最大%d本）。" % Cuts.TRAIL_MAX_PER_SHOT
	status.text = title
	var specs := [
		["count", "本数", 0, Cuts.TRAIL_MAX_PER_TRACK, 1, "StoryTrailCount"],
		["interval", "残像の間隔（秒）", Cuts.TRAIL_INTERVAL_MIN, Cuts.TRAIL_INTERVAL_MAX, 0.01, "StoryTrailInterval"],
		["opacity", "一番近い残像の不透明度（％）", 0, 100, 1, "StoryTrailOpacity"],
	]
	for spec: Array in specs:
		var prop: String = spec[0]
		var multiplier := 100.0 if prop == "opacity" else 1.0
		_label(spec[1])
		var box := SpinBox.new()
		box.name = spec[5]
		box.min_value = spec[2]
		box.max_value = spec[3]
		box.step = spec[4]
		box.value = float(options[prop]) * multiplier
		_fields.add_child(box)
		_watch_spin_edit(box)
		box.value_changed.connect(_set_trail_option.bind(track, prop, multiplier, box, status, title))
	_fields.add_child(status)


func _set_trail_option(value: float, track: Dictionary, prop: String, multiplier: float,
		box: SpinBox, status: Label, guide: String) -> void:
	var existed := track.has("trail")
	var original: Dictionary = track.get("trail", Cuts.TRAIL_DEFAULT)
	var next := original.duplicate()
	next[prop] = value / multiplier
	if next == original:
		return
	var before := _edit_view()
	track.trail = next
	var problem := Cuts.validate(shot)
	if not problem.is_empty():
		if existed:
			track.trail = original
		else:
			track.erase("trail")
		box.set_value_no_signal(float(original[prop]) * multiplier)
		status.text = problem
		return
	status.text = guide
	_changed("残像の設定を変更", before)


# 合成できる種類に合わせて、同じ設定欄に選択肢を並べる。
# AviUtl2 と同じく、標準描画の最後の行に置く。
func _layer_blend_setting(track: Dictionary, modes: Dictionary, rows: Control) -> void:
	var row := HBoxContainer.new()
	row.name = &"StoryPropertyRow_blend"
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var caption := preload("cutscene_number_caption.gd").new()
	caption.text = "合成モード"
	caption.key.visible = false
	row.add_child(caption)
	var blend := OptionButton.new()
	var ids := modes.keys()
	for id: String in ids:
		blend.add_item(modes[id])
	blend.select(ids.find(track.get("blend", "normal")))
	blend.item_selected.connect(func(i: int): _set_layer_blend(ids[i], track))
	blend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(blend)
	row.add_child(Control.new())
	rows.add_child(row)
	_inspector.register_item("drawing", row)
	blend.name = "StoryLayerBlend"
	blend.tooltip_text = "下に描いた絵と色を重ねる方法です。透明部分には元の色が出ます。"


# 通常へ戻したときは、従来と同じく合成の指定を省く。
func _set_layer_blend(mode: String, track: Dictionary) -> void:
	if mode == track.get("blend", "normal"):
		return
	if mode != "normal" and _clip_participant(track):
		_show_track_status("クリッピングで使う帯は通常合成にしてください。")
		return
	if mode == "normal":
		track.erase("blend")
	else:
		track.blend = mode
	_changed("合成方法を変更")


# クリップされる帯と、分割前のIDを含めて土台として参照される帯を調べる。
func _clip_participant(track: Dictionary) -> bool:
	if track.get("kind") != "portrait":
		return false
	if track.has("clip_base"):
		return true
	var id: String = track.id
	var alias: String = track.get("split_group", id)
	return shot.tracks.any(func(other: Dictionary) -> bool: return other.get("clip_base") in [id, alias])


# クリッピングで描画できない項目を、基本値にもキーの一覧にも出さない。
func _without_clip_effects(track: Dictionary, schema: Dictionary) -> Dictionary:
	if _clip_participant(track):
		schema.erase("figure_outline_size")
		schema.erase("figure_outline_color")
		for prop: String in Cuts.MASK_CHANNELS:
			schema.erase(prop)
	return schema


# 参照元を外す前に、どの子が使っているかを確認する。
func _feeds_particles(id: String) -> bool:
	return Cuts.gpu_link_uses(shot, id) or shot.tracks.any(func(track: Dictionary) -> bool:
		return track.get("followup", {}).get("parent", "") == id)


func _apply_particle_followup(link: Dictionary, track: Dictionary) -> void:
	var before := _edit_view()
	if link.is_empty():
		track.erase("followup")
	else:
		track.followup = link
	_rebuild()
	_changed("粒子の連鎖を変更", before)


# 出生中の位置を決める立ち絵と骨を、同じ場面の候補から選ぶ。
func _bone_emitter_settings(track: Dictionary) -> void:
	var binding: Dictionary = track.get("bone_emitter", {})
	var known := {}
	var choices := {"":"粒子帯の位置を使う"}
	for other: Dictionary in shot.tracks:
		var source: String = other.get("source", "")
		if other.kind != "portrait" or not source.ends_with(".json"):
			continue
		var rig: Dictionary = _canvas._rig(source)
		if rig.get("bones", []).is_empty():
			continue
		known[other.id] = rig
		var label := Cuts.BoneEmitters.name_of(other, other.id)
		choices[other.id] = label if label == other.id else "%s（%s）" % [label, other.id]
	var portrait_id: String = binding.get("portrait", "")
	if not choices.has(portrait_id):
		choices[portrait_id] = "参照切れ（%s）" % portrait_id
	var picker := _pick("粒子を出す立ち絵", choices, portrait_id, func(id: String) -> void:
		if id == portrait_id:
			return
		if id.is_empty():
			_edit_bone_link(track, {})
		elif known.has(id):
			_edit_bone_link(track, {"portrait":id, "bone":known[id].bones[0].id, "offset":[0,0]}))
	picker.name = "StoryEmitterPortrait"
	var portrait_ids := choices.keys()
	for i in portrait_ids.size():
		picker.set_item_metadata(i, portrait_ids[i])
	if binding.is_empty():
		return
	var bone_id: String = binding.bone
	var bones := {}
	for bone: Dictionary in known.get(portrait_id, {}).get("bones", []):
		bones[bone.id] = Cuts.BoneEmitters.name_of(bone, bone.id)
	if not bones.has(bone_id):
		bones[bone_id] = "参照切れ（%s）" % bone_id
	var bone_picker := _pick("発生元の骨", bones, bone_id, func(id: String) -> void:
		if id == bone_id:
			return
		var changes := binding.duplicate(true)
		changes.bone = id
		_edit_bone_link(track, changes))
	bone_picker.name = "StoryEmitterBone"
	var bone_ids := bones.keys()
	for i in bone_ids.size():
		bone_picker.set_item_metadata(i, bone_ids[i])
	for i in 2:
		var field := _number("骨から横（px）" if i == 0 else "骨から縦（px）", binding.offset[i],
			-Cuts.BoneEmitters.LIMIT_OFFSET, Cuts.BoneEmitters.LIMIT_OFFSET, func(value: float) -> void:
				var before := _edit_view()
				binding.offset[i] = value
				_changed("発生位置の骨からのずれを変更", before), 0.1)
		field.name = "StoryEmitterBoneOffsetX" if i == 0 else "StoryEmitterBoneOffsetY"
	var problem := Cuts.BoneEmitters.binding_problem(shot, track, _canvas._rig)
	var note := _label("骨の位置は、粒が生まれた時刻に決まります。" if problem.is_empty() else problem)
	note.name = "StoryEmitterBoneStatus"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _edit_bone_link(track: Dictionary, binding: Dictionary) -> void:
	var before := _edit_view()
	if binding.is_empty():
		track.erase("bone_emitter")
	else:
		track.bone_emitter = binding
	_rebuild()
	_changed("粒子を出す骨を変更", before)


# 画面とカメラは舞台の座標、戦場は地図側で判明する地点を使う。
func _particle_space_settings(track: Dictionary) -> void:
	var space := String(track.get("space", "camera"))
	var picker := _pick("座標の基準", Cuts.PARTICLE_SPACES, space, func(value: String) -> void:
		if value == space:
			return
		if value == "camera":
			track.erase("space")
		else:
			track.space = value
		if value == "battle":
			track.anchor = {"cell": [0, 0]}
		else:
			track.erase("anchor")
		_rebuild()
		_changed("粒子の座標の基準を変更"))
	picker.name = "StoryParticleSpace"
	picker.tooltip_text = "画面固定は演出カメラで動きません。戦場は地図のパン・拡大と地面の高さに従います。"
	if space != "battle":
		return
	var anchor: Dictionary = track.anchor
	var kind := "point" if anchor.has("point") else "cell"
	var target := _pick("戦場の地点", {"point": "名前付き地点", "cell": "マスの中心"}, kind,
		func(value: String) -> void:
			if value == kind:
				return
			track.anchor = {"point": "地点"} if value == "point" else {"cell": [0, 0]}
			_rebuild()
			_changed("粒子の地点の種類を変更"))
	target.name = "StoryParticleAnchorKind"
	if kind == "point":
		var name := LineEdit.new()
		name.name = "StoryParticleAnchorPoint"
		name.text = String(anchor.point)
		name.text_submitted.connect(func(value: String) -> void:
			var new_name := value.strip_edges()
			if new_name.is_empty():
				name.text = anchor.point
				return
			anchor.point = new_name
			name.text = new_name
			_changed("粒子が付く地点を変更"))
		_fields.add_child(name)
	else:
		for i in 2:
			_label("マス X" if i == 0 else "マス Y")
			var cell := _number_input(float(anchor.cell[i]), 0.0, 65535.0, func(value: float) -> void:
				anchor.cell[i] = int(value)
				_changed("粒子が付くマスを変更"), 1.0)
			cell.name = "StoryParticleAnchorX" if i == 0 else "StoryParticleAnchorY"
			_fields.add_child(cell)
	var hint := _label("舞台の位置 (960, 780) が地点に重なります。戦場で下見し、移設先でも同じ名前を使います。")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# 揺れの入力欄は区間の下に置き、既存のカメラのキーを編集せず重ねる。
func _camera_shake_settings(track: Dictionary) -> void:
	var settings: Dictionary = track.get("shake", {})
	for field_name: String in Cuts.Shake.FIELDS:
		var spec: Array = Cuts.Shake.FIELDS[field_name]
		var field := _number(spec[0], settings.get(field_name, Cuts.Shake.DEFAULTS[field_name]), spec[1], spec[2],
			_set_camera_shake.bind(track, field_name), spec[3])
		field.name = "StoryShake" + field_name.capitalize()
	_label("同じ時刻の揺れは足し合わせます。テキストと操作欄の位置は変わりません。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _set_camera_shake(value: float, track: Dictionary, field_name: String) -> void:
	var settings: Dictionary = track.get("shake", {})
	settings[field_name] = value
	track.shake = settings
	_changed("カメラの揺れを変更")


# 選んだ帯の種類に関係なく、その場面の全音声の設定を開く。
func _build_audio_mix() -> void:
	var open := _button(_fields, ("▾" if _audio_mix_open else "▸") + " 演出の音量", func():
		_audio_mix_open = not _audio_mix_open
		_rebuild())
	open.name = "StoryAudioMix"
	if not _audio_mix_open:
		return
	_label("再生する場面全体に適用します。入れ子の音も含みます。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var values: Dictionary = shot.get("audio_mix", {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	_fields.add_child(grid)
	for id: String in Cuts.AUDIO_MIX_FIELDS:
		var label := Label.new()
		label.text = Cuts.AUDIO_GROUPS.get(id, "台詞が鳴る間の音楽")
		grid.add_child(label)
		var field := _number_input(float(values.get(id, 100.0)), 0.0, 100.0, _set_audio_mix.bind(id), 1.0)
		field.name = "StoryAudioMix_" + id
		field.suffix = "%"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(field)


# 既定の100%へ戻した欄は省略し、以前の作品と同じ値にする。
func _set_audio_mix(value: float, id: String) -> void:
	var values: Dictionary = shot.get("audio_mix", {}).duplicate()
	if float(values.get(id, 100.0)) == value:
		return
	if value == 100.0:
		values.erase(id)
	else:
		values[id] = value
	if values.is_empty():
		shot.erase("audio_mix")
	else:
		shot.audio_mix = values
	_changed("演出の音量を変更")


# 未分類の帯は既存の音量だけで再生する。
func _audio_group_picker(track: Dictionary) -> void:
	var labels := {"": "未分類"}
	labels.merge(Cuts.AUDIO_GROUPS)
	var picker := _pick("音の区分", labels, String(track.get("audio_group", "")), func(id: String):
		if String(track.get("audio_group", "")) == id:
			return
		if id.is_empty():
			track.erase("audio_group")
		else:
			track.audio_group = id
		_changed("音の区分を変更"))
	picker.name = "StoryAudioGroup"
	var ids := labels.keys()
	for i: int in ids.size():
		picker.set_item_metadata(i, ids[i])


# 端をドラッグしても表示できる1コマを残す。元から短い帯を引き延ばさない。
func _drag_limit(track: Dictionary, left: bool) -> float:
	var first := float(track.start)
	var last := float(track.end)
	if last - first <= 1.0 / MARKER_FPS:
		return first if left else last
	# 表示判定は終了時刻を含まない。1コマ足し引きした誤差を次のコマに持ち越さない。
	var at := last - 1.0 / MARKER_FPS if left else first + 1.0 / MARKER_FPS
	return KeyTools.frame_boundary(at, MARKER_FPS)


# 分割した帯は同じグループの前後だけで制限し、残している範囲外のキーは長さに含めない。
func _track_timing_limits(track: Dictionary, resize_drag := false) -> Dictionary:
	var earliest := 0.0
	var latest := float(shot.duration)
	var required := minf(TRACK_MIN_LENGTH, float(track.end) - float(track.start)) if resize_drag else TRACK_MIN_LENGTH
	var group: String = track.get("split_group", "")
	if not group.is_empty():
		required = minf(required, float(track.end) - float(track.start))
		# 通常の端ドラッグは別段で重ねられる。同段の制限は _band_drag_plan で確認。
		var independent := resize_drag and not SplitDrag.clip_bases(shot.tracks).has(group)
		if not independent:
			for sibling: Dictionary in shot.tracks:
				if sibling.id == track.id or sibling.get("split_group", "") != group:
					continue
				if float(sibling.end) <= float(track.start):
					earliest = maxf(earliest, float(sibling.end))
				elif float(sibling.start) >= float(track.end):
					latest = minf(latest, float(sibling.start))
	else:
		for keys: Array in track.get("keys", {}).values():
			if not keys.is_empty():
				required = maxf(required, float(keys.back()[0]))
	var start_max := float(track.end) - required
	var end_min := float(track.start) + required
	if resize_drag:
		start_max = minf(start_max, _drag_limit(track, true))
		end_min = maxf(end_min, _drag_limit(track, false))
	return {"start_min": earliest, "start_max": start_max, "end_min": end_min, "end_max": latest}


# 切り取り前のキーは残す。現在の範囲内で最も遅いキーだけを最小長に含める。
func _aligned_minimum(track: Dictionary) -> float:
	var length := float(track.end) - float(track.start)
	var minimum := minf(TRACK_MIN_LENGTH, length)
	if track.has("split_group"):
		return minimum
	var offset := float(track.start) - Cuts.key_origin(track)
	for lane: Array in track.get("keys", {}).values():
		for i in range(lane.size() - 1, -1, -1):
			var relative := float(lane[i][0]) - offset
			if relative <= length:
				minimum = maxf(minimum, relative)
				break
	return minimum


# 同じ組でつかんだ側が揃った帯の共通可動域を求める。別の段の隣接帯も一巡で調べる。
func _aligned_edge_plan(track: Dictionary, left: bool, requested: float, linked: Dictionary,
		pin_points := false, translate_side := false, resize_drag := false) -> Dictionary:
	var edge := "start" if left else "end"
	var anchor := float(track[edge])
	var low := 0.0
	var high := float(shot.duration)
	var layers := {}
	var splits := {}
	var bases := SplitDrag.clip_bases(shot.tracks) if resize_drag else {}
	var edges := {}
	var changing := {}
	for index: int in linked:
		var member: Dictionary = shot.tracks[index]
		changing[member.id] = true
		var start: bool = linked[index]
		if member.has("split_group") and (not resize_drag or bases.has(member.split_group)):
			splits[[member.split_group, start]] = true
		# 平行移動する側の可動域はEdgeMotionで計算する。短い組員も同量動く。
		if translate_side and start == left:
			continue
		if pin_points and member.has("midpoints"):
			if start:
				high = minf(high, BandPoints.limit(member, true, MARKER_FPS))
			else:
				low = maxf(low, BandPoints.limit(member, false, MARKER_FPS))
		var minimum := _aligned_minimum(member)
		if resize_drag:
			if start:
				high = minf(high, _drag_limit(member, true))
			else:
				low = maxf(low, _drag_limit(member, false))
		# 例として1.2秒から1秒を引いた結果が0.2秒を下回る場合だけ内側へ補正する。
		var first := float(member.start)
		var last := float(member.end)
		var rounding := maxf(1.0, last) * 2.220446049250313e-16
		if start:
			var latest := last - minimum
			if last - latest < minimum:
				latest = maxf(first, latest - rounding)
			high = minf(high, latest)
		else:
			var earliest := first + minimum
			if earliest - first < minimum:
				earliest = minf(last, earliest + rounding)
			low = maxf(low, earliest)
		if member.has("layer"):
			layers[[Layers.layer_of(member), start]] = true
		edges[index] = PackedFloat64Array([member.start, member.end])
	var locked := BandGroups.protected_group(shot, changing)
	for index in shot.tracks.size():
		var other: Dictionary = shot.tracks[index]
		if linked.has(index):
			locked = locked or other.get("locked", false)
			continue
		var layer := Layers.layer_of(other)
		var split: String = other.get("split_group", other.id)
		if float(other.end) <= anchor + KeyTools.TIME_EPSILON and (layers.has([layer, true]) or splits.has([split, true])):
			low = maxf(low, other.end)
		if float(other.start) >= anchor - KeyTools.TIME_EPSILON and (layers.has([layer, false]) or splits.has([split, false])):
			high = minf(high, other.start)
	var position := anchor if locked or high < low or requested == anchor else clampf(requested, low, high)
	for index: int in edges:
		edges[index][0 if linked[index] else 1] = position
	var guide := PackedFloat64Array([track.start, track.end])
	guide[0 if left else 1] = position
	return {"guide": guide, "shift": 0.0, "edges": edges, "locked": locked, "linked": linked}


const MediaCorrection := preload("cutscene_media_correction.gd")
const SplitDrag := preload("cutscene_split_drag.gd")


# ガイドと確定で同じ素材位置を使う。両端の補正は一度に反映する。
func _apply_single_edge(track: Dictionary, left: bool, guide: PackedFloat64Array) -> void:
	if not left:
		_apply_timeline_edge(track, "end", guide[1])
		return
	var offset := MediaCorrection.offset(_canvas, track, guide[0])
	var corrected := guide[1] != float(track.end)
	if corrected:
		# 補正前の右端で一時的にキー範囲を広げない。
		track.end = guide[1]
	_apply_timeline_edge(track, "start", guide[0])
	if not is_nan(offset):
		track.source_in = offset
	if corrected:
		MediaCorrection.preserve_last_key(track)


# 物の重なりを避ける条件と、キーが収まる長さは数値欄と同じにする。
func _band_drag_plan(track: Dictionary, action: Timeline.BandHit, delta: float, target_layer := -1,
		snap_time := NAN, allow_extension := false) -> Dictionary:
	var first := float(track.start)
	var last := float(track.end)
	if action != Timeline.BandHit.BODY:
		var left := action == Timeline.BandHit.LEFT_EDGE
		var linked := SharedEdge.connected(shot, track, left, _timeline.move_adjacent)
		if not linked.is_empty():
			var requested := KeyTools.frame_boundary((first if left else last) + delta, MARKER_FPS)
			return _aligned_edge_plan(track, left, requested if is_nan(snap_time) else snap_time, linked, true, false, true)
	var limits := _track_timing_limits(track, action != Timeline.BandHit.BODY)
	if allow_extension and action == Timeline.BandHit.BODY:
		limits.end_max = maxf(limits.end_max, last + delta)
	if action != Timeline.BandHit.BODY and track.has("midpoints"):
		limits.start_max = minf(limits.start_max, BandPoints.limit(track, true, MARKER_FPS))
		limits.end_min = maxf(limits.end_min, BandPoints.limit(track, false, MARKER_FPS))
	# 同じ段のとなりの物にぶつかる所で止める。
	var layer := Layers.of(shot, track)
	for other: Dictionary in shot.tracks:
		if target_layer >= 1 and target_layer != layer:
			break
		if other.id == track.id or Layers.of(shot, other) != layer:
			continue
		if float(other.end) <= first + 0.000001:
			limits.start_min = maxf(limits.start_min, float(other.end))
		elif float(other.start) >= last - 0.000001:
			limits.end_max = minf(limits.end_max, float(other.start))
	match action:
		Timeline.BandHit.LEFT_EDGE, Timeline.BandHit.RIGHT_EDGE:
			var left := action == Timeline.BandHit.LEFT_EDGE
			var at := KeyTools.frame_boundary((first if left else last) + delta, MARKER_FPS) if is_nan(snap_time) else snap_time
			var guide := PackedFloat64Array([first, last])
			if left:
				guide[0] = clampf(at, limits.start_min, limits.start_max)
			else:
				guide[1] = clampf(at, limits.end_min, limits.end_max)
			var minimum_end := BandPoints.limit(track, false, MARKER_FPS) if left and track.has("midpoints") else 0.0
			var repeat: Variant = track.get("audio_loop", false)
			# 右端から環境音を伸ばす時だけ、元ファイルの長さではなく既存の帯上限まで許す。
			var repeat_to_end: bool = not left and repeat is bool and repeat and Canvas.audio_loop_supported(track) \
				and Canvas.audio_loop_start(track) < MediaCorrection.available(_canvas, track)
			if not repeat_to_end:
				MediaCorrection.correct(_canvas, track, left, guide, _timeline.fixed_media_start, minimum_end)
			return {"guide": guide, "shift": 0.0}
		_:
			delta = clampf(delta, limits.start_min - first, limits.end_max - last)
			# ガイドの丸めで逆算した差が境界を越えないよう、元の差を確定側にも渡す。
			return {"guide": PackedFloat64Array([maxf(limits.start_min, first + delta),
				minf(limits.end_max, last + delta)]), "shift": delta}


# 通常の帯の編集でも、先に求めたガイドの区間を返す。
func _band_drag_time(track: Dictionary, action: Timeline.BandHit, delta: float, target_layer := -1) -> PackedFloat64Array:
	return _band_drag_plan(track, action, delta, target_layer).guide


# 隣接帯の伸縮とつかんだ帯の移動を一度に検証し、予告と同じ区間を履歴に一件だけ残す。
func _commit_shared_shift(row: int, plan: Dictionary, at: float) -> void:
	if is_zero_approx(plan.shift):
		_select_band(row, false, not _timeline.select_group_on_click)
		seek(at)
		return
	var draft := shot.duplicate()
	draft.duration = plan.duration
	draft.tracks = shot.tracks.duplicate()
	var resized := []
	for index: int in plan.preview:
		draft.tracks[index] = plan.preview[index]
		if draft.tracks[index].has("split_group"):
			resized.append(draft.tracks[index].id)
	if not resized.is_empty():
		draft = SplitDrag.prepare(draft, resized, 0.0)
	var problem := Cuts.validate(draft)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var before := _edit_view()
	pause()
	shot.duration = draft.duration
	shot.tracks = draft.tracks
	_select_band(row, false, not _timeline.select_group_on_click)
	_changed("帯を移動して隣の端を調整", before)


# 離す直前の組と境界で再検査し、複数段を一度の取り消しで戻せるようにする。
# 同じ段の普通文字2本で終了を延ばし、隣の開始だけが動く場合。
func _can_keep_linked_right_inspector(row: int, left: bool, value: float,
		linked: Dictionary, edges: Dictionary, draft: Dictionary) -> bool:
	var track: Dictionary = shot.tracks[row]
	if left or value <= float(track.end) or linked.size() != 2 or edges.size() != 2 \
			or not linked.has(row) or linked[row] or track.kind != "text" \
			or not _curve_panel.curve_channel.is_empty() or _curve_panel.source != null \
			or not _can_keep_clicked_edge_inspector(row, track):
		return false
	var covered_start := float(track.start)
	var covered_end := value
	for index: int in linked:
		if index != row:
			covered_end = maxf(float(shot.tracks[index].end), covered_end)
	for index: int in shot.tracks.size():
		var other: Dictionary = shot.tracks[index]
		if not linked.has(index) and other.get("layer",-1) == track.layer \
				and float(other.start) < covered_end and float(other.end) > covered_start:
			return false
	for index: int in linked:
		var original: Dictionary = shot.tracks[index]
		if original.kind != "text" or original.layer != track.layer or Cuts.Message.is_dialogue(original) \
				or not original.get("keys", {}).is_empty() or not original.get("attached_effects", []).is_empty() \
				or original.has("split_group") or _clip_participant(original) or not BandGroups.group_of(original).is_empty() \
				or (index != row and not linked[index]):
			return false
		var expected := original.duplicate()
		expected["end" if index == row else "start"] = value
		if expected != draft.tracks[index]:
			return false
	return true


func _commit_aligned_edge(row: int, left: bool, position: float, at: float, linked: Dictionary) -> void:
	var track: Dictionary = shot.tracks[row]
	var plan := _aligned_edge_plan(track, left, position, linked, true, false, true)
	var edge := "start" if left else "end"
	var value := float(plan.guide[0 if left else 1])
	if plan.locked or absf(value - float(track[edge])) <= KeyTools.TIME_EPSILON:
		_select_band(row, false, not _timeline.select_group_on_click)
		if plan.locked:
			_show_track_status("組に鍵のかかった帯があります。鍵を外してから操作してください。")
		else:
			seek(at)
		return
	var before := _edit_view()
	var draft := shot.duplicate()
	draft.tracks = shot.tracks.duplicate()
	var resized := []
	for index: int in plan.edges:
		var changed: Dictionary = shot.tracks[index].duplicate()
		if changed.has("split_group"):
			resized.append(changed.id)
		_apply_timeline_edge(changed, "start" if linked[index] else "end", value)
		draft.tracks[index] = changed
	if not resized.is_empty():
		draft = SplitDrag.prepare(draft, resized, 0.0)
	var problem := Cuts.validate(draft)
	if not problem.is_empty():
		_show_track_status(problem)
		return
	var keep_inspector := _can_keep_linked_right_inspector(row, left, value, linked, plan.edges, draft)
	pause()
	if keep_inspector:
		# 検証済みの終了だけを反映して、既存欄が参照する帯を保つ。
		track.end = value
		draft.tracks[row] = track
	shot.tracks = draft.tracks
	# _changed が確定した帯から一覧・波形・段をまとめて更新する。
	_select_band(row, false, not _timeline.select_group_on_click, false, not keep_inspector)
	if keep_inspector:
		_sync_reused_trim_inspector_fields(track)
	_changed("隣接する帯の境界を変更" if linked.values().has(not left) else ("組の開始を変更" if left else "組の終了を変更"), before)


# ドラッグを一回の履歴にし、元の位置で離したクリックは再生位置だけを変える。
func _commit_band_drag(row: int, action: Timeline.BandHit, guide: PackedFloat64Array, at: float,
		layer := -1, shift := NAN, fps := 0.0) -> void:
	var track: Dictionary = shot.tracks[row]
	if action != Timeline.BandHit.BODY:
		var left := action == Timeline.BandHit.LEFT_EDGE
		var linked := SharedEdge.connected(shot, track, left, _timeline.move_adjacent)
		if not linked.is_empty():
			_commit_aligned_edge(row, left, guide[0 if left else 1], at, linked)
			return
	var before := _edit_view()
	var to_layer := layer >= Layers.LAYER_MIN and layer != Layers.of(shot, track) and action == Timeline.BandHit.BODY
	if not to_layer and is_equal_approx(float(track.start), guide[0]) and is_equal_approx(float(track.end), guide[1]):
		# 端をつかんだだけなら、同じ単独の帯の設定欄を作り直さない。
		var keep_inspector := action != Timeline.BandHit.BODY and _can_keep_clicked_edge_inspector(row, track)
		_key_selection.clear()
		if _ctrl_bands:
			_band_selection = BandGroups.selectable(shot, {track.id: true}, _timeline.select_group_on_click)
		elif not _timeline.select_group_on_click and action == Timeline.BandHit.BODY:
			_band_selection = {track.id: true}
		elif not _band_selection.has(track.id):
			_band_selection.clear()
		_select_track_with_timeline_sync(row, not _timeline.select_group_on_click, false, true, not keep_inspector)
		seek(at)
		return
	var label := "トラックを時刻方向に移動"
	var inspector_already_current := false
	if action == Timeline.BandHit.BODY:
		var target_layers := {track.id: layer} if to_layer else {}
		var movement: float = shift
		if is_nan(movement):
			movement = float(guide[1]) - float(track.end) if guide[0] > float(track.start) \
				else float(guide[0]) - float(track.start)
		# 横送りで尺を越える場合も、検証が通ったときだけ移動とまとめて延長する。
		var source := shot.duplicate()
		source.duration = maxf(shot.duration, guide[1])
		var move := KeyTools.translate_bands(source, [track.id], movement, target_layers, fps, true)
		if not String(move.problem).is_empty():
			_show_track_status(move.problem)
			return
		if _ctrl_bands or not _timeline.select_group_on_click:
			_band_selection = {track.id: true}
			_key_selection.clear()
		# 同じ再生準備済み音声の横移動では、時刻欄を二度組み直さない。
		var reuse_audio: bool = not to_layer and track.kind == "audio" and _can_reuse_trim_inspector(row, track, true)
		# 同じ段で選択済みの普通文字・静止PNGを横へ動かした場合も、同じ設定欄を使う。
		var plain_moved: bool = track.kind == "text" or (track.kind == "portrait" and not track.has("figure") \
			and String(track.get("source", "")).get_extension().to_lower() == "png")
		var reuse_plain: bool = plain_moved and not to_layer and move.shot.duration == shot.duration \
			and not _ctrl_bands and _band_selection.size() <= 1 and BandGroups.group_of(track).is_empty() \
			and not track.has("key_start") and not track.has("key_duration") and not track.has("time_curves") \
			and _can_reuse_trim_inspector(row, track)
		var reuse_inspector := reuse_audio or reuse_plain
		_select_track_with_timeline_sync(row, not _timeline.select_group_on_click, false, not reuse_inspector, not reuse_inspector)
		shot.duration = move.shot.duration
		var replacement: Dictionary = move.shot.tracks[KeyTools.track_index(move.shot, track.id)]
		for field: String in ["start", "end", "key_start", "source_clock", "split_group", "motion_origin_id"]:
			if replacement.has(field):
				track[field] = replacement[field]
		if reuse_inspector:
			_sync_reused_trim_inspector_fields(track)
			inspector_already_current = true
		if to_layer:
			Layers.normalize(shot)
			track.layer = replacement.layer
			Layers.sort(shot)
			selected = KeyTools.track_index(shot, track.id)
			label = "物を別の段へ移動"
	else:
		var edge := "start" if action == Timeline.BandHit.LEFT_EDGE else "end"
		var problem := _clip_edit_problem({track.id: {"start": guide[0], "end": guide[1]}}, [])
		if not problem.is_empty():
			_show_track_status(problem)
			return
		var draft := {}
		if track.has("split_group"):
			draft = shot.duplicate()
			draft.tracks = shot.tracks.duplicate()
			draft.tracks[row] = track.duplicate()
			_apply_single_edge(draft.tracks[row], edge == "start", guide)
			draft = SplitDrag.prepare(draft, [track.id], 0.0)
			problem = Cuts.validate(draft)
			if not problem.is_empty():
				_show_track_status(problem)
				return
		if _ctrl_bands and not _band_selection.has(track.id):
			_band_selection = {track.id: true}
		if not draft.is_empty():
			# 別の辞書に置き換わる分割片は、これまでの構築順を残す。
			_select_track_with_timeline_sync(row, not _timeline.select_group_on_click, false, false)
			shot.tracks = draft.tracks
		else:
			var keyed_growth := edge == "end" and guide[1] > float(track.end) and _can_keep_keyed_growth_form(track)
			var key_picker: OptionButton
			if edge == "start" and guide[0] != float(track.start) and guide[1] == float(track.end) \
					and _settings_open and _can_keep_keyed_growth_form(track) \
					and (guide[0] < float(track.start) or _left_shortening_keeps_keys(track, guide[0])):
				var picker := _fields.find_child("StoryTextKeyList", true, false) as OptionButton
				if picker != null and picker.is_inside_tree() and not picker.get_popup().visible \
						and picker.selected == -1 and picker.item_count == (track.keys.x as Array).size():
					key_picker = picker
			var restored_before_trim := false
			if edge == "end" and row != selected and is_equal_approx(float(track.start), guide[0]) \
					and _settings_open and not _ctrl_bands \
					and _band_selection.size() <= 1 and selected_key == -1 and _key_selection.is_empty() \
					and not _wav_inspector_waiting and not _property_details_dirty and not _color_panel.is_visible_in_tree() \
					and track.kind == "text" and not Cuts.Message.is_dialogue(track) and _can_edit_target(track) \
					and BandGroups.group_of(track).is_empty() and track.get("keys", {}).is_empty() \
					and track.get("attached_effects", []).is_empty() and not track.has("source_clock") \
					and not track.has("source_in") and not track.has("midpoints") and not track.has("video") \
					and not track.has("key_start") and not track.has("key_duration") and not track.has("time_curves") \
					and not _clip_participant(track) and _inspector_cache.ready_for(self, track):
				# Restore the same prepared form while its track and layout still match the cache.
				_select_track_with_timeline_sync(row, not _timeline.select_group_on_click, false, false)
				restored_before_trim = true
			var reuse_inspector := _can_reuse_trim_inspector(row, track, edge == "end", keyed_growth or key_picker != null)

			_apply_single_edge(track, edge == "start", guide)
			if not restored_before_trim or not reuse_inspector:
				_select_track_with_timeline_sync(row, not _timeline.select_group_on_click, false, false, not reuse_inspector)
			if reuse_inspector:
				_sync_reused_trim_inspector_fields(track)
				if key_picker != null:
					_refresh_left_edge_key_labels(track, key_picker)
			# 施錠などで選択が返った場合は従来の確定後更新を残す。
			inspector_already_current = not track.get("locked", false)
		label = "トラックの開始を変更" if edge == "start" else "トラックの終了を変更"
	pause()
	if not inspector_already_current:
		_rebuild()
	_changed(label, before)


# 選択全体を検査してから、場面の延長と段の変更を一回の履歴にまとめる。
func _commit_group_drag(row: int, ids: Array, plan: Dictionary, at: float, fps := 0.0, body := false, range_drag := false) -> void:
	if not String(plan.problem).is_empty():
		if not range_drag and not (body and _ctrl_bands) and not BandGroups.group_of(shot.tracks[row]).is_empty():
			_select_band(row, false, not _timeline.select_group_on_click)
		_show_track_status(plan.problem)
		return
	var track: Dictionary = shot.tracks[row]
	var picked := {}
	for id: String in ids:
		picked[id] = true
	var change_layer: bool = plan.layers[track.id] != Layers.of(shot, track)
	if not change_layer and is_zero_approx(plan.shift):
		if range_drag:
			_timeline._set_box_selection(picked)
			return
		_key_selection.clear()
		if _ctrl_bands:
			picked = BandGroups.selectable(shot, {track.id: true}, _timeline.select_group_on_click)
		_band_selection = picked
		select_track(row, not _timeline.select_group_on_click)
		seek(at)
		return
	var source := shot.duplicate()
	source.duration = plan.duration
	# 本体とShiftでつかんだ端のどちらも、別段で重なる片だけ再生IDを分ける。
	var move := KeyTools.translate_bands(source, ids, plan.shift, plan.layers if change_layer else {}, fps, true)
	if not String(move.problem).is_empty():
		_show_track_status(move.problem)
		return
	var before := _edit_view()
	var focus_id: String = _current().get("id", "")
	var focus_grabbed := body and _ctrl_bands and not range_drag
	if focus_grabbed:
		# 移動の後も、取り消した後も、次の削除はつかんだ帯（またはその組）だけ。
		picked = BandGroups.selectable(shot, {track.id: true}, _timeline.select_group_on_click)
	pause()
	_band_selection = picked
	_key_selection.clear()
	shot.duration = move.shot.duration
	shot.tracks = move.shot.tracks
	if range_drag:
		selected = KeyTools.track_index(shot, focus_id) if not focus_id.is_empty() else -1
		_timeline._set_box_selection(picked)
		_rebuild()
	else:
		select_track(KeyTools.track_index(shot, track.id), not _timeline.select_group_on_click)
	if focus_grabbed:
		before = _edit_view()
		before.selected = row
	_changed("選択した帯をまとめて移動", before)


const BandPoints := preload("cutscene_band_points.gd")


# 通常の端ドラッグでは中間点の絶対時刻を保つ。予告と確定で共用する。
func _apply_timeline_edge(track: Dictionary, edge: String, position: float) -> void:
	var origin := Cuts.key_origin(track)
	_apply_track_edge(track, edge, position)
	if edge == "start" and track.has("midpoints"):
		var before: Array = track.midpoints
		var offsets: Array = track.midpoints.duplicate()
		for i in offsets.size():
			offsets[i] = (origin + float(offsets[i])) - Cuts.key_origin(track)
		track.midpoints = offsets
		BandPoints.sync_keys(track, before)


# 端を縮めても曲線と素材の読み始めを数値欄と同じ規則で扱う。
func _apply_track_edge(track: Dictionary, edge: String, position: float) -> void:
	var old_start := float(track.start)
	var old_horizon := float(track.end) - Cuts.key_origin(track)
	track[edge] = position
	if edge == "start":
		if track.has("key_start"):
			# 旧開始との差を先に取る。丸めでキーの起点が帯の開始より後になるのを防ぐ。
			track.key_start = position - (old_start - float(track.key_start))
		track.erase("source_clock")
	if track.has("key_duration"):
		track.key_duration = maxf(float(track.key_duration), maxf(old_horizon, float(track.end) - Cuts.key_origin(track)))


# 時刻を延ばすと別の段の帯が土台と子の間に入ることがある。
func _check_clip_edge(track: Dictionary, edge: String, position: float) -> bool:
	var problem := _clip_edit_problem({track.id: {edge: position}}, [])
	if not problem.is_empty():
		_show_track_status(problem)
		return false
	return true


func _can_keep_clicked_edge_inspector(row: int, track: Dictionary) -> bool:
	if track.kind != "text" and (track.kind != "portrait" or track.has("figure")
			or String(track.get("source", "")).get_extension().nocasecmp_to("png") != 0):
		return false
	if _ctrl_bands or _individual_bands == _timeline.select_group_on_click or _layer_cursor >= 0 \
			or _duplicate_selection or not _lock_origin.is_empty() or not _repair_track_path.is_empty() \
			or not _preview_only_ids.is_empty() or not _preview_only_primary.is_empty() \
			or not BandGroups.group_of(track).is_empty():
		return false
	if not _band_selection.is_empty() and (_band_selection.size() != 1 or not _band_selection.has(track.id)):
		return false
	return _can_reuse_trim_inspector(row, track)


# 左短縮で一覧を保つには、既存の全キーが新しい区間にも収まる必要がある。
func _left_shortening_keeps_keys(track: Dictionary, start: float) -> bool:
	var bounds := {"start": start, "end": track.end}
	for key: Array in track.keys.x:
		var at := start + float(key[0])
		# 終端ちょうどのキーは従来の再構築を保つ。
		if not _time_in_track(bounds, at) or at >= float(track.end) - 0.000001:
			return false
	return true


# 左端の変更でキー配列は同じまま、一覧に表示する絶対時刻だけを変える。
func _refresh_left_edge_key_labels(track: Dictionary, picker: OptionButton) -> void:
	var origin := Cuts.key_origin(track)
	var keys: Array = track.keys.x
	for i in keys.size():
		var key: Array = keys[i]
		picker.set_item_text(i, _text_key_label(origin + float(key[0]), "x", _position_value_for_listing(track, "x", key[1])))


# 帯の外から新たなキーが現れると、既存のキー一覧をそのまま使えない。
func _can_keep_keyed_growth_form(track: Dictionary) -> bool:
	if track.kind != "text" or track.has("key_start") or track.has("key_duration") or track.has("time_curves") \
			or _ctrl_bands or _band_selection.size() > 1 or not _curve_panel.curve_channel.is_empty() \
			or _curve_panel.source != null or not BandGroups.group_of(track).is_empty():
		return false
	var keys: Dictionary = track.get("keys", {})
	if keys.size() != 1 or not keys.has("x") or keys.x.is_empty():
		return false
	for key: Array in keys.x:
		if key.size() != 2 or not _time_in_track(track, float(track.start) + float(key[0])):
			return false
	return true


# 同じ通常帯で設定欄の構造を変えない操作は、作成済みの時間欄だけを使う。
func _can_reuse_trim_inspector(row: int, track: Dictionary, allow_ready_audio := false, allow_keyed_growth := false) -> bool:
	if row != selected or not is_same(track, _trim_inspector_track) or _inspector.master == null \
			or _wav_inspector_waiting or selected_key != -1 or not _key_selection.is_empty() \
			or _property_details_dirty or _color_panel.is_visible_in_tree() or not _can_edit_target(track):
		return false
	if (not allow_keyed_growth and not track.get("keys", {}).is_empty()) or not track.get("attached_effects", []).is_empty() \
			or track.has("source_clock") or track.has("source_in") or track.has("midpoints") \
			or track.has("video") or track.has("split_group") or _clip_participant(track):
		return false
	var kind: String = track.kind
	var plain_picture := kind == "portrait" and (track.has("figure") \
		or String(track.get("source", "")).get_extension().to_lower() == "png")
	var plain_audio: bool = allow_ready_audio and kind == "audio" and not track.has("clear_audio_buffer") \
		and not track.get("audio_loop", false) and track.get("audio_group", "") != "voice"
	var source := String(track.get("source", ""))
	var prepared_wav: bool = plain_audio and _wav_drop_seed.get("verified_pcm_snapshot", false) \
		and WavPrepared.resolved(source) == _wav_drop_seed.get("source", "")
	# 再生資源の生成済み外部MP3だけ。音声の長さや設定欄の構造は変わらない。
	var ready_mp3: bool = plain_audio and source.is_absolute_path() and source.get_extension().to_lower() == "mp3" \
		and not ProjectSettings.localize_path(source).begins_with("res://") \
		and _canvas._sounds.get(Rig.image_path(Canvas.SOURCE_BASE, source)) is AudioStreamMP3
	if kind != "text" and not plain_picture and not prepared_wav and not ready_mp3:
		return false
	# 台詞は既存の設定欄再構築を保つ。音声・待ち・話者の判定は本文と同じ。
	if kind == "text" and Cuts.Message.is_dialogue(track):
		return false
	var channels := _current_channels()
	if channel != (channels[0] if not channels.is_empty() else ""):
		return false
	if _settings_open:
		for key: String in ["start", "end"]:
			var field: SpinBox = _trim_inspector_fields.get(key, null)
			if not is_instance_valid(field) or not field.is_inside_tree():
				return false
			var frames: SpinBox = field.get_meta("frames_field", null)
			if not is_instance_valid(frames) or not frames.is_inside_tree():
				return false
	return true


# 秒とフレームを別々に更新しても、値変更の通知を再入させない。
func _sync_reused_trim_inspector_fields(track: Dictionary) -> void:
	if not _settings_open:
		return
	var controls: Array[SpinBox] = []
	var blocked: Array[bool] = []
	for key: String in ["start", "end"]:
		var field: SpinBox = _trim_inspector_fields[key]
		field.remove_meta("exact_seconds")
		controls.append(field)
		var frames: SpinBox = field.get_meta("frames_field")
		controls.append(frames)
	for control: SpinBox in controls:
		blocked.append(control.is_blocking_signals())
		control.set_block_signals(true)
	_sync_track_edge_fields(track, _trim_inspector_fields, true)
	for i: int in range(controls.size()):
		controls[i].set_block_signals(blocked[i])


# もう一方の入力欄にも、端を変更したあとの範囲を反映する。
func _set_track_edge(track: Dictionary, edge: String, value: float, fields: Dictionary) -> void:
	var limits := _track_timing_limits(track)
	var position := clampf(value, limits.start_min, limits.start_max) if edge == "start" \
		else clampf(value, limits.end_min, limits.end_max)
	if position == float(track[edge]):
		return
	if not _check_clip_edge(track, edge, position):
		fields[edge].set_meta("exact_seconds", track[edge])
		fields[edge].set_value_no_signal(track[edge])
		_sync_frames(fields[edge])
		return
	_apply_track_edge(track, edge, position)
	_sync_track_edge_fields(track, fields)
	if track.has("split_group"):
		_rebuild()
	_changed("トラックの開始を変更" if edge == "start" else "トラックの終了を変更")


func _sync_track_edge_fields(track: Dictionary, fields: Dictionary, exact_frame_view := false) -> void:
	var limits := _track_timing_limits(track)
	fields.start.min_value = limits.start_min
	fields.start.max_value = limits.start_max
	fields.start.set_value_no_signal(track.start)
	fields.end.min_value = limits.end_min
	fields.end.max_value = limits.end_max
	fields.end.set_value_no_signal(track.end)
	if exact_frame_view:
		# Reuse must display the same frame numbers as a fresh _add_time_pair.
		# The seconds widgets are rounded to their display step, not the model.
		_sync_trim_frame_field(fields.start, track.start, limits.start_min, limits.start_max)
		_sync_trim_frame_field(fields.end, track.end, limits.end_min, limits.end_max)
	else:
		_sync_frames(fields.start)
		_sync_frames(fields.end)


func _sync_trim_frame_field(seconds: SpinBox, value: float, minimum: float, maximum: float) -> void:
	var frames: SpinBox = seconds.get_meta("frames_field")
	frames.min_value = float(Units.to_frames(minimum, MARKER_FPS))
	frames.max_value = maxf(frames.min_value, float(Units.to_frames(maximum, MARKER_FPS)))
	frames.set_value_no_signal(float(Units.to_frames(value, MARKER_FPS)))


# 粒子の設定を名前で探し、独立した設定として現在の帯に複製する。
class EmitterPresetWindow extends Window:
	signal apply_requested(preset: Dictionary)

	var track: Dictionary
	var _entries: Array[Dictionary] = []
	var _examples := ParticlePresets.examples()
	var _source: TabBar
	var _purpose: OptionButton
	var _search: LineEdit

	var _list: ItemList
	var _preview: ParticlePreview
	var _last_preview := {}
	var _apply: Button
	enum FileAction { IMPORT, EXPORT }
	var _files: MenuButton
	var _thumbnails := {}
	var _thumbnail_rows := {}
	var _pending: Array[Dictionary] = []
	var _thumb_running := false
	var _thumb_view: SubViewport
	var _thumb_canvas: ParticlePreview.Canvas
	var _placeholder: Texture2D
	var _status: Label

	func _ready() -> void:
		name = &"ParticlePresetWindow"
		title = "粒子のプリセット"
		min_size = Vector2i(844, 472)
		size = min_size
		transient = true
		exclusive = true
		close_requested.connect(queue_free)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side: String in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 12)
		add_child(margin)
		var layout := VBoxContainer.new()
		margin.add_child(layout)

		_source = TabBar.new()
		_source.name = &"ParticlePresetSource"
		_source.add_tab("保存した設定")
		_source.add_tab("見本")
		_source.tab_changed.connect(_change_source)
		layout.add_child(_source)
		var browser := HBoxContainer.new()
		browser.size_flags_vertical = Control.SIZE_EXPAND_FILL
		layout.add_child(browser)
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 290.0
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		browser.add_child(column)
		_purpose = OptionButton.new()
		_purpose.name = &"ParticlePresetPurpose"
		_purpose.item_selected.connect(func(_item: int): _filter(_search.text))
		column.add_child(_purpose)
		_search = LineEdit.new()
		_search.name = &"ParticlePresetSearch"
		_search.placeholder_text = "名前で検索"
		_search.text_changed.connect(_filter)
		column.add_child(_search)
		_list = ItemList.new()
		_list.name = &"ParticlePresetList"
		_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_list.fixed_icon_size = Vector2i(86, 48)
		_list.tooltip_text = "選ぶと右に下見が出ます。ダブルクリックで適用します。"
		_list.item_selected.connect(func(_index: int): _show_selection())
		_list.item_activated.connect(func(_index: int): _request_apply())
		column.add_child(_list)
		_preview = ParticlePreview.new()
		_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preview.size_flags_stretch_ratio = 1.45
		browser.add_child(_preview)

		_status = Label.new()
		_status.name = &"ParticlePresetStatus"
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layout.add_child(_status)

		var actions := HBoxContainer.new()
		layout.add_child(actions)
		var save := _add_button(actions, &"ParticlePresetSave", "今の設定を保存…", _open_save)
		save.tooltip_text = "名前を付けて自分のプリセット一覧へ追加します。"
		_files = MenuButton.new()
		_files.name = &"ParticlePresetFiles"
		_files.text = "…"
		_files.custom_minimum_size.x = 36.0
		_files.tooltip_text = "ファイルで設定を受け渡す"
		_files.get_popup().add_item("ファイルから読み込む…", FileAction.IMPORT)
		_files.get_popup().add_item("選んだ設定を書き出す…", FileAction.EXPORT)
		_files.get_popup().id_pressed.connect(_file_action)
		actions.add_child(_files)
		actions.add_spacer(false)
		_add_button(actions, &"ParticlePresetClose", "閉じる", queue_free)
		_apply = _add_button(actions, &"ParticlePresetApply", "選んだ設定を適用", _request_apply)
		var normal := _apply.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		if normal != null:
			normal.bg_color = Color("#285872")
			_apply.add_theme_stylebox_override("normal", normal)
		_make_thumbnail_view()
		_set_purposes()
		_reload()

	# 小窓の操作と状態通知を、同じボタンの名前で辿れるようにする。
	func _add_button(parent: HBoxContainer, id: StringName, label: String, action: Callable) -> Button:
		var button := Button.new()
		button.name = id
		button.text = label
		button.pressed.connect(action)
		parent.add_child(button)
		return button

	func feedback(value: String) -> void:
		_status.text = value

	# 保存や読み込みのあとにも、入力中の文字に合わせた一覧を作る。
	func _reload() -> void:
		var library := ParticlePresets.library()
		_entries.assign(library.presets)
		_filter(_search.text)
		feedback("壊れたファイルか同名の設定を %d 件除きました。" % library.ignored if library.ignored > 0 else "")

	# 用途は両方の一覧に使う。以前保存した用途のない設定は未分類に置く。
	func _set_purposes() -> void:
		_purpose.clear()
		var labels := {"": "すべての用途"}
		labels.merge(ParticlePresets.PURPOSES)
		if _source.current_tab == 0:
			labels["other"] = "未分類"
		for id: String in labels:
			_purpose.add_item(labels[id])
			_purpose.set_item_metadata(_purpose.item_count - 1, id)
		_purpose.select(0)

	func _change_source(_tab: int) -> void:
		_search.clear()
		_set_purposes()
		_filter(_search.text)

	func _filter(query: String) -> void:
		var prior := _chosen()
		var purpose: String = _purpose.get_selected_metadata()
		var entries: Array[Dictionary] = _entries if _source.current_tab == 0 else _examples
		_list.clear()
		_pending.clear()
		_thumbnail_rows.clear()
		var selected_index := 0
		for preset: Dictionary in ParticlePresets.search(entries, query):
			if not purpose.is_empty() and purpose != ParticlePresets.purpose_of(preset):
				continue
			var key := [_source.current_tab, preset.name]
			var cached: Texture2D = _thumbnails.get(key, _placeholder)
			_thumbnail_rows[preset.name] = _list.item_count
			_list.add_item(preset.name, cached)
			_list.set_item_metadata(_list.item_count - 1, preset)
			if _thumb_view != null and not _thumbnails.has(key):
				_pending.append({"key": key, "preset": preset})
			if preset == prior:
				selected_index = _list.item_count - 1
		if _list.item_count > 0:
			_list.select(selected_index)
		_show_selection()
		if not _thumb_running and not _pending.is_empty():
			_thumb_running = true
			_draw_thumbnails.call_deferred()

	# 一つの小さなキャンバスを使い回して、一覧に出た項目を一画面ずつ描く。
	func _make_thumbnail_view() -> void:
		if DisplayServer.get_name() == "headless":
			return
		_thumb_view = SubViewport.new()
		_thumb_view.size = Vector2i(160, 90)
		_thumb_view.gui_disable_input = true
		_thumb_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_thumb_view)
		_thumb_canvas = ParticlePreview.Canvas.new()
		_thumb_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_thumb_view.add_child(_thumb_canvas)
		var center := Cuts.STAGE_SIZE * 0.5
		var zoom := 5.8
		var focus := center + Vector2(0, 62)
		_thumb_canvas.set_camera_overview(Transform2D(Vector2.RIGHT * zoom, Vector2.DOWN * zoom, center - focus * zoom))
		var blank := Image.create_empty(160, 90, false, Image.FORMAT_RGB8)
		blank.fill(Color("#161922"))
		_placeholder = ImageTexture.create_from_image(blank)

	# 検索中に行番号が変わっても、同じ出所と名前の行だけに絵を貼る。
	func _draw_thumbnails() -> void:
		while not _pending.is_empty():
			var job: Dictionary = _pending.pop_front()
			if _thumbnails.has(job.key):
				continue
			_thumb_canvas.present(ParticlePreview.preview_shot(job.preset))
			_thumb_canvas.seek(ParticlePreview.thumbnail_time(job.preset))
			_thumb_view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			if is_queued_for_deletion():
				return
			var image := _thumb_view.get_texture().get_image()
			if image == null or image.is_empty():
				continue
			var icon := ImageTexture.create_from_image(image)
			_thumbnails[job.key] = icon
			if job.key[0] == _source.current_tab and _thumbnail_rows.has(job.key[1]):
				_list.set_item_icon(_thumbnail_rows[job.key[1]], icon)
		_thumb_running = false

	func _show_selection() -> void:
		var selected := _chosen()
		_apply.disabled = selected.is_empty()
		_files.get_popup().set_item_disabled(FileAction.EXPORT, selected.is_empty())
		if selected != _last_preview:
			_last_preview = selected
			_preview.select_preset(selected)

	func _chosen() -> Dictionary:
		var selected_items := _list.get_selected_items()
		return {} if selected_items.is_empty() else _list.get_item_metadata(selected_items[0])

	func _request_apply() -> void:
		var preset := _chosen()
		if not preset.is_empty():
			apply_requested.emit(preset)

	# 一つの入力窓で保存元と名前を確定する。見本を選んでいるときだけ候補を出す。
	func _open_save() -> void:
		var dialog := ConfirmationDialog.new()
		dialog.name = &"ParticlePresetNameDialog"
		dialog.title = "設定を名前付きで保存"
		dialog.ok_button_text = "保存"
		dialog.cancel_button_text = "取り消す"
		dialog.dialog_hide_on_ok = false
		dialog.transient = true
		dialog.exclusive = true
		var fields := VBoxContainer.new()
		dialog.add_child(fields)
		var example := _chosen() if _source.current_tab == 1 else {}
		var source := OptionButton.new()
		source.name = &"ParticlePresetSaveSource"
		source.add_item("今の帯の設定")
		if not example.is_empty():
			source.add_item("一覧で選んだ見本　" + String(example.name))
		source.visible = not example.is_empty()
		fields.add_child(source)
		var name_field := LineEdit.new()
		name_field.name = &"ParticlePresetName"
		name_field.placeholder_text = "新しいプリセット名"
		fields.add_child(name_field)
		source.item_selected.connect(_suggest_save_name.bind(name_field, example))
		var problem := Label.new()
		problem.name = &"ParticlePresetNameStatus"
		problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fields.add_child(problem)
		dialog.confirmed.connect(_capture_named.bind(dialog, name_field, source, example, problem))
		dialog.register_text_enter(name_field)
		dialog.canceled.connect(dialog.queue_free)
		add_child(dialog)
		dialog.popup_centered(Vector2i(460, 150))
		name_field.grab_focus()

	# 見本の元の名前を入れ、すぐに変更できるようにしておく。
	func _suggest_save_name(choice: int, field: LineEdit, example: Dictionary) -> void:
		if choice == 1 and field.text.strip_edges().is_empty():
			field.text = String(example.name)
		elif choice == 0 and field.text == String(example.name):
			field.clear()
		field.grab_focus()
		field.select_all()

	func _capture_named(dialog: ConfirmationDialog, field: LineEdit, source: OptionButton,
			example: Dictionary, problem: Label) -> void:
		var preset: Dictionary
		if source.selected == 1:
			preset = example.duplicate(true)
			preset.name = field.text.strip_edges()
		else:
			var result := ParticlePresets.capture(field.text, track)
			if not result.problem.is_empty():
				problem.text = result.problem
				return
			preset = result.preset
		problem.text = _save_preset(preset, "プリセットを保存しました。")
		if problem.text.is_empty():
			dialog.hide()
			dialog.queue_free()

	func _save_preset(preset: Dictionary, success: String) -> String:
		var problem := ParticlePresets.save_new(ParticlePresets.DIRECTORY, preset)
		if not problem.is_empty():
			return problem
		_source.current_tab = 0
		_search.clear()
		_set_purposes()
		_reload()
		for i in _list.item_count:
			if _list.get_item_text(i) == preset.name:
				_list.select(i)
				_list.ensure_current_is_visible()
				_show_selection()
				break
		feedback(success if _status.text.is_empty() else success + " " + _status.text)
		return ""

	func _file_action(id: int) -> void:
		_choose_file(id == FileAction.EXPORT)

	# プリセット一件をファイルとして受け渡し、他の環境の設定も一覧に足す。
	func _choose_file(exporting: bool) -> void:
		var preset := _chosen()
		if exporting and preset.is_empty():
			return
		var chooser := FileDialog.new()
		chooser.name = &"ParticlePresetFile"
		chooser.title = "粒子プリセットを書き出す" if exporting else "粒子プリセットを読み込む"
		chooser.access = FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
		chooser.add_filter("*.json", "粒子プリセット")
		if exporting:
			chooser.current_file = "粒子プリセット.json"
		chooser.canceled.connect(chooser.queue_free)
		chooser.file_selected.connect(func(path: String):
			if exporting:
				var problem := ParticlePresets.write_file(path, preset)
				feedback("プリセットを書き出しました。" if problem.is_empty() else problem)
			else:
				var result := ParticlePresets.read_file(path)
				if result.problem.is_empty():
					var problem := _save_preset(result.preset, "プリセットを読み込みました。")
					if not problem.is_empty():
						feedback(problem)
				else:
					feedback(result.problem)
			chooser.queue_free())
		add_child(chooser)
		chooser.popup_centered_ratio(0.65)


# 適用後は既存の履歴から丸ごと戻せるよう、帯の編集を一回だけ確定する。
func _apply_particle_preset(preset: Dictionary, dialog: EmitterPresetWindow) -> void:
	var track := _current()
	if not is_same(track, dialog.track):
		dialog.feedback("粒子の帯を選び直し、プリセットを開いてください。")
		return
	var result := ParticlePresets.build_track(preset, track)
	if not result.problem.is_empty():
		dialog.feedback(result.problem)
		return
	var before := _edit_view()
	track.clear()
	track.merge(result.track, true)
	_rebuild()
	_changed("粒子のプリセットを適用", before)
	dialog.queue_free()


func _open_particle_presets() -> void:
	_finish_current_gesture()
	pause()
	var dialog := EmitterPresetWindow.new()
	dialog.track = _current()
	dialog.apply_requested.connect(_apply_particle_preset.bind(dialog))
	add_child(dialog)
	dialog.popup_centered()


# 0〜100%は一粒の生まれた瞬間から消えるまで。一覧の選択や下見は作品に保存しない。
class ParticleLifetimeEditor extends VBoxContainer:
	var workbench
	var track: Dictionary
	var _channel := "size"
	var _selected := -1
	var _progress: HSlider
	var _births: OptionButton
	var _keys: OptionButton
	var _key_time: SpinBox
	var _value: SpinBox
	var _color: ColorPickerButton
	var _remove: Button
	var _add: Button
	var _ease
	var _preview
	var _preview_pose: Dictionary
	var _preview_size_factor := 1.0
	var _guard := false

	func _ready() -> void:
		name = &"ParticleLifetimeEditor"
		var birth_row := HBoxContainer.new()
		add_child(birth_row)
		workbench._button(birth_row, "このコマの粒", _refresh_births).name = &"ParticleLifetimeRefreshBirths"
		_births = OptionButton.new()
		_births.name = &"ParticleLifetimeBirth"
		_births.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_births.item_selected.connect(_select_birth)
		birth_row.add_child(_births)
		_progress = HSlider.new()
		_progress.name = &"ParticleLifetimeAge"
		_progress.max_value = 100.0
		_progress.step = 0.1
		_progress.tooltip_text = "粒の下見。0%は生まれた瞬間、100%は消える直前です。"
		add_child(_progress)
		_preview = ParticleLifetimePreview.new()
		add_child(_preview)
		_progress.value_changed.connect(_refresh_preview)
		var aspect: SpinBox = workbench._number_input(track.emitter.get("aspect", 1.0),
			Cuts.PARTICLE_ASPECT_MIN, 1.0, _set_aspect, 0.01)
		aspect.name = &"ParticleLifetimeAspect"
		aspect.tooltip_text = "粒の高さ÷幅。1では円、1より小さくすると細長くなり、回転が見えます。"
		_add_row("縦横比", aspect)
		var channel := OptionButton.new()
		channel.name = &"ParticleLifetimeChannel"
		_add_row("曲線", channel)
		for id: String in Cuts.PARTICLE_LIFETIME_CHANNELS:
			channel.add_item(Cuts.PARTICLE_LIFETIME_CHANNELS[id][0])
			channel.set_item_metadata(channel.item_count - 1, id)
		channel.item_selected.connect(func(i: int):
			_channel = channel.get_item_metadata(i)
			_selected = -1
			_sync_lane())
		var key_row := HBoxContainer.new()
		add_child(key_row)
		_keys = OptionButton.new()
		_keys.name = &"ParticleLifetimeKeys"
		_keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_keys.item_selected.connect(_pick_key)
		key_row.add_child(_keys)
		_add = workbench._button(key_row, "キーを足す", _add_key)
		_add.name = &"ParticleLifetimeAdd"
		_remove = workbench._button(key_row, "削除", _remove_key)
		_remove.name = &"ParticleLifetimeRemove"
		_key_time = workbench._number_input(0.0, 0.0, 100.0, _move_key, 0.1)
		_key_time.name = &"ParticleLifetimeKeyTime"
		_key_time.suffix = "%"
		_add_row("キーの時刻", _key_time)
		var value_row := HBoxContainer.new()
		add_child(value_row)
		var title := Label.new()
		title.text = "キーの値"
		value_row.add_child(title)
		_value = workbench._number_input(0.0, 0.0, 400.0, _set_number, 0.1)
		_value.name = &"ParticleLifetimeNumberValue"
		_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value_row.add_child(_value)
		_color = ColorPickerButton.new()
		_color.name = &"ParticleLifetimeColorValue"
		_color.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_color.color_changed.connect(_set_color)
		value_row.add_child(_color)
		_ease = Ease.new()
		_ease.name = &"ParticleLifetimeEase"
		_ease.hide()
		add_child(_ease)
		_ease.edit_started.connect(workbench._begin_edit_group)
		_ease.edit_finished.connect(workbench._finish_edit_group)
		_ease.changed.connect(_set_ease)
		_refresh_births()
		_sync_lane()

	# 長い説明は欄に置かず、名前と設定が同じ行に収まるようにする。
	func _add_row(caption: String, field: Control) -> void:
		var row := HBoxContainer.new()
		add_child(row)
		var label := Label.new()
		label.text = caption
		row.add_child(label)
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(field)

	# 帯自体のキーとは分けて、粒の経過割合だけを並べる。
	func _lane() -> Array:
		return track.emitter.get("lifetime_curves", {}).get(_channel, [])

	func _sync_lane() -> void:
		_guard = true
		var spec: Array = Cuts.PARTICLE_LIFETIME_CHANNELS[_channel]
		var keys := _lane()
		_keys.clear()
		for key: Array in keys:
			_keys.add_item("%.1f%%" % (float(key[0]) * 100.0))
		if keys.is_empty():
			_keys.add_item("キーなし")
		_keys.disabled = keys.is_empty()
		_selected = clampi(_selected, 0, keys.size() - 1) if not keys.is_empty() else -1
		_keys.select(maxi(_selected, 0))
		_remove.disabled = _selected < 0
		_key_time.editable = _selected >= 0
		_value.editable = _selected >= 0
		_color.disabled = _selected < 0
		_color.visible = _channel == "color"
		_value.visible = not _color.visible
		_value.min_value = spec[1]
		_value.max_value = spec[2]
		_value.suffix = spec[4]
		var key: Array = keys[_selected] if _selected >= 0 else [0.0, spec[3]]
		_key_time.set_value_no_signal(float(key[0]) * 100.0)
		if _color.visible:
			_color.color = Color(key[1])
		else:
			_value.set_value_no_signal(float(key[1]))
		_ease.visible = _selected >= 0 and _selected + 1 < keys.size()
		if _ease.visible:
			_ease.set_segment(key[2] if key.size() >= 3 else "linear", key[3] if key.size() >= 4 else null)
		_add.disabled = keys.size() >= Cuts.PARTICLE_LIFETIME_MAX_KEYS
		_guard = false
		_refresh_preview()

	func _pick_key(index: int) -> void:
		_selected = index
		_progress.value = float(_lane()[index][0]) * 100.0
		_sync_lane()

	func _add_key() -> void:
		var at := _progress.value * 0.01
		var keys := _lane()
		if keys.size() >= Cuts.PARTICLE_LIFETIME_MAX_KEYS:
			return
		for index in keys.size():
			if is_equal_approx(float(keys[index][0]), at):
				_pick_key(index)
				return
		var look := Cuts.particle_lifetime_look(track.emitter, at)
		var defaults := {"size": look.x * 100.0, "color": "#" + Cuts.particle_lifetime_tint(track.emitter, at).to_html(),
			"opacity": look.y * 100.0, "rotation": look.z}
		var key := [at, defaults[_channel], "linear"]
		keys.append(key)
		keys.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		var curves: Dictionary = track.emitter.get("lifetime_curves", {})
		curves[_channel] = keys
		track.emitter.lifetime_curves = curves
		_selected = keys.find(key)
		_commit()
		_sync_lane()

	func _remove_key() -> void:
		var keys := _lane()
		keys.remove_at(_selected)
		if keys.is_empty():
			track.emitter.lifetime_curves.erase(_channel)
			if track.emitter.lifetime_curves.is_empty():
				track.emitter.erase("lifetime_curves")
		_commit()
		_sync_lane()

	func _move_key(value: float) -> void:
		if _guard or _selected < 0:
			return
		var keys := _lane()
		var key: Array = keys[_selected]
		var at := value * 0.01
		for other: Array in keys:
			if not is_same(key, other) and is_equal_approx(float(other[0]), at):
				_key_time.set_value_no_signal(float(key[0]) * 100.0)
				return
		key[0] = at
		keys.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		_selected = keys.find(key)
		_progress.value = value
		_commit()
		_sync_lane()

	func _set_number(value: float) -> void:
		if not _guard and _selected >= 0:
			_lane()[_selected][1] = value
			_commit()

	func _set_color(value: Color) -> void:
		if not _guard and _selected >= 0:
			_lane()[_selected][1] = "#" + value.to_html()
			_commit()

	func _set_aspect(value: float) -> void:
		if value == 1.0:
			track.emitter.erase("aspect")
		else:
			track.emitter.aspect = value
		_commit()

	func _set_ease(kind: String, handles: Array) -> void:
		if _guard or _selected < 0:
			return
		var key: Array = _lane()[_selected]
		key.resize(4 if kind == "curve" else 3)
		key[2] = kind
		if kind == "curve":
			key[3] = handles.duplicate()
		_commit()

	func _commit() -> void:
		workbench._changed("粒の寿命の曲線を変更")
		_refresh_preview()

	# メニューから今のコマに実在する粒を選び、その粒の経過割合を下見に写す。
	func _refresh_births() -> void:
		_births.clear()
		_preview_size_factor = 1.0
		_preview_pose = Cuts.CHANNELS.particle.duplicate()
		_preview_pose.merge(track.get("properties", {}), true)
		if _preview_pose.color is String:
			_preview_pose.color = Color(_preview_pose.color)
		for frame: Dictionary in Cuts.sample(workbench.shot, workbench.time).particles:
			if frame.id != track.id:
				continue
			_preview_pose = frame.pose
			var ages: Array[float] = []
			var sizes: Array[float] = []
			Cuts.particle_points(frame, null, ages, sizes)
			for i in ages.size():
				var age := ages[i]
				_births.add_item("粒 %d　%.1f%%" % [_births.item_count + 1, age * 100.0])
				_births.set_item_metadata(_births.item_count - 1, [age * 100.0, sizes[i]])
			break
		_births.disabled = _births.item_count == 0
		if _births.disabled:
			_births.add_item("表示中の粒なし")
		_births.select(-1 if not _births.disabled else 0)
		if not _births.disabled:
			_births.text = "粒を選ぶ…"
		_refresh_preview()

	# 同じコマに生まれた粒でも、選んだ粒の大きさで確認する。
	func _select_birth(index: int) -> void:
		var data: Array = _births.get_item_metadata(index)
		_preview_size_factor = float(data[1])
		_progress.set_value_no_signal(float(data[0]))
		_refresh_preview()

	func _refresh_preview(_value_ignored := 0.0) -> void:
		var at := _progress.value * 0.01
		var look := Cuts.particle_lifetime_look(track.emitter, at)
		look.x *= _preview_size_factor
		var tint: Color = _preview_pose.color * Cuts.particle_lifetime_tint(track.emitter, at)
		tint.a *= look.y * clampf(float(_preview_pose.opacity), 0.0, 1.0)
		_preview.show_particle(look, tint, float(_preview_pose.size), _progress.value, track.emitter,
			workbench._canvas._sprite_bank)
		if _ease.visible:
			var keys := _lane()
			var earlier := float(keys[_selected][0])
			var later := float(keys[_selected + 1][0])
			_ease.set_progress((at - earlier) / (later - earlier))


# 本番と同じ色と形を、舞台のカメラから独立した小さな枠で確認する。
class ParticleLifetimePreview extends Control:
	var _look := Vector4.ZERO
	var _tint := Color.TRANSPARENT
	var _diameter := 0.0
	var _age := 0.0
	var _texture: GradientTexture2D
	var _emitter := {}
	var _sprite := {}
	var _art := {}

	func _ready() -> void:
		custom_minimum_size.y = 116
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_texture = Canvas._make_particle_texture()

	func show_particle(look: Vector4, tint: Color, diameter: float, age: float, emitter: Dictionary,
			bank: Canvas.ParticleSpriteBank) -> void:
		var raw: Dictionary = emitter.get("sprite", {})
		if not is_same(_sprite, raw):
			_sprite = raw
			_art = {}
			if not raw.is_empty() and Cuts.ParticleSprites.validate(raw).is_empty():
				_art = bank.fetch(raw, Cuts.ParticleSprites.image_key(raw))
		_emitter = emitter
		_look = look
		_tint = tint
		_diameter = clampf(diameter * 0.25, 6.0, 27.0) * look.x
		_age = age
		queue_redraw()

	func _draw() -> void:
		var bounds := Rect2(Vector2.ZERO, size)
		draw_rect(bounds, Color("#253443"))
		if _diameter > 0.0 and _tint.a > 0.0:
			var dimensions := Vector2(1.0, _look.w) * _diameter
			if _sprite.is_empty():
				Canvas.paint_lifetime_particle(self, _texture, size * 0.5, dimensions, _look.z, _tint, bounds)
			elif not _art.is_empty() and not _art.textures.is_empty():
				Canvas.paint_sprite_particle(self, _art, _emitter, _age * 0.01, size * 0.5,
					dimensions, _look.z, _tint, bounds)
		draw_string(get_theme_default_font(), Vector2(8, 18), "粒の下見 %.1f%%" % _age, 0, -1, 14, Color.WHITE)



# 素材と時間を閉じても、一粒の曲線をすぐに開ける。
func _particle_lifetime_controls(track: Dictionary) -> void:
	var toggle := _button(_fields, ("▾" if _lifetime_open else "▸") + " 粒の寿命の曲線", func():
		_lifetime_open = not _lifetime_open
		_rebuild())
	toggle.name = &"ParticleLifetimeOpen"
	toggle.tooltip_text = "帯のキーとは別に、一粒の寿命に沿う大きさ・色・不透明度・回転を編集します。"
	if _lifetime_open:
		var editor := ParticleLifetimeEditor.new()
		editor.workbench = self
		editor.track = track
		_fields.add_child(editor)


# 粒の発生や飛び方は、時刻ごとの色や発生位置とは別の欄に置く。
func _particle_settings(emitter: Dictionary, follows := false) -> void:
	_button(_fields, "粒子のプリセット…", _open_particle_presets).name = &"ParticlePresets"
	_emission_settings(emitter)
	_particle_sprite_settings(emitter)
	var grid := GridContainer.new()
	grid.columns = 2
	_fields.add_child(grid)
	for id: String in Cuts.EMITTER_FIELDS:
		if follows and id == "rate":
			continue
		var spec: Array = Cuts.EMITTER_FIELDS[id]
		var label := Label.new()
		label.text = spec[0]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = "ParticleEmitter_" + id
		field.min_value = spec[1]
		field.max_value = spec[2]
		field.step = spec[3]
		field.value = emitter.get(id, Cuts.EMITTER_DEFAULT[id])
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.value_changed.connect(_set_emitter.bind(emitter, id))
		_watch_spin_edit(field)
		grid.add_child(field)
	_particle_variation_settings(emitter)
	if not follows:
		var bursts := preload("cutscene_particle_burst_editor.gd").new()
		_fields.add_child(bursts)
		bursts.build(emitter, maxi(0, roundi((time - Cuts.key_origin(_current())) * Cuts.Bursts.FPS)))
		bursts.edited.connect(_changed.bind("粒子の一斉発生を変更"))
	var collision_fields := VBoxContainer.new()
	_fields.add_child(collision_fields)
	_particle_collision.build(collision_fields, emitter)
	for field: SpinBox in collision_fields.find_children("*", "SpinBox", true, false):
		_watch_spin_edit(field)


# 基準値の増減率を二つ並べ、入力中も下限と上限が逆転しないようにする。
func _particle_variation_settings(emitter: Dictionary) -> void:
	var heading := _label("粒ごとのばらつき（基準からの増減％）")
	heading.tooltip_text = "0％は基準と同じです。寿命は最低0.1秒です。初期サイズは帯の大きさと寿命の曲線に掛けます。"
	var grid := GridContainer.new()
	grid.columns = 3
	_fields.add_child(grid)
	for title in ["", "最小", "最大"]:
		var label := Label.new()
		label.text = title
		grid.add_child(label)
	for id: String in Cuts.PARTICLE_VARIATION_FIELDS:
		var label := Label.new()
		label.text = Cuts.PARTICLE_VARIATION_FIELDS[id]
		grid.add_child(label)
		var bounds := Cuts.particle_variation_range(emitter, id)
		var lower := _particle_variation_field(grid, "ParticleVariation_%s_min" % id, bounds.x)
		var upper := _particle_variation_field(grid, "ParticleVariation_%s_max" % id, bounds.y)
		lower.value_changed.connect(_set_particle_variation.bind(emitter, id, false, upper))
		upper.value_changed.connect(_set_particle_variation.bind(emitter, id, true, lower))


func _particle_variation_field(grid: GridContainer, id: String, value: float) -> SpinBox:
	var field := SpinBox.new()
	field.name = id
	field.min_value = -Cuts.PARTICLE_VARIATION_LIMIT
	field.max_value = Cuts.PARTICLE_VARIATION_LIMIT
	field.step = 1.0
	field.value = value
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_watch_spin_edit(field)
	grid.add_child(field)
	return field


func _set_particle_variation(value: float, emitter: Dictionary, id: String, setting_maximum: bool, other: SpinBox) -> void:
	var lo := minf(value, other.value) if setting_maximum else value
	var hi := value if setting_maximum else maxf(value, other.value)
	other.set_value_no_signal(lo if setting_maximum else hi)
	var ranges: Dictionary = emitter.get("variation", {})
	if lo == 0.0 and hi == 0.0:
		ranges.erase(id)
	else:
		ranges[id] = [lo, hi]
	if ranges.is_empty():
		emitter.erase("variation")
	else:
		emitter.variation = ranges
	_changed("粒ごとのばらつきを変更")


# 発生元の形を編集する。点を選ぶと従来の発生元に戻る。
func _emission_settings(emitter: Dictionary) -> void:
	var shape: Dictionary = emitter.get("emission", {})
	var pick := _pick("粒が出る範囲", Cuts.Emission.KINDS, shape.get("kind", "point"),
		_pick_emission_shape.bind(emitter))
	pick.name = &"StoryEmissionShape"
	if shape.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 2
	_fields.add_child(grid)
	var dimensions := {"width": "幅（px）", "height": "高さ（px）", "rotation": "角度（°）"}
	if shape.kind == "line":
		dimensions.erase("height")
	for field: String in dimensions:
		var angle := field == "rotation"
		var value := _particle_sprite_number(grid, dimensions[field], shape[field],
			-Cuts.Emission.ANGLE_LIMIT if angle else Cuts.Emission.MIN_SIDE,
			Cuts.Emission.ANGLE_LIMIT if angle else Cuts.Emission.MAX_SIDE, 0.1,
			_set_emission_value.bind(shape, field))
		value.name = "StoryEmission" + field.capitalize()
		_emission_inputs[field] = value
	if shape.kind != "line":
		_pick("出す場所", {"area": "面の中", "edge": "輪郭だけ"}, "area" if shape.fill else "edge", func(id: String):
			shape.fill = id == "area"
			_changed("粒が出る場所を変更")).name = &"StoryEmissionFill"
	var guide := CheckButton.new()
	guide.name = &"StoryEmissionShowGuide"
	guide.text = "下見に発生範囲を表示"
	guide.tooltip_text = ("骨の位置を基準に、幅・高さ・角度の目印をドラッグできます。" if _current().has("bone_emitter")
		else "中心と幅・高さ・角度の目印をドラッグできます。位置にキーがあると今の時刻を直します。")
	guide.button_pressed = _show_emission_guide
	guide.toggled.connect(func(enabled: bool):
		_show_emission_guide = enabled
		_sync_preview_bounds())
	_fields.add_child(guide)


func _pick_emission_shape(kind: String, emitter: Dictionary) -> void:
	var before := _edit_view()
	if kind == "point":
		emitter.erase("emission")
	else:
		var shape: Dictionary = emitter.get("emission", Cuts.Emission.settings(kind))
		shape.kind = kind
		emitter.emission = shape
	_rebuild()
	_changed("粒が出る範囲を変更", before)


func _set_emission_value(value: float, shape: Dictionary, field: String) -> void:
	shape[field] = value
	_changed("発生範囲の寸法を変更")


func _set_emission_from_guide(field: String, point: Vector2, origin: Vector2) -> void:
	var track := _current()
	var shape: Dictionary = track.emitter.emission
	if field == "center":
		if track.has("bone_emitter"):
			return
		_set_emission_center(track, point)
		_changed("粒の発生中心を移動")
		return
	var change := point - origin
	var axes := change.rotated(deg_to_rad(-float(shape.rotation)))
	var value := 0.0
	match field:
		"width":
			value = clampf(axes.x * 2.0, Cuts.Emission.MIN_SIDE, Cuts.Emission.MAX_SIDE)
		"height":
			value = clampf(axes.y * 2.0, Cuts.Emission.MIN_SIDE, Cuts.Emission.MAX_SIDE)
		"rotation":
			if change.length_squared() < 1.0:
				return
			value = wrapf(rad_to_deg(change.angle()) + 90.0, -180.0, 180.0)
	shape[field] = snappedf(value, 0.1)
	var input: SpinBox = _emission_inputs.get(field)
	if input != null:
		input.set_value_no_signal(shape[field])
	_changed("発生範囲の寸法を変更")


# 既存の位置キーを持つ帯は、選んだ時刻の値だけを変える。
func _set_emission_center(track: Dictionary, point: Vector2) -> void:
	var base: Dictionary = track.get("properties", {})
	var key_map: Dictionary = track.get("keys", {})
	var at := _key_time(track)
	for axis in 2:
		var field := "x" if axis == 0 else "y"
		var value := snappedf(point[axis], 0.1)
		var keys: Array = key_map.get(field, [])
		if keys.is_empty():
			base[field] = value
			continue
		var replaced := false
		for key: Array in keys:
			if is_equal_approx(float(key[0]), at):
				key[1] = value
				replaced = true
				break
		if not replaced:
			keys.append([at, value, "linear"])
			keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	track.properties = base


# 下見のガイドはハンドルに触れたときだけ入力を受け取り、通常の舞台操作に重ねられる。
class EmissionGuide extends Control:
	const INK := Color("#f0be70")
	const GUIDE_FILL := Color(0.94, 0.75, 0.44, 0.09)
	const GRIP_SIZE := 11.0
	var workbench
	var _shape := {}
	var _origin := Vector2.ZERO
	var _world := Transform2D.IDENTITY
	var _outline := PackedVector2Array()
	var _handles := {}
	var _move_center := true
	var _drag := ""
	var _pickup := Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		hide()

	func position_guide(shape: Dictionary, origin: Vector2, world: Transform2D, move_center := true) -> void:
		_shape = shape
		_move_center = move_center
		_origin = origin
		_world = world
		var form := Cuts.Emission.basis(shape)
		form.origin = origin
		var view := world * form
		_outline.clear()
		_handles = {"center": world * origin, "width": view * Vector2.RIGHT}
		var rotation_handle := Vector2(0.0, -32.0)
		match shape.kind:
			"line":
				_outline = PackedVector2Array([view * Vector2.LEFT, view * Vector2.RIGHT])
			"ellipse":
				for index in 65:
					_outline.append(view * Vector2.from_angle(TAU * index / 64.0))
			"rectangle":
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
					_outline.append(view * corner)
		if shape.kind != "line":
			_handles["height"] = view * Vector2.DOWN
			rotation_handle.y -= float(shape.height) * 0.5
		_handles["rotation"] = world * (origin + rotation_handle.rotated(deg_to_rad(float(shape.rotation))))
		show()
		queue_redraw()

	func _draw() -> void:
		if _outline.is_empty():
			return
		if _shape.kind != "line" and _shape.fill:
			draw_colored_polygon(_outline.slice(0, _outline.size() - 1), GUIDE_FILL)
		draw_polyline(_outline, INK, 1.5, true)
		draw_dashed_line(_handles.center, _handles.rotation, INK, 1.0, 5.0)
		draw_circle(_handles.center, 4.5, INK)
		draw_circle(_handles.rotation, 5.0, INK, false, 1.7, true)
		for field: String in ["width", "height"]:
			if _handles.has(field):
				var point: Vector2 = _handles[field]
				draw_rect(Rect2(point - Vector2(4, 4), Vector2(8, 8)), INK)

	func _handle_at(point: Vector2) -> String:
		var nearest := GRIP_SIZE * GRIP_SIZE
		var field := ""
		for id: String in _handles:
			if id == "center" and not _move_center:
				continue
			var distance: float = point.distance_squared_to(_handles[id])
			if distance < nearest:
				nearest = distance
				field = id
		return field

	func _has_point(point: Vector2) -> bool:
		return not _drag.is_empty() or not _handle_at(point).is_empty()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var field := _handle_at(event.position)
				if field.is_empty():
					return
				workbench.pause()
				workbench._pointer_edit_input(event, self)
				_drag = field
				_pickup = event.position - Vector2(_handles[field])
			elif not _drag.is_empty():
				finish_drag()
				workbench._pointer_edit_input(event, self)
			else:
				return
			accept_event()
		elif event is InputEventMouseMotion:
			if _drag.is_empty():
				mouse_default_cursor_shape = Control.CURSOR_MOVE
				return
			var point: Vector2 = _world.affine_inverse() * (event.position - _pickup)
			workbench._set_emission_from_guide(_drag, point, _origin)
			accept_event()

	func finish_drag() -> void:
		_drag = ""


# 粒の画像は読み込んだときに作品へ取り込み、元のファイルを外しても使える。
func _particle_sprite_settings(emitter: Dictionary, repair_path: Array = []) -> void:
	_label("粒の絵")
	var status := Label.new()
	status.name = &"StoryParticleImageStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(_fields, "PNG一枚を選ぶ…",
		_choose_particle_png.bind(emitter, status, false, Vector3i.ZERO, repair_path)).name = &"StoryParticleImage"
	var sequence := _button(_fields, "連番PNGを選ぶ…",
		_choose_particle_png.bind(emitter, status, true, Vector3i.ZERO, repair_path))
	sequence.name = &"StoryParticleSequence"
	sequence.tooltip_text = "連番はファイル名の数字順に取り込みます。"
	_button(_fields, "格子シートを選ぶ…", _particle_sheet_setup.bind(emitter, status, repair_path)).name = &"StoryParticleSheet"
	_fields.add_child(status)
	var sprite: Dictionary = emitter.get("sprite", {})
	status.text = "丸い粒" if sprite.is_empty() else "取り込んだ絵　%dコマ" % int(sprite.frames)
	if sprite.is_empty() or not repair_path.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = 2
	_fields.add_child(grid)
	if sprite.frames > 1:
		var fps := _particle_sprite_number(grid, "1秒のコマ数", sprite.fps, 1.0, Cuts.ParticleSprites.MAX_FPS,
			0.01, _set_particle_sprite_fps.bind(sprite))
		fps.name = &"StoryParticleFps"
	for axis in 2:
		var field := _particle_sprite_number(grid, "支点の横（%）" if axis == 0 else "支点の縦（%）",
			float(sprite.pivot[axis]) * 100.0, 0.0, 100.0, 0.1, _set_particle_sprite_pivot.bind(sprite, axis))
		field.name = &"StoryParticlePivotX" if axis == 0 else &"StoryParticlePivotY"
	var tint := CheckButton.new()
	tint.name = &"StoryParticleTint"
	tint.text = "粒子の色を絵に掛ける"
	tint.button_pressed = emitter.get("sprite_tint", false)
	tint.toggled.connect(func(enabled: bool):
		if enabled:
			emitter.sprite_tint = true
		else:
			emitter.erase("sprite_tint")
		_changed("粒の絵に掛ける色を変更"))
	_fields.add_child(tint)
	_button(_fields, "丸い粒に戻す", func():
		var before := _edit_view()
		emitter.erase("sprite")
		emitter.erase("sprite_tint")
		_rebuild()
		_changed("丸い粒に戻す", before)).name = &"StoryParticleRemoveImage"


func _particle_sprite_number(table: GridContainer, title: String, value: float, minimum: float,
		maximum: float, step: float, callback: Callable) -> SpinBox:
	var label := Label.new()
	label.text = title
	table.add_child(label)
	var input := _number_input(value, minimum, maximum, callback, step)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(input)
	return input


func _set_particle_sprite_fps(value: float, sprite: Dictionary) -> void:
	sprite.fps = value
	_changed("粒の絵の速さを変更")


func _set_particle_sprite_pivot(value: float, sprite: Dictionary, axis: int) -> void:
	sprite.pivot[axis] = value * 0.01
	_changed("粒の絵の支点を変更")


func _particle_sheet_setup(emitter: Dictionary, status: Label, repair_path: Array) -> void:
	var panel := ConfirmationDialog.new()
	panel.name = &"StoryParticleSheetSettings"
	panel.title = "格子シートのコマ"
	panel.ok_button_text = "PNGシートを開く…"
	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	var columns := _particle_sprite_number(grid, "列数", 2, 1, Cuts.ParticleSprites.MAX_FRAMES, 1, func(_value: float): pass)
	var rows := _particle_sprite_number(grid, "行数", 1, 1, Cuts.ParticleSprites.MAX_FRAMES, 1, func(_value: float): pass)
	var count := _particle_sprite_number(grid, "使うコマ数（0で全て）", 0, 0, Cuts.ParticleSprites.MAX_FRAMES, 1,
		func(_value: float): pass)
	columns.name = &"StoryParticleSheetColumns"
	rows.name = &"StoryParticleSheetRows"
	count.name = &"StoryParticleSheetFrames"
	panel.confirmed.connect(func():
		_choose_particle_png(emitter, status, false, Vector3i(int(columns.value), int(rows.value), int(count.value)), repair_path)
		panel.queue_free())
	panel.canceled.connect(panel.queue_free)
	add_child(panel)
	panel.popup_centered(Vector2i(410, 180))


func _choose_particle_png(emitter: Dictionary, status: Label, sequence: bool, sheet: Vector3i, repair_path: Array) -> void:
	if not is_instance_valid(status) or status.is_queued_for_deletion():
		return
	var target := _particle_image_target(repair_path)
	if not is_same(target.get("emitter"), emitter):
		return
	var opened := {"shot": shot, "track": target, "sprite": emitter.get("sprite", {}).duplicate(true)}
	var chooser := FileDialog.new()
	chooser.name = &"StoryParticleImageFile"
	chooser.title = "粒の絵にするPNG"
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILES if sequence else FileDialog.FILE_MODE_OPEN_FILE
	chooser.filters = PackedStringArray(["*.png ; 透過PNG"])
	chooser.files_selected.connect(func(paths: PackedStringArray):
		chooser.queue_free()
		_import_particle_png(paths, emitter, status, true, sheet, repair_path, opened))
	chooser.file_selected.connect(func(path: String):
		chooser.queue_free()
		_import_particle_png(PackedStringArray([path]), emitter, status, false, sheet, repair_path, opened))
	chooser.canceled.connect(chooser.queue_free)
	add_child(chooser)
	chooser.popup_centered_ratio(0.65)


# 検査で選んだ埋め込み帯を使う。通常の選択では現在の帯だけを使う。
func _particle_image_target(repair_path: Array) -> Dictionary:
	if repair_path.is_empty():
		var current := _current()
		return current if current.get("kind") == Cuts.PARTICLE and not current.get("locked", false) else {}
	if _repair_track_path != repair_path or _current().get("id") != repair_path[0] \
			or not Composition.locked_track_at_path(shot, repair_path).is_empty():
		return {}
	var target := Composition.track_at_path(shot, repair_path)
	return target if target.get("kind") == Cuts.PARTICLE else {}


func _import_particle_png(paths: PackedStringArray, emitter: Dictionary, status: Label,
		sequence: bool, sheet: Vector3i, repair_path: Array, opened: Dictionary) -> void:
	if paths.is_empty() or not is_instance_valid(status) or status.is_queued_for_deletion() \
			or not is_same(shot, opened.shot):
		return
	var target := _particle_image_target(repair_path)
	if not is_same(target, opened.track) or not is_same(target.get("emitter"), emitter) \
			or emitter.get("sprite", {}) != opened.sprite:
		return
	if paths.size() > Cuts.ParticleSprites.MAX_FRAMES:
		status.text = "連番は%dコマまで取り込めます。" % Cuts.ParticleSprites.MAX_FRAMES
		return
	var ordered := Array(paths)
	ordered.sort_custom(func(a: String, b: String) -> bool:
		var order := a.get_file().naturalnocasecmp_to(b.get_file())
		return a < b if order == 0 else order < 0)
	var bytes: Array[PackedByteArray] = []
	for file: String in ordered:
		var loaded := Cuts.ParticleSprites.read_png_file(file)
		if not loaded.problem.is_empty():
			status.text = "%s　%s" % [file.get_file(), loaded.problem]
			return
		bytes.append(loaded.bytes)
	var original: Dictionary = emitter.get("sprite", {})
	var pivot: Array = original.get("pivot", [0.5, 0.5])
	var anchor := Vector2(float(pivot[0]), float(pivot[1]))
	var fps := float(original.get("fps", 12.0)) if original.get("frames", 1) > 1 else 12.0
	var result: Dictionary
	if sequence:
		result = Cuts.ParticleSprites.pack_sequence(bytes, fps, anchor)
	elif sheet != Vector3i.ZERO:
		var count := sheet.z if sheet.z > 0 else sheet.x * sheet.y
		result = Cuts.ParticleSprites.pack_sheet(bytes[0], sheet.x, sheet.y, count, fps, anchor)
	else:
		result = Cuts.ParticleSprites.pack_png(bytes[0], anchor)
	if not result.problem.is_empty():
		status.text = result.problem
		return
	var before := _edit_view()
	emitter.sprite = result.sprite
	_rebuild()
	_changed("粒の絵を取り込む", before)


# 速さや向きが変わったら、今の再生位置の粒をすぐに作り直す。
func _set_emitter(value: float, emitter: Dictionary, id: String) -> void:
	emitter[id] = value
	_changed("粒子の設定を変更")


# 立ち絵の枠はカメラや立ち絵と別に、演出画面の座標で指定する。
func _portrait_frame_settings(track: Dictionary) -> void:
	var frame: Dictionary = track.get("frame", Cuts.PORTRAIT_FRAME_DEFAULT.duplicate())
	var grid := _stage_rect_inputs(frame, "PortraitFrame")
	grid.visible = frame.mode != "none"
	var mode := _pick("立ち絵の枠", Cuts.PORTRAIT_FRAME_MODES, frame.mode, func(id: String):
		frame.mode = id
		track.frame = frame
		grid.visible = id != "none"
		_changed("立ち絵の枠を変更"))
	mode.name = "PortraitFrameMode"
	mode.tooltip_text = "「上にはみ出す」は、左右と下を枠で切り、上辺を立ち絵で覆います。"
	_fields.add_child(grid)


# 範囲を残したまま、この効果だけを切り替えられる。
func _grayscale_settings(track: Dictionary) -> void:
	var enabled := CheckButton.new()
	enabled.name = "GrayscaleEnabled"
	enabled.text = "白黒にする"
	enabled.button_pressed = track.get("enabled", true)
	enabled.toggled.connect(func(value: bool):
		track.enabled = value
		_changed("白黒の有効状態を変更"))
	_fields.add_child(enabled)
	_fields.add_child(_stage_rect_inputs(track.region, "Grayscale"))


# 範囲は画面に固定し、効果の値だけを通常のキーで動かせるようにする。
func _region_effect_settings(track: Dictionary) -> void:
	var config: Dictionary = REGION_EFFECTS[track.kind]
	var prefix: String = config.prefix
	var enabled := CheckButton.new()
	enabled.name = prefix + "Enabled"
	enabled.text = config.enabled_label
	enabled.button_pressed = track.get("enabled", true)
	enabled.toggled.connect(func(active: bool):
		track.enabled = active
		_changed("画面効果の有効状態を変更"))
	_fields.add_child(enabled)
	var grid := _stage_rect_inputs(track.region, prefix)
	_fields.add_child(grid)
	for key: String in ["x", "y", "width", "height"]:
		_region_inputs[key] = grid.get_node(prefix + key.capitalize())
	var outline := CheckButton.new()
	outline.name = prefix + "ShowBounds"
	outline.text = "下見で範囲を動かす"
	outline.button_pressed = _region_show_bounds.get(track.kind, true)
	outline.toggled.connect(func(active: bool):
		_region_show_bounds[track.kind] = active
		_sync_preview_bounds())
	_fields.add_child(outline)
	var guide := _label(config.guide)
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_region_notice = _label("")
	_region_notice.name = prefix + "Status"
	_region_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_region_jump = _button(_fields, "帯の先頭へ", func(): seek(float(track.start)))
	_region_jump.name = prefix + "Jump"


# 帯が有効な時刻にだけ、手で動かせる範囲を表示する。
func _sync_region_effect_guide(track: Dictionary) -> void:
	var active := bool(track.get("enabled", true))
	var on_track := time >= float(track.start) and (time < float(track.end) or time == float(shot.duration) and time == float(track.end))
	var caption: String = Cuts.KINDS[track.kind]
	if _region_notice != null:
		_region_notice.text = "今の再生位置は、%sの帯の外です。" % caption
		_region_notice.visible = active and not on_track
		_region_jump.visible = _region_notice.visible
	if active and on_track and _settings_open and _region_show_bounds.get(track.kind, true) and not _playing:
		var area: Dictionary = track.region
		var box := Rect2(area.x, area.y, area.width, area.height)
		_mask_overlay.present(box, _canvas._stage_view(), "rectangle", caption, _drag_region_effect)
	else:
		_mask_overlay.hide()


func _drag_region_effect(original: Rect2, delta: Vector2, mode: String) -> void:
	var track := _current()
	var edited_values: Dictionary
	if mode == "size":
		edited_values = {"width": original.size.x + delta.x, "height": original.size.y + delta.y}
	else:
		edited_values = {"x": original.position.x + delta.x, "y": original.position.y + delta.y}
	for key: String in edited_values:
		var bounds: Vector2 = Cuts.STAGE_RECT_LIMITS[key]
		var value := clampf(roundf(float(edited_values[key])), bounds.x, bounds.y)
		track.region[key] = value
		_region_inputs[key].set_value_no_signal(value)
	_changed("画面効果の範囲を変更")


# 立ち絵の枠と画面効果で、位置と大きさの入力をそろえる。
func _stage_rect_inputs(region: Dictionary, prefix: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	var fields := {"x": ["横位置", "X"], "y": ["縦位置", "Y"], "width": ["幅", "Width"], "height": ["高さ", "Height"]}
	for key: String in fields:
		var label := Label.new()
		label.text = fields[key][0]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = prefix + fields[key][1]
		field.tooltip_text = "演出画面（1920 × 1080）の左上を基準にしたピクセル数"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bounds: Vector2 = Cuts.STAGE_RECT_LIMITS[key]
		field.min_value = bounds.x
		field.max_value = bounds.y
		field.step = 1.0
		field.value = region[key]
		field.value_changed.connect(func(value: float):
			region[key] = value
			_changed("範囲の位置・大きさを変更"))
		_watch_spin_edit(field)
		grid.add_child(field)
	return grid


# 場面名の変更が参照にも見えるよう、トラック名の既定値は保存しない。
func _scene_title(track: Dictionary = {}) -> String:
	if track.is_empty():
		return shot.get("scene_name", _default_scene_title)
	return track.shot.scene_name if track.shot.has("scene_name") else track_title(track)


func track_title(track: Dictionary) -> String:
	var title := String(track.get("name", track.get("title", "")))
	if not title.is_empty():
		return title
	if track.has("clear_audio_buffer") or track.kind in Cuts.FilterObjects.KINDS:
		return _object_label(track)
	if track.kind == Cuts.COMPOSITION:
		return _composition_label(track)
	if track.kind == Cuts.FRAME_CLIP:
		if track.has("model_object") or track.has("frame_source") or (track.has("video") and not track.has("frame_clip")):
			return _object_label(track)
		return track.get("frame_clip", {}).get("name", track.id)
	return track.id


func _composition_label(track: Dictionary) -> String:
	var reference: Variant = track.get("shot_ref")
	if reference is Dictionary:
		var event_id := String(reference.get("event", ""))
		var node_id := String(reference.get("node", ""))
		return _composition_labels.get([event_id, node_id], "見つからない場面（%s ／ %s）" % [event_id, node_id])
	return "取り込んだ演出" if track.has("shot") else "参照先なし"


func _available_compositions() -> Array[Dictionary]:
	return _composition_choices.filter(func(choice: Dictionary) -> bool:
		return choice.event != _origin.get("event") or choice.node != _origin.get("node"))


func _composition_settings(track: Dictionary) -> void:
	if track.has("shot_ref"):
		_label("参照する演出　" + _composition_label(track)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_button(_fields, "参照先を選び直す…", _choose_composition.bind(track)).name = "StoryCompositionChange"
		preload("cutscene_cast.gd").add_settings(self, track)
	elif track.has("shot"):
		_button(_fields, "シーンを開く…", _open_embedded_scene.bind(track)).name = &"StoryCompositionOpen"
		if _repair_track_path.size() > 1 and _repair_track_path[0] == track.id:
			var child := Composition.track_at_path(shot, _repair_track_path)
			if child.get("kind") == Cuts.COMPOSITION and child.has("shot_ref"):
				_label("埋め込んだ帯「%s」　%s" % [child.get("title", child.id), _composition_label(child)]).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_button(_fields, "参照先を選び直す…", _choose_composition.bind(child, -1, _repair_track_path.duplicate())).name = "StoryCompositionChange"
			elif child.get("kind") == Cuts.PARTICLE and child.get("emitter") is Dictionary \
					and Composition.locked_track_at_path(shot, _repair_track_path).is_empty():
				_label("埋め込んだ帯「%s」" % track_title(child)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_particle_sprite_settings(child.emitter, _repair_track_path.duplicate())
	else:
		_button(_fields, "参照先を選ぶ…", _choose_composition.bind(track)).name = "StoryCompositionChange"
	_source_offset_field(track, "元の演出の何秒から使うか", &"StoryCompositionSourceIn",
		Cuts.composition_loop_start(track) if track.get("loop", false) else -1.0)
	var loop := CheckBox.new()
	loop.name = &"StoryCompositionLoop"
	loop.text = "繰り返す"
	loop.button_pressed = track.get("loop", false)
	loop.tooltip_text = "繰り返す範囲は読み始めから終点までです。帯の「クリック待ちの間も動き続ける」を入れると、親が止まっても繰り返します。"
	_fields.add_child(loop)
	loop.toggled.connect(func(value: bool):
		var before := _edit_view()
		track.loop = value
		_rebuild()
		_changed("入れ子の繰り返しを変更", before))
	if loop.button_pressed:
		var limit := _composition_source_duration(track)
		var finish := float(track.get("loop_end", 0.0))
		var field := _number("繰り返しの終点（0＝元の終わり）", finish, 0.0, maxf(limit, finish), func(value: float):
			var before := _edit_view()
			if value == 0.0:
				track.erase("loop_end")
			else:
				track.loop_end = value
			_changed("繰り返しの終点を変更", before))
		field.name = &"StoryCompositionLoopEnd"
		field.suffix = "秒"
	var note := _label("小窓の位置と回転の支点は窓の中心。拡大率1が原寸です。")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# 削除後に同じIDが再利用されても、別の子を途中から開かない。
func _prune_child_positions(model: Dictionary) -> void:
	_navigation.prune_ranges(model)
	_navigation.prune_clipboard(model)
	if _child_positions.is_empty():
		return
	var remaining := {}
	for track: Dictionary in model.tracks + model.get("editor_scenes", []):
		if track.has("shot") and _child_positions.has(track.id):
			remaining[track.id] = _child_positions[track.id]
	_child_positions = remaining


# 子の帯を同じ編集面で操作できるよう、親に反映するまで別の辞書で編集する。
func _open_embedded_scene(track: Dictionary) -> void:
	if not track.get("shot") is Dictionary or track.get("locked", false):
		return
	_finish_current_gesture()
	pause()
	var opened := {"parent": shot, "id": track.id, "track": track, "child": track.shot, "original": track.shot.duplicate(true),
		"project": _project, "origin": _origin.duplicate()}
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StoryCompositionEdit"
	dialog.title = _scene_title(track)
	dialog.ok_button_text = "反映する"
	dialog.dialog_hide_on_ok = false
	dialog.transient = true
	dialog.exclusive = true
	var panel := VBoxContainer.new()
	var view_size := get_viewport().get_visible_rect().size
	panel.custom_minimum_size = view_size * 0.8
	dialog.add_child(panel)
	var workbench := get_script().new() as Control
	workbench.name = &"StoryCompositionWorkbench"
	workbench._default_scene_title = track_title(track)
	workbench.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(workbench)
	var notice := Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.hide()
	panel.add_child(notice)
	add_child(dialog)
	workbench.history_changed.connect(func(): dialog.title = workbench._scene_title())
	workbench.edit_shot(opened.original.duplicate(true), _project)
	# 親子の再生位置は独立。閉じたときの位置だけをこの編集セッションに残す。
	if _child_positions.has(opened.id):
		workbench.seek(_child_positions[opened.id])
		workbench._timeline.reveal_time(workbench.time)
	dialog.tree_exiting.connect(func():
		if is_same(shot, opened.parent) and is_same(Composition.track_at_path(shot, [opened.id]), opened.track):
			_child_positions[opened.id] = workbench.time)
	opened.baseline = workbench.shot.duplicate(true)
	dialog.confirmed.connect(_apply_embedded_scene.bind(opened, workbench, dialog, notice))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.9)


# 親と子の利用箇所を確認し、参照先を含めて有効な変更だけを一回の履歴に入れる。
func _apply_embedded_scene(opened: Dictionary, workbench: Control, dialog: ConfirmationDialog, notice: Label) -> void:
	var path: Array = [opened.id]
	var current := Composition.track_at_path(shot, path)
	var owner_changed: bool = not is_same(shot, opened.parent) or not is_same(_project, opened.project) or _origin != opened.origin
	if not _origin.is_empty() and not is_same(Composition.source_shot(_project, _origin), _navigation.document(shot)):
		owner_changed = true
	var problem := ""
	if owner_changed or not is_same(current, opened.track) or current.get("kind") != Cuts.COMPOSITION \
			or not is_same(current.get("shot"), opened.child) \
			or current.get("shot") != opened.original or current.get("locked", false):
		problem = "親の場面または子シーンの帯が変わりました。子シーンを開き直してください。"
	elif workbench._media_import_thread != null:
		problem = "素材を取り込み中です。完了してから反映してください。"
	else:
		workbench._finish_current_gesture()
		var edited_child: Dictionary = workbench._navigation.document(workbench.shot)
		if edited_child == opened.baseline:
			dialog.queue_free()
			return
		# 子を編集中でも、反映して窓を閉じる前にRootからの深さと総数を検査する。
		var branch := _navigation.branch(shot)
		var independent := not is_same(branch, _navigation.document(shot))
		var candidate := branch.duplicate(true)
		var full_path := _navigation.parents.slice(1 if independent else 0).map(func(parent: Dictionary): return parent.id)
		full_path.append(opened.id)
		var updated := Composition.track_at_path(candidate, full_path)
		if updated.is_empty():
			notice.text = "シーンを開き直してください。"
			notice.show()
			return
		updated.shot = edited_child.duplicate(true)
		problem = Composition.replacement_problem(candidate, _project, {} if independent else _origin)
		if problem.is_empty():
			var before := _edit_view()
			current.shot = updated.shot
			dialog.queue_free()
			_rebuild()
			_changed("子シーンの変更を反映", before, true)
			return
	notice.text = problem
	notice.show()


# 参照が切れていても入力欄を残し、正しい素材を選び直せるようにする。
func _composition_source_duration(track: Dictionary) -> float:
	if track.has("shot"):
		return float(track.shot.duration)
	var ref: Dictionary = track.get("shot_ref", {})
	for choice: Dictionary in _composition_choices:
		if choice.event == ref.get("event") and choice.node == ref.get("node"):
			return float(choice.duration)
	return 600.0


# 選んだ音声帯だけを変更し、オフは従来どおり設定を持たない。
func _set_audio_loop(enabled: bool, track: Dictionary) -> void:
	if not is_same(_current(), track) or track.get("locked", false) or not Canvas.audio_loop_supported(track):
		return
	var before := _edit_view()
	if enabled:
		track.audio_loop = true
	else:
		track.erase("audio_loop")
	_changed("帯の終わりまでの繰り返しを変更", before)


# 選んだ音声帯から、曲線やテキストを保ったまま素材が尽きる時刻を見る。
func _build_audio_source_end() -> void:
	_audio_source_end_info = _label("")
	_audio_source_end_info.name = &"StoryAudioSourceEndInfo"
	_audio_source_end_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_audio_source_end_jump = _button(_fields, "音源の終わりへ", func():
		pause()
		_timeline.reveal_time(_audio_source_end_at)
		seek(_audio_source_end_at))
	_audio_source_end_jump.name = &"StoryAudioSourceEnd"
	if not _provisional_audio_end_owner.is_empty() and _current().get("id") == _provisional_audio_end_owner:
		# _changed は同じcommitでCanvasを再ロードしてから、確定した長さを一度だけ照会する。
		_audio_source_end_at = -1.0
		_audio_source_end_jump.disabled = true
		return
	_refresh_audio_source_end()


func _refresh_audio_source_end() -> void:
	if _audio_source_end_info == null:
		return
	var track := _current()
	_feed_wav_preview(track)
	var source := String(track.get("source", ""))
	var key := Rig.image_path(Canvas.SOURCE_BASE, source)
	var hint: Variant = null if source.is_empty() or _canvas._sounds.has(key) else WavColdPreview.lane().length_hint(
		self, key, _refresh_audio_source_end)
	if hint != null and float(hint) < 0.0:
		_audio_source_end_at = -1.0
		_audio_source_end_info.text = ""
		_audio_source_end_jump.disabled = true
		return
	if hint == null and not source.is_empty() and not _canvas._sounds.has(key):
		hint = _settled_wav_source_end_metadata(track, key)
	var length: float = _canvas.audio_source_length(source) if hint == null else float(hint)
	_audio_source_end_at = -1.0
	_audio_source_end_jump.disabled = true
	if length <= 0.0:
		_audio_source_end_info.text = "音源の長さを取得できません。"
		return
	var start := float(track.start)
	if Canvas.audio_loop_supported(track) and track.get("audio_loop", false) is bool and track.get("audio_loop", false):
		var cycle_start := Canvas.audio_loop_start(track)
		if cycle_start >= length:
			_audio_source_end_info.text = "開始位置が音源の最後以降なので、繰り返せる音がありません。"
			return
		var cycle := length - cycle_start
		var first_end := start + cycle - fposmod(Cuts._media_time(track, start) - cycle_start, cycle)
		_audio_source_end_info.text = "素材 %.3f〜%.3f 秒を帯の終わりまで繰り返します。" % [cycle_start, length]
		if first_end <= float(track.end):
			_audio_source_end_at = first_end
			_audio_source_end_jump.disabled = false
		return
	var at := start + length - Cuts._media_time(track, start)
	if at <= start or at > float(track.end) + MARKER_TIME_EPSILON:
		_audio_source_end_info.text = "音源の終わりは帯の範囲外です。"
		return
	_audio_source_end_at = minf(at, float(track.end))
	_audio_source_end_info.text = "音源の終わり　%.3f 秒" % _audio_source_end_at
	_audio_source_end_jump.disabled = false


# 停止中に既存の長尺WAVの終点を見るだけなら、再生用のPCMを構築しない。
func _settled_wav_source_end_metadata(track: Dictionary, key: String) -> Variant:
	if _playing or _audio_end_committing_media or _media_import_thread != null or _wav_inspector_waiting \
			or not _provisional_audio_end_owner.is_empty() or track.get("kind") != "audio" \
			or track.has("split_group") or track.get("loop", false) or track.get("audio_effects", []) != []:
		return null
	var audio_count := 0
	for item: Dictionary in shot.get("tracks", []):
		var kind: String = item.get("kind", "")
		if kind in [Cuts.COMPOSITION, Cuts.FRAME_CLIP, "video", "message_window", "audio_buffer"] \
				or item.has("voice") or item.has("clear_audio_buffer"):
			return null
		if kind == "audio":
			audio_count += 1
	if audio_count != 1 or not key.is_absolute_path() or key.begins_with("res://") or key.begins_with("user://"):
		return null
	var path := WavPrepared.resolved(key)
	var normalized := path.to_lower()
	if key.replace("\\", "/").begins_with("//") or normalized.begins_with("//") \
			or path.get_extension().to_lower() != "wav" or ResourceLoader.exists(key, "AudioStream"):
		return null
	for scheme in ["res://", "user://"]:
		var base := WavPrepared.resolved(scheme).to_lower().trim_suffix("/")
		if normalized == base or normalized.begins_with(base + "/"):
			return null
	var stamp := FileAccess.get_modified_time(path)
	var input := FileAccess.open(path, FileAccess.READ)
	if stamp == 0 or input == null:
		return null
	var size := input.get_length()
	if size <= WavPrepared.WAV_HEADER + WavPrepared.PCM_LIMIT:
		return null
	var header := input.get_buffer(WavPrepared.WAV_HEADER)
	input.close()
	var info := WavPrepared.new()._single_pcm_info(header, size)
	if info.is_empty() or FileAccess.get_modified_time(path) != stamp:
		return null
	# 開き直して同じサイズとヘッダーを確認し、差し替わった素材は従来の照会へ戻す。
	var proof := FileAccess.open(path, FileAccess.READ)
	if proof == null or proof.get_length() != size:
		return null
	var confirmed := proof.get_buffer(WavPrepared.WAV_HEADER)
	proof.close()
	if confirmed != header or FileAccess.get_modified_time(path) != stamp:
		return null
	return float(info.frames) / float(info.rate)


# 音と参照演出は、帯の位置を保ったまま元の素材の再生位置を変えられる。
func _source_offset_field(track: Dictionary, title: String, field_id: StringName, shown_offset := -1.0) -> void:
	var offset := float(track.get("source_in", 0.0)) if shown_offset < 0.0 else shown_offset
	var source_in := _number(title, offset, 0.0, maxf(600.0, offset), func(v: float):
		var current := Cuts.composition_loop_start(track) if track.get("loop", false) else float(track.get("source_in", 0.0))
		if v == current:
			return
		var before := _edit_view()
		track.source_in = v
		track.erase("source_clock")
		_changed("素材の再生開始位置を変更", before))
	source_in.name = field_id
	source_in.suffix = "秒"


# 参照先を決めるまで、現在の演出にはトラックを増やさない。
# 名前が欄に入り切らない同名候補だけ、IDを先にして見える幅に収める。
func _composition_picker_label(picker: OptionButton, choice: Dictionary, panel_width: float) -> String:
	if not choice.has("shared_label"):
		return choice.label
	var font := picker.get_theme_font("font")
	var font_size := picker.get_theme_font_size("font_size")
	var width := panel_width - picker.get_theme_stylebox("normal").get_minimum_size().x \
		- picker.get_theme_icon("arrow").get_size().x - 24.0
	if font.get_string_size(choice.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return choice.label
	var identifier := "（%s ／ %s）" % [choice.event, choice.node]
	var label: String = choice.shared_label
	var low := 0
	var high := label.length()
	while low < high:
		var mid := (low + high + 1) >> 1
		var shown := identifier + " " + label.left(mid) + "…"
		if font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
			low = mid
		else:
			high = mid - 1
	return identifier if low == 0 else identifier + " " + label.left(low) + "…"


func _choose_composition(track: Dictionary = {}, insert_at := -1, nested_path: Array[String] = [], place := {}) -> void:
	var choices := _available_compositions()
	if choices.is_empty():
		_show_composition_problem("この場面とは別に、同じ作品へ演出の場面を作ってください。")
		return
	pause()
	var opened_shot := shot
	var path := nested_path.duplicate()
	if path.is_empty() and not track.is_empty():
		path.append(track.id)
	var opened_reference: Variant = track.get("shot_ref")
	if opened_reference is Dictionary:
		opened_reference = opened_reference.duplicate(true)
	var dialog := ConfirmationDialog.new()
	dialog.title = "参照する演出を選ぶ"
	dialog.ok_button_text = "この演出を使う"
	dialog.dialog_hide_on_ok = false
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 460.0
	dialog.add_child(panel)
	var picker := OptionButton.new()
	picker.name = "StoryCompositionChoice"
	picker.fit_to_longest_item = false
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(picker)
	var notice := Label.new()
	notice.name = "StoryCompositionChoiceProblem"
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(notice)
	for choice: Dictionary in choices:
		picker.add_item(_composition_picker_label(picker, choice, panel.custom_minimum_size.x))
		var index := picker.item_count - 1
		picker.set_item_tooltip(index, "%s　長さ %.2f秒" % [choice.label, choice.duration])
		var reference := {"event": choice.event, "node": choice.node}
		picker.set_item_metadata(index, reference)
		if track.get("shot_ref", {}) == reference:
			picker.select(index)
	picker.item_selected.connect(func(_index: int): notice.text = "")
	var accept := dialog.get_ok_button()
	accept.name = "StoryCompositionAdd"
	dialog.confirmed.connect(func():
		var current := Composition.track_at_path(shot, path)
		if not is_same(shot, opened_shot) or not is_same(Composition.source_shot(_project, _origin), opened_shot) \
				or (not path.is_empty() and (not is_same(current, track) or current.get("kind") != Cuts.COMPOSITION
					or current.has("shot") or current.get("shot_ref") != opened_reference)):
			notice.text = "選んだ帯の参照が変わりました。作品の検査を更新して、もう一度開いてください。"
			return
		if not Composition.locked_track_at_path(shot, path).is_empty():
			notice.text = "帯に鍵がかかっています。鍵を外してから選び直してください。"
			return
		var reference: Dictionary = picker.get_selected_metadata()
		var problem := _check_composition(reference, current, path)
		if not problem.is_empty():
			notice.text = problem
			return
		var length := float(choices[picker.selected].duration)
		if not place.is_empty():
			var span := Layers.free_span(shot, place.layer, place.at, length)
			if span.is_empty() or span[1] - span[0] < TRACK_MIN_LENGTH:
				notice.text = "ここには置けません。"
				return
			_pending_place = {"layer": place.layer, "start": span[0], "end": span[1]}
		_set_composition(reference, length, current, insert_at, path)
		_pending_place = {}
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


# 健全な台本では合計も検査し、壊れた草稿は参照を一つずつ直せる。
func _check_composition(reference: Dictionary, track: Dictionary = {}, path: Array[String] = []) -> String:
	var trial := shot.duplicate(true)
	var target_path := path.duplicate()
	var candidate: Dictionary
	if track.is_empty():
		var end := minf(1.0, float(shot.duration))
		candidate = {"id": _id(Cuts.COMPOSITION), "kind": Cuts.COMPOSITION, "start": 0.0, "end": end}
		if Layers.layered(shot):
			candidate.layer = Layers.max_layer(shot) + 1
		trial.tracks.append(candidate)
		target_path.append(candidate.id)
	else:
		if target_path.is_empty():
			target_path.append(track.id)
		candidate = Composition.track_at_path(trial, target_path)
	candidate["shot_ref"] = reference
	return Composition.reference_replacement_problem(trial, _project, _origin, target_path)


func _set_composition(reference: Dictionary, length: float, track: Dictionary, insert_at := -1,
		path: Array[String] = []) -> void:
	var before := _edit_view()
	if track.is_empty():
		var start := clampf(time, 0.0, maxf(0.0, float(shot.duration) - minf(length, 0.01)))
		track = {"id": _id(Cuts.COMPOSITION), "kind": Cuts.COMPOSITION, "start": start,
			"end": minf(float(shot.duration), start + length), "source_in": 0.0}
		if _place_new_track(track, insert_at) < 0:
			return
	# 別の演出に替えると帯のidの持ち主も変わるので、出演者の差し替えは外す。
	if track.get("shot_ref", reference) != reference:
		track.erase("cast")
	track["shot_ref"] = reference
	_settings_open = true
	select_track(KeyTools.track_index(shot, path[0] if not path.is_empty() else track.id))
	_changed("参照する演出を設定", before)


# 未解決でも元の帯を編集できるように、下見に限り参照の帯を外す。
func _resolved_preview() -> Dictionary:
	if not shot.tracks.any(func(track: Dictionary) -> bool: return track.kind == Cuts.COMPOSITION):
		_show_composition_problem(Cuts.particle_followup_plan(shot).problem)
		return shot
	var compiled := Composition.resolve(shot, _project, _origin)
	_show_composition_problem(compiled.problem)
	if compiled.problem.is_empty():
		return Cuts.upgrade_layer_order(compiled.shot)
	var preview := shot.duplicate()
	preview.tracks = shot.tracks.filter(func(track: Dictionary) -> bool: return track.kind != Cuts.COMPOSITION)
	return preview


func _show_composition_problem(problem: String) -> void:
	# #1178：この場面を使う親が上限を超えたことも、子を編集したその場で知らせる。
	var notice := Composition.ancestor_limit_notice(_project, _origin) if not _origin.is_empty() else ""
	var lines := PackedStringArray()
	for line: String in [problem, notice]:
		if not line.is_empty():
			lines.append(line)
	_composition_status.text = "\n".join(lines)
	_composition_status.visible = not lines.is_empty()


# マスクのキーフレームが無いときの値は、トラックのマスク欄だけに置く。
func _base_value(track: Dictionary, prop: String, fallback: Variant) -> Variant:
	if Cuts.MASK_CHANNELS.has(prop):
		return track.mask.get(prop.trim_prefix("mask_"), fallback)
	return track.get("properties", {}).get(prop, fallback)


# 分割前の補間を残すキーと、今の帯に表示するキーを見分ける。
func _time_in_track(track: Dictionary, at: float) -> bool:
	return at >= float(track.start) - 0.000001 and at <= float(track.end) + 0.000001


func _key_time(track: Dictionary) -> float:
	var origin := Cuts.key_origin(track)
	return clampf(snappedf(time - origin, 0.001), float(track.start) - origin, float(track.end) - origin)


func _mask_settings(track: Dictionary) -> void:
	var section := _button(_fields, ("▾" if _mask_panel_open else "▸") + " マスク", func():
		_mask_panel_open = not _mask_panel_open
		_rebuild())
	section.name = "StoryMaskSection"
	if not _mask_panel_open:
		return
	var mask: Dictionary = track.get("mask", {})
	var enabled := CheckButton.new()
	enabled.name = "StoryMaskEnabled"
	enabled.text = "マスクを使う"
	enabled.button_pressed = track.has("mask") and bool(mask.get("enabled", true))
	enabled.toggled.connect(func(active: bool):
		var before := _edit_view()
		var saved: Dictionary = track.get("mask", Cuts.MASK_DEFAULTS.duplicate())
		saved.enabled = active
		track.mask = saved
		_rebuild()
		_changed("マスクの有効状態を変更", before)
		if active:
			_apply_histogram_pending_mask(track))
	_fields.add_child(enabled)
	if not track.has("mask"):
		return
	var shape := String(mask.get("kind", Cuts.MASK_DEFAULTS.kind))
	var kind_picker := _pick("形", MASK_KINDS, shape, _set_mask_kind.bind(track))
	kind_picker.name = "StoryMaskKind"
	for index in kind_picker.item_count:
		kind_picker.set_item_metadata(index, MASK_KINDS.keys()[index])
	if shape == "png_alpha":
		var source := String(mask.get("source", ""))
		if not FileAccess.file_exists(Rig.image_path("res://data/strategy/scenario.json", source)):
			_mask_file_problem = "マスクのPNG画像が見つかりません。「PNGを選ぶ…」で選び直してください。"
		var shown := _label(source.get_file() if not source.is_empty() else "PNG画像が未選択です。")
		shown.tooltip_text = source
		shown.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_button(_fields, "PNGを選ぶ…", _choose_mask_png.bind(track)).name = "StoryMaskChoose"
	var invert := CheckButton.new()
	invert.name = "StoryMaskInvert"
	invert.text = "見せる部分と隠す部分を反転"
	invert.button_pressed = bool(mask.get("invert", false))
	invert.toggled.connect(func(active: bool):
		mask.invert = active
		_changed("マスクの反転を変更"))
	_fields.add_child(invert)
	_label("位置は画面の左上が基準です。")
	var rows := GridContainer.new()
	rows.columns = 2
	rows.add_theme_constant_override("h_separation", 12)
	_fields.add_child(rows)
	var display_fields := {"mask_x":"横位置", "mask_y":"縦位置", "mask_width":"幅", "mask_height":"高さ", "mask_feather":"縁のぼかし"}
	for prop: String in display_fields:
		if prop == "mask_feather" and shape == "png_alpha":
			continue
		var bounds: Vector2 = Cuts.MASK_CHANNELS[prop]
		var key := prop.trim_prefix("mask_")
		var caption := Label.new()
		caption.text = display_fields[prop]
		rows.add_child(caption)
		var field := _number_input(float(mask.get(key, Cuts.MASK_DEFAULTS[key])),
			bounds.x, bounds.y, _set_mask_base.bind(track, prop))
		field.name = "StoryMask" + key.capitalize()
		field.suffix = "px"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_child(field)
		_mask_inputs[prop] = field
	var overlay := CheckButton.new()
	overlay.name = "StoryMaskShowBounds"
	overlay.text = "下見で枠を動かす"
	overlay.button_pressed = _mask_show_bounds
	overlay.toggled.connect(func(active: bool):
		_mask_show_bounds = active
		_sync_preview_bounds())
	_fields.add_child(overlay)
	_mask_notice = _label("")
	_mask_notice.name = "StoryMaskStatus"
	_mask_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mask_jump = _button(_fields, "帯の先頭へ", func(): seek(float(track.start)))
	_mask_jump.name = "StoryMaskJump"
	_button(_fields, "マスクを消す", _clear_mask.bind(track)).name = "StoryMaskClear"


func _set_mask_kind(kind: String, track: Dictionary) -> void:
	var mask: Dictionary = track.mask
	if kind == mask.get("kind", Cuts.MASK_DEFAULTS.kind):
		return
	if kind == "png_alpha":
		var source := Rig.image_path("res://data/strategy/scenario.json", String(mask.get("source", "")))
		if not FileAccess.file_exists(source):
			_choose_mask_png(track)
			return
	mask.kind = kind
	_rebuild()
	_changed("マスクの形を変更")


# 選択が終わるまでは前の形のままにし、画像が開けたときだけ切り替える。
func _choose_mask_png(track: Dictionary) -> void:
	pause()
	var chooser := FileDialog.new()
	chooser.name = "StoryMaskPngDialog"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.title = "マスクのPNG画像を選ぶ"
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.filters = PackedStringArray(["*.png ; PNG"])
	chooser.file_selected.connect(func(path: String):
		var image := Image.new()
		if path.get_extension().to_lower() == "png" and image.load(path) == OK and not image.is_empty():
			var previous := String(track.mask.get("source", ""))
			var previous_preview := _canvas._textures.get(previous) as Texture2D
			track.mask.kind = "png_alpha"
			track.mask.source = ProjectSettings.localize_path(path)
			_rebuild()
			_changed("マスクの画像を変更", {}, true)
			if previous == String(track.mask.source):
				_refresh_histogram_reloaded_mask(track, previous, previous_preview)
		else:
			_rebuild()
			_mask_file_problem = "PNG画像を開けませんでした。別の画像を選んでください。"
			_sync_preview_bounds()
		chooser.queue_free())
	chooser.canceled.connect(func():
		chooser.queue_free()
		_rebuild())
	add_child(chooser)
	chooser.popup_centered_ratio(0.65)


# 同じ外部PNGを読み直した場合だけ、集計用マスクが持つ画像の中身を更新する。
# 同じ画像オブジェクトを保つため、既に参照しているシェーダーや他の素材は作り直さない。
func _refresh_histogram_reloaded_mask(track: Dictionary, source: String, previous_preview: Texture2D) -> void:
	_histogram_pending_mask.clear()
	if not source.is_absolute_path() or not _histogram.is_visible_in_tree() or not is_same(_histogram._source, shot) \
			or not is_instance_valid(_histogram._surface):
		return
	var old_mask := _histogram._surface._textures.get(source) as ImageTexture
	var new_mask := _canvas._textures.get(source) as ImageTexture
	if old_mask == null or new_mask == null or old_mask == new_mask:
		return
	if old_mask == previous_preview:
		# 立ち絵と共有中の画像は書き換えない。無効のマスクは、有効にしたときに専用の画像へ切り替える。
		if not bool(track.mask.get("enabled", true)):
			_histogram_pending_mask = {"shot": shot, "track": track, "source": source, "old": old_mask, "new": new_mask}
		return
	if old_mask == _scene_player.surface._textures.get(source):
		return
	var pixels := new_mask.get_image()
	if pixels == null or pixels.is_empty():
		return
	old_mask.set_image(pixels)
	_histogram._elapsed = 1.0


# 取り消し・やり直しは帯の辞書を作り直すので、待っている画像を同じIDの帯へ結び直す。
# その操作でマスクが有効になったときは、切り替えボタンと同じく画像を当てる。
func _restore_histogram_pending_mask() -> void:
	if _histogram_pending_mask.is_empty() or not is_same(_histogram_pending_mask.shot, shot):
		return
	var id := String(_histogram_pending_mask.track.get("id", ""))
	if id.is_empty():
		return
	for track: Dictionary in shot.get("tracks", []):
		if String(track.get("id", "")) != id:
			continue
		_histogram_pending_mask.track = track
		if track.has("mask") and bool(track.mask.get("enabled", true)):
			_apply_histogram_pending_mask(track)
		return


# 同じ作品・帯でマスクを有効にした場合だけ、読み直し済みの画像を集計面の専用の参照にする。
func _apply_histogram_pending_mask(track: Dictionary) -> void:
	var pending := _histogram_pending_mask
	if pending.is_empty() or not is_same(pending.track, track) or not is_same(pending.shot, shot):
		return
	_histogram_pending_mask = {}
	var source: String = pending.source
	if String(track.mask.get("source", "")) != source or not _histogram.is_visible_in_tree() \
			or not is_instance_valid(_histogram._surface) or not is_same(_histogram._surface._textures.get(source), pending.old):
		return
	var pixels := (pending.new as ImageTexture).get_image()
	if pixels == null or pixels.is_empty():
		return
	_histogram._surface._textures[source] = ImageTexture.create_from_image(pixels)
	_histogram._surface.queue_redraw()
	_histogram._elapsed = 1.0


func _clear_mask(track: Dictionary) -> void:
	var before := _edit_view()
	track.erase("mask")
	var keys: Dictionary = track.get("keys", {})
	for prop: String in Cuts.MASK_CHANNELS:
		keys.erase(prop)
	selected_key = -1
	_rebuild()
	_changed("マスクを削除", before)


func _set_mask_base(value: float, track: Dictionary, prop: String) -> void:
	track.mask[prop.trim_prefix("mask_")] = value
	_sync_mask_inputs(track)
	_changed("マスクの基本値を変更")


func _sync_mask_inputs(track: Dictionary) -> void:
	for prop: String in _mask_inputs:
		var input: SpinBox = _mask_inputs[prop]
		input.set_value_no_signal(float(_base_value(track, prop, 0.0)))
	if _mask_base_field != null:
		_mask_base_field.set_value_no_signal(float(_base_value(track, channel, 0.0)))


# 下見では、今の時刻にキーがあればその値で枠を出す。
func _mask_rect(track: Dictionary) -> Rect2:
	var at := clampf(time, float(track.start), float(track.end)) - Cuts.key_origin(track)
	var mask := Cuts._sample_mask(track, at)
	return Rect2(mask.x, mask.y, mask.width, mask.height)


# 編集中の見え方だけを更新し、選択枠と各ガイドも同じ倍率に合わせる。
func _set_preview_percent(percent: int, offset := Vector2.ZERO) -> void:
	_canvas.editor_percent = percent
	_canvas.pan = offset
	_preview_stage.sync_clip()
	_canvas._on_resize()
	_sync_preview_bounds()


# 別窓に移したときは、倍率の監視先も切り替える。
func _watch_preview_window(entering: bool) -> void:
	var viewport := _canvas.get_viewport()
	if entering:
		viewport.size_changed.connect(_refresh_preview_percent)
		_refresh_preview_percent.call_deferred()
	elif viewport.size_changed.is_connected(_refresh_preview_percent):
		viewport.size_changed.disconnect(_refresh_preview_percent)


# 論理サイズが同じままウィンドウの物理サイズだけが変わることがある。
func _refresh_preview_percent() -> void:
	if _canvas.is_inside_tree() and _canvas.editor_percent > 0:
		_set_preview_percent(_canvas.editor_percent, _canvas.pan)


func _sync_preview_bounds() -> void:
	if _mask_overlay == null or _canvas == null:
		return
	var track := _current()
	if _motion_edit_button != null:
		if track.is_empty():
			# 地図へ戻る途中のリサイズでは、もう編集する帯がない。
			_motion_edit_button.hide()
			_motion_edit_button.disabled = true
		else:
			_motion_edit_button.visible = str(track.get("source", "")).get_extension().to_lower() == "json"
			var start := float(track.start)
			var end := float(track.end)
			_motion_edit_button.disabled = time < start or time > end or (time == end and end < float(shot.duration))
			_motion_edit_button.tooltip_text = "帯の中に再生位置を移すと開けます。" if _motion_edit_button.disabled \
				else "現在の向きと動きを開きます。別名保存すると、この帯だけが新しい素材を使います。"
	_sync_camera_path(track)
	_sync_object_guide(track)
	if _preview_hidden_ids.has(track.get("id", "")):
		_particle_collision.sync_preview(false, Transform2D.IDENTITY, Transform2D.IDENTITY)
		_emission_guide.hide()
		_mask_overlay.hide()
		return
	var particle_settings: bool = track.get("kind") == Cuts.PARTICLE and _settings_open and not _playing
	var stage_view: Transform2D = _canvas._stage_view()
	var camera_pose: Transform2D = _canvas._camera_pose() if particle_settings and _canvas._pose.has("camera") else Transform2D.IDENTITY
	_particle_collision.sync_preview(particle_settings, stage_view, camera_pose)
	_sync_emission_guide(track, particle_settings, stage_view * camera_pose)
	if REGION_EFFECTS.has(track.get("kind")):
		_sync_region_effect_guide(track)
	else:
		_sync_mask_guide(track)


# 下見の補助表示だけを切り替え、作品には保存しない。
func _guide_toggle(parent: Control, id: String, label: String, active: bool) -> CheckButton:
	var control := CheckButton.new()
	control.name = id
	control.text = label
	control.button_pressed = active
	parent.add_child(control)
	return control


# 操作枠を持つ種類だけを対象にし、帯そのもののロックや作品の値は変更しない。
func _has_preview_anchor(kind: String) -> bool:
	return kind in ["background", "portrait", "text", "message_window", Cuts.FRAME_CLIP]


func _toggle_anchor_lock() -> void:
	if shot.is_empty():
		return
	var track := _current()
	if not _has_preview_anchor(track.get("kind", "")):
		return
	_object_guide.finish_gesture()
	if not _anchor_locks.erase(track.id):
		_anchor_locks[track.id] = true
	_inspector.sync_time()
	_sync_object_guide(track)


func _clear_preview_only() -> void:
	_preview_only_ids.clear()
	_preview_only_primary = ""


func _toggle_layer_preview_lock() -> void:
	_object_guide.finish_gesture()
	_timeline.lock_preview_with_layer = not _timeline.lock_preview_with_layer
	_clear_preview_only()
	if not shot.is_empty():
		_sync_object_guide(_current())


func _sync_object_guide(track: Dictionary) -> void:
	if _anchor_guide != null:
		_anchor_guide.sync(track)
	if _object_guide == null:
		return
	var active := _object_guide_mode.button_pressed and not _playing and not shot.is_empty() and not _camera_guide.visible
	if not active:
		_object_guide.finish_gesture()
		_object_guide.hide()
		return
	_present_object_guide(track)
	_object_guide.show()


# 操作枠に今の選択と物の枠を渡す（表示はしない）。メニューの「正面に向ける」「画面にフィット」は、
# 直接操作を切って操作枠が隠れている間もこれで選択を最新にしてから使う。
func _present_object_guide(track: Dictionary) -> void:
	var items := ObjectGeometry.items(_canvas, shot, _timeline.lock_preview_with_layer)
	if not _anchor_locks.is_empty():
		items = items.filter(func(item: Dictionary) -> bool: return not _anchor_locks.has(item.id))
	var ids := PackedStringArray()
	var primary := String(track.get("id", ""))
	if not _preview_only_ids.is_empty() or _anchor_locks.has(primary) or items.any(func(item: Dictionary) -> bool: return item.id == primary):
		for item in items:
			if item.id == primary or _band_selection.has(item.id) or _preview_only_ids.has(item.id):
				ids.append(item.id)
	# 右欄の主選択は維持し、操作枠だけ未ロックの帯へ移す。
	if primary.is_empty() and ids.has(_preview_only_primary):
		primary = _preview_only_primary
	elif _anchor_locks.has(primary) or (primary.is_empty() and not _preview_only_ids.is_empty()):
		primary = ids[-1] if not ids.is_empty() else ""
	# 選んだ物だけ、中間点で動く X・Y の道筋（移動軌跡）を足す。
	for item in items:
		if ids.has(item.id):
			item.merge(ObjectGeometry.move_path(shot, item, MARKER_FPS))
	_object_guide.preview_time = time
	_object_guide.present(items, ids, primary, _canvas.output_rect())


# 下見の選択をタイムラインと右欄に反映する。
func _select_preview_objects(ids: PackedStringArray, primary: String) -> void:
	_band_selection.clear()
	_key_selection.clear()
	for id in ids:
		_band_selection[id] = true
	var preview_only := {}
	var index := -1
	for i in shot.tracks.size():
		var track: Dictionary = shot.tracks[i]
		if track.get("locked", false):
			if _band_selection.erase(track.id) and not _timeline.lock_preview_with_layer:
				preview_only[track.id] = true
		elif track.id == primary:
			index = i
	select_track(index, false, not _band_selection.is_empty() and not _band_selection.has(primary))
	if not preview_only.is_empty():
		_preview_only_ids = preview_only
		if preview_only.has(primary):
			_preview_only_primary = primary
		_sync_object_guide(_current())


# 通常の本体ドラッグだけ、移動の開始時点で適用する親とオフセットを記憶する。
func _begin_preview_object_edit() -> void:
	_begin_edit_group()
	_preview_portrait_move.clear()
	_preview_edit_items.clear()
	_preview_edit_tracks.clear()
	for item: Dictionary in _object_guide.items:
		if _object_guide.selected.has(item.id):
			_preview_edit_items[item.id] = item
	for track: Dictionary in shot.tracks:
		if _preview_edit_items.has(track.id):
			_preview_edit_tracks[track.id] = track.duplicate(true)
	var id := _object_guide.body_portrait_drag_id()
	if id.is_empty() or _playing or _preview_clock.waiting or _object_guide.get_viewport() != get_viewport():
		return
	# 段なしの旧作品では、非表示帯を除くと既定の段番号が変わる。その経路は触らない。
	if not _preview_hidden_ids.is_empty() and not Layers.layered(shot):
		return
	var track := _current()
	var source := String(track.get("source", ""))
	if track.get("id", "") != id or source.is_empty() or source.get_extension().to_lower() == "json" \
			or track.has("ref_expr") or track.get("run_during_wait", false):
		return
	# 同じドラッグで自動キーが生えても、途中から既存キー編集には切り替えない。
	var x_keys: Array = track.get("keys", {}).get("x", [])
	if not x_keys.is_empty() and _camera_key_at(x_keys, _key_time(track)) < 0:
		return
	# 時間の写し替えや他の画面全体の変換は、この限定した座標補正には含めない。
	for other: Dictionary in shot.tracks:
		if other.kind in ["camera", Cuts.CAMERA_CONTROL, Cuts.CAMERA_SHAKE, Cuts.TIME_CONTROL_OBJECT,
				Cuts.IMAGE_COMPOSITE, Cuts.COMPOSITION]:
			return
		if other.kind == Cuts.FRAME_CLIP and other.get("frame_source", {}).get("type", "") == "frame_buffer":
			return
	var effect := {}
	var parent := {}
	for group: Dictionary in Cuts._active_groups(shot, time, float(shot.duration), {}):
		if _preview_hidden_ids.has(group.id):
			continue
		var single: Array[Dictionary] = [group]
		var applied := Cuts.group_effect(shot, track, single)
		if applied.is_empty():
			continue
		if not effect.is_empty():
			return
		effect = applied
		parent = group
	if effect.is_empty():
		return
	var controller_index: int = shot.tracks.find_custom(func(other: Dictionary) -> bool: return other.id == parent.id)
	if controller_index < 0:
		return
	var controller: Dictionary = shot.tracks[controller_index]
	if controller.get("run_during_wait", false):
		return
	var pose := Cuts._track_pose(controller, Motion.key_time(controller, time, {}) - Cuts.key_origin(controller))
	if not is_zero_approx(float(pose.z)) or not is_zero_approx(float(pose.rotation_x)) \
			or not is_zero_approx(float(pose.rotation_y)) or not is_zero_approx(float(pose.rotation)) \
			or not is_equal_approx(float(pose.scale), 1.0) or not is_zero_approx(float(pose.y)):
		return
	var transform: Transform2D = effect.transform
	if not is_zero_approx(transform.origin.x):
		_preview_portrait_move = {"id": id, "time": time, "offset": transform.origin.x}


# 下見の直接操作の値を書く。AviUtl2 2.1.21a のプレビュー編集と同じく、中間点（キー）は増やさない。
#   本体の移動（translate）は、X・Y のすべてのキーに同じ量を足して軌跡ごと平行に動かす（実機で確認）。
#   ほかの項目（拡大率・回転など）は今いる区間の値を変える。区間の開始フレームなら開始の値、
#   それ以外のフレームなら終了の値（推定。実機では未確認）。
#   区間の枠をつかんだときは、その中間点の X・Y を動かす（section_time と shift）。
#   値はつかんだ時点のキーに、マウスで動かした量を足す（拡大率は掛ける）。
func _set_preview_object_values(changes: Array[Dictionary]) -> void:
	var staged: Array[Dictionary] = []
	for change in changes:
		var index: int = shot.tracks.find_custom(func(track: Dictionary) -> bool: return track.id == change.id)
		var shown: int = _object_guide.items.find_custom(func(item: Dictionary) -> bool: return item.id == change.id)
		if index < 0 or shown < 0:
			continue
		var track: Dictionary = shot.tracks[index]
		if (_timeline.lock_preview_with_layer and track.get("locked", false)) or _preview_hidden_ids.has(track.id) or _anchor_locks.has(track.id):
			continue
		var item: Dictionary = _preview_edit_items.get(track.id, _object_guide.items[shown])
		var past: Dictionary = _preview_edit_tracks.get(track.id, track)
		var at := _key_time(track)
		if change.has("section_time"):
			var shift: Dictionary = change.shift
			for prop: String in ["x", "y"]:
				staged.append(_preview_key_edit(track, past, prop, float(change.section_time), float(shift[prop]), false))
			continue
		var xy_times := ObjectGeometry.section_times(past)
		for prop: String in change.values:
			var value: float = change.values[prop]
			var sampled: float = item.position.x if prop == "x" else (item.position.y if prop == "y" else item[prop])
			var keys: Array = past.get("keys", {}).get(prop, [])
			if keys.is_empty() and change.get("absolute", false):
				if not is_equal_approx(value, float(_base_value(track, prop, value))):
					staged.append({"track": track, "prop": prop, "value": value, "at": at,
						"keys": track.get("keys", {}).get(prop, []), "key": -1})
				continue
			if keys.is_empty():
				var current: Dictionary = _object_guide.items[shown]
				var now: float = current.position.x if prop == "x" else (current.position.y if prop == "y" else current[prop])
				if is_equal_approx(value, now):
					continue
				# 変更なしの判定は表示座標同士。作品に書くXだけ親の移動を除く。
				if prop == "x" and _preview_portrait_move.get("id", "") == track.id \
						and float(_preview_portrait_move.time) == time:
					value -= float(_preview_portrait_move.offset)
				staged.append({"track": track, "prop": prop, "value": value, "at": at,
					"keys": track.get("keys", {}).get(prop, []), "key": -1})
				continue
			if change.get("translate", false) and prop in ["x", "y"]:
				# 本体の移動：すべてのキー（中間点）に同じ量を足して、軌跡ごと平行に動かす。
				for i in keys.size():
					staged.append(_preview_key_edit(track, past, prop, float(keys[i][0]), value - sampled, false))
				continue
			var times: Array = xy_times if prop in ["x", "y"] and xy_times.size() >= 2 else keys.map(func(key: Array) -> float: return float(key[0]))
			var target := _preview_section_end(times, at)
			if change.get("absolute", false):
				var old := _camera_key_at(keys, target)
				var origin := float(keys[old][1]) if old >= 0 else value
				staged.append(_preview_key_edit(track, past, prop, target, value - origin, false))
			elif prop == "scale" and not is_zero_approx(sampled):
				staged.append(_preview_key_edit(track, past, prop, target, value / sampled, true))
			else:
				var edit := _preview_key_edit(track, past, prop, target, value - sampled, false)
				# Shift の吸着は、書き換える区間の値を15度刻みにそろえる。
				if change.get("snap", false) and prop in ["rotation", "rotation_x", "rotation_y"] and not edit.is_empty():
					edit.value = snappedf(float(edit.value), ObjectGuide.SNAP_DEGREES)
				staged.append(edit)
	staged = staged.filter(func(edit: Dictionary) -> bool: return not edit.is_empty())
	if staged.is_empty():
		return
	for edit in staged:
		if edit.get("remove", false):
			edit.keys.remove_at(edit.key)
			continue
		var inserted: bool = edit.key < 0 and not edit.keys.is_empty()
		_write_playhead_number(edit.track, edit.prop, edit.value, edit.at, edit.keys, edit.key)
		if inserted:
			_inherit_key_method(edit.keys, edit.at)
	_show_track_status("")
	_changed("下見で帯の位置・大きさ・向きを調整", _group_view)


# 今の時刻で、直接操作が書き換える中間点の時刻（区間の開始フレームなら開始、ほかは終了）。
func _preview_section_end(times: Array, at: float) -> float:
	if times.is_empty():
		return at
	if times.size() == 1 or at <= float(times[0]) + 0.5 / MARKER_FPS:
		return float(times[0])
	var left := ObjectGeometry.section_index(times, at, 0.5 / MARKER_FPS)
	if absf(at - float(times[left])) <= 0.5 / MARKER_FPS:
		return float(times[left])
	return float(times[left + 1])


# つかんだ時点のキー（past）を元に、その時刻のキーへ動かした量を足す。キーが無い項目は基本の値を変える。
# その時刻にキーが無い項目（X と Y でキーの時刻が違うとき）は、その時刻の値でキーを足す。
func _preview_key_edit(track: Dictionary, past: Dictionary, prop: String, key_time: float, amount: float, ratio: bool) -> Dictionary:
	var keys: Array = track.get("keys", {}).get(prop, [])
	var old_keys: Array = past.get("keys", {}).get(prop, [])
	if old_keys.is_empty():
		var shown: Dictionary = _preview_edit_items.get(track.id, {})
		var fallback := 0.0
		if shown.has("position"):
			fallback = shown.position.x if prop == "x" else (shown.position.y if prop == "y" else 0.0)
		var base := float(_base_value(past, prop, fallback))
		var value := base * amount if ratio else base + amount
		if keys.is_empty() and not is_equal_approx(value, float(_base_value(track, prop, 0.0))):
			return {"track": track, "prop": prop, "value": value, "at": key_time, "keys": keys, "key": -1}
		return {}
	var old := _camera_key_at(old_keys, key_time)
	var origin := float(old_keys[old][1]) if old >= 0 else float(_property_at(past, prop, 0.0, key_time))
	var value := origin * amount if ratio else origin + amount
	if ratio:
		value = clampf(value, 0.0, maxf(10000.0, origin))
	# 下見の座標は32ビットの Vector2 で計算するので、位置は1000分の1pxにそろえて端数を残さない。
	if prop in ["x", "y", "center_x", "center_y"]:
		value = snappedf(value, 0.001)
	var key := _camera_key_at(keys, key_time)
	if old < 0 and is_equal_approx(value, origin):
		# このドラッグで足したキーは、元の位置に戻したら消す。
		return {"track": track, "prop": prop, "keys": keys, "key": key, "remove": true} if key >= 0 else {}
	if key >= 0 and is_equal_approx(float(keys[key][1]), value):
		return {}
	return {"track": track, "prop": prop, "value": value, "at": key_time, "keys": keys, "key": key}


# 区間の途中に足したキーは、分けた区間の移動方法（と設定）を受け継ぐ。
func _inherit_key_method(keys: Array, at: float) -> void:
	var index := _camera_key_at(keys, at)
	if index <= 0:
		return
	var previous: Array = keys[index - 1]
	if previous.size() <= 2:
		return
	var key: Array = keys[index]
	key.resize(2)
	key.append_array(previous.slice(2).duplicate(true))


func _finish_preview_object_edit() -> void:
	_preview_portrait_move.clear()
	_finish_edit_group()
	_rebuild()
	_sync_timeline()


# 切替は作品に保存せず、再生中は本番と同じ画角に戻す。
func _build_camera_path_controls() -> void:
	var toggle := _button(_fields, "経路編集を終える" if _camera_editing else "カメラの経路を編集", _toggle_camera_path)
	toggle.name = &"StoryCameraPathMode"
	toggle.tooltip_text = "停止中の下見を固定し、カメラの注目点と画角のキーを画面上で編集します。"
	if _camera_editing:
		var help := _label("キーの点を押すとその時刻へ移動します。注目点と枠の角はドラッグで編集できます。中ドラッグで下見を移動、ホイールで拡大縮小。")
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_button(_fields, "下見の位置と倍率を戻す", _camera_guide.reset_view).name = &"StoryCameraPathReset"


func _toggle_camera_path() -> void:
	_finish_current_gesture()
	pause()
	_camera_editing = not _camera_editing
	_rebuild()


func _sync_camera_path(track: Dictionary) -> void:
	if _camera_guide == null:
		return
	var enabled: bool = _camera_editing and not _playing and track.get("kind") == "camera" \
		and not _preview_hidden_ids.has(track.id)
	if enabled:
		_canvas.set_camera_overview(_camera_guide.overview())
		_camera_guide.present(track, time, _canvas._stage_view(), _canvas.camera_background_bounds())
	else:
		_camera_guide.finish_drag()
		_camera_guide.hide()
		_canvas.set_camera_overview(null)


# 座標と拡大のキーは同じ時刻に揃っていなくても、その点から編集を始められる。
func _pick_camera_path_point(at: float) -> void:
	var track := _current()
	var candidates: Array[String] = [channel, "x", "y", "zoom"]
	for choice: String in candidates:
		var keys: Array = track.get("keys", {}).get(choice, [])
		var index := _camera_key_at(keys, at - Cuts.key_origin(track))
		if index >= 0:
			_select_key_ref([track.id, choice, float(keys[index][0])], false)
			return
	seek(at)


func _camera_key_at(keys: Array, at: float) -> int:
	var nearest := -1
	var gap := 0.00051
	for i: int in keys.size():
		var distance := absf(float(keys[i][0]) - at)
		if distance < gap:
			nearest = i
			gap = distance
	return nearest


func _begin_camera_path_edit(chosen_channel: String) -> void:
	_begin_edit_group()
	channel = chosen_channel
	_camera_drag_refresh = true


func _move_camera_center(center: Vector2) -> void:
	_update_camera_path({"x": clampf(snappedf(center.x, 0.01), -10000.0, 10000.0),
		"y": clampf(snappedf(center.y, 0.01), -10000.0, 10000.0)})


func _resize_camera_frame(zoom: float) -> void:
	_update_camera_path({"zoom": snappedf(zoom, 0.001)})


# マウスからは値だけを更新し、既存キーの時刻とイージングを保つ。
func _update_camera_path(values: Dictionary) -> void:
	var track := _current()
	var key_map: Dictionary = track.get("keys", {})
	var at := time - Cuts.key_origin(track)
	if _camera_drag_refresh:
		_key_selection.clear()
	for id: String in values:
		var keys: Array = key_map.get(id, [])
		var index := _camera_key_at(keys, at)
		if index < 0:
			var entry := [_key_time(track), values[id], "linear"]
			keys.append(entry)
			keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			index = keys.find(entry)
		else:
			keys[index][1] = values[id]
		key_map[id] = keys
		if _camera_drag_refresh:
			_key_selection[[track.id, id, float(keys[index][0])]] = true
		if channel == id:
			selected_key = index
	track.keys = key_map
	# 入れ子の参照は解決済みのまま、自分のカメラ帯だけを下見に渡す。
	if not is_same(_canvas.shot, shot):
		var preview_tracks: Array = _canvas.shot.tracks
		for i: int in preview_tracks.size():
			if preview_tracks[i].id == track.id:
				preview_tracks[i] = track
				break
	if _camera_drag_refresh:
		_camera_drag_refresh = false
		_rebuild()
	if _camera_key_field != null:
		_camera_key_field.set_value_no_signal(values[channel])
	seek(time)
	_queue_edit("カメラの画角を変更" if channel == "zoom" else "カメラの注目点を変更", _edit_view())


func _finish_camera_path_edit() -> void:
	_finish_edit_group()
	_rebuild()
	_sync_timeline()


func _sync_emission_guide(track: Dictionary, active: bool, world: Transform2D) -> void:
	var shape: Variant = track.get("emitter", {}).get("emission")
	if active and _show_emission_guide and shape is Dictionary and world.determinant() != 0.0:
		for frame: Dictionary in _canvas._pose.get("particles", []):
			if frame.id != track.id:
				continue
			var attached := track.has("bone_emitter")
			var center: Variant = Vector2(frame.pose.x, frame.pose.y)
			if attached:
				var series: Cuts.BoneEmitters.Series = frame.get("bone_origin")
				center = series.at(time) if series != null else null
			if center is Vector2:
				_emission_guide.position_guide(shape, center, world, not attached)
				return
	_emission_guide.hide()


func _sync_mask_guide(track: Dictionary) -> void:
	if not _mask_panel_open or not _settings_open or _clip_participant(track):
		_mask_overlay.hide()
		return
	var mask: Dictionary = track.get("mask", {})
	var active := track.has("mask") and bool(mask.get("enabled", true))
	var on_track := not track.is_empty() and time >= float(track.start) and time <= float(track.end)
	if _mask_notice != null:
		_mask_notice.text = "枠をドラッグし、右下の四角で大きさを変えます。" if on_track else "今の再生位置は、この帯の外です。"
		if not active:
			_mask_notice.text = "マスクは無効です。設定とキーは残ります。"
		elif not _mask_file_problem.is_empty():
			_mask_notice.text = _mask_file_problem
		elif on_track and track.kind == Cuts.COMPOSITION and not _canvas._pose.get("compositions", []).any(func(frame: Dictionary) -> bool: return frame.id == track.id):
			_mask_notice.text = "この時刻には、参照した演出の絵がありません。"
	if _mask_jump != null:
		_mask_jump.visible = active and not on_track
	if active and _mask_show_bounds and on_track and not _playing:
		var view: Transform2D = _canvas._stage_view()
		if track.kind == Cuts.COMPOSITION:
			for frame: Dictionary in _canvas._pose.get("compositions", []):
				if frame.id == track.id:
					view *= frame.placement
					break
		_mask_overlay.present(_mask_rect(track), view,
			String(mask.get("kind", Cuts.MASK_DEFAULTS.kind)), "マスク", _drag_mask)
	else:
		_mask_overlay.hide()


# キーがある項目は、今の位置にキーを置いて下見から直接調整する。
func _drag_mask(original: Rect2, delta: Vector2, mode: String) -> void:
	var before := _edit_view()
	var track := _current()
	if not track.has("mask"):
		return
	var values: Dictionary
	if mode == "size":
		values = {"mask_width": original.size.x + delta.x, "mask_height": original.size.y + delta.y}
	else:
		values = {"mask_x": original.position.x + delta.x, "mask_y": original.position.y + delta.y}
	var at := _key_time(track)
	var next_key := selected_key
	for prop: String in values:
		var bounds: Vector2 = Cuts.MASK_CHANNELS[prop]
		var value := clampf(snappedf(float(values[prop]), 0.01), bounds.x, bounds.y)
		var keys: Array = track.get("keys", {}).get(prop, [])
		if keys.is_empty():
			track.mask[prop.trim_prefix("mask_")] = value
			continue
		var index := 0
		while index < keys.size() and float(keys[index][0]) < at - 0.000001:
			index += 1
		if index < keys.size() and absf(float(keys[index][0]) - at) <= 0.000001:
			keys[index][1] = value
		else:
			keys.insert(index, [at, value, "linear"])
		if prop == channel:
			next_key = index
	if next_key != selected_key:
		selected_key = next_key
		_rebuild()
	elif _mask_key_field != null:
		var key: Array = track.keys[channel][selected_key]
		_mask_key_field.set_value_no_signal(float(key[1]))
		_mask_key_picker.set_item_text(_mask_key_picker.selected, "%.2f 秒　%s" % [Cuts.key_origin(track) + float(key[0]), str(key[1])])
	_sync_mask_inputs(track)
	_changed("マスクの範囲を変更", before)


# 高い発生数でも数値の入力中に粒を作り直さず、「反映」でまとめて更新する。
func _gpu_particle_settings(track: Dictionary) -> void:
	var draft: Dictionary = track.gpu.duplicate(true)
	var emitter: Dictionary = draft.get_or_add("emitter", {})
	var maps: Dictionary = emitter.get_or_add("maps", {})
	var wipe: Dictionary = emitter.get("wipe", {}).duplicate()
	var attach: Dictionary = draft.get("attach", {}).duplicate()
	var kids: Dictionary = draft.get("children", {}).duplicate()
	var floor_settings: Dictionary = draft.get_or_add("floor", {})
	var advanced := TextEdit.new()
	var source := {"path": track.get("source", "")}
	var selection := {"id": ""}
	var preset := _pick("粒子の見本", GpuPresets.LABELS, "", _set_gpu_value.bind(selection, "id"))
	preset.name = &"GpuPreset"
	var use_preset := _button(_fields, "見本を使う", func():
		var settings := GpuPresets.make(selection.id)
		if not settings.is_empty():
			_apply_gpu_preset(track, settings))
	use_preset.name = &"GpuPresetApply"
	use_preset.disabled = true
	preset.item_selected.connect(func(i: int): use_preset.disabled = i == 0)
	var apply_slot := _fields.get_child_count()
	var problem := _label(_canvas.gpu_band_problem(track.id))
	problem.name = &"GpuProblem"
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var curves := GpuCurves.new()
	curves.name = &"GpuCurves"
	var curve_toggle := Button.new()
	curve_toggle.name = &"GpuCurveToggle"
	curve_toggle.text = "曲線と色の途中点を開く"
	_fields.add_child(curve_toggle)
	curve_toggle.toggle_mode = true
	curve_toggle.toggled.connect(func(open: bool):
		curves.visible = open
		curve_toggle.text = "曲線と色の途中点を閉じる" if open else "曲線と色の途中点を開く"
		var scroll := _inspector.contents
		if open and scroll != null:
			scroll.ensure_control_visible.call_deferred(curves))
	_fields.add_child(curves)
	curves.hide()
	curves.build(draft, float(draft.get("duration", 1.0)), func():
		if not problem.text.is_empty():
			problem.text = "")
	var behavior := _pick("発生のしかた", {"continuous": "一定時間出す", "explode": "一度に出す"},
		draft.get("behavior", "continuous"), _set_gpu_value.bind(draft, "behavior"))
	behavior.item_selected.connect(func(_index: int): curves.refresh_duration())
	var source_kinds := {"point": "点", "box": "四角", "ellipse": "楕円", "line": "線",
		"grid": "格子", "image": "元の絵（PNG）", "text": "文字", "object": "舞台の物（帯）"}
	var source_pick := _pick("発生源", source_kinds, emitter.get("kind", "point"),
		_set_gpu_value.bind(emitter, "kind"))
	source_pick.name = &"GpuSource"
	var image_start := _fields.get_child_count()
	_gpu_png_field("発生源のPNG", source, "path")
	var text_start := _fields.get_child_count()
	var text_options: Dictionary = emitter.get_or_add("text", {"value": "星の門", "size": 96.0})
	_gpu_text_fields(text_options)
	var object_start := _fields.get_child_count()
	# 舞台の物（帯）：今の絵の形から粒を出す帯を選ぶ（パーティクル拡張②）。
	_pick("発生源にする帯", _gpu_link_choices(track, true, String(emitter.get("target", ""))),
		String(emitter.get("target", "")), _set_gpu_value.bind(emitter, "target")).name = &"GpuObjectTarget"
	var source_end := _fields.get_child_count()
	var image_fields := _fields.get_children().slice(image_start, text_start)
	var text_fields := _fields.get_children().slice(text_start, object_start)
	var object_fields := _fields.get_children().slice(object_start, source_end)
	var sync_fields := func(kind: String):
		for field: Control in image_fields:
			field.visible = kind == "image"
		for field: Control in text_fields:
			field.visible = kind == "text"
		for field: Control in object_fields:
			field.visible = kind == "object"
	sync_fields.call(emitter.get("kind", "point"))
	source_pick.item_selected.connect(func(i: int):
		sync_fields.call(source_kinds.keys()[i])
		curves.refresh_duration())
	_number("発生源の幅（四角・楕円・格子）", emitter.get("width", 120.0), 0.0, 4096.0,
		_set_gpu_value.bind(emitter, "width"), 1.0)
	_number("発生源の高さ（四角・楕円・格子）", emitter.get("height", 60.0), 0.0, 4096.0,
		_set_gpu_value.bind(emitter, "height"), 1.0)
	_number("画像を調べる間隔（画素）", emitter.get("step", 1), 1.0, 4096.0,
		_set_gpu_value.bind(emitter, "step"), 1.0)
	# 付いていく先（パーティクル拡張④）：帯の原点を、その帯の位置（＋ずれ）に置く。出た粒は置いていかれる。
	_pick("付いていく先", _gpu_link_choices(track, false, String(attach.get("target", ""))),
		String(attach.get("target", "")), _set_gpu_value.bind(attach, "target")).name = &"GpuAttachTarget"
	_number("付いていく先からのずれ X", attach.get("x", 0.0), -4096.0, 4096.0,
		_set_gpu_value.bind(attach, "x"), 1.0).name = &"GpuAttachX"
	_number("付いていく先からのずれ Y", attach.get("y", 0.0), -4096.0, 4096.0,
		_set_gpu_value.bind(attach, "y"), 1.0).name = &"GpuAttachY"
	for field: Array in [
		["rate", "1秒あたりの数", 100.0, 0.0, 200000.0, 1.0],
		["count", "一度に出す数", 500.0, 0.0, 200000.0, 1.0],
		["duration", "発生を続ける秒数", 1.0, 0.0, 600.0, 0.01],
		["life", "粒が残る秒数", 1.5, 0.01, 120.0, 0.01],
		["size", "粒の大きさ", 4.0, 0.1, 512.0, 0.1],
		["velocity", "初速", 120.0, 0.0, 100000.0, 1.0],
		["angle", "方向の角度", 0.0, -360.0, 360.0, 1.0],
		["gravity", "重力", 0.0, -100000.0, 100000.0, 1.0]]:
		var control := _number(field[1], draft.get(field[0], field[2]), field[3], field[4],
			_set_gpu_value.bind(draft, field[0]), field[5])
		if field[0] in ["duration", "rate"]:
			control.value_changed.connect(func(_value: float): curves.refresh_duration())
	_pick("飛ぶ向き", {"uniform": "全方向", "directional": "角度で指定", "bidirectional": "両方向",
		"disc": "円盤", "outwards": "外へ", "inwards": "内へ", "sphere": "球状"},
		draft.get("direction", "uniform"), _set_gpu_value.bind(draft, "direction"))
	_pick("粒の形", {"square": "四角", "circle": "丸", "sphere": "球", "glow": "光", "star": "星", "sprite": "PNG"},
		draft.get("shape", "square"), _set_gpu_value.bind(draft, "shape"))
	var base_color := _color_input("粒の色", draft.get("color", "#ffffffff"), _set_gpu_value.bind(draft, "color"))
	base_color.color_changed.connect(func(_color: Color): curves.refresh_duration())
	_gpu_png_field("粒のPNG（元の絵は source）", draft, "sprite")
	_gpu_png_field("明るさの順や大きさに使うPNG", maps, "image")
	_pick("画像から粒が出る順", {"none": "指定なし", "bright_first": "明るい所から", "dark_first": "暗い所から"},
		maps.get("birth", "none"), _set_gpu_value.bind(maps, "birth"))
	_number("明るさによる大きさの変化（%）", maps.get("size", 0.0), 0.0, 100.0,
		_set_gpu_value.bind(maps, "size"), 1.0)
	var wipe_on := CheckButton.new()
	wipe_on.text = "粒が出た所から元絵を消す"
	wipe_on.button_pressed = not wipe.is_empty()
	_fields.add_child(wipe_on)
	_number("消える向き（度）", wipe.get("angle", 90.0), -360.0, 360.0, _set_gpu_value.bind(wipe, "angle"), 1.0)
	_number("消え終わるまで（秒）", wipe.get("duration", 1.0), 0.0, 600.0, _set_gpu_value.bind(wipe, "duration"))
	_gpu_force_fields(draft)
	_pick("床での粒の動き", {"none": "床なし", "bounce": "跳ね返る", "slide": "滑る", "stick": "止まる", "kill": "消える"},
		floor_settings.get("mode", "none"), _set_gpu_value.bind(floor_settings, "mode"))
	_number("発生位置から床まで（px、下が正）", floor_settings.get("y", 200.0), -4096.0, 4096.0,
		_set_gpu_value.bind(floor_settings, "y"), 1.0)
	var child := _pick("子の粒", {"none": "なし", "trail": "尾", "end": "消える時", "bounce": "床で跳ねた時"},
		kids.get("mode", "none"), _set_gpu_value.bind(kids, "mode"))
	child.name = &"GpuChildEmission"
	_number("子の粒の数（尾は1秒あたり）", 20.0 if kids.is_empty() else kids.get("rate" if kids.get("mode") == "trail" else "count", 20.0),
		1.0, 1000.0, func(value: float): kids.merge({"count": value, "rate": value}, true), 1.0)
	var apply := _button(_fields, "GPU粒子の設定を反映", func():
		if wipe_on.button_pressed and wipe.is_empty():
			wipe["duration"] = 1.0
		emitter["wipe"] = wipe if wipe_on.button_pressed else {}
		if emitter.get("kind") == "object":
			emitter.get_or_add("target", "")
		else:
			emitter.erase("target")
		if String(attach.get("target", "")).is_empty():
			draft.erase("attach")
		else:
			draft["attach"] = attach
		if emitter.get("kind") in ["box", "ellipse", "grid"]:
			emitter.get_or_add("width", 120.0)
			emitter.get_or_add("height", 60.0)
		draft["children"] = {} if kids.get("mode", "none") == "none" else kids
		# 使っていない台本に項目を増やさない。
		if draft.get("forces", []).is_empty():
			draft.erase("forces")
		if _apply_gpu_settings(track, draft, source.path, problem) and advanced.visible:
			advanced.text = JSON.stringify(track.gpu, "\t"))
	apply.name = &"GpuApply"
	_fields.move_child(apply, apply_slot)
	_button(_fields, "画像を読み直す", func():
		_changed("GPU粒子の画像を読み直す", _edit_view(), true)
		problem.text = _canvas.gpu_band_problem(track.id))
	advanced.name = &"GpuAdvancedSettings"
	advanced.custom_minimum_size.y = 180
	advanced.hide()
	_fields.add_child(advanced)
	var advanced_apply := _button(_fields, "詳細設定を反映", func():
		var parsed: Variant = JSON.parse_string(advanced.text)
		if parsed is Dictionary:
			if _apply_gpu_settings(track, parsed, source.path, problem):
				_rebuild.call_deferred()
		else:
			problem.text = "詳細設定のJSONを読み取れません。")
	advanced_apply.name = &"GpuAdvancedApply"
	advanced_apply.hide()
	_button(_fields, "詳細設定（JSON）を表示", func():
		if not advanced.visible:
			advanced.text = JSON.stringify(track.gpu, "\t")
		advanced.visible = not advanced.visible
		advanced_apply.visible = advanced.visible)


# 発生源・付いていく先に選べる帯（段の番号と名前）。自分自身は出さない。今の値が一覧に無ければ「参照切れ」で残す。
func _gpu_link_choices(track: Dictionary, object_only: bool, current: String) -> Dictionary:
	var choices := {"": "帯を選ぶ" if object_only else "なし"}
	for other: Dictionary in shot.tracks:
		if other.id == track.id or other.get("kind") not in Cuts.GPU_ATTACH_KINDS:
			continue
		if object_only and other.kind != "portrait":
			continue
		choices[other.id] = "段%d %s" % [Layers.of(shot, other), _object_label(other)]
	if not choices.has(current):
		choices[current] = "参照切れ（%s）" % current
	return choices


# 見本を帯へ反映する。再選択で設定や素材を戻せるよう、履歴に残す。
func _apply_gpu_preset(track: Dictionary, settings: Dictionary) -> void:
	var before := _edit_view()
	track.gpu = settings
	track.source = ""
	_changed("GPU粒子の見本を反映", before)
	_rebuild.call_deferred()


# 入力した文字だけで元絵を作る。外部書体は作品の素材として運べる。
func _gpu_text_fields(options: Dictionary) -> void:
	_label("粒にする文字")
	var input := TextEdit.new()
	input.name = &"GpuSourceText"
	input.custom_minimum_size.y = 62.0
	input.text = options.get("value", "")
	input.text_changed.connect(func(): options["value"] = input.text)
	_fields.add_child(input)
	_pick("書体", {"regular": "標準", "bold": "太字", "mono": "等幅"},
		options.get("style", "regular"), _set_gpu_value.bind(options, "style")).name = &"GpuFontChoice"
	_number("文字の大きさ（px）", options.get("size", 96), 8.0, 256.0,
		_set_gpu_value.bind(options, "size"), 1.0)
	_color_input("文字の色", options.get("color", "#ffffffff"), _set_gpu_value.bind(options, "color"))
	var field := _text("外部書体（任意）", options.get("font", ""), _set_gpu_value.bind(options, "font"))
	field.tooltip_text = "同じ字形を別の端末でも使うには、書体ファイルを選び、作品と一緒に書き出してください。"
	_button(_fields, "書体ファイルを選ぶ…", func():
		var chooser := FileDialog.new()
		chooser.title = "文字の書体"
		chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		chooser.access = FileDialog.ACCESS_FILESYSTEM
		chooser.filters = PackedStringArray(["*.ttf,*.otf,*.ttc ; 書体"])
		chooser.file_selected.connect(func(path: String):
			options["font"] = ProjectSettings.localize_path(path)
			if is_instance_valid(field):
				field.text = options["font"]
			chooser.queue_free())
		chooser.canceled.connect(chooser.queue_free)
		add_child(chooser)
		chooser.popup_centered_ratio(0.65))


# 力の場（引き寄せ・渦・押し出し）の欄。行の増減は写しだけを変え、「反映」で粒に効く。
func _gpu_force_fields(draft: Dictionary) -> void:
	_label("力の場")
	var note := _label("強さ：引き寄せ・押し出しは1秒あたりの割合、渦は1秒に回る角度（度、正で時計回り）。範囲 0 は制限なし。")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var rows := VBoxContainer.new()
	rows.name = &"GpuForces"
	_fields.add_child(rows)
	var add := _button(_fields, "力の場を足す", _add_gpu_force.bind(draft, rows))
	add.name = &"GpuForceAdd"
	_fill_gpu_force_rows(draft, rows)


func _add_gpu_force(draft: Dictionary, rows: VBoxContainer) -> void:
	var forces: Array = draft.get_or_add("forces", [])
	if forces.size() >= Cuts.Gpu.MAX_FORCES:
		return
	forces.append({"kind": "attract", "x": 0.0, "y": 0.0, "strength": 1.0, "radius": 0.0, "pull": 0.0})
	_fill_gpu_force_rows(draft, rows)


func _remove_gpu_force(draft: Dictionary, rows: VBoxContainer, index: int) -> void:
	(draft.forces as Array).remove_at(index)
	_fill_gpu_force_rows(draft, rows)


func _fill_gpu_force_rows(draft: Dictionary, rows: VBoxContainer) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	var forces: Array = draft.get("forces", [])
	var add := rows.get_parent().find_child("GpuForceAdd", false, false) as Button
	if add != null:
		add.disabled = forces.size() >= Cuts.Gpu.MAX_FORCES
	var kinds := {"attract": "引き寄せ", "vortex": "渦", "repel": "押し出し"}
	for i in forces.size():
		var force: Dictionary = forces[i]
		var head := HBoxContainer.new()
		rows.add_child(head)
		var kind := OptionButton.new()
		kind.name = "GpuForceKind%d" % i
		kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for id: String in kinds:
			kind.add_item(kinds[id])
		kind.select(kinds.keys().find(force.get("kind", "attract")))
		kind.item_selected.connect(_set_gpu_force_kind.bind(force, kinds.keys()))
		head.add_child(kind)
		_button(head, "消す", _remove_gpu_force.bind(draft, rows, i)).name = "GpuForceRemove%d" % i
		var grid := GridContainer.new()
		grid.columns = 2
		rows.add_child(grid)
		for field: Array in [["x", "X", -100000.0, 100000.0, 1.0], ["y", "Y", -100000.0, 100000.0, 1.0],
				["strength", "強さ", -100000.0, 100000.0, 0.1], ["radius", "範囲", 0.0, 100000.0, 1.0],
				["pull", "吸い込み（渦）", 0.0, 1000.0, 0.1]]:
			var title := Label.new()
			title.text = field[1]
			grid.add_child(title)
			var input := _number_input(float(force.get(field[0], 0.0)), field[2], field[3],
				_set_gpu_value.bind(force, field[0]), field[4])
			input.name = "GpuForce%s%d" % [String(field[0]).capitalize(), i]
			input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(input)


func _set_gpu_force_kind(index: int, force: Dictionary, ids: Array) -> void:
	force["kind"] = ids[index]


# 値は編集中の写しだけに書く。
func _set_gpu_value(value: Variant, owner: Dictionary, key: String) -> void:
	owner[key] = value


# 画像は既存の作品の素材確認と同じファイル参照にする。
func _gpu_png_field(title: String, owner: Dictionary, key: String) -> void:
	var field := _text(title, owner.get(key, ""), _set_gpu_value.bind(owner, key))
	_button(_fields, "PNGを選ぶ…", func():
		var chooser := FileDialog.new()
		chooser.title = title
		chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		chooser.access = FileDialog.ACCESS_FILESYSTEM
		chooser.filters = PackedStringArray(["*.png ; PNG"])
		chooser.file_selected.connect(func(path: String):
			owner[key] = ProjectSettings.localize_path(path)
			if is_instance_valid(field):
				field.text = owner[key]
			chooser.queue_free())
		chooser.canceled.connect(chooser.queue_free)
		add_child(chooser)
		chooser.popup_centered_ratio(0.65))


# 間違った設定は現在の帯に書き込まず、理由を欄に残す。
func _apply_gpu_settings(track: Dictionary, draft: Dictionary, source: String, problem: Label) -> bool:
	var error := Cuts.Gpu.validate(draft)
	if error.is_empty() and (not Cuts.Gpu.png_path(source)
			or (draft.get("emitter", {}).get("kind") == "image" and source.is_empty())):
		error = "発生源のPNGを選んでください。"
	if not error.is_empty():
		problem.text = error
		return false
	var before := _edit_view()
	track.gpu = draft.duplicate(true)
	track.source = source
	if time < float(track.start) or time >= float(track.end):
		time = float(track.start)
	_changed("GPU粒子の設定を反映", before)
	problem.text = _canvas.gpu_band_problem(track.id)
	return true


func _choose_asset(track: Dictionary) -> void:
	var chooser := FileDialog.new()
	chooser.title = "演出に使う素材"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	if track.kind == "background" or track.kind == "portrait":
		var patterns := PackedStringArray()
		for extension in Canvas.IMAGE_EXTENSIONS:
			patterns.append("*." + extension)
		chooser.add_filter(",".join(patterns), "画像")
		if track.kind == "portrait":
			chooser.add_filter("*.json", "動きの文書")
	elif track.kind == "audio":
		chooser.filters = PackedStringArray([Canvas.audio_file_filter()])
	chooser.file_selected.connect(func(path: String):
		var source := ProjectSettings.localize_path(path)
		if track.kind == "audio" and Canvas.probe_audio_length(source) < 0.0:
			_rebuild()
			_label(Canvas.ExternalAudio.MISSING_PROBLEM if Canvas.missing_audio_decoder(source) \
				else "音声を開けませんでした。選択した音声の形式と長さを確認してください。")
		else:
			var problem := Canvas.asset_problem(track.kind, path)
			if problem.is_empty():
				track.source = source
				_rebuild()
				_changed("素材ファイルを変更")
			else:
				# 読めない素材では、今の素材・キー・編集履歴を変えない（#1199 #1202）。
				_rebuild()
				_label(problem)
		chooser.queue_free())
	chooser.canceled.connect(chooser.queue_free)
	add_child(chooser)
	chooser.popup_centered_ratio(0.65)


func _changed(label: String, before: Dictionary = {}, reload_assets := false) -> void:
	_inspector_cache.live_dirty = true
	_preview_row.parent_overlay.invalidate()
	var active := _current()
	if not _wav_drop_seed.is_empty() and active.get("kind") == "audio" \
			and label in ["素材ファイルを変更", "音声素材を変更"]:
		_canvas._sounds.erase(_wav_drop_seed.source)
		_wav_drop_seed = {}
		_timeline._reset_wav_view()
	if active.get("kind") == "text":
		var style_row := _fields.get_node_or_null("StoryPropertyRows/StoryTextStyle")
		if style_row:
			style_row.get_node("StoryText_decoration").select(preload("cutscene_text_style.gd").decoration_index(active))
			var fallback := 0 if active.get("properties", {}).get("align") == "left" else 4
			style_row.get_node("StoryText_anchor").select(int(active.get("text_style", {}).get("anchor", fallback)))
	if before.is_empty():
		before = _edit_view()
	var preview := _resolved_preview()
	if reload_assets:
		# 同じ名前でPNGを差し替えた場合も、前の画像の写しを破棄する。
		_canvas.present(preview)
		_feed_wav_preview()
	else:
		_canvas.shot = preview
	_sync_timeline()
	_refresh_audio_source_end()
	seek(time)
	_queue_edit(label, before)


func _queue_edit(label: String, before: Dictionary) -> void:
	if _group_view.is_empty():
		_record_edit(label, before)
	else:
		_group_label = label


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	_fields.add_child(label)
	return label


# 再生やトラック追加の並びから、現在の演出の履歴を操作する。
func _build_history_controls(bar: Control) -> void:
	_undo_button = _button(bar, "元に戻す", undo_edit)
	_undo_button.name = &"StoryHistoryUndo"
	_redo_button = _button(bar, "やり直す", redo_edit)
	_redo_button.name = &"StoryHistoryRedo"
	_history_menu = MenuButton.new()
	_history_menu.name = &"StoryHistoryList"
	_history_menu.text = "履歴"
	_history_menu.tooltip_text = "操作を選ぶと、その直後の状態に戻ります。"
	bar.add_child(_history_menu)
	_history_menu.about_to_popup.connect(_populate_history_menu)
	_history_menu.get_popup().id_pressed.connect(restore_edit_history_position)
	_history_status = Label.new()
	_history_status.name = &"StoryHistoryStatus"
	bar.add_child(_history_status)
	history_changed.connect(_sync_history_controls)
	_sync_history_controls()


# 直前と次の操作名をボタンの説明に出し、変更の有無を知らせる。
func _sync_history_controls() -> void:
	var history := get_edit_history()
	var labels: Array = history.labels
	var position: int = history.position
	_action_state(_undo_button, "元に戻せる操作がありません。" if not can_undo_edit() else "", "元に戻す（Ctrl+Z）")
	_action_state(_redo_button, "やり直せる操作がありません。" if not can_redo_edit() else "", "やり直す（Ctrl+Shift+Z / Ctrl+Y）")
	_action_state(_history_menu, "まだ履歴がありません。" if labels.is_empty() else "", "操作を選ぶと、その直後の状態に戻ります。")
	if position > 0:
		_undo_button.tooltip_text += "　" + String(labels[position - 1])
	if position < labels.size():
		_redo_button.tooltip_text += "　" + String(labels[position])
	_history_status.text = "未保存" if is_edit_dirty() else ""
	_history_status.tooltip_text = "この演出に未保存の変更があります。"


# 履歴の先頭と各操作後の状態を並べ、今表示している位置に印を付ける。
func _populate_history_menu() -> void:
	var history := get_edit_history()
	var popup := _history_menu.get_popup()
	popup.clear()
	popup.add_radio_check_item("履歴の先頭", 0)
	for label: String in history.labels:
		popup.add_radio_check_item(label, popup.item_count)
	popup.set_item_checked(history.position, true)


# タイムライン自身がフォーカスを持つときだけ、専用の編集キーを受け取る。
func _timeline_shortcut(event: InputEventKey) -> bool:
	event = Shortcuts.translate(event)  # #1563 設定で変えたキーを既定のキーへ読み替える
	if event == null:
		return true  # 割り当てを外した既定のキーは、ここで止めて何もしない
	if EffectMenu.shortcut(self, event, _timeline.get_window()):
		return true
	if MediaKeys.apply(self, event):
		return true
	if event.alt_pressed:
		return false
	if event.is_command_or_control_pressed():
		if event.keycode == KEY_G and _display == 0 and _key_selection.is_empty():
			_group_bands(event.shift_pressed)
			return true
		if not event.shift_pressed and _display == 0:
			if event.keycode in [KEY_C, KEY_X, KEY_D] and _key_selection.is_empty() and not _command_track().is_empty():
				match event.keycode:
					KEY_C: _copy_bands()
					KEY_X: _remove_bands(true)
					KEY_D: _duplicate_bands()
				return true
			if event.keycode == KEY_V and _last_copy_was_bands:
				_paste_bands()
				return true
		if not event.shift_pressed and event.keycode == KEY_SPACE and not _play.disabled:
			_toggle()
			return true
		return false
	if not event.shift_pressed and event.keycode in [KEY_PERIOD, KEY_COMMA] and _display == 0:
		return ObjectSelection.apply(self, ObjectSelection.Mode.LATER if event.keycode == KEY_PERIOD else ObjectSelection.Mode.EARLIER)
	if event.keycode == KEY_TAB and _display == 0:
		if event.echo:
			return ObjectSelection.available(self, ObjectSelection.Mode.HERE)
		return ObjectSelection.apply(self, ObjectSelection.Mode.PREVIOUS if event.shift_pressed else ObjectSelection.Mode.NEXT)
	if event.keycode == KEY_P and _display == 0:
		var command := "オブジェクトの中間点を削除" if event.shift_pressed else "オブジェクトの中間点を追加"
		if BandPoints.available(self, command):
			BandPoints.activate(self, command)
		return true
	if event.shift_pressed:
		if _display == 0 and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END]:
			pause()
			_timeline.frame_range.begin(_timeline)
			var at := time + (-1.0 if event.keycode == KEY_LEFT else 1.0) / MARKER_FPS
			if event.keycode in [KEY_HOME, KEY_END]:
				at = 0.0 if event.keycode == KEY_HOME else float(shot.duration)
			_timeline.frame_range.move(_timeline, at)
			return true
		if _display != 1 or event.keycode != KEY_P:
			return false
		var track := _current()
		var index := selected_key
		if index < 0 and not track.is_empty() and _time_in_track(track, time):
			var at := time - Cuts.key_origin(track)
			var keys: Array = track.get("keys", {}).get(channel, [])
			index = keys.find_custom(func(key: Array) -> bool:
				return absf(float(key[0]) - at) <= KeyTools.TIME_EPSILON)
		_remove_channel_key(index)
		return true
	match event.keycode:
		KEY_LEFT, KEY_RIGHT:
			_step_timeline_frame(-1 if event.keycode == KEY_LEFT else 1)
		KEY_HOME, KEY_END:
			pause()
			seek_display(0.0 if event.keycode == KEY_HOME else float(shot.duration))
		KEY_F2:
			if _display != 0 or not _key_selection.is_empty() or _command_track().is_empty() or _command_track().get("locked", false):
				return false
			_rename_object(_command_track())
		KEY_DELETE:
			if _display != 0 or not _key_selection.is_empty() or _command_track().is_empty():
				return false
			_remove_bands(false)
		KEY_S:
			_split_current_track()
		KEY_P:
			if _display != 1:
				return false
			_add_toolbar_key()
		_:
			return false
	return true


# 入力欄自身の取り消しを優先し、演出パネル内で残ったキーだけ扱う。
func _unhandled_key_input(event: InputEvent) -> void:
	_panel_key_input(event, get_viewport())


# ウィンドウごとにフォーカスと処理済みの入力を管理する。
func _panel_key_input(event: InputEvent, viewport: Viewport) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var focus := viewport.gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus) or focus is LineEdit or focus is TextEdit:
		return
	event = Shortcuts.translate(event)  # #1563
	if event == null:
		return
	if EffectMenu.shortcut(self, event, viewport.get_window()) or MediaKeys.apply(self, event):
		viewport.set_input_as_handled()
		return
	if focus in [_timeline, _frame_table] and not (event.is_command_or_control_pressed() or event.alt_pressed or event.shift_pressed):
		if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			_timeline.frame_range.jump_custom(_timeline, "A", -1 if event.keycode == KEY_PAGEUP else 1)
			viewport.set_input_as_handled()
			return
		if event.keycode == KEY_SPACE and not _play.disabled:
			if _playing and _preview_clock.waiting:
				_toggle()
			else:
				_play_stop()
			viewport.set_input_as_handled()
			return
	if not event.is_command_or_control_pressed() or event.alt_pressed:
		return
	var handled := false
	if event.keycode == KEY_Z:
		handled = redo_edit() if event.shift_pressed else undo_edit()
	elif event.keycode == KEY_Y and not event.shift_pressed:
		handled = redo_edit()
	elif not event.shift_pressed and focus in [_timeline, _frame_table]:
		if event.keycode == KEY_C and not _key_copy.disabled:
			_copy_keys()
			handled = true
		elif event.keycode == KEY_V and not _key_paste.disabled:
			_paste_keys(false)
			handled = true
	if handled:
		viewport.set_input_as_handled()


# 無効なときは手順を、押せるときは操作の結果を同じ場所で読めるようにする。
func _action_state(button: BaseButton, reason: String, description: String) -> void:
	button.disabled = not reason.is_empty()
	button.tooltip_text = description if reason.is_empty() else reason


func _button(parent: Control, title: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _pick(title: String, items: Dictionary, value: String, callback: Callable) -> OptionButton:
	_label(title)
	var options := OptionButton.new()
	var ids := items.keys()
	for id in ids:
		options.add_item(items[id])
	options.select(ids.find(value))
	options.item_selected.connect(func(i: int): callback.call(ids[i]))
	_fields.add_child(options)
	return options


func _value(title: String, value: Variant, callback: Callable) -> void:
	var track := _current()
	var prop := channel
	var track_kind: String = track.get("kind", "")
	if _position_panel_origin(track, prop) != 0.0 and (value is float or value is int):
		var stored := float(value)
		var limits := _panel_limits(track, prop, stored)
		var field := _number(title, _panel_value(track, prop, stored), limits[0], limits[1], func(shown: float):
			callback.call(_panel_input(track, prop, shown)), limits[2])
		var prefix := "StoryText" if track_kind == "text" else "StoryPosition"
		field.name = prefix + ("Key_" if title == "キーの値" else "Base_") + prop
		field.suffix = " px"
		field.tooltip_text = "画面の中央が 0 です。回転支点の中心X・中心Yは別の設定です。"
		field.get_line_edit().tooltip_text = field.tooltip_text
		return
	if REGION_EFFECTS.has(track_kind):
		var config: Dictionary = REGION_EFFECTS[track_kind]
		var spec: Array = config.fields[channel]
		var field := _number(title, value, spec[1], spec[2], callback, spec[3])
		field.suffix = config.units[channel]
		field.name = config.prefix + ("Key_" if title == "キーの値" else "Base_") + channel
	elif track_kind == "camera":
		var is_zoom := channel == "zoom"
		var field := _number(title, value,
			minf(value, Cuts.CAMERA_ZOOM_MIN) if is_zoom else -10000.0,
			maxf(value, Cuts.CAMERA_ZOOM_MAX) if is_zoom else 10000.0, callback, 0.001 if is_zoom else 0.01)
		if title == "キーの値":
			field.name = "StoryCameraKey_" + channel
			_camera_key_field = field
		else:
			field.name = "StoryCameraBase_" + channel
		field.suffix = "×" if is_zoom else "px"
	elif track_kind == "audio" and channel == "pan":
		var field := _number(title, value, -Cuts.AUDIO_PAN_LIMIT, Cuts.AUDIO_PAN_LIMIT, callback, 0.1)
		field.name = &"StoryAudioPanKey" if title == "キーの値" else &"StoryAudioPanBase"
		field.tooltip_text = "−100 は左、0 は中央、100 は右です。"
		field.get_line_edit().tooltip_text = field.tooltip_text
	elif track_kind == "text" or track_kind == "message_window":
		var prefix := "StoryTextKey_" if title == "キーの値" else "StoryTextBase_"
		var name := prefix + channel
		var spec_table: Dictionary = Cuts.TEXT_FIELDS if track_kind == "text" else Cuts.WINDOW_FIELDS
		if spec_table.has(channel):
			var spec: Array = spec_table[channel]
			var field := _number(title, value, spec[1], spec[2], callback, spec[3])
			field.name = name
			field.suffix = spec[4]
		elif Cuts.is_color_channel(channel):
			_color_input(title, value, callback, true).name = name
		else:
			var low := 0.0 if channel == "opacity" else -10000.0
			var high := 1.0 if channel == "opacity" else 10000.0
			_number(title, value, low, high, callback).name = name
	elif value is String:
		if Cuts.is_expression_motion_channel(channel):
			var options: Dictionary = _canvas.expression_motion_options(_current().get("source", ""))
			if not options.has(value):
				options[value] = value + "（素材にありません）"
			var selector := _pick(title, options, value, callback)
			selector.name = channel.to_pascal_case() + ("KeyValue" if title == "キーの値" else "BaseValue")
			selector.tooltip_text = "対応する「位置（%）」で、選んだ動きにキーのある骨の項目を動かします。"
		elif channel in ["expression", "mouth"]:
			var source := String(_current().get("source", ""))
			var options: Dictionary = _canvas.mouth_options(source) if channel == "mouth" else _canvas.expression_options(source)
			if not options.has(value):
				options[value] = value + "（素材にありません）"
			var selector := _pick(title, options, value, callback)
			if channel == "mouth":
				selector.name = "PortraitMouth" + ("KeyValue" if title == "キーの値" else "BaseValue")
		elif Cuts.is_color_channel(channel):
			_color_input(title, value, callback, true)
		else:
			_text(title, value, callback)
	elif Cuts.is_expression_progress_channel(channel):
		var field := _number(title, value, 0, 100, callback, 0.1)
		field.name = channel.to_pascal_case() + ("KeyValue" if title == "キーの値" else "BaseValue")
		field.suffix = "%"
	elif channel == "figure_outline_size":
		var field := _number(title, value, 0, Cuts.FIGURE_OUTLINE_MAX, callback)
		field.name = "FigureOutlineSize" + ("KeyValue" if title == "キーの値" else "BaseValue")
		field.suffix = "px"
	elif channel in ["strength", "silhouette"]:
		var field := _number(title, value, 0, 100, callback)
		var prefix := "Grayscale" if channel == "strength" else "PortraitSilhouette"
		field.name = prefix + ("KeyValue" if title == "キーの値" else "BaseValue")
		field.suffix = "%"
	elif Cuts.MASK_CHANNELS.has(channel):
		var bounds: Vector2 = Cuts.MASK_CHANNELS[channel]
		var field := _number(title, value, bounds.x, bounds.y, callback)
		field.suffix = "px"
		if title == "キーの値":
			field.name = "StoryMaskKey_" + channel
			_mask_key_field = field
		else:
			field.name = "StoryMaskBase_" + channel
			_mask_base_field = field
	elif channel == "opacity" and track_kind == Cuts.COMPOSITION:
		var field := _number(title, value, 0.0, 1.0, callback)
		field.name = "StoryCompositionOpacityKey" if title == "キーの値" else "StoryCompositionOpacity"
	elif track_kind == Cuts.COMPOSITION and Cuts.COMPOSITION_FIELDS.has(channel):
		var spec: Array = Cuts.COMPOSITION_FIELDS[channel]
		var field := _number(title, value, spec[1], spec[2], callback, spec[3])
		field.name = ("StoryCompositionKey_" if title == "キーの値" else "StoryCompositionBase_") + channel
		field.suffix = spec[4]
	elif channel == "size":
		var field := _number(title, value, Cuts.PARTICLE_SIZE.x, Cuts.PARTICLE_SIZE.y, callback)
		field.name = "ParticleSize" + ("KeyValue" if title == "キーの値" else "BaseValue")
		field.suffix = "px"
	else:
		_number(title, value, -10000, 10000, callback)


func _color_input(title: String, value: String, callback: Callable, active := false) -> ColorPickerButton:
	_label(title)
	var color := ColorPickerButton.new()
	color.color = Color(value)
	color.color_changed.connect(func(c: Color): callback.call("#" + c.to_html()))
	color.picker_created.connect(func():
		var gesture := ColorGesture.new()
		gesture.pointer_input = _pointer_edit_input.bind(color)
		color.get_picker().add_child(gesture))
	color.popup_closed.connect(func():
		if _pointer_owner == color:
			_finish_pointer_edit(_pointer_gesture))
	_fields.add_child(color)
	_color_panel.offer_color(color, title, active)
	return color


func _text(title: String, value: String, callback: Callable) -> LineEdit:
	_label(title)
	var field := LineEdit.new()
	field.text = value
	field.text_changed.connect(callback)
	_fields.add_child(field)
	return field


func _number(title: String, value: float, minimum: float, maximum: float, callback: Callable, step := 0.01) -> SpinBox:
	_label(title)
	var field := _number_input(value, minimum, maximum, callback, step)
	_fields.add_child(field)
	return field


# 時間の欄：秒の欄とフレームの欄を並べ、片方を変えるともう片方が追従する（保存は秒のまま）。
# 返すのは秒の欄。フレームの欄は <名前>Frames。コードから値を直したときは _sync_frames を呼ぶ。
func _number_with_frames(title: String, value: float, minimum: float, maximum: float, callback: Callable,
		step := 0.01, field_name: StringName = &"") -> SpinBox:
	_label(title)
	var row := HBoxContainer.new()
	_fields.add_child(row)
	return _add_time_pair(row, value, minimum, maximum, callback, step, field_name)


func _add_time_pair(parent: Control, value: float, minimum: float, maximum: float, callback: Callable,
		step := 0.01, field_name: StringName = &"") -> SpinBox:
	var seconds := _number_input(value, minimum, maximum, Callable(), step)
	var frames := _number_input(float(Units.to_frames(value, MARKER_FPS)), float(Units.to_frames(minimum, MARKER_FPS)),
		float(Units.to_frames(maximum, MARKER_FPS)), Callable(), 1.0)
	seconds.value_changed.connect(_time_seconds_changed.bind(seconds, callback))
	frames.value_changed.connect(_time_frames_changed.bind(seconds, callback))
	seconds.suffix = "秒"
	frames.suffix = "フレーム"
	frames.tooltip_text = "1秒を60フレームとして指定します。秒の欄と連動します。"
	seconds.set_meta("frames_field", frames)
	if field_name != &"":
		seconds.name = field_name
		frames.name = StringName(String(field_name) + "Frames")
	parent.add_child(seconds)
	parent.add_child(frames)
	return seconds


func _time_seconds_changed(value: float, seconds: SpinBox, callback: Callable) -> void:
	seconds.remove_meta("exact_seconds")
	callback.call(value)
	_sync_frames(seconds)


func _time_frames_changed(value: float, seconds: SpinBox, callback: Callable) -> void:
	var exact := Units.from_frames(roundi(value), MARKER_FPS)
	seconds.set_value_no_signal(exact)
	seconds.set_meta("exact_seconds", exact)  # 秒の欄は刻みで丸まるので、フレームで入れた値は別に覚える
	callback.call(exact)
	_sync_frames(seconds)


# 秒の欄の値・範囲に、フレームの欄を合わせる（signal は出さない）。
func _sync_frames(seconds: SpinBox) -> void:
	var frames: SpinBox = seconds.get_meta("frames_field", null)
	if frames == null:
		return
	frames.min_value = float(Units.to_frames(seconds.min_value, MARKER_FPS))
	frames.max_value = float(Units.to_frames(seconds.max_value, MARKER_FPS))
	frames.set_value_no_signal(float(Units.to_frames(seconds.value, MARKER_FPS)))


# 秒の欄の値。フレームで入れた直後は、丸めない フレーム/60 を返す。
func _time_value(seconds: SpinBox) -> float:
	return float(seconds.get_meta("exact_seconds", seconds.value))


func _set_time_pair_editable(seconds: SpinBox, enabled: bool) -> void:
	seconds.editable = enabled
	var frames: SpinBox = seconds.get_meta("frames_field", null)
	if frames != null:
		frames.editable = enabled


func _number_input(value: float, minimum: float, maximum: float, callback: Callable, step := 0.01) -> SpinBox:
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maxf(minimum, maximum)
	field.step = step
	field.value = value
	field.update_on_text_changed = false
	if callback.is_valid():
		field.value_changed.connect(callback)
	_watch_spin_edit(field)
	return field

# 作者の下見だけが、合流のため早く着いた本文の表示を一時的に保つ。
var _author_text_wait_state := 0
var _author_text_wait_index := -1
var _author_text_wait_stamp := {}


func _author_preview_text_arrival(at: float) -> Dictionary:
	if not _playing:
		_author_text_wait_state = 0
		_author_text_wait_stamp = {}
		return {}
	if at != _preview_clock.t:
		return {}
	var state_id := _preview_clock.get_instance_id()
	if state_id != _author_text_wait_state:
		_author_text_wait_state = state_id
		_author_text_wait_index = -1
		_author_text_wait_stamp = {}
	var index := _preview_clock.next_stop
	if _preview_clock.waiting and index != _author_text_wait_index:
		_author_text_wait_index = index
		_author_text_wait_stamp = _author_preview_wait_entry(index)
	if _author_text_wait_stamp.is_empty():
		return {}
	# 「続ける」と同じ時刻で文字を戻さず、自然な文字送りが追いついたら通常描画に任せる。
	var active := _preview_clock.waiting and index == _author_text_wait_index
	var just_released := not _preview_clock.waiting and index == _author_text_wait_index + 1
	if (not active and not just_released) or at >= float(_author_text_wait_stamp.natural_time):
		_author_text_wait_stamp = {}
	return _author_text_wait_stamp


func _author_preview_wait_entry(index: int) -> Dictionary:
	if index < 0 or index >= _preview_markers.size():
		return {}
	var marker: Dictionary = _preview_markers[index]
	if not marker.has("name") or marker.has("choice") or not marker.get("index") is int:
		return {}
	for track: Dictionary in shot.get("tracks", []):
		if track.get("kind") != "text" or track.id != marker.get("text"):
			continue
		var boundary: int = marker.index
		var points := Cuts.Message.text_stops(track)
		if boundary < 0 or boundary >= points.size():
			return {}
		var point: Dictionary = points[boundary]
		if not _author_preview_early_text_stop(marker, track, point):
			return {}
		var values: Dictionary = track.get("properties", {})
		var body := String(values.get("text", ""))
		var chars := int(point.chars)
		var whole := int(Cuts.Message.reveal_text(body, 0.0).count)
		return {"id": track.id, "body": body, "speed": float(values.get("reveal_speed", 0.0)),
			"start": float(track.start), "end": float(track.end),
			"natural_time": float(point.time), "visible": -1 if chars >= whole else chars}
	return {}


func _author_preview_early_text_stop(marker: Dictionary, track: Dictionary, point: Dictionary) -> bool:
	var marker_time := float(marker.time)
	var natural_time := float(point.time)
	return marker_time >= float(track.start) and natural_time > marker_time and natural_time - marker_time < Clock.SAME_STOP
