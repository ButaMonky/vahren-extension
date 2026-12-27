# 作業中の下見と戦略画面で共通の演出表示。
extends Control

const Cuts := preload("cutscene_sample.gd")
const ScriptControl := preload("cutscene_script_control.gd")
const ScriptSound := preload("cutscene_script_sound.gd")
const ScriptAssets := preload("cutscene_script_assets.gd")
const Pixels := preload("cutscene_script_pixels.gd")
const ScriptShader := preload("cutscene_script_shader.gd")
const ScriptAudio := preload("cutscene_script_audio.gd")
const ScriptInput := preload("cutscene_script_input.gd")
const Choice := preload("cutscene_choice.gd")
const ChoicePlay := preload("cutscene_choice_play.gd")
const IMAGE_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const ExternalAudio := preload("cutscene_external_audio.gd")
const AUDIO_EXTENSIONS := ["wav", "ogg", "mp3", "flac", "w64", "rf64"] + ExternalAudio.EXTENSIONS
const NATIVE_AUDIO_HEADERS := {"flac": "fLaC", "w64": "riff", "rf64": "RF64"}
const NATIVE_AUDIO_RATE := 48000
const NATIVE_AUDIO_BLOCK_FRAMES := 32768
const NATIVE_AUDIO_MAX_SECONDS := 600.0
const NATIVE_AUDIO_MAX_INPUT_BYTES := 256 * 1024 * 1024
const FrameClip := preload("cutscene_frame_clip.gd")
const VideoPlayback := preload("cutscene_video_playback.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigArt := preload("res://scripts/motion_rig_art.gd")
const Glow := preload("res://shaders/cutscene_region_glow.gdshader")
const Ripple := preload("res://shaders/cutscene_region_ripple.gdshader")
const Grayscale := preload("res://shaders/cutscene_region_grayscale.gdshader")
const LayerMask := preload("res://shaders/cutscene_layer_mask.gdshader")
const ClipGroup := preload("res://shaders/cutscene_clip_group.gdshader")
const OutlineHorizontal := preload("res://shaders/cutscene_outline_horizontal.gdshader")
const LayerBlend := preload("res://shaders/cutscene_layer_blend.gdshader")
const PainterBlend := preload("res://shaders/cutscene_painter_blend.gdshader")
const ObjectFilterChain := preload("cutscene_object_filter_chain.gd")
const ScriptRender := preload("cutscene_script_render.gd")
const CameraLights := preload("cutscene_camera_lights.gd")
const ObjectAlphaEffects := preload("cutscene_object_alpha_effects.gd")
const MASK_KINDS := ["rectangle", "ellipse", "png_alpha"]
const FRAME := Cuts.STAGE_SIZE
const MID := FRAME / 2.0
const FrameTiming := preload("res://scripts/map_anim_clip.gd")
const SOURCE_BASE := "res://data/strategy/scenario.json"
const GPU_HIDDEN_PARTICLE_LIMIT := 400000

const TextStyle := preload("cutscene_text_style.gd")
const TextFace := preload("cutscene_text_face.gd")
const TextMarkup := preload("cutscene_text_markup.gd")
const TEXT_FONT_SIZE := 44
const TEXT_LINE_SPACING := 50.0
const TEXT_SPEAKER_SIZE := 30
static var _text_font: SystemFont
var _text_layouts := {}
# 制御文字のある本文の文字ごとの置き場所（物の番号ごと）と、制御文字で選んだ書体。
var _rich_layouts := {}
var _rich_fonts := {}
var _dialogue_fonts: Dictionary[String, Font] = {}
var _message_styles := {}
var dialogue_hidden := false

var shot := {}
var seconds := 0.0
# スクリプト制御の input に渡すマウスの写し（#2673 段階7）。空は決まった値（書き出し・小さい絵・診断など）。
var input_snapshot := {}
# 遅れて追う効果の覚え（#2673 段階7c）。保存しない。
var follow_store := {}
# 画素の関数（#2673 段階3c）：この canvas だけの読み戻しの店。Canvas と PreviewCanvas で共有しない。
var _pixel_store := Pixels.Store.new()
# この採時で何番目の場面の文を動かしているか（シェーダーの量を描き手ごとに数える）。
var _sample_count := 0
# 止まった場面の採時し直し（3.6）：同じ時刻での回数、その時刻、直近の seek の再生中か・時計。
const PIXEL_RESAMPLE_LIMIT := 3
var _pixel_resamples := 0
var _pixel_resample_time := -1.0
var _pixel_resampling := false
var _last_playing := false
var _last_clock := {}
var _pose := {}
var _dialogue_frames: Array[Dictionary] = []
var _textures := {}
var _frame_timings: Dictionary = {}
var _rigs := {}
var _sounds := {}
# 編集窓だけが変更する試聴用の倍率。作品のミックスと出力バスは共有しない。
var monitor_gain := 1.0
var _playing := {}
# 台本の効果音（#2673 段階7e）。音の帯の _playing とは別に持つ（_sync_audio が帯に無い id を止めるため）。
const SCRIPT_SOUND_NAME_LIMIT := 5
const SCRIPT_SOUND_LIMIT := 32
const SCRIPT_SOUND_SECONDS := 30.0
const SCRIPT_SOUND_LOG_LIMIT := 256
# ファイルの長さの記憶：鍵 [場所, 変更時刻] → 秒。ログは同じ名前で1回だけ。
static var _script_sound_lengths := {}
static var _script_sound_warned := {}
var script_sound := false  # 台本の音を鳴らす画面だけ真
var script_sound_log: Array[Dictionary] = []  # 試験用。256 件まで
var _script_players := {}  # id → {player, name, volume, age}
var _script_sound_streams := {}
var _script_sound_requests: Array = []
var _script_sound_keys := {}  # 前の回に呼ばれた鍵
# 見えない入れ子の場面を飛ばした回も覚えを残す：子の道順 → その子が最後に呼んだ鍵。
var _script_sound_children := {}
var _script_sound_held: Array = []
var _script_sound_serial := 0
var _script_sound_time := -1.0
var _script_sound_dialogue_paused := false
var _script_sound_presenting := false
var _script_sound_quiet := 0
# 動画ファイルの物の再生器（帯ごと）。
var _videos: RefCounted
var _audio_origins := {}
var _camera_overview: Variant = null
var _audio_panners: Dictionary[Variant, AudioEffectPanner] = {}
# 音声フィルタ効果「モノラル化」用。定位のバスに一緒に置き、左右の差を消す（pan_pullout が 0 で左右が同じになる）。
var _audio_monos: Dictionary[Variant, AudioEffectStereoEnhance] = {}
# 効果（エコー・残響・音の高さ）を使う帯の覚え：{chain, stream, on}。on は効果のバスを作れたとき。
var _audio_fx: Dictionary[Variant, Dictionary] = {}
# 効果の部品のクラス名。試験は、部品が無い状態を作るために差し替える。
var audio_effect_class := Cuts.AudioEffects.NATIVE_CLASS
static var _audio_effect_notice_shown := false
# Settings sliders affect only game presentation, not authoring previews.
var apply_player_audio_settings := false
# 下見の再生速度（#1210）。動画の進みを合わせ、1倍以外では音を鳴らさない。
var preview_speed := 1.0
const PLAYER_AUDIO_SETTINGS := {"music": "bgm_volume", "sfx": "se_volume", "voice": "voice_volume"}
var _preview_hidden := {}
var _preview_muted := {}
var _preview_solo := ""
var _ripple_layer: Control
var _ripples: Array[Dictionary] = []
var _glow_layer: Control
var _glow_scene: SubViewport
var _glow_scene_output: TextureRect
var _opaque_glow_source := false
# カットシーン編集用。通常再生や素材のサムネイルとは背景を分ける。
var editor_backdrop := false
# 子演出は背景を透過したまま、字幕の補間だけを親から継承する。
var _smooth_subtitles := false
# 0はWindowSize。固定倍率は作品のピクセル数を基準にする。
var editor_percent := 0
var _glows: Array[Dictionary] = []
var _grayscale_buffer: BackBufferCopy
# 下の絵（スクリプト制御の load("framebuffer")、#2673 2h）：読む物の番号 → 下の段だけを描いた子画面。1コマ 4 個まで。
var _below := {}
var _below_dirty := {}
# ほかの段の物の絵（load("layer")・load("before")、#2673 2i）：「段|効果の後か」→ その段の物 1 つだけを描いた子画面。
var _layer_pictures := {}
var _layer_dirty := {}
const FRAME_READER_LIMIT := 4
var _grayscale_rect: ColorRect
var _grayscale_material: ShaderMaterial
var _texts: Control
var _window_painter: Control
var _choice_painter: Control
var _particle_texture: GradientTexture2D
var _particle_births := {}
var _bone_origins := Cuts.bone_origins(_rig)
var _particle_layer: Control
var _particle_outputs := {}
var _gpu_bands := {}
var _gpu_fonts := {}
# ボーンの人物を粒の発生源にするための絵の覚え。鍵は姿勢、値は {surface（描いている間だけ）, painted, texture, origin, problem, figure, stamp, used}。
# 子画面も一番上の画面（_gpu_root）の覚えを使い、絵が出来たら一番上が同じ時刻で描き直す。
var _gpu_figures := {}
var _gpu_root: Control
var _gpu_copies := {}  # ワイプで消える人物の「消えていく写し」を出せるか（帯と相手ごと）
var _particle_resolution := Vector2i.ZERO
var _particle_map_projector: Callable
var _particle_map_transform: Variant = null
var _particle_map_views := {}
var _particle_map_last_transform := Transform2D.IDENTITY
var _sprite_bank := ParticleSpriteBank.new()
var _sprite_tracks := {}
var _composition_layer: Control
var _portrait_layer: Control
var _portrait_outputs := {}
var _clip_groups := {}
var _uses_portrait_outputs := false
var _composition_outputs := {}
var _premultiplied: CanvasItemMaterial
var _foreground: Control
var _compositions := {}
var _composition_count := 0
const FrameBufferPreviewStage := preload("cutscene_preview_stage.gd")
var _frame_buffer_surface: SubViewport
var _frame_buffer_original: TextureRect
var _frame_buffer_copy: TextureRect
var _frame_buffer_id := ""
var _frame_buffer_shift := Vector2.ZERO
var _frame_buffer_draw_pose := {}
var _inside_composition := false
# 子画面の Canvas を作った親の Canvas。描画の範囲（_area）を親と揃えるのに使う。
var _area_host: Control = null
# 親が決めた子画面の範囲（子シーンが親より大きいとき、子シーンの枠まで広げた範囲）。空なら親の範囲。
var _given_area := Rect2()
# 子画面がシーン（演出の参照）を描くとき true。シーンの背景色を塗り、枠の外を切り取る。
# フィルタオブジェクトや画像合成のまとめた絵では、親と同じ舞台を描くので塗らない。
var scene_frame := false
var _scene_settings_seen: Array = []
# 作品の面（シーンの枠）の位置や大きさが変わったとき。編集画面の切り抜きが合わせ直す。
signal output_changed
# 一番上に置き、シーンの枠の外を下地の色で隠す（全画面・下見のとき）。
var _scene_mask: Control
var _draw_depth := {}
# 物の出力（_portrait_outputs）のうち、立ち絵・画像・図形・動画以外の種類（背景・テキスト・窓・選択肢・単色・粒子）。
# どの種類も同じ出力（描き手・描画面・フィルタ効果の並び・合成・重なり順）を通り、違うのは元の絵を描く一歩（_draw_object）だけ。
# 粒子はフィルタ効果が付いたときだけここを通る（付いていない粒子は、加算をまとめる粒子の出力のまま）。
const BAND_KINDS := ["background", "effect", "text", "message_window", "choice", "particle"]
# 背景・テキスト・窓の合成モード。帯ごとの描き手に付ける材質を、合成モードごとに1つ作って使い回す。
var _painter_blends := {}
const PAINTER_BLEND_KINDS := ["background", "text", "message_window"]
# 乗算：透明な部分は白として掛け、背後の色を変えない。
const MULTIPLY_CODE := "shader_type canvas_item;\nrender_mode unshaded, blend_mul;\n" \
	+ "void fragment() { COLOR = mix(vec4(1.0), vec4(COLOR.rgb, 1.0), COLOR.a); }\n"
# スクリーン：背後の色を読み、1−(1−前)(1−後) を透明さの分だけ重ねる。
const SCREEN_CODE := "shader_type canvas_item;\nrender_mode unshaded;\n" \
	+ "uniform sampler2D behind : hint_screen_texture, filter_nearest, repeat_disable;\n" \
	+ "void fragment() { vec3 d = texture(behind, SCREEN_UV).rgb; COLOR = vec4(COLOR.rgb + d - COLOR.rgb * d, COLOR.a); }\n"
# 上のオブジェクトでクリッピング：土台のIDごとに {base, clips}。clips は描く順。
var _upper_runs := {}
var _upper_base_of := {}
var _upper_holders := {}
const UPPER_CLIP_KINDS := ["background", "portrait", Cuts.FRAME_CLIP, "text", "message_window"]


func _ready() -> void:
	set_process(false)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 立ち絵、合成した子画面、画面全体の効果、テキストの順に描く。
	_portrait_layer = Control.new()
	_portrait_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait_layer)
	_composition_layer = Control.new()
	_composition_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_composition_layer.clip_contents = true
	_composition_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_composition_layer)
	_premultiplied = CanvasItemMaterial.new()
	_premultiplied.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	_foreground = Control.new()
	_foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foreground.draw.connect(_draw_foreground)
	add_child(_foreground)
	_ripple_layer = Control.new()
	_ripple_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ripple_layer)
	# 親で描いた背景と立ち絵を読み、その後にテキストを描く順番にする。
	_grayscale_buffer = BackBufferCopy.new()
	_grayscale_buffer.name = "GrayscaleBuffer"
	_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	add_child(_grayscale_buffer)
	_grayscale_material = ShaderMaterial.new()
	_grayscale_material.shader = Grayscale
	_grayscale_rect = ColorRect.new()
	_grayscale_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grayscale_rect.material = _grayscale_material
	_grayscale_rect.hide()
	add_child(_grayscale_rect)
	_glow_layer = Control.new()
	_glow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow_layer)
	_smooth_subtitles = _smooth_subtitles or editor_backdrop
	_texts = Control.new()
	_texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texts.draw.connect(_draw_texts)
	# 下見の字幕だけを滑らかに縮小し、会話窓と選択肢の画像は元の補間を保つ。
	if _smooth_subtitles:
		_window_painter = Control.new()
		_window_painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_window_painter.draw.connect(_draw_editor_windows)
		add_child(_window_painter)
		_texts.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_texts)
	if _smooth_subtitles:
		_choice_painter = Control.new()
		_choice_painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_choice_painter.draw.connect(_draw_editor_choices)
		add_child(_choice_painter)
	_scene_mask = Control.new()
	_scene_mask.name = "SceneMask"
	_scene_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene_mask.z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	_scene_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene_mask.draw.connect(_draw_scene_mask)
	add_child(_scene_mask)
	resized.connect(_on_resize)
	get_viewport().size_changed.connect(_sync_screen_effects)
	set_notify_transform(true)
	_refresh_frame()
	if not _pose.is_empty():
		seek(seconds)


# 分割した編集パネルが移動しても、画面効果の範囲とコピー元を合わせる。
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _grayscale_rect != null:
		_sync_screen_effects()


# 再生中の演出を閉じると音と一時バスを片付ける。
func _exit_tree() -> void:
	for id in _playing.keys():
		_stop_audio(id)
	_audio_origins.clear()
	stop_script_sounds()


func present(document: Dictionary) -> void:
	# 次の場面へ前の響きを持ち越さない。
	for id: Variant in _audio_fx.keys():
		if _audio_fx[id].on:
			_stop_audio(id)
	follow_store.clear()
	_pixel_store.clear()
	_pixel_resamples = 0
	_pixel_resample_time = -1.0
	# スクリプト制御の global（全部のスクリプトで共用の表）は、作品を出し直したときに空へ戻す。
	ScriptControl.clear_global()
	# 下見の編集の描き直しでは「呼び始め」の覚えを残す。
	if not editor_backdrop:
		_forget_script_sounds()
	if not script_sound:
		stop_script_sounds()
	_script_sound_streams.clear()
	ScriptAssets.clear()
	_drop_frame_buffer()
	_drop_below_pictures()
	_drop_layer_pictures()
	shot = Cuts.upgrade_layer_order(document)
	_keep_videos()
	_frame_timings.clear()
	_textures.clear()
	_rigs.clear()
	_bone_origins.clear()
	_sounds.clear()
	_particle_births.clear()
	_sprite_tracks.clear()
	_sprite_bank.clear()
	_text_layouts.clear()
	_dialogue_fonts.clear()
	_message_styles.clear()
	_drop_glow_scene()
	_sync_compositions([], Vector2i.ZERO)
	_sync_portrait_outputs([], Vector2i.ZERO, false)
	_sync_band_outputs(Vector2i.ZERO, false)
	_sync_particle_outputs([], Vector2i.ZERO)
	for entry: Dictionary in _gpu_bands.values():
		_remove_output(entry.clip)
	_gpu_bands.clear()
	_gpu_fonts.clear()
	_gpu_copies.clear()
	_refresh_gpu_figures()
	_particle_map_views.clear()
	_pose = {}
	_frame_buffer_draw_pose = {}
	# この中の採時では台本の音を集めない（覚えも鳴っている音も変えない）。
	_script_sound_presenting = true
	seek(0.0)
	_script_sound_presenting = false


# 戦場に取り込まれたときだけ、表示先の地図とカメラを受け取る。
func set_particle_map_projector(projector: Callable, to_screen: Variant = null) -> void:
	_particle_map_projector = projector
	_particle_map_transform = to_screen


func _particle_canvas_to_screen() -> Transform2D:
	return get_global_transform_with_canvas() if _particle_map_transform == null else _particle_map_transform


func _init() -> void:
	_pixel_store.landed.connect(_resample_pixels, CONNECT_DEFERRED)


# 再生位置を止めたまま、両方の地図の移動と拡大を反映する。
func _process(delta: float) -> void:
	_advance_script_sounds(delta)
	_resample_pixels()
	if _choice_motion != null:
		advance_choice(delta)
	if _videos != null:
		_videos.idle()
	if is_visible_in_tree():
		_refresh_particle_map_views()


# 止まった場面の描き直し（#2673 段階3c）：新しい読み戻しが届いたら、同じ時刻でもう1回採時する（同じ時刻で 3 回まで）。
# 再生中は何もしない（次のコマの採時が新しい読み戻しを使う）。
func _resample_pixels() -> void:
	if not _pixel_store.arrived or _last_playing or shot.is_empty():
		return
	_pixel_store.arrived = false
	if _pixel_resamples >= PIXEL_RESAMPLE_LIMIT:
		return
	_pixel_resamples += 1
	_pixel_resampling = true
	seek(seconds, false, _last_clock)
	_pixel_resampling = false


# 今のコマに、読み戻しを待っている物が無ければ真。1コマだけ描いて使う道は、真になるまで同じ時刻で描き直してから使う。
func pixels_settled() -> bool:
	return _pixel_store.settled() and not (is_inside_tree() and get_tree().process_frame.is_connected(_resample_shaders)) \
		and _gpu_figures_settled()


# シェーダーの翻訳を次のコマに回した時（#2673 段階6d）：止めたままでも、次のコマで同じ時刻を採時し直す。
# 翻訳は1コマに2個・起動中 64 個までなので、繰り返しは必ず終わる。
# 止めている下見で、getaudio が次のコマに回した分を採り直す回数の上限（続けて）。
const AUDIO_RETRIES := 60
var _audio_retries := 0


func _resample_shaders() -> void:
	if not _last_playing and not shot.is_empty():
		seek(seconds, false, _last_clock)


# 試験用：この時刻での採時し直しの回数と、店。
func pixel_resamples() -> int:
	return _pixel_resamples


func pixel_store() -> Pixels.Store:
	return _pixel_store


func _refresh_particle_map_views() -> void:
	var next := {}
	if _particle_map_projector.is_valid():
		for frame: Dictionary in _pose.get("particles", []):
			if frame.get("space") == "battle":
				next[frame.id] = _particle_map_projector.call(frame.anchor)
	var current := _particle_canvas_to_screen()
	if next == _particle_map_views and current == _particle_map_last_transform:
		return
	_particle_map_views = next
	_particle_map_last_transform = current
	_foreground.queue_redraw()
	for entry: Dictionary in _particle_outputs.values():
		entry.painter.queue_redraw()
		if entry.surface != null:
			entry.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	var node := get_parent()
	while node != null:
		if node is SubViewport:
			node.render_target_update_mode = SubViewport.UPDATE_ONCE
		node = node.get_parent()


# 入れ子を置いたときの変換も伝え、戦場の点を同じ表示ピクセルに保つ。
func _sync_child_particle_map(child, output: Control, surface: SubViewport) -> void:
	if not _particle_map_projector.is_valid():
		return
	var container := output.get_parent() as Control
	var pixel_scale := output.size / Vector2(surface.size)
	var image_to_output := Transform2D(0.0, pixel_scale, 0.0, Vector2.ZERO)
	var to_screen := _particle_canvas_to_screen() * container.get_transform() * output.get_transform() * image_to_output
	child.set_particle_map_projector(_particle_map_projector, to_screen)


# 編集画面にだけ、保存する場面を変更せず一時表示と試聴を指定する。
func set_preview_tracks(hidden: Dictionary, muted: Dictionary, solo: String) -> void:
	# 下見で新しく消音・単独試聴にしたら、鳴りかけの台本の音も止める（覚えは残す）。
	if (not solo.is_empty() and solo != _preview_solo) \
			or muted.keys().any(func(id: String) -> bool: return not _preview_muted.has(id)):
		stop_script_sounds()
	_preview_hidden = hidden.duplicate()
	_preview_muted = muted.duplicate()
	_preview_solo = solo


# 目標へ追い付く途中の覚えがあるか（下見が描き直しを続けるかの判断に使う）。
func follow_moving() -> bool:
	return follow_store.values().any(func(entry: Dictionary) -> bool: return entry["moving"])


# seek_audio は、時刻を指定して移動したときに真（音の響きを残さない）。
func seek(time: float, playing := false, clock := {}, seek_audio := false) -> void:
	var at := clampf(time, 0.0, float(shot.get("duration", 0)))
	_follow_scene_settings()
	_last_playing = playing
	_last_clock = clock
	# 同じ時刻への手動 seek では _pixel_resamples を戻さない（仕様）：読み戻しの採時し直しは同じ時刻で 3 回までで、手で何度 seek しても増えない。
	if not _pixel_resampling and not is_equal_approx(at, _pixel_resample_time):
		_pixel_resample_time = at
		_pixel_resamples = 0
	# 読み戻しを待つ物は、この採時でもう一度数える。再生中は届いた印も、この採時が使うので外す。
	_pixel_store.pending.clear()
	if playing:
		_pixel_store.arrived = false
	var rewind := at < seconds
	# 時刻 0 に戻したとき（再生の頭）も global を空へ戻す。
	if rewind and at <= 0.0:
		ScriptControl.clear_global()
		follow_store.clear()
		if not _script_sound_presenting:
			_forget_script_sounds()
	_script_sound_requests = []
	_script_sound_held = []
	var preview := not _preview_hidden.is_empty() or not _preview_muted.is_empty() or not _preview_solo.is_empty()
	var document := shot
	if not _preview_hidden.is_empty():
		document = shot.duplicate()
		# カメラ等は他の帯へ戻れるよう、絵を決める前に外す。参照の帯は音を残す。
		document.tracks = shot.get("tracks", []).filter(func(track: Dictionary) -> bool:
			return track.kind == Cuts.COMPOSITION or not _preview_hidden.has(track.id))
		# 目を閉じた帯にも付いていけるようにし、目を閉じたGPU粒子は立ち絵を消さない。
		document.link_tracks = shot.get("tracks", []).filter(func(track: Dictionary) -> bool:
			return track.kind != Cuts.GPU_PARTICLE or not _preview_hidden.has(track.id))
	var sounds: Array = []
	_sample_count = 0
	ScriptShader.forget(get_instance_id())
	var deferred := ScriptShader.deferred_count()
	# getaudio が上限で次のコマに回した分も、止めている下見で採り直す（#2673 段階6の仕上げ）。
	var audio_deferred := ScriptAudio.deferred_count()
	var audio_progress := ScriptAudio.progress_count()
	for entry: Dictionary in follow_store.values():
		entry["used"] = false
	var frame := _sample_frame(document, at, [], sounds, playing, true, preview, true, clock, -1.0, true, [], follow_store)
	# この採時で使わなかった遅れの覚えは捨てる。
	for key: String in follow_store.keys():
		if not follow_store[key]["used"]:
			follow_store.erase(key)
	_dialogue_frames.clear()
	if clock.has("scene"):
		_collect_dialogue_frames(frame, _dialogue_frames)
	_apply_frame(frame, _composition_resolution(frame.count))
	_sync_audio(sounds if is_equal_approx(preview_speed, 1.0) else [], at, rewind, seek_audio)
	# クリック待ち・選択画面の待ちは playing が偽だが、下見の再生は続いている。
	_sync_script_sounds(at, playing or bool(clock.get("play_loops", false)))
	# 音は覚えに入らないほど多い呼び出しだと毎回回すので、何も進まない採り直しは続けて AUDIO_RETRIES 回まで。
	# 長い曲を少しずつ読んでいる間（読んだ量が増えている間）は数えない。再生中は数えない。
	var audio_retry := false
	if playing or ScriptAudio.deferred_count() == audio_deferred or ScriptAudio.progress_count() != audio_progress:
		_audio_retries = 0
	if not playing and ScriptAudio.deferred_count() != audio_deferred:
		_audio_retries += 1
		audio_retry = _audio_retries <= AUDIO_RETRIES
	if not playing and not _inside_composition and is_inside_tree() \
			and (ScriptShader.deferred_count() != deferred or audio_retry) \
			and not get_tree().process_frame.is_connected(_resample_shaders):
		get_tree().process_frame.connect(_resample_shaders, CONNECT_ONE_SHOT)


# 見える子画面を数え、音だけ必要な透明な子も、同じ現地時刻から音を集める。
func _sample_frame(document: Dictionary, at: float, path: Array, sounds: Array, playing: bool, draw_branch: bool,
		preview := false, allow_trails := true, clock := {}, audio_clock := -1.0, sound_branch := true,
		follow_path: Array = [], follow: Variant = null) -> Dictionary:
	Pixels.use(_pixel_store)
	_sample_count += 1
	ScriptShader.scope = "%d:%d" % [get_instance_id(), _sample_count]
	ScriptInput.use(input_snapshot, follow, str(follow_path))
	Cuts.use_gpu_copy_check(_gpu_copy_ready)
	if script_sound and _script_sound_quiet == 0 and not _script_sound_presenting:
		ScriptSound.use(_script_sound_requests, document, shot, str(follow_path))
	var pose := Cuts.sample(document, at, allow_trails and draw_branch, _bone_origins if draw_branch else null, clock)
	ScriptSound.use(null)
	Cuts.use_gpu_copy_check(Callable())
	Pixels.use(null)
	ScriptInput.use({})
	ScriptShader.scope = ""
	if pose.has("has_battle_particles") and not _particle_map_projector.is_valid():
		pose.particles = pose.particles.filter(func(particle: Dictionary) -> bool: return particle.get("space") != "battle")
		pose.erase("has_battle_particles")
		if pose.has("additive_particle_count"):
			pose.additive_particle_count = pose.particles.filter(func(particle: Dictionary) -> bool: return particle.get("blend") == "add").size()
			if pose.additive_particle_count == 0:
				pose.erase("additive_particle_count")
	if sound_branch and (playing or clock.get("play_loops", false)):
		for sound: Dictionary in pose.audio:
			if not playing and not sound.get("message_voice", false):
				continue
			var scene_voice: bool = sound.get("message_voice", false) and clock.has("scene")
			var voice_path: Array = clock.get("scene_path", [])
			if sound.get("message_voice", false) and (clock.get("skip_voice", {}) == {"text": sound.id} or
					[voice_path, sound.id] in clock.get("skip_voices", [])):
				continue
			if preview and not _preview_audio_enabled(sound.id):
				continue
			var playback_id: String = sound.get("playback_id", sound.id)
			if not scene_voice and path.is_empty() and playback_id == sound.id and audio_clock < 0.0:
				sounds.append(sound)
			else:
				var keyed := sound.duplicate()
				var sound_path := voice_path if scene_voice else path
				keyed.id = playback_id if sound_path.is_empty() else sound_path + [playback_id]
				if audio_clock >= 0.0:
					keyed.audio_clock = audio_clock
				sounds.append(keyed)
	var children: Array[Dictionary] = []
	var clip_runs := {}
	var count := 0
	if draw_branch:
		if _has_glow(pose.glow_regions):
			count += 1
		count += int(pose.get("additive_particle_count", 0))
		if pose.has("has_portrait_trails"):
			var portraits := []
			for portrait: Dictionary in pose.portraits:
				for ghost: Dictionary in portrait.get("trails", []):
					portraits.append(ghost)
				portraits.append(portrait)
			pose.portraits = portraits
		clip_runs = _portrait_clip_runs(pose.portraits)
		for portrait: Dictionary in pose.portraits:
			if clip_runs.has(portrait.id) and not portrait.has("trail_key") and float(portrait.pose.opacity) > 0.0:
				count += 2
			elif (clip_runs.is_empty() or _portrait_clip_base(portrait).is_empty()) and _visible_portrait_surface(portrait):
				count += 1 + int(not Cuts.figure_outline(portrait.pose).is_empty())
		count += _band_effect_count(pose)
	for fragment: Dictionary in pose.get("compositions", []):
		var mask: Dictionary = fragment.get("mask", {})
		var visible_branch := draw_branch and (not preview or not _preview_hidden.has(fragment.id))
		# 遅れの覚えの道順は音の道順と別に持つ（残像の子は音の道順が空）。
		var child_follow: Array = follow_path if fragment.get("filter_object", false) \
			else follow_path + [fragment.get("playback_id", fragment.id)]
		if visible_branch and fragment.has("trails"):
			for ghost: Dictionary in fragment.trails:
				if float(ghost.opacity) <= 0.0 or not _mask_available(ghost.mask):
					continue
				# 残像の音と、残像の中にある残像は重複させない。
				# 残像は覚えの写しを使い、本体の覚えを過去の位置へ進めない。
				_script_sound_quiet += 1
				var past := _sample_frame(ghost.shot, ghost.time, [], sounds, false, true, false, false, {}, -1.0, true,
					child_follow, follow.duplicate(true) if follow is Dictionary else null)
				_script_sound_quiet -= 1
				children.append(_composition_frame(ghost, past))
				count += past.count + 1 + int(not ghost.get("outline", {}).is_empty())
		var show_child := visible_branch and float(fragment.opacity) > 0.0 and _mask_available(mask)
		var independent: bool = fragment.get("independent_clock", false)
		var child_audio_clock := float(clock.e) if independent and not clock.is_empty() else audio_clock
		var play_during_wait: bool = independent and clock.get("play_loops", false)
		var play_child := (playing or play_during_wait) and (not preview or _preview_solo.is_empty())
		# 台本の音の覚えは子ごとに持つ（直前オブジェクトなどは音の道順が親と同じなので、道順とは別の名前にする）。
		var sound_child := str(follow_path + [fragment.get("playback_id", fragment.id)])
		var gathers := script_sound and _script_sound_quiet == 0 and not _script_sound_presenting
		if not play_child and not show_child:
			if gathers:
				_script_sound_held.append_array(_script_sound_children.get(sound_child, []))
			continue
		# フィルタオブジェクトの子画面は同じ場面の上の段なので、音の鍵は親のまま（鳴り直さない）。
		var child_path := path if fragment.get("filter_object", false) else path + [fragment.get("playback_id", fragment.id)]
		# 独立ループでは子の位置に待った時間が含まれる。
		var child_clock := {} if independent else clock
		if not child_clock.is_empty():
			child_clock = clock.duplicate()
			child_clock.origin = float(clock.get("origin", 0.0)) + at - float(fragment.time)
			if fragment.has("scene_branch"):
				child_clock.scene = fragment.scene_branch
				child_clock.scene_path = clock.get("scene_path", []) + [fragment.scene_segment]
		# 作者下見の消音はトップの配置だけを選び、画像・子の時計はそのまま。
		# 直前オブジェクトの子画面（silent）は、元の物の音を重ねて鳴らさない。
		var child_sound: bool = sound_branch and not fragment.get("silent", false) and (not preview or fragment.get("filter_object", false)
			or not _preview_muted.has(fragment.id))
		var first_sound := sounds.size()
		# 音を重ねない子（直前オブジェクト・下見で消音した場面）では台本の音も集めない。
		var quiet := 0 if child_sound else 1
		_script_sound_quiet += quiet
		var first_request := _script_sound_requests.size()
		var first_held := _script_sound_held.size()
		var child := _sample_frame(fragment.shot, fragment.time, child_path, sounds, play_child, show_child,
			false, allow_trails, child_clock, child_audio_clock, child_sound, child_follow, follow)
		_script_sound_quiet -= quiet
		if gathers:
			if child_sound:
				var keys := _script_sound_held.slice(first_held)
				for request: Dictionary in _script_sound_requests.slice(first_request):
					if request["op"] == "play":
						keys.append(request["key"])
				_script_sound_children[sound_child] = keys
			else:
				# 下見で消音した場面は、外した時に鳴り直さないよう覚えだけ残す。
				_script_sound_held.append_array(_script_sound_children.get(sound_child, []))
		if fragment.has("layer_audio"):
			_apply_layer_audio(sounds, first_sound, fragment.layer_audio)
		if show_child:
			children.append(_composition_frame(fragment, child))
			count += child.count + 1 + int(not fragment.get("outline", {}).is_empty())
	return {"pose": pose, "children": children, "time": at, "count": count, "clip_runs": clip_runs}


# シーンの物が置かれた段のレイヤー設定（音量は掛け算、左右は足して -100〜100）を、子の音に重ねる。
func _apply_layer_audio(sounds: Array, first: int, layer: Dictionary) -> void:
	for index in range(first, sounds.size()):
		var sound: Dictionary = sounds[index].duplicate()
		var pose: Dictionary = sound.get("pose", {}).duplicate()
		pose.volume = float(pose.get("volume", 1.0)) * float(layer.volume)
		pose.pan = clampf(float(pose.get("pan", 0.0)) + float(layer.pan), -100.0, 100.0)
		sound.pose = pose
		sounds[index] = sound


# 戦略の履歴は、実際に表示する子を描画の並びと同じ順でたどる。
func _collect_dialogue_frames(frame: Dictionary, result: Array[Dictionary]) -> void:
	var pose: Dictionary = frame.pose
	var children := {}
	for child: Dictionary in frame.children:
		# シーンチェンジの前の場面は見せない子画面なので、台詞の履歴に数えない。
		if child.id is String and not child.get("hidden", false):
			children[child.id] = child.frame
	for layer: Dictionary in pose.order:
		if layer.kind == "text":
			var text: Dictionary = pose.texts[layer.slot]
			if text.get("dialogue", false) and text.has("path") and _dialogue_has_ink(text):
				result.append(text)
		elif layer.kind == Cuts.COMPOSITION and children.has(layer.id):
			_collect_dialogue_frames(children[layer.id], result)


# 本文・縁取り・名前札のどれも描かない台詞は、表示した履歴や既読に含めない。
func _dialogue_has_ink(frame: Dictionary) -> bool:
	var style: Dictionary = frame.pose
	if float(style.opacity) <= 0.0:
		return false
	var speaker: String = frame.speaker
	var plate: Color = style.get("name_plate_color", Color.TRANSPARENT)
	if not speaker.is_empty() and style.get("align", "center") == "left" and plate.a > 0.0:
		return true
	var ink: Color = style.color
	var edge: Color = style.outline_color
	if ink.a <= 0.0 and (edge.a <= 0.0 or (TextStyle.outline(style) <= 0 and TextStyle.shadow(style) <= 0)):
		return false
	if not speaker.strip_edges().is_empty():
		return true
	var body: String = style.text
	var limit: int = frame.visible_characters
	if limit == 0 or body.is_empty():
		return false
	if not String(body[0]).strip_edges().is_empty():
		return true
	if limit < 0:
		return not body.strip_edges().is_empty()
	# 行頭の空白の間は、実際の描画と同じ文字境界で判定する。
	var ends := TextServerManager.get_primary_interface().string_get_character_breaks(body, "ja")
	var count := mini(limit, body.length())
	if not ends.is_empty():
		count = ends[limit - 1] if limit < ends.size() else body.length()
	return not body.left(count).strip_edges().is_empty()


# 残像には通常の帯と衝突しないキーを使う。
func _composition_frame(fragment: Dictionary, child: Dictionary) -> Dictionary:
	return {"id":fragment.get("trail_key", fragment.id), "shot":fragment.shot, "frame":child,
		"mask":fragment.mask, "opacity":fragment.opacity, "placement":fragment.placement, "blend":fragment.blend,
		"outline":fragment.get("outline", {}), "filters":fragment.get("filters", []), "hidden":fragment.get("hidden", false)}


func _visible_portrait_surface(frame: Dictionary) -> bool:
	return _needs_portrait_surface(frame) and float(frame.pose.opacity) > 0.0 and _mask_available(frame.get("mask", {}))


# 単独試聴中は選んだ音を優先し、解除するとそれまでの消音に戻る。
func _preview_audio_enabled(id: String) -> bool:
	if not _preview_solo.is_empty():
		return id == _preview_solo
	return not _preview_muted.has(id)


# 一画面あたりの解像度をそろえ、同時に使う描画面の合計を1080p四枚分に抑える。
func _composition_resolution(count: int) -> Vector2i:
	var span := _area().size
	var usable := (span * _stage_view().x.x).min(span).max(Vector2.ONE * 2.0)
	var pixels := usable.x * usable.y * maxi(1, count)
	var factor := sqrt(minf(1.0, 4.0 * FRAME.x * FRAME.y / pixels))
	return Vector2i((usable * factor).floor()).max(Vector2i(2, 2))


func _apply_frame(frame: Dictionary, resolution: Vector2i, force := false) -> bool:
	# フェード・点滅など、物の透明度だけを変える付加効果（AviUtl2 と同じ式）。
	ObjectAlphaEffects.apply(frame)
	frame = _prepare_frame_buffer(frame)
	var capture: Dictionary = frame.get("frame_buffer", {})
	var capture_changed := _sync_frame_buffer(capture, resolution, force)
	var has_glow := _has_glow(frame.pose.glow_regions)
	var births_changed := false
	if has_glow:
		_particle_births.clear()
	else:
		births_changed = _sync_particle_births(frame.pose.particles)
	var sprites_changed := _sync_particle_sprites([] if has_glow else frame.pose.particles)
	var dirty := force or births_changed or sprites_changed or _visual_changed(frame.pose, frame.time)
	_resolve_upper_clips(frame.pose, frame.get("clip_runs", {}))
	var depth := _layer_depths(frame.pose, not capture.is_empty())
	var order_changed := depth != _draw_depth
	_draw_depth = depth
	seconds = frame.time
	_pose = frame.pose
	var map_particles := _particle_map_projector.is_valid() and _pose.has("has_battle_particles")
	set_process(map_particles or _choice_motion != null)
	if map_particles or not _particle_map_views.is_empty():
		_refresh_particle_map_views()
	var gpu_changed := _sync_gpu_bands([] if has_glow else _pose.gpu_particles)
	_composition_count = frame.count
	var below_changed := _sync_below_pictures(frame, resolution, force, has_glow)
	below_changed = _sync_layer_pictures(frame, resolution, force, has_glow) or below_changed
	if _particle_texture == null and not _pose.particles.is_empty():
		_particle_texture = _make_particle_texture()
	var had_glow := _glow_scene != null
	var had_particle_outputs := _particle_layer != null
	var child_changed := false
	var portrait_changed := false
	var layered := false
	var source_changed := false
	if has_glow:
		if not had_glow:
			_sync_compositions([], resolution)
			_sync_portrait_outputs([], resolution, false)
			_sync_band_outputs(resolution, false)
			_sync_particle_outputs([], resolution)
			_glow_scene = _new_composition(resolution, editor_backdrop)
			if not _glows.is_empty():
				_glow_scene.reparent(_glows.back().filter)
			_glow_scene.get_child(0)._opaque_glow_source = not _inside_composition or _opaque_glow_source
			_glow_scene_output = _new_output(_glow_scene, _glow_layer)
			_glow_layer.move_child(_glow_scene_output, 0)
			_foreground.hide()
			_ripple_layer.hide()
			_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
			_grayscale_rect.hide()
		source_changed = _render_glow_scene(frame, resolution, force)
	else:
		if had_glow:
			_drop_glow_scene()
		child_changed = _sync_compositions(frame.children, resolution, force)
		var portraits: Array = _pose.portraits
		var clip_runs: Dictionary = frame.get("clip_runs", {})
		layered = not _draw_depth.is_empty() or not clip_runs.is_empty() or portraits.any(_needs_portrait_surface)
		portrait_changed = _sync_portrait_outputs(portraits, resolution, layered, force, clip_runs)
		portrait_changed = _sync_band_outputs(resolution) or portrait_changed
		if _pose.has("additive_particle_count") or (not _draw_depth.is_empty() and not _pose.particles.is_empty()):
			if dirty or order_changed or not had_particle_outputs or resolution != _particle_resolution:
				_sync_particle_outputs(_pose.particles.filter(_shares_particle_output), resolution, not _draw_depth.is_empty())
		elif had_particle_outputs:
			_sync_particle_outputs([], resolution)
	var portrait_layout_changed := _uses_portrait_outputs != layered
	_uses_portrait_outputs = layered
	var layout_changed := had_glow != has_glow or portrait_layout_changed or had_particle_outputs != (_particle_layer != null)
	if dirty or layout_changed or order_changed:
		_sync_layer_order()
		_refresh_frame()
	if source_changed:
		for item: Dictionary in _glows:
			if item.display.visible:
				item.filter.render_target_update_mode = SubViewport.UPDATE_ONCE
	# 編集で選べるのは元の物だけ。前段の画素は引き続き子画面からだけ描く。
	var guide: Dictionary = frame.get("frame_buffer_guide", {})
	_frame_buffer_draw_pose = frame.pose if not guide.is_empty() else {}
	if not guide.is_empty():
		_pose = guide
	# 描いた子画面が変われば、参照している親のビューポートも描き直す。
	return dirty or gpu_changed or child_changed or portrait_changed or source_changed or layout_changed \
		or order_changed or capture_changed or below_changed


# 順番が旧来と同じ区間は、描画命令をまとめていた経路を使える。
# 描画済みの画面を読み戻さず、取り込みより前の絵だけを同じ時刻の透明な子画面へ渡す。
func _prepare_frame_buffer(frame: Dictionary) -> Dictionary:
	var pose: Dictionary = frame.pose
	var captures: Array = pose.get("frame_buffers", [])
	if captures.is_empty():
		return frame
	var order: Array = pose.order
	var filtered: Array = order.filter(func(item: Dictionary) -> bool: return item.kind != Cuts.FRAME_BUFFER_DRAW)
	var output := frame.duplicate()
	var output_pose := pose.duplicate()
	output_pose.order = filtered
	output_pose.erase("frame_buffers")
	output.pose = output_pose
	if not _frame_buffer_preview() or not pose.get("order_is_free", false) or captures.size() != 1 \
			or not frame.children.is_empty() or not frame.clip_runs.is_empty() or not pose.get("clip_masks", []).is_empty() \
			or pose.get("camera_sorted", false):
		return output
	var option: Dictionary = captures[0]
	var value: Dictionary = option.pose
	var flags: Dictionary = Cuts.heading_flags(option.track)
	if not option.source.keep_alpha or flags.upper or flags.light \
			or option.track.get("blend", "normal") != "normal" or option.track.has("mask") \
			or not option.track.get("attached_effects", []).is_empty() \
			or float(value.scale) != 1.0 or float(value.rotation) != 0.0 \
			or Cuts.standard_extra(Cuts.FRAME_CLIP, value) != Transform2D.IDENTITY:
		return output
	for item: Dictionary in filtered:
		if item.kind not in ["background", "portrait", Cuts.FRAME_CLIP]:
			return output
		var list: Array = pose[Cuts.ARRAY_KEYS[item.kind]]
		var entry: Dictionary = list[item.slot]
		var properties: Dictionary = entry.track
		var heading: Dictionary = Cuts.heading_flags(properties)
		if properties.get("blend", "normal") != "normal" or properties.has("mask") or properties.has("video") \
				or properties.has("trail") or not properties.get("attached_effects", []).is_empty() \
				or heading.upper or heading.light or (not entry.get("portrait_frame", {}).is_empty()):
			return output
	var before := pose.duplicate()
	var guide := output_pose.duplicate() if not option.source.clear_buffer else {}
	var earlier := true
	for recipient: Dictionary in [before, output_pose]:
		recipient.backgrounds = []
		recipient.portraits = []
		recipient.order = []
		recipient.erase("frame_buffers")
	for item: Dictionary in order:
		if item.kind == Cuts.FRAME_BUFFER_DRAW:
			earlier = false
			continue
		var recipient: Dictionary = before if earlier else output_pose
		var key: String = Cuts.ARRAY_KEYS[item.kind]
		var sequence: Array = recipient[key]
		recipient.order.append({"kind":item.kind, "id":item.id, "slot":sequence.size()})
		sequence.append(pose[key][item.slot])
	if before.order.is_empty():
		return _frame_without_buffer(frame, filtered)
	if not guide.is_empty():
		output.frame_buffer_guide = guide
	var empty_children: Array[Dictionary] = []
	output.frame_buffer = {"id":option.id, "shift":Vector2(value.x, value.y) - FRAME * 0.5,
		"opacity":clampf(float(value.opacity), 0.0, 1.0), "clear":option.source.clear_buffer,
		"frame":{"pose":before, "children":empty_children, "time":frame.time, "count":0, "clip_runs":{}}}
	output.count = frame.count + 1
	return output


# 編集・再生の既存の枠に載る下見だけを使い、共有Canvasのゲームや集計を変えない。
func _frame_buffer_preview() -> bool:
	if not editor_backdrop or _inside_composition:
		return false
	var clip := get_parent()
	var stage := clip.get_parent() as FrameBufferPreviewStage if clip != null else null
	return stage != null and stage._canvas == self and stage._clip == clip

# 非対応や空の取り込みでは、他の帯を従来の順序でそのまま表示する。
func _frame_without_buffer(frame: Dictionary, order: Array) -> Dictionary:
	var output := frame.duplicate()
	var pose: Dictionary = frame.pose.duplicate()
	pose.order = order
	pose.erase("frame_buffers")
	output.pose = pose
	return output


func _sync_frame_buffer(capture: Dictionary, resolution: Vector2i, force: bool) -> bool:
	if capture.is_empty():
		return _drop_frame_buffer()
	var rebuilt: bool = _frame_buffer_surface == null or _frame_buffer_id != capture.id
	if rebuilt:
		_drop_frame_buffer()
		_frame_buffer_surface = _new_composition(resolution)
		_frame_buffer_original = _new_output(_frame_buffer_surface, self)
		_frame_buffer_copy = _new_output(_frame_buffer_surface, self)
		_frame_buffer_id = capture.id
	var changed: bool = rebuilt
	var resized := _frame_buffer_surface.size != resolution
	if resized:
		_resize_surface(_frame_buffer_surface, resolution)
	var child: Control = _frame_buffer_surface.get_child(0)
	if child._apply_frame(capture.frame, resolution, force or rebuilt or resized):
		_frame_buffer_surface.render_target_update_mode = SubViewport.UPDATE_ONCE
		changed = true
	var shift: Vector2 = capture.shift
	var tint := Color(capture.opacity, capture.opacity, capture.opacity, capture.opacity)
	if _frame_buffer_shift != shift:
		_frame_buffer_shift = shift
		changed = true
	if _frame_buffer_original.visible == capture.clear:
		_frame_buffer_original.visible = not capture.clear
		changed = true
	if _frame_buffer_copy.self_modulate != tint:
		_frame_buffer_copy.self_modulate = tint
		changed = true
	_layout_frame_buffer()
	return changed


func _layout_frame_buffer() -> void:
	if _frame_buffer_surface == null:
		return
	var view := _stage_view()
	var placed := _area_on(view)
	var extent := placed.size
	var moved := placed.position + _frame_buffer_shift * view.x.x
	if _frame_buffer_original.position != placed.position:
		_frame_buffer_original.position = placed.position
	if _frame_buffer_copy.position != moved:
		_frame_buffer_copy.position = moved
	for output: TextureRect in [_frame_buffer_original, _frame_buffer_copy]:
		if output.size != extent:
			output.size = extent


func _drop_frame_buffer() -> bool:
	if _frame_buffer_surface == null:
		return false
	_remove_output(_frame_buffer_original)
	_remove_output(_frame_buffer_copy)
	_remove_output(_frame_buffer_surface)
	_frame_buffer_original = null
	_frame_buffer_copy = null
	_frame_buffer_surface = null
	_frame_buffer_id = ""
	return true


func _layer_depths(pose: Dictionary, force_order := false) -> Dictionary:
	if not pose.get("order_is_free", false):
		return {}
	var order: Array = pose.get("order", [])
	# クリッピングする組は1つの描画単位にまとめるため、帯ごとに重なり順を持たせる。
	# 背景・テキスト・窓に合成モードがあるときも、帯ごとの描き手に分けて材質を付ける。
	# カメラ制御で奥行きの順に並べ直したときも、帯ごとの重なり順を使う。
	# 背景・テキストなどにフィルタ効果があるときも、帯ごとの物の出力に分けて効果を掛ける。
	if force_order or pose.get("force_order", false) or not _frame_readers(pose).is_empty() or not pose.gpu_particles.is_empty() or not _upper_runs.is_empty() or _uses_painter_blend(pose) \
			or pose.get("camera_sorted", false) or _band_effect_count(pose) > 0:
		var depths := {}
		for index in order.size():
			depths[order[index].id] = index + 1
		return depths
	var previous := -1
	for item: Dictionary in order:
		if item.kind == Cuts.REGION_GLOW:
			continue
		var rank: int = Cuts.LEGACY_KIND_RANK[item.kind]
		if rank < previous:
			var depths := {}
			for index in order.size():
				depths[order[index].id] = index + 1
			return depths
		previous = rank
	return {}


# 残像は元の帯の直前に置き、同じ段の中で既存の出力順を使う。
func _depth_for(id: Variant) -> int:
	return _draw_depth.get(id[0] if id is Array else id, 0)


func _sync_layer_order() -> void:
	for id: String in _gpu_bands:
		_gpu_bands[id].clip.z_index = _depth_for(id)
	for id: Variant in _portrait_outputs:
		_portrait_outputs[id].layer.z_index = _depth_for(id)
	for id: String in _clip_groups:
		_clip_groups[id].output.z_index = _depth_for(id)
	for id: Variant in _composition_outputs:
		_composition_outputs[id].z_index = _depth_for(id)
	for id: String in _particle_outputs:
		_particle_outputs[id].layer.z_index = _depth_for(id)
	_sync_upper_holders()


# 帯ごとの重なり順で描く間、背景・テキスト・窓・選択肢・単色も、立ち絵と同じ物の出力（_portrait_outputs）に置く。
# フィルタ効果が付いた帯だけ描画面を持ち、効果の並び（ObjectFilterChain）を通す。付いていない帯は描き手だけで軽いまま。
func _sync_band_outputs(resolution: Vector2i, enabled := true) -> bool:
	var frames := {}
	if enabled and not _draw_depth.is_empty() and _glow_scene == null:
		for item: Dictionary in _pose.order:
			if item.kind not in BAND_KINDS:
				continue
			if _upper_runs.has(item.id) or _upper_base_of.has(item.id):
				continue
			var list: Array = _pose[Cuts.ARRAY_KEYS[item.kind]]
			if int(item.slot) < list.size() and (item.kind != Cuts.PARTICLE or _particle_has_own_output(list[item.slot])):
				frames[item.id] = {"kind": item.kind, "frame": list[item.slot]}
	var dirty := false
	for id: Variant in _portrait_outputs.keys():
		if _portrait_outputs[id].get("kind", "portrait") in BAND_KINDS and not frames.has(id):
			_drop_portrait_output(id)
			dirty = true
	for id: String in frames:
		var kind: String = frames[id].kind
		var frame: Dictionary = frames[id].frame
		var isolated := ObjectFilterChain.active(frame)
		if _portrait_outputs.has(id) and (isolated != (_portrait_outputs[id].surface != null) or _portrait_outputs[id].kind != kind):
			_drop_portrait_output(id)
		if not _portrait_outputs.has(id):
			_portrait_outputs[id] = _new_object_output(id, kind, isolated, resolution)
			dirty = true
		var entry: Dictionary = _portrait_outputs[id]
		entry.layer.z_index = _depth_for(id)
		var drawing := frame
		if isolated:
			# フィルタ効果は不透明度を掛ける前の絵にかけ、不透明度と合成モードは出力で一回だけ掛ける（立ち絵と同じ）。
			drawing = frame.duplicate()
			drawing.pose = frame.pose.duplicate()
			drawing.pose.opacity = 1.0
			var mode: String = _script_blend(frame, frame.get("track", {}).get("blend", "normal"))
			if not Cuts.LAYER_BLENDS.has(mode):
				mode = "normal"
			dirty = _apply_output(entry.layer, {}, clampf(float(frame.pose.get("opacity", 1.0)), 0.0, 1.0), mode) or dirty
			if _sync_object_surface(entry, resolution):
				entry.erase("frame")
		else:
			entry.painter.material = _painter_blend(frame)
		if _smooth_subtitles:
			entry.painter.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if kind == "text" else CanvasItem.TEXTURE_FILTER_PARENT_NODE
		if entry.get("frame") != drawing:
			entry.frame = drawing
			entry.painter.queue_redraw()
			if entry.surface != null:
				entry.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
			dirty = true
		if entry.surface != null:
			dirty = _sync_object_filters(entry, frame, resolution) or dirty
	return dirty


# 背景・テキスト・窓・選択肢・単色の出力を描き直す（会話を隠す・選択肢が動く・画面の大きさが変わるときなど）。
func _redraw_band_outputs() -> void:
	for entry: Dictionary in _portrait_outputs.values():
		if entry.get("kind", "portrait") not in BAND_KINDS:
			continue
		entry.painter.queue_redraw()
		if entry.surface != null:
			entry.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
			if entry.has("filters"):
				entry.filters.arm()


# 背景・テキスト・窓・選択肢・単色・粒子のうち、フィルタ効果が付いていて描画面を持つ帯の数。
static func _band_effect_count(pose: Dictionary) -> int:
	var count := 0
	for kind: String in BAND_KINDS:
		for frame: Dictionary in pose.get(Cuts.ARRAY_KEYS[kind], []):
			if ObjectFilterChain.active(frame) and (kind != Cuts.PARTICLE or _particle_has_own_output(frame)):
				count += 1
	return count


# 粒子の出力（加算をまとめる面）に描く粒子か。フィルタ効果が付いた粒子は物の出力へ描くので外す。
static func _shares_particle_output(frame: Dictionary) -> bool:
	return not _particle_has_own_output(frame)


# フィルタ効果が付いた粒子は、ほかの種類と同じ物の出力に描く。戦場の地点に置く粒子は窓全体に描くので対象外。
static func _particle_has_own_output(frame: Dictionary) -> bool:
	return frame.get("space") != "battle" and ObjectFilterChain.active(frame)


static func _uses_painter_blend(pose: Dictionary) -> bool:
	for key: String in ["backgrounds", "texts", "message_windows"]:
		for frame: Dictionary in pose.get(key, []):
			if frame.get("track", {}).get("blend", "normal") != "normal":
				return true
	return false


# 加算・減算は Godot の材質、乗算とスクリーンは小さなシェーダー、オーバーレイ〜差分は背後を読むシェーダーで描く。通常は材質なし。
func _painter_blend(frame: Dictionary) -> Material:
	var mode: String = frame.get("track", {}).get("blend", "normal")
	if mode == "normal" or not Cuts.LAYER_BLENDS.has(mode):
		return null
	if not _painter_blends.has(mode):
		var material: Material
		if mode in ["add", "subtract"]:
			var fixed := CanvasItemMaterial.new()
			fixed.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if mode == "add" else CanvasItemMaterial.BLEND_MODE_SUB
			material = fixed
		elif mode in ["multiply", "screen"]:
			var shader := Shader.new()
			shader.code = MULTIPLY_CODE if mode == "multiply" else SCREEN_CODE
			var shaded := ShaderMaterial.new()
			shaded.shader = shader
			material = shaded
		else:
			var mixing := ShaderMaterial.new()
			mixing.shader = PainterBlend
			mixing.set_shader_parameter("blend_mode", Cuts.LAYER_BLENDS.keys().find(mode))
			material = mixing
		_painter_blends[mode] = material
	return _painter_blends[mode]


# 再生位置だけが動いたときは、粒ごとのデータを作り直さない。
func _sync_gpu_bands(frames: Array) -> bool:
	var dirty := false
	var active := {}
	for frame: Dictionary in frames:
		active[frame.id] = true
		if not _gpu_bands.has(frame.id):
			var clip := Control.new()
			clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			clip.clip_contents = true
			add_child(clip)
			move_child(clip, _foreground.get_index())
			var particles := Cuts.Gpu.new()
			clip.add_child(particles)
			var wipe := Sprite2D.new()
			wipe.centered = false
			wipe.show_behind_parent = true
			particles.add_child(wipe)
			_gpu_bands[frame.id] = {"node": particles, "clip": clip, "wipe": wipe,
				"input": [], "time": -INF, "problem": "", "last_active": 0, "linked": {}}
		var entry: Dictionary = _gpu_bands[frame.id]
		entry.last_active = Engine.get_process_frames()
		var particles: Node2D = entry.node
		var link: Dictionary = frame.get("gpu_link", {})
		var input := [frame.source, frame.track.gpu]
		if not link.is_empty():
			# 付いていく先の帯の動き・絵と、帯の時刻が変わったときだけ粒を作り直す（パーティクル拡張②④）。
			input.append_array([link.target, link.get("follow", {}), frame.track.start, frame.track.end, frame.track.get("key_start"),
				frame.track.get("keys", {}), frame.track.get("properties", {})])
		if entry.input != input:
			var settings: Dictionary = frame.track.gpu
			var texture := _texture(frame.source) if not frame.source.is_empty() else null
			var linked: Dictionary = {} if link.is_empty() else Cuts.gpu_linked(frame.track, link.target, link.get("follow", {}))
			var linked_problem: String = linked.get("problem", "")
			if not linked.is_empty():
				settings = linked.gpu
				if linked.object:
					var source := String(linked.source)
					if source.get_extension().to_lower() != "json":
						texture = _texture(source) if not source.is_empty() else null
					elif linked_problem.is_empty():
						var figure := _gpu_figure(linked.figure)
						if figure.is_empty():
							# 人物の絵を描いている間は帯を隠す。input を残さないので、次の機会に作り直す。
							dirty = dirty or entry.clip.visible
							entry.clip.hide()
							entry.input = []
							entry.problem = ""
							continue
						texture = figure.texture
						linked_problem = figure.problem
						linked["origin"] = figure.origin
			entry.input = input.duplicate(true)
			entry.linked = linked
			entry.problem = linked_problem if not linked_problem.is_empty() \
				else particles.setup(settings, texture, _texture, _gpu_font)
			var wipe: Sprite2D = entry.wipe
			# 付いていく指定を外した帯に、前の写しの位置を残さない。
			wipe.position = Vector2.ZERO
			wipe.texture = particles.source_texture
			wipe.visible = entry.problem.is_empty() and not particles.config.emitter.get("wipe", {}).is_empty()
			wipe.material = particles.wipe_material() if wipe.visible else null
			particles.set_band_opacity(clampf(float(frame.pose.opacity), 0.0, 1.0))
			entry.time = -INF
			dirty = true
		var show_band: bool = entry.problem.is_empty()
		dirty = dirty or entry.clip.visible != show_band
		entry.clip.visible = show_band
		if show_band and entry.time != frame.offset:
			entry.time = frame.offset
			particles.set_time(frame.offset)
			dirty = true
	var inactive: Array[String] = []
	var remembered := 0
	for id: String in _gpu_bands:
		if active.has(id):
			continue
		var entry: Dictionary = _gpu_bands[id]
		dirty = dirty or entry.clip.visible
		entry.clip.hide()
		inactive.append(id)
		remembered += maxi(1000, entry.node.prepared_count())
	if remembered > GPU_HIDDEN_PARTICLE_LIMIT:
		inactive.sort_custom(func(a: String, b: String) -> bool:
			return _gpu_bands[a].last_active < _gpu_bands[b].last_active)
		for id: String in inactive:
			if remembered <= GPU_HIDDEN_PARTICLE_LIMIT:
				break
			var entry: Dictionary = _gpu_bands[id]
			remembered -= maxi(1000, entry.node.prepared_count())
			_remove_output(entry.clip)
			_gpu_bands.erase(id)
	return dirty


# 付いていく帯の置き方：付ける先の開始時の位置（＋ずれ）に原点を置き、帯自身の回転・拡大を掛ける。
# 舞台の物から出すときは、絵の左上が原点（image と同じ）なので、人物の基準点が付ける先の位置に重なるようずらす。
# 基準点は、一枚絵では絵の中心、ボーンの人物では動きの文書の原点（linked.origin）。
func _gpu_linked_transform(entry: Dictionary, pose: Dictionary) -> Transform2D:
	var linked: Dictionary = entry.linked
	var placed: Transform2D = linked.anchor * Transform2D(deg_to_rad(float(pose.get("rotation", 0.0))),
		Vector2.ONE * float(pose.get("scale", 1.0)), 0.0, Vector2.ZERO)
	var texture: Texture2D = entry.node.source_texture
	if linked.object and texture != null:
		var origin: Vector2 = linked.get("origin", texture.get_size() * 0.5)
		placed = placed * Transform2D(0.0, -origin)
	return placed


# ボーンの人物の、帯の開始時の姿勢の絵を返す（カメラ・帯の位置・回転・拡大を含まない人物そのもの）。
# 絵は別の描き先に1回描くので、描き上がる前は空の辞書を返す。
func _gpu_figure(figure: Dictionary) -> Dictionary:
	if _gpu_root != null:
		return _gpu_root._gpu_figure(figure)
	var p: Dictionary = figure.pose
	var rig := _rig(figure.source)
	var key := [figure.source, figure.offset, p.get("clip"), p.get("clip_offset"), p.get("facing"), p.get("expression"),
		p.get("mouth"), p.get("expression_motion"), p.get("expression_progress"), p.get("silhouette"),
		Cuts.expression_axes(p, rig.get("clips", {}))]
	if not _gpu_figures.has(key):
		var made := _start_gpu_figure(figure)
		made["figure"] = figure.duplicate(true)
		made["stamp"] = _gpu_figure_stamp(figure)
		_gpu_figures[key] = made
	var entry: Dictionary = _gpu_figures[key]
	entry["used"] = true
	return entry if entry.surface == null else {}


# 絵の元（部品の並びと画像ファイルの更新時刻）。開き直したときに、変わった絵だけを作り直す。
func _gpu_figure_stamp(figure: Dictionary) -> Array:
	var rig_path := Rig.image_path(SOURCE_BASE, figure.source)
	var stamp := []
	for pair: Array in _rig_parts(figure, {}):
		var part: Dictionary = pair[0]
		var path := Rig.image_path(rig_path, part.image)
		stamp.append([part.duplicate(true), FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0])
	return stamp


# 作品を開き直すとき、前回から使っていない絵と、元が変わった絵の覚えを捨てる。
func _refresh_gpu_figures() -> void:
	for key: Array in _gpu_figures.keys():
		var entry: Dictionary = _gpu_figures[key]
		if entry.used and entry.stamp == _gpu_figure_stamp(entry.figure):
			entry.used = false
			continue
		if entry.surface != null:
			_remove_output(entry.surface)
		_gpu_figures.erase(key)


# 採時が、ワイプで立ち絵を消してよいか聞く。写しを出せないうち（絵を描いている間・帯に問題がある）は消さない。
func _gpu_copy_ready(track: Dictionary, target: Dictionary, follow: Dictionary) -> bool:
	var key := [track, target, follow]
	if _gpu_copies.has(key):
		return _gpu_copies[key]
	var linked := Cuts.gpu_linked(track, target, follow)
	var ready: bool = String(linked.problem).is_empty()
	if ready:
		var source := String(linked.source)
		var texture: Texture2D = null
		if source.get_extension().to_lower() == "json":
			var figure := _gpu_figure(linked.figure)
			if figure.is_empty():
				return false
			ready = String(figure.problem).is_empty()
			texture = figure.texture
		elif not source.is_empty():
			texture = _texture(source)
		if ready:
			ready = Cuts.Gpu.source_problem(linked.gpu, texture, _texture, _gpu_font).is_empty()
	_gpu_copies[key] = ready
	return ready


# 部品の外接矩形の大きさの透明な描き先を作り、人物を描き始める。
func _start_gpu_figure(figure: Dictionary) -> Dictionary:
	var entry := {"surface": null, "painted": false, "texture": null, "origin": Vector2.ZERO, "problem": ""}
	var bounds := Rect2()
	var first := true
	for pair: Array in _rig_parts(figure, {}):
		var image: Texture2D = pair[1]
		for point: Vector2 in RigArt.part_geometry(pair[0], image.get_size()).points:
			bounds = Rect2(point, Vector2.ZERO) if first else bounds.expand(point)
			first = false
	var corner := bounds.position.floor() - Vector2.ONE
	var size := bounds.end.ceil() + Vector2.ONE - corner
	if first:
		entry.problem = "人物の絵を描けません。動きの文書と部品の画像を確認してください。"
		return entry
	if not size.is_finite() or maxf(size.x, size.y) > 4096.0:
		entry.problem = "人物の絵が大きすぎます（縦横 4096 画素まで）。"
		return entry
	var surface := _new_surface(Vector2i(size))
	if is_inside_tree():
		surface.canvas_item_default_texture_filter = get_viewport().canvas_item_default_texture_filter
	var painter := Node2D.new()
	painter.texture_filter = texture_filter
	entry.surface = surface
	entry.origin = -corner
	painter.draw.connect(_paint_gpu_figure.bind(painter, figure.duplicate(true), entry))
	surface.add_child(painter)
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(surface, false, Node.INTERNAL_MODE_BACK)
	if not RenderingServer.frame_post_draw.is_connected(_on_gpu_figures_drawn):
		RenderingServer.frame_post_draw.connect(_on_gpu_figures_drawn)
	return entry


func _paint_gpu_figure(painter: Node2D, figure: Dictionary, entry: Dictionary) -> void:
	var light := 1.0 - clampf(float(figure.pose.get("silhouette", 0.0)) / 100.0, 0.0, 1.0)
	_draw_portrait_figure(figure, Transform2D.IDENTITY, Transform2D(0.0, entry.origin), Color(light, light, light, 1.0),
		Rect2(), painter, false, {})
	entry.painted = true


# 描き上がった人物の絵を取り出し、待っていた帯の粒を作る。
func _on_gpu_figures_drawn() -> void:
	var done := false
	var waiting := false
	for entry: Dictionary in _gpu_figures.values():
		if entry.surface == null:
			continue
		if not entry.painted:
			waiting = true
			continue
		var image: Image = entry.surface.get_texture().get_image()
		if image == null or image.is_empty():
			entry.problem = "人物の絵を取り出せません。"
		else:
			entry.texture = ImageTexture.create_from_image(_straight_alpha(image))
		_remove_output(entry.surface)
		entry.surface = null
		done = true
	if not waiting:
		RenderingServer.frame_post_draw.disconnect(_on_gpu_figures_drawn)
	# 同じ時刻を採時し直す（子画面・発光・効果の描き直しまで伝わる）。再生中は次のコマの採時が使う。
	if done and not _last_playing and not shot.is_empty():
		seek(seconds, false, _last_clock)


# 透明な描き先の色は濃さを掛けた値なので、半透明の画素は元の色に戻す。
static func _straight_alpha(image: Image) -> Image:
	image.convert(Image.FORMAT_RGBA8)
	var bytes := image.get_data()
	for i in range(3, bytes.size(), 4):
		var alpha := bytes[i]
		if alpha == 0 or alpha == 255:
			continue
		for c in range(i - 3, i):
			bytes[c] = mini(255, roundi(bytes[c] * 255.0 / alpha))
	return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, bytes)


# 描き上がりを待っている人物の絵が無いか。
func _gpu_figures_settled() -> bool:
	return _gpu_figures.values().all(func(entry: Dictionary) -> bool: return entry.surface == null)


# 同じ作品で使う外部書体は、下見を開き直すまで共有する。
func _gpu_font(path: String) -> Font:
	if not _gpu_fonts.has(path):
		_gpu_fonts[path] = Cuts.Gpu.load_font(Rig.image_path(SOURCE_BASE, path))
	return _gpu_fonts[path]


# 下見の警告は帯ごとに出し、他の帯の表示は続ける。
func gpu_band_problem(id: String) -> String:
	if _glow_scene != null:
		return _glow_scene.get_child(0).gpu_band_problem(id)
	return _gpu_bands.get(id, {}).get("problem", "")


# 上のオブジェクトでクリッピング（AviUtl2 の物の見出しの切り替え）。
# 1つ上の段で同時に描いている物を土台にし、土台の不透明な所だけに描く。続けて切り替えた段は同じ土台を使う。
# 土台やクリッピングする物が、別の描画面を使う立ち絵（マスク・合成・輪郭）や読み込んだ画像のクリッピングなら、今まで通り描く。
func _resolve_upper_clips(pose: Dictionary, psd_runs: Dictionary) -> void:
	_upper_runs = {}
	_upper_base_of = {}
	if pose.is_empty():
		return
	var portraits := {}
	for frame: Dictionary in pose.portraits:
		if not frame.has("trail_key"):
			portraits[frame.id] = frame
	var previous := {}
	var entries := {}
	for item: Dictionary in pose.get("order", []):
		var kind: String = item.kind
		var entry := {}
		if kind in ["portrait", Cuts.FRAME_CLIP]:
			if portraits.has(item.id):
				entry = {"kind": kind, "frame": portraits[item.id]}
		elif kind in UPPER_CLIP_KINDS:
			var list: Array = pose[Cuts.ARRAY_KEYS[kind]]
			if int(item.slot) < list.size():
				entry = {"kind": kind, "frame": list[item.slot]}
		if entry.is_empty() or not _upper_supported(entry, psd_runs):
			previous = {}
			continue
		var track: Dictionary = entry.frame.get("track", {})
		entry.layer = Cuts.Layers.layer_of(track) if track.has("layer") else -1
		entries[item.id] = entry
		var adjacent: bool = not previous.is_empty() and (entry.layer < 0 or previous.layer < 0 or previous.layer == entry.layer - 1)
		if adjacent and Cuts.heading_flags(track).upper:
			var above: String = previous.frame.id
			var base_id: String = _upper_base_of.get(above, above)
			if not _upper_runs.has(base_id):
				_upper_runs[base_id] = {"base": previous, "clips": []}
			_upper_runs[base_id].clips.append(entry)
			_upper_base_of[entry.frame.id] = base_id
		previous = entry
	_resolve_clip_masks(pose, entries)


# クリッピングオブジェクト（見出しの切り替え light）。組は cutscene_sample.gd が clip_masks に入れる。
# 切り抜く物ごとに1つの節を作り、形の物（複数なら全部）をその節に描いて、子の絵を形の不透明な所だけに切り抜く。
# 形の物そのものは見せない（CLIP_CHILDREN_ONLY）。節の重なり順は切り抜く物の順。
# 上のオブジェクトでクリッピングの組に入っている物、別の描画面を使う物（演出の参照・画像合成・粒子など）は組にしない。
func _resolve_clip_masks(pose: Dictionary, entries: Dictionary) -> void:
	for run: Dictionary in pose.get("clip_masks", []):
		var masks: Array = []
		for id: String in run.masks:
			if entries.has(id) and not _upper_runs.has(id) and not _upper_base_of.has(id):
				masks.append(entries[id])
		if masks.size() != run.masks.size():
			continue
		var made := false
		for id: String in run.targets:
			if not entries.has(id) or _upper_runs.has(id) or _upper_base_of.has(id):
				continue
			_upper_runs[id] = {"masks": masks, "clips": [entries[id]]}
			made = true
		if made:
			for mask: Dictionary in masks:
				_upper_base_of[mask.frame.id] = ""


# 1枚の描画命令でそのまま描ける物だけを組にする。
func _upper_supported(entry: Dictionary, psd_runs: Dictionary) -> bool:
	var frame: Dictionary = entry.frame
	if entry.kind in ["portrait", Cuts.FRAME_CLIP]:
		return not psd_runs.has(frame.id) and _portrait_clip_base(frame).is_empty() and not _needs_portrait_surface(frame)
	return true


# 組にした物は、土台の節（_sync_upper_holders）でまとめて描く。
func _upper_member(frame: Dictionary) -> bool:
	return not _draw_depth.is_empty() and not frame.has("trail_key") \
		and (_upper_runs.has(frame.id) or _upper_base_of.has(frame.id))


# 土台を描く節に clip_children（子を親の不透明な所で切り抜く Godot の機能）を使い、
# クリッピングする物はその子として描く。土台は今まで通り見える（CLIP_CHILDREN_AND_DRAW）。
func _sync_upper_holders() -> void:
	var active := {} if _draw_depth.is_empty() or _glow_scene != null else _upper_runs
	for id: String in _upper_holders.keys():
		if not active.has(id):
			_remove_output(_upper_holders[id])
			_upper_holders.erase(id)
	for id: String in active:
		var holder: Control = _upper_holders.get(id)
		if holder == null:
			holder = Control.new()
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.draw.connect(_draw_upper_base.bind(id, holder))
			add_child(holder)
			_upper_holders[id] = holder
		# クリッピングオブジェクトの形は見せず、上のオブジェクトでクリッピングの土台は見せる。
		holder.clip_children = CanvasItem.CLIP_CHILDREN_ONLY if active[id].has("masks") else CanvasItem.CLIP_CHILDREN_AND_DRAW
		holder.z_index = _depth_for(id)
		holder.size = size
		var count: int = active[id].clips.size()
		while holder.get_child_count() > count:
			var extra := holder.get_child(holder.get_child_count() - 1)
			holder.remove_child(extra)
			extra.queue_free()
		while holder.get_child_count() < count:
			var painter := Control.new()
			painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
			painter.draw.connect(_draw_upper_clip.bind(id, holder.get_child_count(), painter))
			holder.add_child(painter)
		for painter: Control in holder.get_children():
			painter.size = size
	_redraw_upper_holders()


func _redraw_upper_holders() -> void:
	for holder: Control in _upper_holders.values():
		holder.queue_redraw()
		for painter: Control in holder.get_children():
			painter.queue_redraw()


func _draw_upper_base(id: String, painter: Control) -> void:
	var run: Dictionary = _upper_runs.get(id, {})
	if run.has("masks"):
		for mask: Dictionary in run.masks:
			_draw_upper_entry(mask, painter)
	elif not run.is_empty():
		_draw_upper_entry(run.base, painter)


func _draw_upper_clip(id: String, index: int, painter: Control) -> void:
	var run: Dictionary = _upper_runs.get(id, {})
	if not run.is_empty() and index < run.clips.size():
		_draw_upper_entry(run.clips[index], painter)


func _draw_upper_entry(entry: Dictionary, painter: CanvasItem) -> void:
	_draw_object(entry.kind, entry.frame, _stage_view(), painter)


# 元の絵を描く一歩。種類ごとに違うのはここだけで、描いた後（描画面・フィルタ効果・合成・重なり順）は全種類で同じ。
# view は舞台の座標から描く先（画面または描画面）の画素への変換。
func _draw_object(kind: String, frame: Dictionary, view: Transform2D, painter: CanvasItem) -> void:
	match kind:
		"background":
			_draw_background(frame, view, _camera_for(frame), painter)
		"effect":
			_draw_color_effect(frame, _area_on(view), painter)
		"message_window":
			_draw_window_frames([frame], painter, view)
		"text":
			_draw_text_frames([frame], painter, view)
		"choice":
			_draw_choice_frames([frame], painter, view)
		"particle":
			_draw_spaced_particles(painter, frame, view * _camera_pose(), view, _area_on(view))
		_:
			_draw_portrait(frame, view, _camera_for(frame), painter)


func _has_glow(frames: Array) -> bool:
	return frames.any(func(frame: Dictionary) -> bool:
		return float(frame.pose.strength) > 0.0 and float(frame.pose.threshold) < 100.0)


# 発光より手前の画面を一度だけ描く。テキストは元の画面で最後に描く。
func _render_glow_scene(frame: Dictionary, resolution: Vector2i, force: bool) -> bool:
	var resized_now := _glow_scene.size != resolution
	_resize_surface(_glow_scene, resolution)
	var content := frame.duplicate()
	var pose: Dictionary = frame.pose.duplicate()
	pose.glow_regions = []
	pose.texts = []
	pose.message_windows = []
	pose.choices = []
	content.pose = pose
	var painter = _glow_scene.get_child(0)
	_sync_child_particle_map(painter, _glow_scene_output, _glow_scene)
	var view_changed: bool = painter._camera_overview != _camera_overview
	painter._camera_overview = _camera_overview
	var changed: bool = painter._apply_frame(content, resolution, force or resized_now or view_changed)
	if changed:
		_glow_scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	return changed


func _drop_glow_scene() -> void:
	if _glow_scene == null:
		return
	_remove_output(_glow_scene_output)
	_remove_output(_glow_scene)
	_glow_scene_output = null
	_glow_scene = null
	_foreground.show()
	_ripple_layer.show()


# 画面に出ている帯だけ出生時の値を保持する。停止中のキー編集も描き直しに反映する。
func _sync_particle_births(frames: Array) -> bool:
	if frames.is_empty():
		_particle_births.clear()
		return false
	var active := {}
	var changed := false
	for track_frame: Dictionary in frames:
		if track_frame.has("followup"):
			continue
		var cache: Cuts.ParticleBirths = _particle_births.get(track_frame.id)
		if cache == null:
			cache = Cuts.ParticleBirths.new()
		changed = cache.update_track(track_frame.track, Cuts.particle_longest_lifetime(track_frame.track.emitter)) or changed
		active[track_frame.id] = cache
	_particle_births = active
	return changed


# 音だけが進む時や静止した絵では、GPUに子画面を描き直させない。
func _visual_changed(pose: Dictionary, at: float) -> bool:
	var drawn := _pose if _frame_buffer_draw_pose.is_empty() else _frame_buffer_draw_pose
	if drawn.is_empty() or pose.camera != drawn.camera:
		return true
	if pose.get(Cuts.CAMERA_SHAKE) != drawn.get(Cuts.CAMERA_SHAKE):
		return true
	if at != seconds and not pose.particles.is_empty():
		return true
	for key: String in ["backgrounds", "portraits", "particles", "gpu_particles", "effects", "distortion_regions", "grayscale_regions", "glow_regions", "texts", "message_windows", "choices"]:
		var next: Array = pose[key]
		var previous: Array = drawn[key]
		if next.size() != previous.size():
			return true
		for i in next.size():
			var a: Dictionary = next[i]
			var b: Dictionary = previous[i]
			if a.id != b.id or a.source != b.source or a.pose != b.pose or a.track != b.track:
				return true
			if a.get("group_transform") != b.get("group_transform"):
				return true
			if key == "particles" and (a.offset != b.offset or a.get("blend") != b.get("blend")
					or a.get("space") != b.get("space") or a.get("anchor") != b.get("anchor")
					or a.get("followup") != b.get("followup") or a.get("bone_origin") != b.get("bone_origin")
					or a.get("bone_wait_history") != b.get("bone_wait_history")):
				return true
			if key == "texts" and (a.visible_characters != b.visible_characters
					or a.get("font", "") != b.get("font", "") or a.get("color_runs", []) != b.get("color_runs", [])
					or a.get("rich") != b.get("rich") or a.get("glyph_moves") != b.get("glyph_moves")):
				return true
			if key == "portraits" and (a.get("portrait_frame") != b.get("portrait_frame")
					or a.get("trail_key") != b.get("trail_key") or a.get("trail_fade") != b.get("trail_fade")
					or a.get("figure") != b.get("figure") or a.get("frame_clip") != b.get("frame_clip") or a.get("frame_tag") != b.get("frame_tag")
					or a.get("video_stream") != b.get("video_stream")
					or a.get("model") != b.get("model") or a.get("troop") != b.get("troop")
					or ((a.offset != b.offset or a.get("troop_seconds") != b.get("troop_seconds")) and _portrait_uses_clock(a))):
				return true
			if key == "distortion_regions" and a.offset != b.offset and float(a.pose.amount) > 0.0 and float(a.pose.rate) != 0.0:
				return true
	var next_children: Array = pose.get("compositions", [])
	var previous_children: Array = drawn.get("compositions", [])
	if next_children.size() != previous_children.size():
		return true
	for i in next_children.size():
		if next_children[i].id != previous_children[i].id or next_children[i].opacity != previous_children[i].opacity:
			return true
	return false


# 名前があってもリグに動きが無ければ、絵は時刻によらない。
func _portrait_uses_clock(frame: Dictionary) -> bool:
	if frame.has("troop"):
		return frame.source.ends_with(".json") and _rig(frame.source).get("clips", {}).has(frame.troop.clip)
	return frame.has("frame_clip") or frame.has("video_stream") or frame.has("model") or (frame.source.ends_with(".json") and _rig(frame.source).get("clips", {}).has(frame.pose.clip))


# 一つの立ち絵の部品をすべて同じ透明面に描き、切り抜きはその後の一回で済ませる。
func _sync_portrait_outputs(frames: Array, resolution: Vector2i, layered: bool, force := false,
		clip_runs := {}) -> bool:
	if _portrait_layer == null:
		return false
	var active := {}
	var active_groups := {}
	var dirty := false
	if layered:
		var at := 0
		for listed: Dictionary in frames:
			var frame := _with_script_blend(listed)
			var mask: Dictionary = frame.get("mask", {})
			if _upper_member(frame):
				continue
			if not _mask_available(mask) or float(frame.pose.opacity) <= 0.0 \
					or (not clip_runs.is_empty() and not _portrait_clip_base(frame).is_empty()):
				continue
			var id: Variant = frame.get("trail_key", frame.id)
			if clip_runs.has(id):
				active_groups[id] = true
				dirty = _sync_clip_group(frame, clip_runs[id], resolution, at, force) or dirty
				at += 1
				continue
			active[id] = true
			var isolated := _needs_portrait_surface(frame)
			if _portrait_outputs.has(id) and isolated != (_portrait_outputs[id].surface != null):
				_drop_portrait_output(id)
			if not _portrait_outputs.has(id):
				_portrait_outputs[id] = _new_portrait_output(id, isolated, resolution)
				dirty = true
			var entry: Dictionary = _portrait_outputs[id]
			var layer: Control = entry.layer
			dirty = _order_layer(layer, at) or dirty
			at += 1
			var surface: SubViewport = entry.surface
			var stroke := Cuts.figure_outline(frame.pose)
			# フィルタ効果は不透明度を掛ける前の絵にかける（影の濃さが帯の不透明度で二重に薄まらない）。
			var filtered := surface != null and ObjectFilterChain.active(frame)
			var combined_opacity: bool = frame.blend != "normal" or not stroke.is_empty() or filtered
			if surface != null:
				var filter := texture_filter if stroke.is_empty() else CanvasItem.TEXTURE_FILTER_NEAREST
				if entry.painter.texture_filter != filter:
					entry.painter.texture_filter = filter
					surface.render_target_update_mode = SubViewport.UPDATE_ONCE
				var opacity := clampf(float(frame.pose.opacity), 0.0, 1.0) if combined_opacity else 1.0
				opacity *= float(frame.get("trail_fade", 1.0))
				# フィルタ効果があるときは、縁取りを効果の前段で付けるので表示では付けない。
				var appearance_changed := _apply_output(layer, mask, opacity, frame.blend, not stroke.is_empty() and not filtered)
				layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if not stroke.is_empty() else CanvasItem.TEXTURE_FILTER_LINEAR
				if _sync_portrait_surface(entry, frame, resolution, appearance_changed):
					entry.painter.queue_redraw()
					dirty = true
				dirty = appearance_changed or dirty
			# マスクの形や位置は元の絵を描く条件に含めない。
			var local_time: float = 0.0
			if _portrait_uses_clock(frame):
				local_time = frame.troop_seconds if frame.has("troop") else frame.pose.get("clip_offset", frame.offset)
			var drawing := frame
			# 合成する立ち絵は部品を描き終えてから、全体の不透明度を一回だけ掛ける。
			if frame.blend != "normal" or (surface != null and (frame.has("trail_fade") or not stroke.is_empty() or filtered)):
				drawing = frame.duplicate()
				drawing.erase("trail_fade")
				if combined_opacity:
					drawing.pose = frame.pose.duplicate()
					drawing.pose.opacity = 1.0
			var art_pose: Dictionary = drawing.pose
			if art_pose.has("clip_offset"):
				art_pose = art_pose.duplicate()
				art_pose.erase("clip_offset")
			if art_pose.has("figure_outline_size"):
				art_pose = art_pose.duplicate()
				art_pose.erase("figure_outline_size")
				art_pose.erase("figure_outline_color")
			var signature := [frame.source, art_pose, frame.get("figure"), frame.get("portrait_frame"), frame.get("frame_clip"),
				frame.get("frame_tag"), local_time, frame.get("model"), _video_signature(frame),
				_pose.camera, _pose.get(Cuts.CAMERA_SHAKE), drawing.get("trail_fade"), frame.get("troop")]
			entry.frame = drawing
			if force or entry.get("signature") != signature:
				entry.signature = signature
				entry.painter.queue_redraw()
				if surface != null:
					surface.render_target_update_mode = SubViewport.UPDATE_ONCE
				dirty = true
			if surface != null:
				_sync_outline(layer, surface, resolution, stroke)
				dirty = _sync_object_filters(entry, frame, resolution) or dirty
	for id: Variant in _portrait_outputs.keys():
		# 背景・テキストなどの出力は _sync_band_outputs が受け持つ。
		if not active.has(id) and _portrait_outputs[id].get("kind", "portrait") not in BAND_KINDS:
			_drop_portrait_output(id)
			dirty = true
	dirty = _sync_light_shadows(resolution) or dirty
	for id: String in _clip_groups.keys():
		if not active_groups.has(id):
			var group: Dictionary = _clip_groups[id]
			_clip_groups.erase(id)
			_remove_output(group.output)
			_remove_output(group.base_surface)
			_remove_output(group.clip_surface)
			dirty = true
	return dirty


# 土台が同じ場面で表示される時だけ、順番どおりにクリップ帯を描く。
static func _portrait_clip_base(frame: Dictionary) -> String:
	var track: Dictionary = frame.get("track", {})
	if not track.has("clip_base") or not Cuts.heading_flags(track).upper:
		return ""
	return String(track.clip_base)


static func _portrait_clip_runs(frames: Array) -> Dictionary:
	if not frames.any(func(frame: Dictionary) -> bool: return not _portrait_clip_base(frame).is_empty()):
		return {}
	# 分割後の帯にも元のIDが残る。現に描いているIDがあればそちらを優先する。
	var direct := {}
	var aliases := {}
	for frame: Dictionary in frames:
		if frame.has("trail_key") or not _portrait_clip_base(frame).is_empty():
			continue
		direct[frame.id] = true
		var split_group: String = frame.get("track", {}).get("split_group", "")
		if not split_group.is_empty() and not aliases.has(split_group):
			aliases[split_group] = frame.id
	var runs := {}
	for frame: Dictionary in frames:
		var base := _portrait_clip_base(frame)
		if base.is_empty():
			continue
		if not direct.has(base):
			base = aliases.get(base, base)
		if not runs.has(base):
			runs[base] = []
		runs[base].append(frame)
	return runs


# 土台と重ねる帯を舞台と同じ座標で別々に描き、一枚の出力にまとめる。
func _sync_clip_group(base: Dictionary, clips: Array, resolution: Vector2i, at: int, force: bool) -> bool:
	var id: String = base.id
	var created := not _clip_groups.has(id)
	if created:
		var base_surface := _new_clip_surface(id, true, resolution)
		var clip_surface := _new_clip_surface(id, false, resolution)
		var output := _new_output(clip_surface, _portrait_layer)
		var material := ShaderMaterial.new()
		material.shader = ClipGroup
		material.set_shader_parameter("clip_base_texture", base_surface.get_texture())
		output.material = material
		_clip_groups[id] = {"output": output, "base_surface": base_surface, "clip_surface": clip_surface}
	var group: Dictionary = _clip_groups[id]
	var moved := _order_layer(group.output, at)
	group.output.z_index = _depth_for(id)
	group.output.z_index = _depth_for(id)
	var resized: bool = group.base_surface.size != resolution
	var signature := [base, clips, _camera_for(base), texture_filter]
	if not (created or force or resized or group.get("signature") != signature):
		return moved
	group.signature = signature
	group.base = base
	group.clips = clips
	for surface: SubViewport in [group.base_surface, group.clip_surface]:
		_resize_surface(surface, resolution)
		var painter := surface.get_child(0) as Control
		painter.texture_filter = texture_filter
		painter.queue_redraw()
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func _new_clip_surface(id: String, base: bool, resolution: Vector2i) -> SubViewport:
	var surface := _new_surface(resolution)
	var painter := Control.new()
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painter.size = resolution
	painter.draw.connect(_draw_clip_surface.bind(id, base, painter))
	surface.add_child(painter)
	add_child(surface)
	return surface


func _draw_clip_surface(id: String, base: bool, painter: Control) -> void:
	var group: Dictionary = _clip_groups[id]
	var view := _portrait_surface_view(Vector2i(painter.size))
	var camera := _camera_for(group.base)
	if base:
		_draw_portrait(group.base, view, camera, painter)
	else:
		for frame: Dictionary in group.clips:
			_draw_portrait(frame, view, camera, painter)


# マスクも合成も、骨で動く部品を先に一枚へ描いてから掛ける。
func _needs_portrait_surface(frame: Dictionary) -> bool:
	return (not frame.get("mask", {}).is_empty() or frame.blend != "normal"
		or (frame.has("trail_key") and frame.source.ends_with(".json")) or not Cuts.figure_outline(frame.pose).is_empty()
		or ObjectFilterChain.active(frame))


# 枠や骨を使わない一枚絵は、回転後の外接矩形と線形補間の余白だけを描く。
func _portrait_surface_rect(frame: Dictionary, resolution: Vector2i) -> Rect2i:
	var full := Rect2i(Vector2i.ZERO, resolution)
	var mask: Dictionary = frame.get("mask", {})
	var stroke := Cuts.figure_outline(frame.pose)
	# フィルタ効果は影やぼかしで絵の外へ広がるため、切り出さずに舞台全体の面を使う。
	if frame.blend != "normal" or (mask.is_empty() and stroke.is_empty()) or frame.has("frame_clip") or frame.has("video_stream") \
			or ObjectFilterChain.active(frame) or frame.has("troop") \
			or frame.has("trail_key") or frame.get("portrait_frame", {}).get("mode", "none") != "none" \
			or String(frame.source).get_extension().nocasecmp_to("png") != 0 \
			or not _portrait_pixels_align(resolution) or (not mask.is_empty() and not _portrait_mask_edge_is_stable(mask, resolution)):
		return full
	var image := _texture(frame.source)
	if image == null:
		return full
	var art := Rect2(-image.get_size() * 0.5, image.get_size())
	var projected := _portrait_surface_view(resolution) * _portrait_pose_transform(frame.pose, _camera_for(frame)) * art
	var span := _area().size
	var padding := 2.0 + ceilf(float(stroke.get("width", 0.0)) * maxf(resolution.x / span.x, resolution.y / span.y))
	var covered := projected.grow(padding).intersection(Rect2(full))
	if not covered.has_area():
		return Rect2i(0, 0, 2, 2)
	var start := Vector2i(covered.position.floor()).min(resolution - Vector2i(2, 2))
	var end := Vector2i(covered.end.ceil()).max(start + Vector2i(2, 2))
	return Rect2i(start, end - start)


# 端数の拡縮・位置合わせは、従来どおり舞台全体を補間する。
func _portrait_pixels_align(resolution: Vector2i) -> bool:
	var view := _stage_view()
	var canvas := get_global_transform_with_canvas()
	var placed := _area_on(view)
	var origin := canvas * placed.position
	return not _inside_composition and _camera_overview == null \
		and placed == Rect2(Vector2.ZERO, Vector2(resolution)) \
		and canvas.x == Vector2.RIGHT and canvas.y == Vector2.DOWN and origin == origin.round()


# 硬い境界を画素の中心で評価すると、切り出しによる丸めの差で透過が反転しうる。
func _portrait_mask_edge_is_stable(mask: Dictionary, resolution: Vector2i) -> bool:
	if mask.kind != "png_alpha" and float(mask.feather) >= 1.0:
		return true
	if mask.kind == "ellipse":
		return false
	var area := _area()
	var pixels := Vector2(resolution) / area.size
	var first := (Vector2(mask.x, mask.y) - area.position) * pixels
	var last := (Vector2(mask.x + mask.width, mask.y + mask.height) - area.position) * pixels
	for edge: float in [first.x, first.y, last.x, last.y]:
		if absf(edge - floorf(edge) - 0.5) < 0.001:
			return false
	return true


# 画素の位置とマスクの座標を、切り出す前の舞台に合わせる。
func _sync_portrait_surface(entry: Dictionary, frame: Dictionary, resolution: Vector2i,
		appearance_changed := false) -> bool:
	var rect := _portrait_surface_rect(frame, resolution)
	var changed: bool = entry.get("rect") != rect or entry.get("resolution") != resolution
	entry.rect = rect
	entry.resolution = resolution
	_resize_surface(entry.surface, rect.size)
	if changed:
		_set_portrait_layout(entry)
	if (changed or appearance_changed) and frame.blend == "normal" and not frame.get("mask", {}).is_empty():
		var material := entry.layer.material as ShaderMaterial
		var area := _area()
		var base := area.size / Vector2(resolution)
		var mask: Dictionary = frame.mask
		var origin := Vector2(mask.x, mask.y) - area.position - Vector2(rect.position) * base
		material.set_shader_parameter("stage_size", area.size if rect.size == resolution else Vector2(rect.size) * base)
		material.set_shader_parameter("mask_rect", Vector4(origin.x, origin.y, mask.width, mask.height))
	return changed


# 物の描画面の大きさと位置を合わせる（全種類で共通の入口）。立ち絵は絵の範囲だけを切り出し、縁取りも付ける。
# 背景・テキストなどはフィルタ効果が絵の外へ広がるので、舞台全体の面を使う。
func _sync_object_surface(entry: Dictionary, resolution: Vector2i) -> bool:
	if entry.get("kind", "portrait") not in BAND_KINDS:
		var changed := _sync_portrait_surface(entry, entry.frame, resolution)
		_sync_outline(entry.layer, entry.surface, resolution, Cuts.figure_outline(entry.frame.pose))
		return changed
	var rect := Rect2i(Vector2i.ZERO, resolution)
	if entry.get("rect") == rect and entry.get("resolution") == resolution:
		return false
	entry.rect = rect
	entry.resolution = resolution
	_resize_surface(entry.surface, resolution)
	_set_portrait_layout(entry)
	return true


# 切り出した描画面を、元の舞台の同じ画素に重ねる。
func _set_portrait_layout(entry: Dictionary) -> void:
	var rect: Rect2i = entry.rect
	if rect.size == entry.resolution:
		_set_output_layout(entry.layer)
		return
	var placed := _area_on(_stage_view())
	var pixel_size := placed.size / Vector2(entry.resolution)
	entry.layer.position = placed.position + Vector2(rect.position) * pixel_size
	entry.layer.size = Vector2(rect.size) * pixel_size


# 切り出す前の描画面の倍率を保つ。
func _portrait_surface_view(resolution: Vector2i) -> Transform2D:
	return _area_pixels(Vector2(resolution))


func _new_portrait_output(id: Variant, isolated: bool, resolution: Vector2i) -> Dictionary:
	return _new_object_output(id, "portrait", isolated, resolution)


# 物の出力を作る（全種類で共通）。isolated なら描画面（SubViewport）に描き、その絵を出力（TextureRect）で重ねる。
# そうでなければ描き手が画面へ直接描く。背景・テキストなどの描き手は今までどおり Canvas の直下に置く。
func _new_object_output(id: Variant, kind: String, isolated: bool, resolution: Vector2i) -> Dictionary:
	var painter := Control.new()
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painter.texture_filter = texture_filter
	painter.draw.connect(_draw_portrait_output.bind(id, painter))
	if not isolated:
		if kind in BAND_KINDS:
			add_child(painter)
		else:
			_portrait_layer.add_child(painter)
		return {"kind": kind, "layer": painter, "painter": painter, "surface": null}
	var surface := _new_surface(resolution)
	painter.size = resolution
	surface.add_child(painter)
	add_child(surface)
	var layer := _new_output(surface, _portrait_layer)
	return {"kind": kind, "layer": layer, "painter": painter, "surface": surface}


func _drop_portrait_output(id: Variant) -> void:
	var entry: Dictionary = _portrait_outputs[id]
	_portrait_outputs.erase(id)
	if entry.has("filters"):
		entry.filters.release()
	_remove_output(entry.layer)
	if entry.surface != null:
		_remove_output(entry.surface)


func _draw_portrait_output(id: Variant, painter: Control) -> void:
	var entry: Dictionary = _portrait_outputs.get(id, {})
	if not entry.has("frame"):
		return
	var view := _stage_view()
	var surface: SubViewport = entry.surface
	if surface != null:
		view = _portrait_surface_view(entry.resolution)
		view.origin -= Vector2(entry.rect.position)
	_draw_object(entry.get("kind", "portrait"), entry.frame, view, painter)


func _new_output(surface: SubViewport, container: Control) -> TextureRect:
	var output := TextureRect.new()
	output.texture = surface.get_texture()
	output.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	output.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	output.mouse_filter = Control.MOUSE_FILTER_IGNORE
	output.material = _premultiplied
	_set_output_layout(output)
	container.add_child(output)
	return output


# スクリプト制御が frm に描いた物は、帯の合成モードが「通常」のとき、スクリプトが最後に選んだ合成モードで下の段へ重ねる
# （#2673 段階2b。物の出力が持つ13種に直せない合成モード（仮想バッファ専用の alpha_ など）は通常になる）。
static func _script_blend(frame: Dictionary, mode: String) -> String:
	var pose: Variant = frame.get("pose")
	if mode == "normal" and pose is Dictionary and pose.get("script_blend") is String:
		return pose.script_blend
	return mode


# 立ち絵の枠（frame.blend を使う描き方）に、上の合成モードを反映した枠を返す。変える必要が無ければそのまま返す。
static func _with_script_blend(frame: Dictionary) -> Dictionary:
	var mode: String = _script_blend(frame, str(frame.get("blend", "normal")))
	if mode == frame.get("blend", "normal"):
		return frame
	var changed := frame.duplicate()
	changed.blend = mode
	return changed


# 通常の帯は背後を読み取らずに描き、合成する帯だけ直前の色を取得する。
func _apply_output(output: TextureRect, mask: Dictionary, opacity: float, mode: String, outlined := false) -> bool:
	var tint := Color(opacity, opacity, opacity, opacity)
	var changed := output.self_modulate != tint
	if changed:
		output.self_modulate = tint
	var signature := [mask, mode, outlined]
	if output.get_meta(&"appearance", [{}, "normal", false]) == signature:
		return changed
	output.set_meta(&"appearance", signature)
	var copy := output.get_node_or_null("BlendBackdrop") as BackBufferCopy
	if mode == "normal":
		if copy != null:
			_remove_output(copy)
	else:
		if copy == null:
			copy = BackBufferCopy.new()
			copy.name = "BlendBackdrop"
			copy.show_behind_parent = true
			copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
			output.add_child(copy)
	if mask.is_empty() and mode == "normal" and not outlined:
		output.material = _premultiplied
		return true
	var shader := LayerMask if mode == "normal" else LayerBlend
	var material := output.material as ShaderMaterial
	if material == null or material.shader != shader:
		material = ShaderMaterial.new()
		material.shader = shader
		output.material = material
	if mode != "normal":
		material.set_shader_parameter("blend_mode", Cuts.LAYER_BLENDS.keys().find(mode))
	material.set_shader_parameter("mask_enabled", not mask.is_empty())
	material.set_shader_parameter("outline_enabled", outlined)
	if not mask.is_empty():
		var kind := MASK_KINDS.find(mask.kind)
		material.set_shader_parameter("mask_kind", kind)
		material.set_shader_parameter("mask_rect", Vector4(mask.x, mask.y, mask.width, mask.height))
		material.set_shader_parameter("feather", mask.feather)
		material.set_shader_parameter("invert_mask", mask.invert)
		material.set_shader_parameter("mask_image", _texture(mask.source) if kind == 2 else null)
	else:
		material.set_shader_parameter("mask_image", null)
	return true


# 横方向に透過を広げ、表示時に縦方向へ広げる。元の絵は一枚へ合成済み。
# 物に付けたフィルタ効果（AviUtl2）を、描画面（縁取りがあればその外側）に順にかけて表示に出す。
func _sync_object_filters(entry: Dictionary, frame: Dictionary, resolution: Vector2i) -> bool:
	var layer := entry.layer as TextureRect
	var surface: SubViewport = entry.surface
	var items := ObjectFilterChain.effects(frame)
	var below_id: Variant = frame.get("id")
	items = _with_below(items, _below.get(below_id))
	items = _with_layers(items)
	var chain = entry.get("filters")
	if items.is_empty():
		if chain == null:
			return false
		chain.release()
		entry.erase("filters")
		layer.texture = surface.get_texture()
		return true
	if chain == null:
		chain = ObjectFilterChain.new()
		entry.filters = chain
	var horizontal := layer.get_meta(&"outline_horizontal") as SubViewport if layer.has_meta(&"outline_horizontal") else null
	var top: SubViewport = horizontal if horizontal != null else surface
	var home: Node = layer if horizontal != null else self
	# 物の画素（物の中心が原点）から描画面の画素へ（拡大・回転・反転・カメラ）。種類ごとの違いは _object_geometry だけ。
	var geometry := _object_geometry(entry.get("kind", "portrait"), frame)
	var rect: Rect2 = geometry.rect
	var basis := _portrait_surface_view(resolution) * (geometry.place as Transform2D) * Transform2D(0.0, rect.get_center())
	var outline := {}
	if horizontal != null:
		var stroke := Cuts.figure_outline(frame.pose)
		var radius: Vector2 = float(stroke.get("width", 0.0)) * Vector2(resolution) / _area().size
		outline = {"surface": surface.get_texture(), "alpha": horizontal.get_texture(), "radius": radius.y,
			"color": stroke.get("color", Color.TRANSPARENT)}
	var rebuilt: bool = chain.sync(layer, top, home, items, basis, outline, _texture, rect.size * 0.5,
		float(frame.get("offset", 0.0)), ObjectAlphaEffects.object_length(frame.get("track", {})), rect.get_center())
	if surface.render_target_update_mode == SubViewport.UPDATE_ONCE or top.render_target_update_mode == SubViewport.UPDATE_ONCE \
			or _below_dirty.has(below_id):
		chain.arm()
	if layer.texture != chain.output:
		layer.texture = chain.output
		rebuilt = true
	return rebuilt


# ---- 下の絵（#2673 段階2h） ----
# スクリプト制御が load("framebuffer")・copybuffer("…","frm") で読む物は、自分より下の段だけを描いた舞台と同じ大きさの子画面を持つ。
# 子画面は同じ Canvas（入れ子）で描くので、描画面を持たない物（背景など）も同じに描ける。動く場面では1コマ遅れてよい。
# 下の絵を読む物が無ければ何も作らない（今までどおり軽いまま）。入れ子の中ではさらに下の絵は作らない。
func _frame_readers(pose: Dictionary) -> Array:
	var found := []
	if _inside_composition or not pose.get("order_is_free", false):
		return found
	var order: Array = pose.get("order", [])
	for index in order.size():
		var item: Dictionary = order[index]
		var key: String = Cuts.ARRAY_KEYS.get(item.kind, "")
		var list: Variant = pose.get(key)
		if key.is_empty() or not list is Array or int(item.slot) >= list.size():
			continue
		var owner: Variant = list[item.slot]
		if owner is Dictionary and owner.get("pose") is Dictionary:
			var effects: Variant = owner.pose.get("object_effects")
			var frame_read := ScriptRender.reads_frame(effects)
			var layer_reads := ScriptRender.layer_reads(effects)
			if frame_read or not layer_reads.is_empty():
				found.append({"id": item.id, "index": index, "frame": frame_read, "layers": layer_reads})
				if found.size() >= FRAME_READER_LIMIT:
					break
	return found


# 並びの上から index 個より前の物だけを残した pose（下の絵の子画面に描かせる）。
func _below_pose(pose: Dictionary, upto: int) -> Dictionary:
	var below := pose.duplicate()
	for key: Variant in Cuts.ARRAY_KEYS.values():
		if str(key) != "audio":
			below[key] = []
	below.audio = []
	below.order = []
	below.erase("frame_buffers")
	below.erase("additive_particle_count")
	below.erase("has_portrait_trails")
	below.force_order = true
	var order: Array = pose.order
	for index in upto:
		var item: Dictionary = order[index]
		var key: String = Cuts.ARRAY_KEYS.get(item.kind, "")
		var source: Variant = pose.get(key)
		if key.is_empty() or key == "audio" or not source is Array or int(item.slot) >= source.size():
			continue
		below.order.append({"kind": item.kind, "id": item.id, "slot": (below[key] as Array).size()})
		below[key].append(source[item.slot])
	return below


# 下の絵の子画面を、読む物の数に合わせる。描き直したものは _below_dirty に入れ（読む物の描き手が描き直す）、変わったら真。
func _sync_below_pictures(frame: Dictionary, resolution: Vector2i, force: bool, has_glow: bool) -> bool:
	_below_dirty.clear()
	var readers := [] if has_glow else _frame_readers(frame.pose)
	if readers.is_empty() and _below.is_empty():
		return false
	var changed := false
	var live := {}
	for reader: Dictionary in readers:
		if not reader.frame:
			continue
		var id: Variant = reader.id
		live[id] = true
		var surface: SubViewport = _below.get(id)
		var fresh := surface == null
		if fresh:
			surface = _new_composition(resolution)
			_below[id] = surface
		var resized := surface.size != resolution
		if resized:
			_resize_surface(surface, resolution)
		var child = surface.get_child(0)
		child.shot = shot
		child.dialogue_hidden = dialogue_hidden
		var no_children: Array[Dictionary] = []
		var below_frame := {"pose": _below_pose(frame.pose, int(reader.index)), "children": no_children, "time": frame.time,
			"count": 0, "clip_runs": {}}
		if child._apply_frame(below_frame, resolution, force or fresh or resized):
			surface.render_target_update_mode = SubViewport.UPDATE_ONCE
			_below_dirty[id] = true
			changed = true
		if fresh or resized:
			_below_dirty[id] = true
			changed = true
	for id: Variant in _below.keys():
		if not live.has(id):
			_remove_output(_below[id])
			_below.erase(id)
			changed = true
	return changed


# 段 → 物の番号（今の作品の帯から）。
func _layer_owners() -> Dictionary:
	var result := {}
	for track: Variant in shot.get("tracks", []):
		if track is Dictionary:
			result[str(track.get("id", ""))] = Cuts.Layers.of(shot, track)
	return result


# 並びの index 番目の物だけを描く pose（同じ段に物が複数あっても、写すのは並びで最初の1つだけ。合成はしない）。効果の前（after が偽）なら、その物のフィルタ効果を外す。
func _layer_pose(pose: Dictionary, index: int, after: bool) -> Dictionary:
	var single := _below_pose(pose, 0)
	var item: Dictionary = pose.order[index]
	var key: String = Cuts.ARRAY_KEYS.get(item.kind, "")
	var source: Variant = pose.get(key)
	if key.is_empty() or key == "audio" or not source is Array or int(item.slot) >= source.size():
		return single
	var owner: Variant = source[item.slot]
	if not after and owner is Dictionary:
		owner = owner.duplicate()
		if owner.get("track") is Dictionary:
			var bare: Dictionary = owner.track.duplicate()
			bare["attached_effects"] = []
			owner["track"] = bare
		if owner.get("pose") is Dictionary:
			var plain: Dictionary = owner.pose.duplicate()
			plain["object_effects"] = []
			owner["pose"] = plain
	single.order.append({"kind": item.kind, "id": item.id, "slot": 0})
	single[key].append(owner)
	return single


# ほかの段の絵の子画面を、読まれている「段・効果の後か」に合わせて作る。作り直し・描き直しは _below_dirty の印で読む物に伝える。
func _sync_layer_pictures(frame: Dictionary, resolution: Vector2i, force: bool, has_glow: bool) -> bool:
	_layer_dirty.clear()
	var readers := [] if has_glow else _frame_readers(frame.pose)
	# 1コマに作る段の子画面は ScriptAssets.LAYER_PICTURE_LIMIT 個まで（Lua 側の load も同じ数で false にする。超えた分は作らない）。
	var wanted := {}
	for reader: Dictionary in readers:
		for ask: Dictionary in reader.layers:
			var key := ScriptRender.layer_key(ask)
			if not wanted.has(key) and wanted.size() < ScriptAssets.LAYER_PICTURE_LIMIT:
				wanted[key] = ask
	if wanted.is_empty() and _layer_pictures.is_empty():
		return false
	var changed := false
	var owners := _layer_owners() if not wanted.is_empty() else {}
	var order: Array = frame.pose.get("order", [])
	for name: String in wanted:
		var ask: Dictionary = wanted[name]
		var index := -1
		for at in order.size():
			if int(owners.get(str(order[at].id), -1)) == int(ask["layer"]):
				index = at
				break
		var surface: SubViewport = _layer_pictures.get(name)
		var fresh := surface == null
		if fresh:
			surface = _new_composition(resolution)
			_layer_pictures[name] = surface
		var resized := surface.size != resolution
		if resized:
			_resize_surface(surface, resolution)
		var child = surface.get_child(0)
		child.shot = shot
		child.dialogue_hidden = dialogue_hidden
		var no_children: Array[Dictionary] = []
		var picked: Dictionary = _layer_pose(frame.pose, index, bool(ask["after"])) if index >= 0 else _below_pose(frame.pose, 0)
		var picture := {"pose": picked, "children": no_children, "time": frame.time, "count": 0, "clip_runs": {}}
		if child._apply_frame(picture, resolution, force or fresh or resized):
			surface.render_target_update_mode = SubViewport.UPDATE_ONCE
			_layer_dirty[name] = true
			changed = true
		if fresh or resized:
			_layer_dirty[name] = true
			changed = true
	for name: String in _layer_pictures.keys():
		if not wanted.has(name):
			_remove_output(_layer_pictures[name])
			_layer_pictures.erase(name)
			changed = true
	for reader: Dictionary in readers:
		for ask: Dictionary in reader.layers:
			if _layer_dirty.has(ScriptRender.layer_key(ask)):
				_below_dirty[reader.id] = true
	return changed


func _drop_layer_pictures() -> void:
	for surface: SubViewport in _layer_pictures.values():
		_remove_output(surface)
	_layer_pictures.clear()
	_layer_dirty.clear()


func _drop_below_pictures() -> void:
	for surface: SubViewport in _below.values():
		_remove_output(surface)
	_below.clear()
	_below_dirty.clear()


# 効果の並びの、スクリプト制御の描く段に、下の絵（項目の before）を付ける。
func _with_below(items: Array, surface: Variant) -> Array:
	if surface == null:
		return items
	var result := []
	for item: Variant in items:
		if item is Dictionary and str(item.get("filter_name")) == ScriptRender.TITLE:
			var copy: Dictionary = item.duplicate()
			copy.before = (surface as SubViewport).get_texture()
			result.append(copy)
		else:
			result.append(item)
	return result


# スクリプト制御の描く段に、読むほかの段の絵（描く回の番号 → 絵）を付ける。
func _with_layers(items: Array) -> Array:
	if _layer_pictures.is_empty():
		return items
	var result := []
	for item: Variant in items:
		var asks := ScriptRender.layer_reads([item])
		if asks.is_empty():
			result.append(item)
			continue
		var textures := {}
		for ask: Dictionary in asks:
			var surface: Variant = _layer_pictures.get(ScriptRender.layer_key(ask))
			if surface != null:
				textures[ScriptRender.layer_pass(int(ask["layer"]), bool(ask["after"]))] = (surface as SubViewport).get_texture()
		var copy: Dictionary = item.duplicate()
		var data: Dictionary = copy.script_draw.duplicate()
		data["layers"] = textures
		copy["script_draw"] = data
		result.append(copy)
	return result


# 物の置き方（place：物の座標から舞台の座標へ）と、物の絵の範囲（rect：物の座標）。
# フィルタ効果の大きさ・ずらす量は AviUtl2 と同じく物の画素で決まるので、これで描画面の画素へ直す。
func _object_geometry(kind: String, frame: Dictionary) -> Dictionary:
	var p: Dictionary = frame.get("pose", {})
	match kind:
		"background":
			var area := Rect2(Vector2(float(p.x), float(p.y)), FRAME * maxf(0.0, float(p.scale)))
			var place := _background_camera(frame, _camera_for(frame)) * Cuts.draw_transform(p)
			var turn := float(p.get("rotation", 0.0))
			if turn != 0.0:
				place *= Transform2D(deg_to_rad(turn), area.get_center()) * Transform2D(0.0, -area.get_center())
			return {"place": place, "rect": area}
		"text":
			return {"place": _group_matrix(frame), "rect": _text_rect(frame)}
		"message_window":
			return {"place": _group_matrix(frame),
				"rect": Rect2(float(p.x), float(p.y), float(p.width), float(p.height))}
		"effect", "choice", "particle":
			return {"place": Transform2D.IDENTITY, "rect": _area()}
		_:
			return {"place": _portrait_pose_transform(p, _camera_for(frame)), "rect": _object_rect(frame)}


# テキストの絵の範囲（舞台の座標）。行ごとの描く位置（_draw_text_frames と同じ式）と幅をまとめ、縁取りと影の分を足す。
func _text_rect(frame: Dictionary) -> Rect2:
	var p: Dictionary = frame.pose
	var layout := _frame_layout(frame)
	var font: Font = layout.font
	var size_px: int = layout.size_px
	var ratio: float = layout.ratio
	var ascent := font.get_ascent(size_px) * ratio
	var height := font.get_height(size_px) * ratio
	var box := Rect2(Vector2(float(p.x), float(p.y)), Vector2.ZERO)
	for i in layout.lines.size():
		var line: Dictionary = layout.lines[i]
		var pos := TextStyle.baseline(p, line, i, layout.lines.size(), text_step(p), ascent, height)
		var piece := Rect2(pos - Vector2(0.0, ascent), Vector2(float(line.width), height))
		box = piece if i == 0 else box.merge(piece)
	return box.grow(float(TextStyle.outline(p)) + absf(float(TextStyle.shadow(p))))


# カメラ制御の光源の影：光を当てる段のある物ごとに、同じカメラ制御の他の光を当てる物を「影を落とす物」として渡す。
func _sync_light_shadows(resolution: Vector2i) -> bool:
	var lit := []
	for id: Variant in _portrait_outputs:
		var entry: Dictionary = _portrait_outputs[id]
		if entry.get("filters") == null or entry.get("surface") == null or not entry.has("frame") \
				or entry.get("kind", "portrait") in BAND_KINDS:
			continue
		var item := CameraLights.item_of(ObjectFilterChain.effects(entry.frame))
		if not item.is_empty():
			lit.append({"entry": entry, "item": item})
	var changed := false
	var to_uv := Transform2D(Vector2(1.0 / maxf(resolution.x, 1.0), 0.0), Vector2(0.0, 1.0 / maxf(resolution.y, 1.0)), Vector2.ZERO)
	for receiver: Dictionary in lit:
		var list := []
		var redraw := false
		if CameraLights.casts_shadow(receiver.item):
			for caster: Dictionary in lit:
				if caster == receiver or caster.item.get("group") != receiver.item.get("group") \
						or caster.entry.frame.has("trail_key") or list.size() >= CameraLights.MAX_OCCLUDERS:
					continue
				var frame: Dictionary = caster.entry.frame
				var placed: Transform2D = caster.item.get("placed", Transform2D.IDENTITY)
				if absf(placed.determinant()) < 1e-9:
					continue
				var to_surface := to_uv * _portrait_surface_view(resolution) \
					* _portrait_pose_transform(frame.pose, _camera_for(frame)) * placed.affine_inverse()
				var shade := CameraLights.occluder(caster.item, to_surface)
				var surface: SubViewport = caster.entry.surface
				shade.texture = surface.get_texture()
				redraw = redraw or surface.render_target_update_mode == SubViewport.UPDATE_ONCE
				list.append(shade)
		changed = receiver.entry.filters.set_shadows(CameraLights.occluder_values(list), redraw) or changed
	return changed


# 物の絵の範囲（描くときの原点から）。AviUtl2 のフィルタ効果の中心X・Yはこの中心から測り、
# 「サイズ固定」と「境界ぼかし」はこの大きさを使う。骨組みの立ち絵は分からないので原点（足元）の大きさ0。
# 一枚絵の立ち絵は AviUtl2 の画像ファイルと同じく絵の中央が原点。
func _object_rect(frame: Dictionary) -> Rect2:
	if has_art(frame):
		var art := _frame_clip_art(frame)
		if not art.is_empty():
			return Rect2(-art.foot, (art.region as Rect2).size)
		return Rect2()
	if String(frame.get("source", "")).ends_with(".json"):
		return Rect2()
	var image := _texture(String(frame.get("source", "")))
	if image == null:
		return Rect2()
	var size := image.get_size()
	var single := Rect2(-size * 0.5, size)
	return Cuts.Troop.rect(frame.troop, single) if frame.has("troop") else single


func _sync_outline(output: TextureRect, source: SubViewport, resolution: Vector2i, stroke: Dictionary) -> void:
	# フィルタ効果があると縁取りの子画面はその中へ入れ子にされるため、名前でなく覚えた物で引く。
	var horizontal := output.get_meta(&"outline_horizontal") as SubViewport if output.has_meta(&"outline_horizontal") else null
	if stroke.is_empty():
		if horizontal != null:
			source.reparent(self)
			_remove_output(horizontal)
			output.remove_meta(&"outline")
			output.remove_meta(&"outline_parameters")
			output.remove_meta(&"outline_horizontal")
		return
	output.set_meta(&"outline", stroke)
	if horizontal == null:
		horizontal = _new_surface(source.size)
		horizontal.name = "OutlineHorizontal"
		output.add_child(horizontal)
		output.set_meta(&"outline_horizontal", horizontal)
		var plate := TextureRect.new()
		plate.texture = source.get_texture()
		plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		horizontal.add_child(plate)
		var material := ShaderMaterial.new()
		material.shader = OutlineHorizontal
		plate.material = material
		source.reparent(horizontal)
		horizontal.render_target_update_mode = SubViewport.UPDATE_ONCE
	var plate := horizontal.get_child(0) as TextureRect
	var radius: Vector2 = float(stroke.width) * Vector2(resolution) / _output_area(output).size
	if horizontal.size != source.size:
		horizontal.size = source.size
		horizontal.render_target_update_mode = SubViewport.UPDATE_ONCE
	plate.size = horizontal.size
	var horizontal_material := plate.material as ShaderMaterial
	if horizontal_material.get_shader_parameter("radius") != radius.x:
		horizontal_material.set_shader_parameter("radius", radius.x)
		horizontal.render_target_update_mode = SubViewport.UPDATE_ONCE
	if source.render_target_update_mode == SubViewport.UPDATE_ONCE:
		horizontal.render_target_update_mode = SubViewport.UPDATE_ONCE
	var output_material := output.material as ShaderMaterial
	if output_material == null:
		# フィルタ効果の前段で縁取りを付けるので、表示の材質は縁取りを持たない。
		output.remove_meta(&"outline_parameters")
		return
	var parameters := [stroke.color, radius.y, output.self_modulate.a, output_material.get_instance_id()]
	if output.get_meta(&"outline_parameters", []) != parameters:
		output.set_meta(&"outline_parameters", parameters)
		output_material.set_shader_parameter("outline_alpha", horizontal.get_texture())
		output_material.set_shader_parameter("outline_radius_y", radius.y)
		output_material.set_shader_parameter("outline_color", stroke.color)
		output_material.set_shader_parameter("outline_opacity", output.self_modulate.a)


func _mask_available(mask: Dictionary) -> bool:
	return mask.is_empty() or mask.kind != "png_alpha" or _texture(mask.source) != null


func _order_layer(layer: Control, index: int) -> bool:
	if layer.get_index() == index:
		return false
	layer.get_parent().move_child(layer, index)
	return true


func _remove_output(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()


func _set_output_layout(output: TextureRect) -> void:
	var placed := _area_on(_stage_view())
	output.position = placed.position
	output.size = placed.size


# 子を描いた面とUVは保ち、親に重ねる絵だけを舞台内で移動・拡大・回転する。
# シーンの解像度が舞台と違う子は、そのシーンの枠だけを切り出して重ねる（meta の crop、舞台の座標）。
func _set_composition_layout(output: TextureRect, placement: Transform2D) -> bool:
	var stage_scale := _stage_view().x.x
	var area := _area()
	var crop: Rect2 = output.get_meta(&"crop", area)
	# 出力は子画面の層（親の範囲の左上が原点）に置く。
	var top_left := (placement * crop.position - area.position) * stage_scale
	var size := crop.size * stage_scale
	var factor := placement.get_scale()
	var angle := placement.get_rotation()
	_crop_composition_texture(output, crop)
	if output.position == top_left and output.size == size and output.scale == factor and output.rotation == angle:
		return false
	output.position = top_left
	output.size = size
	output.scale = factor
	output.rotation = angle
	return true


# 枠で切り出す子は、面の絵の一部を使う。面の範囲全体を使う子は面の絵をそのまま使う。
func _crop_composition_texture(output: TextureRect, crop: Rect2) -> void:
	var area := _output_area(output)
	var whole := crop == area
	var atlas := output.texture as AtlasTexture
	if whole:
		if atlas != null:
			output.texture = atlas.atlas
		return
	if atlas == null:
		atlas = AtlasTexture.new()
		atlas.atlas = output.texture
		output.texture = atlas
	var pixels := Vector2(atlas.atlas.get_size()) / area.size
	var region := Rect2((crop.position - area.position) * pixels, crop.size * pixels)
	if atlas.region != region:
		atlas.region = region


# 同じ描画更新で交代する兄弟にだけ、同じ解像度の面と表示先を渡す。予備は次の更新へ持ち越さない。
func _sync_compositions(frames: Array[Dictionary], resolution: Vector2i, force := false) -> bool:
	if _composition_layer == null or (_compositions.is_empty() and frames.is_empty()):
		return false
	var active := {}
	for item: Dictionary in frames:
		active[item.id] = true
	var retiring := []
	var dirty := false
	for id: Variant in _compositions.keys():
		if active.has(id):
			continue
		if _compositions[id].size == resolution:
			retiring.append(id)
		else:
			_drop_composition(id)
		dirty = true
	for i in frames.size():
		var item: Dictionary = frames[i]
		var id: Variant = item.id
		var rebound := false
		if not _compositions.has(id):
			if retiring.is_empty():
				var surface := _new_composition(resolution)
				_compositions[id] = surface
				_composition_outputs[id] = _new_output(surface, _composition_layer)
			else:
				var previous: Variant = retiring.pop_back()
				_compositions[id] = _compositions[previous]
				_composition_outputs[id] = _composition_outputs[previous]
				_compositions.erase(previous)
				_composition_outputs.erase(previous)
				rebound = true
			dirty = true
		var surface: SubViewport = _compositions[id]
		var output: TextureRect = _composition_outputs[id]
		dirty = _order_layer(output, i) or dirty
		var stroke: Dictionary = item.get("outline", {})
		dirty = _apply_output(output, item.mask, item.opacity, item.blend, not stroke.is_empty()) or dirty
		output.set_meta(&"placement", item.placement)
		var real_scene := not item.has("filter_object") and not item.has("image_composite")
		# 子シーンの面は、親の範囲と子シーンの枠を合わせた範囲を描く（子シーンが親より大きくても切れない）。
		# どちらも中心は舞台の中心なので、面の中心は変わらない。
		var span := _area().merge(Cuts.scene_rect(item.shot)) if real_scene else _area()
		var span_changed: bool = output.get_meta(&"area", span) != span
		output.set_meta(&"area", span)
		output.set_meta(&"crop", Cuts.scene_rect(item.shot) if real_scene else span)
		dirty = _set_composition_layout(output, item.placement) or dirty
		var resized_now := surface.size != resolution
		if resized_now:
			_resize_surface(surface, resolution)
			_crop_composition_texture(output, output.get_meta(&"crop"))
		var canvas = surface.get_child(0)
		canvas._given_area = span
		_sync_child_particle_map(canvas, output, surface)
		# 子のIDが同じでも、参照先や親が替わった最初の描画では奥の面から描き直す。
		var source_changed := not is_same(canvas.shot, item.shot)
		var hide_changed: bool = canvas.dialogue_hidden != dialogue_hidden
		canvas.dialogue_hidden = dialogue_hidden
		canvas.scene_frame = real_scene
		canvas.shot = item.shot
		if canvas._apply_frame(item.frame, resolution, force or rebound or source_changed or resized_now or hide_changed or span_changed):
			surface.render_target_update_mode = SubViewport.UPDATE_ONCE
			dirty = true
		_sync_outline(output, surface, resolution, stroke)
		output.visible = not item.get("hidden", false)
		dirty = _sync_composition_filters(output, surface, _with_scene_before(item.get("filters", [])), resolution) or dirty
	for id in retiring:
		_drop_composition(id)
	return dirty


# シーンチェンジの項目に、前の場面の子画面の絵を渡す（前の場面は同じ並びの先に作ってある）。
func _with_scene_before(items: Array) -> Array:
	var result := []
	for item: Dictionary in items:
		if item.has("before_id"):
			var surface: SubViewport = _compositions.get(item.before_id)
			item = item.duplicate()
			item.before = surface.get_texture() if surface != null else null
			# 前の場面に効果が掛かっていれば（自作の場面切替の obj.effect）、掛けた後の絵を渡す。
			var shown: TextureRect = _composition_outputs.get(item.before_id)
			if shown != null and shown.has_meta(&"filter_chain"):
				item.before = shown.texture
		result.append(item)
	return result


# フィルタオブジェクトの効果を、上の段をまとめた子画面の絵全体に掛ける（物に付けた効果と同じ仕組み）。
# 子画面の絵は描画の範囲（_area。普通は舞台）と同じ大きさで、中心が舞台の中央。効果の時刻はフィルタオブジェクトの帯のもの。
func _sync_composition_filters(output: TextureRect, surface: SubViewport, items: Array, resolution: Vector2i) -> bool:
	var chain = output.get_meta(&"filter_chain") if output.has_meta(&"filter_chain") else null
	output.set_meta(&"filter_items", items)
	if items.is_empty():
		if chain == null:
			return false
		chain.release()
		output.remove_meta(&"filter_chain")
		output.texture = surface.get_texture()
		return true
	if chain == null:
		chain = ObjectFilterChain.new()
		output.set_meta(&"filter_chain", chain)
	# 範囲の中心はいつも舞台の中心（MID）なので、中心はそのまま、倍率だけ面の範囲に合わせる。
	var basis := Transform2D(0.0, Vector2(resolution) / _output_area(output).size, 0.0, Vector2(resolution) * 0.5)
	var rebuilt: bool = chain.sync(output, surface, self, items, basis, {}, _texture, FRAME * 0.5)
	if surface.render_target_update_mode == SubViewport.UPDATE_ONCE:
		chain.arm()
	if output.texture != chain.output:
		output.texture = chain.output
		rebuilt = true
	return rebuilt


# 引き継ぐ相手のない描画先は、子孫ごと描画ツリーから外す。
func _drop_composition(id: Variant) -> void:
	_sync_composition_filters(_composition_outputs[id], _compositions[id], [], Vector2i.ZERO)
	_remove_output(_composition_outputs[id])
	_remove_output(_compositions[id])
	_composition_outputs.erase(id)
	_compositions.erase(id)


func _new_surface(resolution: Vector2i) -> SubViewport:
	var surface := SubViewport.new()
	surface.disable_3d = true
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	surface.size = resolution
	return surface


func _new_composition(resolution: Vector2i, preview := false) -> SubViewport:
	var surface := _new_surface(resolution)
	var canvas = get_script().new()
	canvas._inside_composition = true
	canvas._area_host = self
	canvas.editor_backdrop = preview
	canvas._smooth_subtitles = _smooth_subtitles
	canvas._textures = _textures
	canvas._rigs = _rigs
	canvas._sprite_bank = _sprite_bank
	canvas._gpu_root = self if _gpu_root == null else _gpu_root
	canvas.size = resolution
	surface.add_child(canvas)
	add_child(surface)
	return surface


func _resize_surface(surface: SubViewport, resolution: Vector2i) -> void:
	if surface.size != resolution:
		surface.size = resolution
		var content: Control = surface.get_child(0)
		content.size = resolution
		content.queue_redraw()
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE


func _resize_composition_tree(resolution: Vector2i) -> void:
	if _frame_buffer_surface != null:
		_resize_surface(_frame_buffer_surface, resolution)
	if _glow_scene != null:
		_resize_surface(_glow_scene, resolution)
		_glow_scene.get_child(0)._resize_composition_tree(resolution)
	for entry: Dictionary in _portrait_outputs.values():
		if entry.surface != null and entry.has("frame"):
			if _sync_object_surface(entry, resolution):
				entry.painter.queue_redraw()
	for group: Dictionary in _clip_groups.values():
		for surface: SubViewport in [group.base_surface, group.clip_surface]:
			if surface.size != resolution:
				_resize_surface(surface, resolution)
				surface.get_child(0).queue_redraw()
				surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _particle_layer != null:
		_particle_resolution = resolution
		for entry: Dictionary in _particle_outputs.values():
			if entry.surface != null:
				_resize_surface(entry.surface, _particle_output_resolution(resolution, entry.battle))
	for id: Variant in _compositions:
		var surface: SubViewport = _compositions[id]
		var output: TextureRect = _composition_outputs[id]
		_resize_surface(surface, resolution)
		surface.get_child(0)._resize_composition_tree(resolution)
		_sync_outline(output, surface, resolution, output.get_meta(&"outline", {}))
		_sync_composition_filters(output, surface, _with_scene_before(output.get_meta(&"filter_items", [])), resolution)


func _on_resize() -> void:
	if not _inside_composition and _composition_count > 0:
		_resize_composition_tree(_composition_resolution(_composition_count))
	_refresh_frame()


# 場面を描く順に、画面を読む範囲とテキストも今の時刻にそろえる。
func _refresh_frame() -> void:
	queue_redraw()
	_layout_frame_buffer()
	if not _pose.is_empty():
		for frame: Dictionary in _pose.gpu_particles:
			var entry: Dictionary = _gpu_bands.get(frame.id, {})
			if entry.is_empty():
				continue
			var view := _stage_view()
			var placed := _area_on(view)
			entry.clip.position = placed.position
			entry.clip.size = placed.size
			var local := view * _camera_for(frame)
			local.origin -= placed.position
			var pose: Dictionary = frame.pose
			var linked: Dictionary = entry.get("linked", {})
			if linked.is_empty():
				entry.node.transform = local * Transform2D(deg_to_rad(float(pose.get("rotation", 0.0))), Vector2.ONE * float(pose.scale),
					0.0, Vector2(pose.x, pose.y))
			else:
				entry.node.transform = local * _gpu_linked_transform(entry, pose)
			var opacity := clampf(float(pose.opacity), 0.0, 1.0)
			entry.node.set_band_opacity(opacity)
			entry.wipe.modulate.a = opacity
			if not linked.is_empty() and linked.object:
				# 舞台の物から出す帯の「消えていく写し」は、立ち絵を描かなくなってから、人物の今の位置に描く。
				var link: Dictionary = frame.get("gpu_link", {})
				entry.wipe.modulate.a = opacity * float(link.get("target_opacity", 1.0)) if link.get("hiding", false) else 0.0
				# 写しは人物の位置に置く（帯の元の道筋でずらした分は含めない）。
				var shift := Vector2.ZERO
				if not linked.own_keys.is_empty():
					shift = Cuts.Gpu.path_at(linked.own_keys, float(frame.offset))[0]
				entry.wipe.position = entry.node.emitter_offset(float(frame.offset)) - shift
	if _composition_layer != null:
		var placed := _area_on(_stage_view())
		_composition_layer.position = placed.position
		_composition_layer.size = placed.size
		if _glow_scene_output != null:
			_set_output_layout(_glow_scene_output)
			_sync_child_particle_map(_glow_scene.get_child(0), _glow_scene_output, _glow_scene)
		for id: Variant in _composition_outputs:
			var output: TextureRect = _composition_outputs[id]
			_set_composition_layout(output, output.get_meta(&"placement", Transform2D.IDENTITY))
			var surface: SubViewport = _compositions[id]
			_sync_child_particle_map(surface.get_child(0), output, surface)
		for entry: Dictionary in _portrait_outputs.values():
			if entry.surface == null:
				entry.painter.queue_redraw()
			else:
				_set_portrait_layout(entry)
		for group: Dictionary in _clip_groups.values():
			_set_output_layout(group.output)
		for entry: Dictionary in _particle_outputs.values():
			if entry.surface == null:
				entry.painter.queue_redraw()
			else:
				_place_particle_output(entry)
		_foreground.queue_redraw()
	_redraw_band_outputs()
	_redraw_upper_holders()
	if _texts != null:
		_redraw_dialogue()
		_sync_screen_effects()


# 演出座標を余白のある下見と全画面の両方に当てはめる。
# 全画面と下見では、シーンの設定の解像度の枠（中心は舞台の中心）を画面いっぱいに合わせる。
func _stage_view() -> Transform2D:
	var area := _view_area()
	var fitted := minf(size.x / area.size.x, size.y / area.size.y)
	if editor_percent > 0:
		fitted = editor_percent / 100.0 / get_viewport().get_stretch_transform().x.length()
	return Transform2D(Vector2.RIGHT * fitted, Vector2.DOWN * fitted, (size - area.size * fitted) * 0.5 - area.position * fitted)


# 画面に合わせる範囲（舞台の座標）。子画面では親の描画面の範囲（_area）、戦場の上では今までどおり舞台全体。
func _view_area() -> Rect2:
	if _inside_composition:
		return _area()
	if not _fits_scene():
		return Rect2(Vector2.ZERO, FRAME)
	return Cuts.scene_rect(shot)


# 描画面（子画面・物の描画面・画面を読む効果）が受け持つ舞台の範囲。普通は舞台全体（1920×1080）。
# 舞台より大きいシーンでは、シーンの枠まで広げる（子画面で描く物が中央の 1920×1080 で切れないように）。
# 枠と舞台はどちらも中心が舞台の中心なので、範囲の中心はいつも舞台の中心。子画面の中の Canvas は親の範囲を使う。
func _area() -> Rect2:
	if _inside_composition:
		if _given_area.has_area():
			return _given_area
		# 子画面は効果や縁取りの子画面へ入れ子にされることがあるので、親の木ではなく作った Canvas を覚えて引く。
		if _area_host != null and is_instance_valid(_area_host):
			return _area_host._area()
		return Rect2(Vector2.ZERO, FRAME)
	if not _fits_scene():
		return Rect2(Vector2.ZERO, FRAME)
	return Rect2(Vector2.ZERO, FRAME).merge(Cuts.scene_rect(shot))


# 子画面の出力が持つ面の範囲（子シーンは親より広いことがある）。
func _output_area(output: Control) -> Rect2:
	return output.get_meta(&"area", _area())


# 描画面の範囲を view で写した四角（画面または描画面の画素）。
func _area_on(view: Transform2D) -> Rect2:
	var area := _area()
	return Rect2(view * area.position, area.size * view.x.x)


# 舞台の座標を、範囲全体を resolution の画素に収めた描画面の画素へ写す変換。
func _area_pixels(resolution: Vector2) -> Transform2D:
	var area := _area()
	var scale_xy := resolution / area.size
	return Transform2D(Vector2.RIGHT * scale_xy.x, Vector2.DOWN * scale_xy.y, -area.position * scale_xy)


func _fits_scene() -> bool:
	return not _inside_composition and not _particle_map_projector.is_valid()


# シーンの解像度・背景色が変わったら、描画面の並びと編集画面の切り抜きを合わせ直す。
func _follow_scene_settings() -> void:
	var settings := [Cuts.scene_rect(shot), Cuts.scene_background(shot)]
	if settings == _scene_settings_seen:
		return
	var resized_frame: bool = _scene_settings_seen.is_empty() or settings[0] != _scene_settings_seen[0]
	_scene_settings_seen = settings
	queue_redraw()
	if resized_frame and is_inside_tree():
		_on_resize()
		output_changed.emit()


# 画面上の作品の面（全画面・下見ではシーンの枠、子画面では舞台全体）。編集画面の切り抜きと操作枠に使う。
func output_rect() -> Rect2:
	var view := _stage_view()
	var area := _view_area()
	return Rect2(view * area.position, area.size * view.x.x)


# 画面上のシーンの枠。
func _scene_screen_rect(view: Transform2D) -> Rect2:
	var area := Cuts.scene_rect(shot)
	return Rect2(view * area.position, area.size * view.x.x)


# シーンの枠の外を、下地の色で覆う（枠の外の物は AviUtl2 と同じく見せない）。
func _draw_scene_mask() -> void:
	if not _fits_scene() or not draws_opaque_backdrop() or Cuts.scene_size(shot) == FRAME:
		return
	var outside := Color("404040") if editor_backdrop else Color("#10171f")
	var inner := _scene_screen_rect(_stage_view())
	var whole := Rect2(Vector2.ZERO, size)
	var right := inner.end.x
	var bottom := inner.end.y
	_scene_mask.draw_rect(Rect2(0, 0, whole.size.x, maxf(0.0, inner.position.y)), outside)
	_scene_mask.draw_rect(Rect2(0, bottom, whole.size.x, maxf(0.0, whole.size.y - bottom)), outside)
	_scene_mask.draw_rect(Rect2(0, inner.position.y, maxf(0.0, inner.position.x), inner.size.y), outside)
	_scene_mask.draw_rect(Rect2(right, inner.position.y, maxf(0.0, whole.size.x - right), inner.size.y), outside)


# 先の効果を含む画面を次の効果が読むよう、トラック順にコピーと描画を交互に置く。
func _make_screen_region(layer: Control, shader: Shader) -> Dictionary:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	layer.add_child(copy)
	var display := ColorRect.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = shader
	display.material = material
	layer.add_child(display)
	return {"copy": copy, "display": display, "material": material}


func _sync_screen_effects() -> void:
	if _glow_scene == null:
		_sync_ripples()
		_sync_grayscale()
	_sync_glows()


func _sync_ripples() -> void:
	var frames: Array = _pose.get("distortion_regions", [])
	if frames.is_empty() and _ripples.is_empty():
		return
	var used := 0
	var view := _stage_view()
	if view.x.x > 0.0 and not frames.is_empty():
		var stage := _area()
		var to_pixels := get_viewport().get_final_transform() * get_global_transform_with_canvas()
		var stage_pixels := to_pixels * _area_on(view)
		if stage_pixels.has_area():
			for frame: Dictionary in frames:
				var pose: Dictionary = frame.pose
				if float(pose.amount) <= 0.0:
					continue
				var region: Dictionary = frame.track.region
				var authored := Rect2(region.x, region.y, region.width, region.height)
				var inside := stage.intersection(authored)
				if not inside.has_area():
					continue
				if used == _ripples.size():
					_ripples.append(_make_screen_region(_ripple_layer, Ripple))
				var item: Dictionary = _ripples[used]
				item.copy.z_index = _depth_for(frame.id)
				item.display.z_index = _depth_for(frame.id)
				_update_ripple(item, frame, authored, inside, view, to_pixels, stage_pixels)
				used += 1
	for i in range(used, _ripples.size()):
		var item: Dictionary = _ripples[i]
		item.copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
		item.display.hide()


func _update_ripple(item: Dictionary, frame: Dictionary, authored: Rect2, inside: Rect2,
		view: Transform2D, to_pixels: Transform2D, stage_pixels: Rect2) -> void:
	var pose: Dictionary = frame.pose
	var axis := Vector2.RIGHT.rotated(deg_to_rad(float(pose.angle)))
	var displacement := to_pixels.basis_xform(axis * float(pose.amount) * view.x.x)
	var box := Rect2(view * inside.position, inside.size * view.x.x)
	var screen := to_pixels * box
	# 端の画素を補間できるように、波が届く範囲の少し外まで取る。
	var margin := displacement.abs() + Vector2.ONE * 2.0
	var padded := Rect2(screen.position - margin, screen.size + 2.0 * margin).intersection(stage_pixels)
	var first := padded.position.floor()
	var copy: BackBufferCopy = item.copy
	var copy_rect := Rect2(first, padded.end.ceil() - first)
	if copy.rect != copy_rect:
		copy.rect = copy_rect
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	var display: ColorRect = item.display
	display.position = box.position
	display.size = box.size
	var material: ShaderMaterial = item.material
	var offset := inside.position - authored.position
	material.set_shader_parameter("stage_pixels", Vector4(stage_pixels.position.x, stage_pixels.position.y,
		stage_pixels.size.x, stage_pixels.size.y))
	material.set_shader_parameter("logical_crop", Vector4(offset.x, offset.y, inside.size.x, inside.size.y))
	material.set_shader_parameter("region_size", authored.size)
	material.set_shader_parameter("wave_axis", Vector2(-axis.y, axis.x) / float(pose.wavelength))
	material.set_shader_parameter("amplitude_pixels", displacement)
	material.set_shader_parameter("phase", fposmod(float(frame.offset) * float(pose.rate), 1.0))
	material.set_shader_parameter("feather", pose.feather)
	display.show()


# 白黒まで描かれた画面から、各範囲の光だけを小さい画面に作る。
func _sync_glows() -> void:
	var frames: Array = _pose.get("glow_regions", [])
	var used := 0
	var view := _stage_view()
	if _glow_scene != null and view.x.x > 0.0:
		var stage := _area()
		var to_pixels := get_viewport().get_final_transform() * get_global_transform_with_canvas()
		for frame: Dictionary in frames:
			var pose: Dictionary = frame.pose
			if float(pose.strength) <= 0.0 or float(pose.threshold) >= 100.0:
				continue
			var region: Dictionary = frame.track.region
			var authored := Rect2(region.x, region.y, region.width, region.height)
			var inside := stage.intersection(authored)
			if not inside.has_area():
				continue
			var box := Rect2(view * inside.position, inside.size * view.x.x)
			var screen := to_pixels * box
			if not screen.has_area():
				continue
			if used == _glows.size():
				_glows.append(_make_glow_region())
			_update_glow(_glows[used], pose, authored, inside, box, screen)
			used += 1
	for i in range(used, _glows.size()):
		var item: Dictionary = _glows[i]
		if not item.display.visible:
			continue
		item.copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
		item.display.hide()
		item.filter.render_target_update_mode = SubViewport.UPDATE_DISABLED
		item.filter.size = Vector2i(2, 2)
		item.passes[0].material.set_shader_parameter("source_image", null)
		item.signature = []


# 小さな画面で明るい色を取り出し、横と縦を別にぼかす。
func _make_glow_region() -> Dictionary:
	var item := _make_screen_region(_glow_layer, Glow)
	var filter := _new_surface(Vector2i(2, 2))
	# 子の画面から先に描く順序を使い、どの発光も今の場面を読めるようにする。
	var parent: Node = self if _glows.is_empty() else _glows.back().filter
	parent.add_child(filter)
	_glow_scene.reparent(filter)
	var passes: Array[ColorRect] = []
	for operation in 3:
		if operation > 0:
			var copy := BackBufferCopy.new()
			copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
			filter.add_child(copy)
		var panel := ColorRect.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = Glow
		material.set_shader_parameter("operation", operation)
		panel.material = material
		filter.add_child(panel)
		passes.append(panel)
	item["filter"] = filter
	item["passes"] = passes
	item["signature"] = []
	item.material.set_shader_parameter("glow_image", filter.get_texture())
	return item


func _update_glow(item: Dictionary, pose: Dictionary, authored: Rect2, inside: Rect2,
		box: Rect2, screen: Rect2) -> void:
	var copy: BackBufferCopy = item.copy
	var first := screen.position.floor()
	var rect := Rect2(first, screen.end.ceil() - first)
	if copy.rect != rect:
		copy.rect = rect
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	var display: ColorRect = item.display
	display.position = box.position
	display.size = box.size
	var material: ShaderMaterial = item.material
	var offset := inside.position - authored.position
	material.set_shader_parameter("logical_crop", Vector4(offset.x, offset.y, inside.size.x, inside.size.y))
	material.set_shader_parameter("region_size", authored.size)
	material.set_shader_parameter("strength", float(pose.strength) * 0.01)
	material.set_shader_parameter("feather", pose.feather)
	var signature := [inside, pose.radius, pose.threshold, _glow_scene, _glow_scene.size]
	if item.signature != signature:
		item.signature = signature
		_filter_glow(item, pose, inside)
	display.show()


func _filter_glow(item: Dictionary, pose: Dictionary, inside: Rect2) -> void:
	var radius := float(pose.radius)
	var reduction := 1 if radius <= 4.0 else (2 if radius <= 24.0 else 4)
	var area := _area()
	var source_uv := Rect2((inside.position - area.position) / area.size, inside.size / area.size)
	var full_size := source_uv.size * Vector2(_glow_scene.size)
	var filtered_size := Vector2i((full_size / float(reduction)).ceil()).max(Vector2i(2, 2))
	var surface: SubViewport = item.filter
	surface.size = filtered_size
	for panel: ColorRect in item.passes:
		panel.size = filtered_size
	var prefilter: ShaderMaterial = item.passes[0].material
	prefilter.set_shader_parameter("source_image", _glow_scene.get_texture())
	prefilter.set_shader_parameter("source_rect", Vector4(source_uv.position.x, source_uv.position.y, source_uv.size.x, source_uv.size.y))
	prefilter.set_shader_parameter("source_step", source_uv.size / Vector2(filtered_size))
	prefilter.set_shader_parameter("samples_per_axis", reduction)
	prefilter.set_shader_parameter("threshold", float(pose.threshold) * 0.01)
	var horizontal: ShaderMaterial = item.passes[1].material
	var vertical: ShaderMaterial = item.passes[2].material
	horizontal.set_shader_parameter("blur_radius", radius * float(filtered_size.x) / inside.size.x)
	vertical.set_shader_parameter("blur_radius", radius * float(filtered_size.y) / inside.size.y)
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE


# 描く範囲の少し外までコピーし、端のピクセルもコピーされた色を読む。
func _sync_grayscale() -> void:
	var frames: Array = _pose.get("grayscale_regions", [])
	if frames.is_empty() or float(frames[0].pose.strength) <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		if _grayscale_rect.visible:
			_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
			_grayscale_rect.hide()
		return
	var frame: Dictionary = frames[0]
	_grayscale_buffer.z_index = _depth_for(frame.id)
	_grayscale_rect.z_index = _depth_for(frame.id)
	var region: Dictionary = frame.track.region
	var stage_box := _area()
	var inside := stage_box.intersection(Rect2(region.x, region.y, region.width, region.height))
	var view := _stage_view()
	var rect := Rect2(view * inside.position, inside.size * view.x.x)
	# Godot 4.7 の描画側は、コピー範囲をビューポートの描画ピクセルで受け取る。
	var to_pixels := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var copied := (to_pixels * rect).grow(2.0)
	if _grayscale_buffer.rect != copied:
		_grayscale_buffer.rect = copied
	if _grayscale_buffer.copy_mode != BackBufferCopy.COPY_MODE_RECT:
		_grayscale_buffer.copy_mode = BackBufferCopy.COPY_MODE_RECT
	_grayscale_rect.position = rect.position
	_grayscale_rect.size = rect.size
	_grayscale_material.set_shader_parameter("strength", clampf(float(frame.pose.strength) * 0.01, 0.0, 1.0))
	_grayscale_rect.show()


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = Rig.read_image("res://data/strategy/scenario.json", path)
	return _textures[path]


func _rig(path: String) -> Dictionary:
	if not _rigs.has(path):
		_rigs[path] = Rig.load_file(Rig.image_path("res://data/strategy/scenario.json", path))
	return _rigs[path]


# 作者が経路を操作する間だけ、世界を固定した倍率と位置で描く。
func set_camera_overview(view: Variant) -> void:
	if _camera_overview == view:
		return
	_camera_overview = view
	for entry: Dictionary in _portrait_outputs.values():
		if entry.surface != null and entry.has("frame"):
			_sync_object_surface(entry, entry.resolution)
			entry.painter.queue_redraw()
			entry.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
			_sync_object_filters(entry, entry.frame, entry.resolution)
	for group: Dictionary in _clip_groups.values():
		for surface: SubViewport in [group.base_surface, group.clip_surface]:
			surface.get_child(0).queue_redraw()
			surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _glow_scene != null:
		var painter = _glow_scene.get_child(0)
		painter.set_camera_overview(view)
		_glow_scene.render_target_update_mode = SubViewport.UPDATE_ONCE
		for item: Dictionary in _glows:
			if item.display.visible:
				item.filter.render_target_update_mode = SubViewport.UPDATE_ONCE
	_refresh_frame()


# 現在絵がある背景の矩形を、画角に余白が入るかの判定に使う。
func camera_background_bounds() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for frame: Dictionary in _pose.get("backgrounds", []):
		var pose: Dictionary = frame.pose
		if float(pose.opacity) > 0.0 and float(pose.scale) > 0.0 and _texture(frame.source) != null:
			result.append(Rect2(Vector2(pose.x, pose.y), FRAME * float(pose.scale)))
	return result


# カメラは自分の画面にある絵と粒子にだけ掛ける。
func _camera_pose() -> Transform2D:
	if _camera_overview != null:
		return _camera_overview
	var camera: Dictionary = _pose.camera
	var zoom := clampf(float(camera.zoom), Cuts.CAMERA_ZOOM_MIN, Cuts.CAMERA_ZOOM_MAX)
	var origin := MID - Vector2(camera.x, camera.y) * zoom
	if _pose.has(Cuts.CAMERA_SHAKE):
		origin += Vector2(_pose[Cuts.CAMERA_SHAKE])
	return Transform2D(Vector2.RIGHT * zoom, Vector2.DOWN * zoom, origin)


# カメラ制御の対象を外した物は、カメラを掛けずに画面へ直接描く。
# 上のオブジェクトでクリッピングする物は、土台と同じカメラを使う。
func _camera_for(frame: Dictionary) -> Transform2D:
	return _camera_pose() if _follows_camera(frame) else Transform2D.IDENTITY


func _follows_camera(frame: Dictionary) -> bool:
	if _camera_overview != null:
		return true
	var track: Dictionary = frame.get("track", {})
	var flags := Cuts.heading_flags(track)
	if flags.upper:
		var run: Dictionary = _upper_runs.get(_upper_base_of.get(frame.get("id"), ""), {})
		return true if run.is_empty() else _follows_camera(run.base.frame)
	return flags.camera


# グループ制御を描くときの行列で重ねる種類（テキスト・窓・粒子）。
static func _group_matrix(frame: Dictionary) -> Transform2D:
	return frame.get("group_transform", Transform2D.IDENTITY)


func _background_camera(frame: Dictionary, camera: Transform2D) -> Transform2D:
	var follow := float(frame.track.get("pan_follow", 1.0))
	if follow == 1.0 or _camera_overview != null:
		return camera
	# 注目点の移動だけを変え、画面中央を基準にした拡大と揺れは共通にする。
	var focus := Vector2(_pose.camera.x, _pose.camera.y)
	camera.origin += (MID - focus) * camera.x.x * (follow - 1.0)
	return camera


func draws_opaque_backdrop() -> bool:
	return (not _inside_composition or _opaque_glow_source) and not _particle_map_projector.is_valid()


func _draw() -> void:
	if draws_opaque_backdrop():
		if editor_backdrop:
			var stage := _stage_view()
			draw_rect(Rect2(Vector2.ZERO, size), Color("404040"))
			draw_rect(_scene_screen_rect(stage) if _fits_scene() else Rect2(stage.origin, FRAME * stage.x.x), Color.BLACK)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color("#10171f"))
	# シーンの設定の背景色を、シーンの枠の中に一番下として塗る（透明なら塗らない）。
	if draws_opaque_backdrop() or scene_frame:
		var fill := Cuts.scene_background(shot)
		if fill.a > 0.0:
			draw_rect(_scene_screen_rect(_stage_view()), fill)
	if _scene_mask != null:
		_scene_mask.queue_redraw()
	var drawn := _pose if _frame_buffer_draw_pose.is_empty() else _frame_buffer_draw_pose
	if drawn.is_empty() or _glow_scene != null or not _draw_depth.is_empty():
		return
	var view := _stage_view()
	for frame: Dictionary in drawn.backgrounds:
		_draw_background(frame, view, _camera_for(frame), self)
	# マスクが無い場面は、従来通り一つの描画命令列にまとめる。
	if not _uses_portrait_outputs:
		for frame: Dictionary in drawn.portraits:
			if frame.get("mask", {}).is_empty():
				_draw_portrait(frame, view, _camera_for(frame), self)

func _draw_background(frame: Dictionary, view: Transform2D, camera_pose: Transform2D, painter: CanvasItem) -> void:
	var image := _texture(frame.source)
	if image == null:
		return
	var p: Dictionary = frame.pose
	var placed := view * _background_camera(frame, camera_pose) * Cuts.draw_transform(p)
	var area := Rect2(Vector2(p.x, p.y), FRAME * maxf(0, p.scale))
	# Z軸回転は絵の中心で回す（残りの標準描画は上の行列）。
	var turn := float(p.get("rotation", 0.0))
	if turn != 0.0:
		var center := area.get_center()
		placed *= Transform2D(deg_to_rad(turn), center) * Transform2D(0.0, -center)
	painter.draw_set_transform_matrix(placed)
	painter.draw_texture_rect(image, area, false, Color(1, 1, 1, clampf(p.opacity, 0, 1)))


func _draw_foreground() -> void:
	if _pose.is_empty() or not _draw_depth.is_empty():
		return
	var view := _stage_view()
	var stage := _area_on(view)
	if _particle_layer == null and not _pose.particles.is_empty():
		var world := view * _camera_pose()
		for frame: Dictionary in _pose.particles:
			_draw_spaced_particles(_foreground, frame, world, view, stage)
	for frame: Dictionary in _pose.effects:
		_draw_color_effect(frame, stage, _foreground)


func _draw_color_effect(frame: Dictionary, stage: Rect2, painter: CanvasItem) -> void:
	var color: Color = frame.pose.color
	color.a *= clampf(frame.pose.opacity, 0, 1)
	painter.draw_rect(stage, color)


# 通常帯の連続部分をまとめ、加算帯だけ直前の画面と重ねる。
func _sync_particle_outputs(frames: Array, resolution: Vector2i, ordered := false) -> void:
	if frames.is_empty():
		if _particle_layer != null:
			for id: String in _particle_outputs.keys():
				_drop_particle_output(id)
			_remove_output(_particle_layer)
			_particle_layer = null
		return
	if _particle_layer == null:
		_particle_layer = Control.new()
		_particle_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_particle_layer.show_behind_parent = true
		_foreground.add_child(_particle_layer)
	_particle_resolution = resolution
	var groups: Array[Dictionary] = []
	var previous_depth := -1
	for frame: Dictionary in frames:
		var additive: bool = frame.get("blend", "normal") == "add"
		var depth := _depth_for(frame.id)
		if (ordered and depth != previous_depth + 1) or additive or groups.is_empty() or groups.back().additive:
			groups.append({"id": frame.id, "additive": additive,
				"battle": additive and frame.get("space") == "battle", "frames": []})
		groups.back().frames.append(frame)
		previous_depth = depth
	var active := {}
	for i in groups.size():
		var group: Dictionary = groups[i]
		var id: String = group.id
		active[id] = true
		if _particle_outputs.has(id):
			var previous: Dictionary = _particle_outputs[id]
			if (previous.surface != null) != group.additive or previous.battle != group.battle:
				_drop_particle_output(id)
		if not _particle_outputs.has(id):
			_particle_outputs[id] = _new_particle_output(id, group.additive, resolution, group.battle)
		var entry: Dictionary = _particle_outputs[id]
		entry.frames = group.frames
		_order_layer(entry.layer, i)
		entry.painter.queue_redraw()
		var surface: SubViewport = entry.surface
		if surface != null:
			_resize_surface(surface, _particle_output_resolution(resolution, entry.battle))
			surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	for id: String in _particle_outputs.keys():
		if not active.has(id):
			_drop_particle_output(id)


# 加算帯を一枚の透過面に描いてから、立ち絵と同じ計算で重ねる。
func _new_particle_output(id: String, additive: bool, resolution: Vector2i, battle: bool) -> Dictionary:
	var painter := Control.new()
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painter.texture_filter = texture_filter
	painter.draw.connect(_draw_particle_output.bind(id, painter))
	if not additive:
		_particle_layer.add_child(painter)
		return {"layer": painter, "painter": painter, "surface": null, "battle": false}
	var surface := _new_surface(_particle_output_resolution(resolution, battle))
	painter.size = surface.size
	surface.add_child(painter)
	add_child(surface)
	var layer := _new_output(surface, _particle_layer)
	_apply_output(layer, {}, 1.0, "add")
	var entry := {"layer": layer, "painter": painter, "surface": surface, "battle": battle}
	_place_particle_output(entry)
	return entry


# 戦場は舞台の黒帯の範囲にも映るため、加算面を表示区画全体に広げる。
func _particle_output_resolution(resolution: Vector2i, battle: bool) -> Vector2i:
	if not battle or size.x <= 0.0 or size.y <= 0.0:
		return resolution
	var ratio := sqrt(minf(1.0, float(resolution.x * resolution.y) / (size.x * size.y)))
	return Vector2i((size * ratio).floor()).max(Vector2i(2, 2))


func _place_particle_output(entry: Dictionary) -> void:
	if entry.battle:
		entry.layer.position = Vector2.ZERO
		entry.layer.size = size
	else:
		_set_output_layout(entry.layer)


func _drop_particle_output(id: String) -> void:
	var entry: Dictionary = _particle_outputs[id]
	_particle_outputs.erase(id)
	_remove_output(entry.layer)
	if entry.surface != null:
		_remove_output(entry.surface)


# 表示の描画先が変わっても、同じカメラと粒子の位置・見た目を使う。
func _draw_particle_output(id: String, painter: Control) -> void:
	var entry: Dictionary = _particle_outputs.get(id, {})
	if not entry.has("frames"):
		return
	var view := _stage_view()
	var stage := _area_on(view)
	var surface: SubViewport = entry.surface
	var canvas_to_painter := Transform2D.IDENTITY
	if surface != null:
		if entry.battle:
			canvas_to_painter = Transform2D(0.0, Vector2(surface.size) / size, 0.0, Vector2.ZERO)
		else:
			view = _area_pixels(Vector2(surface.size))
			stage = Rect2(Vector2.ZERO, Vector2(surface.size))
	var world := view * _camera_pose()
	for frame: Dictionary in entry.frames:
		_draw_spaced_particles(painter, frame, world, view, stage, canvas_to_painter)


# 出生と運動は一つの式で求め、描く場所だけを切り替える。
func _draw_spaced_particles(painter: CanvasItem, frame: Dictionary, camera_world: Transform2D,
		stage_view: Transform2D, stage: Rect2, canvas_to_painter := Transform2D.IDENTITY) -> void:
	match frame.get("space", "camera"):
		"battle":
			var projections: Array = _particle_map_views.get(frame.id, [])
			if projections.is_empty():
				return
			painter.draw_set_transform_matrix(canvas_to_painter * _particle_canvas_to_screen().affine_inverse())
			var origin := Vector2(Cuts.CHANNELS.particle.x, Cuts.CHANNELS.particle.y)
			for selection: Dictionary in projections:
				var zoom: float = selection.zoom
				var at: Vector2 = selection.at - origin * zoom
				_draw_particles(painter, frame, Transform2D(0.0, Vector2.ONE * zoom, 0.0, at), selection.clip)
			painter.draw_set_transform_matrix(Transform2D.IDENTITY)
		"screen":
			_draw_particles(painter, frame, stage_view * _group_matrix(frame), stage)
		_:
			# カメラ制御の対象を外した粒子は、画面に固定したときと同じに描く。
			var world := camera_world if _follows_camera(frame) else stage_view
			_draw_particles(painter, frame, world * _group_matrix(frame), stage)


# 柔らかい縁のテクスチャを、最初に粒が見える時だけ作る。
static func _make_particle_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.65), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient
	return texture


# 入れ子の描画もアトラスを共有する。現在の帯で使う絵は再生中に捨てない。
class ParticleSpriteBank extends RefCounted:
	const MAX_PIXELS := 8 * 1024 * 1024
	const MAX_ENTRIES := 24
	var _entries := {}
	var _pixels := 0

	func fetch(sprite: Dictionary, key: Array) -> Dictionary:
		if _entries.has(key):
			var cached: Dictionary = _entries[key]
			_entries.erase(key)
			_entries[key] = cached
			return cached
		var loaded := Cuts.ParticleSprites.read(sprite)
		var textures: Array[Texture2D] = []
		var frame_size := Vector2i.ZERO
		if loaded.problem.is_empty():
			var image: Image = loaded.image
			frame_size = Cuts.ParticleSprites.frame_rect(sprite, image.get_size(), 0).size
			for index in int(sprite.frames):
				var region := Cuts.ParticleSprites.frame_rect(sprite, image.get_size(), index)
				# 隣のコマが混ざらないように切り出し、透明の縁を線形補間に合わせる。
				var frame := image.get_region(region)
				frame.fix_alpha_edges()
				textures.append(ImageTexture.create_from_image(frame))
		else:
			push_warning(String(loaded.problem))
		var pixels := frame_size.x * frame_size.y * textures.size()
		while not _entries.is_empty() and (_entries.size() >= MAX_ENTRIES or _pixels + pixels > MAX_PIXELS):
			var oldest: Array = _entries.keys()[0]
			_pixels -= int(_entries[oldest].pixels)
			_entries.erase(oldest)
		var art := {"textures": textures, "size": frame_size, "pixels": pixels}
		_entries[key] = art
		_pixels += pixels
		return art

	func clear() -> void:
		_entries.clear()
		_pixels = 0


# 秒ごとのサンプルからは、同じ帯と画像を参照するだけで復号しない。
func _sync_particle_sprites(frames: Array) -> bool:
	var records := {}
	var changed := false
	for frame: Dictionary in frames:
		var raw: Variant = frame.track.emitter.get("sprite")
		if not raw is Dictionary:
			continue
		var record: Dictionary = _sprite_tracks.get(frame.id, {})
		var pivot: Array = raw.get("pivot", []) if raw.get("pivot", []) is Array else []
		var look := [raw.get("fps"), pivot.duplicate(), frame.track.emitter.get("sprite_tint", false)]
		if record.is_empty() or not is_same(raw, record.sprite):
			var art := {}
			if Cuts.ParticleSprites.validate(raw).is_empty():
				art = _sprite_bank.fetch(raw, Cuts.ParticleSprites.image_key(raw))
			record = {"sprite": raw, "art": art, "look": look}
			changed = true
		elif record.look != look:
			record.look = look
			changed = true
		records[frame.id] = record
	changed = changed or records.size() != _sprite_tracks.size()
	_sprite_tracks = records
	return changed


# 描画は演出の枠で切り、黒い余白には出さない。
func _draw_particles(painter: CanvasItem, frame: Dictionary, world: Transform2D, stage: Rect2) -> void:
	var emitter: Dictionary = frame.track.emitter
	if emitter.has("sprite"):
		var art: Dictionary = _sprite_tracks.get(frame.id, {}).get("art", {})
		if not art.is_empty() and not art.textures.is_empty():
			_draw_lifetime_particles(painter, frame, world, stage, emitter, art)
		return
	if (not emitter.get("lifetime_curves", {}).is_empty() or float(emitter.get("aspect", 1.0)) < 1.0
			or Cuts.particle_variation_range(emitter, "size") != Vector2.ZERO):
		_draw_lifetime_particles(painter, frame, world, stage, emitter)
		return
	var tint: Color = frame.pose.color
	var alpha := tint.a
	var diameter := float(frame.pose.size) * world.x.x
	if alpha <= 0.0 or diameter <= 0.0:
		return
	var dimensions := Vector2.ONE * diameter
	var source_scale := _particle_texture.get_width() / diameter
	var cache: Cuts.ParticleBirths = _particle_births.get(frame.id)
	for particle: Vector3 in Cuts.particle_points(frame, cache):
		if particle.z <= 0.0:
			continue
		var center := world * Vector2(particle.x, particle.y)
		var area := Rect2(center - dimensions * 0.5, dimensions)
		var clipped := stage.intersection(area)
		if not clipped.has_area():
			continue
		tint.a = alpha * particle.z
		if clipped == area:
			painter.draw_texture_rect(_particle_texture, area, false, tint)
		else:
			var source := Rect2((clipped.position - area.position) * source_scale, clipped.size * source_scale)
			painter.draw_texture_rect_region(_particle_texture, clipped, source, tint)


# 形を設定した帯だけは、出生時刻ごとに見た目を変えて描く。
func _draw_lifetime_particles(painter: CanvasItem, frame: Dictionary, world: Transform2D, stage: Rect2, emitter: Dictionary,
		art := {}) -> void:
	var color: Color = frame.pose.color
	color.a *= clampf(float(frame.pose.opacity), 0.0, 1.0)
	var diameter := float(frame.pose.size) * world.x.x
	if color.a <= 0.0 or diameter <= 0.0:
		return
	var cache: Cuts.ParticleBirths = _particle_births.get(frame.id)
	var ages: Array[float] = []
	var sizes: Variant = [] if Cuts.particle_variation_range(emitter, "size") != Vector2.ZERO else null
	var points := Cuts.particle_points(frame, cache, ages, sizes)
	var sprite: Dictionary = emitter.sprite if not art.is_empty() else {}
	var texture: Texture2D = _particle_texture
	var pivot := Vector2(0.5, 0.5)
	var sprite_aspect := Vector2.ONE
	var sprite_tint := bool(emitter.get("sprite_tint", false))
	var lifetime := float(emitter.lifetime)
	if not sprite.is_empty():
		var sprite_size: Vector2i = art.size
		sprite_aspect.y = float(sprite_size.y) / sprite_size.x
		pivot = Vector2(float(sprite.pivot[0]), float(sprite.pivot[1]))
	var last_age := -1.0
	var look := Vector4.ZERO
	var tint := Color.TRANSPARENT
	# 一斉発生した粒は、同じ齢で同じ曲線と絵のコマを使う。
	for index in points.size():
		var age := ages[index]
		if age != last_age:
			last_age = age
			look = Cuts.particle_lifetime_look(emitter, age)
			tint = color * Cuts.particle_lifetime_tint(emitter, age)
			tint.a *= look.y
			if not sprite.is_empty():
				texture = art.textures[Cuts.ParticleSprites.frame_at(sprite, age * lifetime)]
				if not sprite_tint:
					tint = Color(1, 1, 1, tint.a)
		if tint.a <= 0.0 or look.x <= 0.0:
			continue
		var size_factor := 1.0 if sizes == null else float(sizes[index])
		if size_factor <= 0.0:
			continue
		var point := points[index]
		var center := world * Vector2(point.x, point.y)
		var dimensions := Vector2(1.0, look.w) * (diameter * look.x * size_factor) * sprite_aspect
		paint_lifetime_particle(painter, texture, center, dimensions, look.z, tint, stage, pivot)


# 大きさは横を基準にし、縦は原画の比率と設定した縦横比を掛ける。
static func paint_sprite_particle(node: CanvasItem, art: Dictionary, emitter: Dictionary, age: float,
		anchor: Vector2, dimensions: Vector2, degrees: float, tint: Color, bounds: Rect2) -> void:
	var sprite: Dictionary = emitter.sprite
	var size: Vector2i = art.size
	var dimension := dimensions * Vector2(1.0, float(size.y) / size.x)
	var pivot := Vector2(float(sprite.pivot[0]), float(sprite.pivot[1]))
	var look := tint if emitter.get("sprite_tint", false) else Color(1.0, 1.0, 1.0, tint.a)
	var age_seconds := age * float(emitter.lifetime)
	var texture: Texture2D = art.textures[Cuts.ParticleSprites.frame_at(sprite, age_seconds)]
	paint_lifetime_particle(node, texture, anchor, dimension, degrees, look, bounds, pivot)


# 回転した四隅を舞台の縁で切り、切った点のテクスチャ座標を求める。
static func paint_lifetime_particle(node: CanvasItem, texture: Texture2D, center: Vector2,
		dimensions: Vector2, degrees: float, tint: Color, bounds: Rect2,
		pivot := Vector2(0.5, 0.5)) -> void:
	var offset := dimensions * pivot
	var opposite := dimensions - offset
	if is_zero_approx(fmod(degrees, 360.0)):
		var area := Rect2(center - offset, dimensions)
		var clipped := bounds.intersection(area)
		if clipped == area:
			node.draw_texture_rect(texture, area, false, tint)
		elif clipped.has_area():
			var scale := texture.get_size() / dimensions
			node.draw_texture_rect_region(texture, clipped,
				Rect2((clipped.position - area.position) * scale, clipped.size * scale), tint)
		return
	var pose := Transform2D(deg_to_rad(degrees), center)
	var polygon := PackedVector2Array([
		pose * -offset, pose * Vector2(opposite.x, -offset.y), pose * opposite, pose * Vector2(-offset.x, opposite.y)])
	if bounds.has_point(polygon[0]) and bounds.has_point(polygon[1]) \
			and bounds.has_point(polygon[2]) and bounds.has_point(polygon[3]):
		node.draw_colored_polygon(polygon, tint,
			PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]), texture)
		return
	var border := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	var inverse := pose.affine_inverse()
	for visible: PackedVector2Array in Geometry2D.intersect_polygons(polygon, border):
		var uv := PackedVector2Array()
		for point: Vector2 in visible:
			uv.append((inverse * point + offset) / dimensions)
		node.draw_colored_polygon(visible, tint, uv, texture)


# テキストは白黒の処理より後に描き、ゲームと編集のどちらでも上に出す。
# 再生時は一枚、編集時は会話枠・字幕・選択肢の順を保って更新する。
func _redraw_dialogue() -> void:
	_texts.queue_redraw()
	if _window_painter != null:
		_window_painter.queue_redraw()
		_choice_painter.queue_redraw()


# 個別に重なり順を指定している間は各帯の描画に任せる。
func _draw_shared_dialogue() -> bool:
	return not _pose.is_empty() and (_glow_scene != null or _draw_depth.is_empty())


# 編集用の会話枠は字幕より奥に描く。
func _draw_editor_windows() -> void:
	if _draw_shared_dialogue():
		_draw_window_frames(_pose.message_windows, _window_painter)


# 選択肢の画像は字幕より手前に描く。
func _draw_editor_choices() -> void:
	if _draw_shared_dialogue():
		_draw_choice_frames(_pose.choices, _choice_painter)


func _draw_texts() -> void:
	if not _draw_shared_dialogue():
		return
	if _window_painter == null:
		_draw_window_frames(_pose.message_windows, _texts)
	if not _pose.texts.is_empty():
		_draw_text_frames(_pose.texts, _texts)
	if _choice_painter == null:
		_draw_choice_frames(_pose.choices, _texts)


# view を省くと画面（舞台の見え方）へ描く。物の出力の描画面へ描くときは描画面の変換を渡す。
func _draw_window_frames(frames: Array, painter: CanvasItem, view: Variant = null) -> void:
	if dialogue_hidden or frames.is_empty():
		return
	var stage: Transform2D = view if view is Transform2D else _stage_view()
	for frame: Dictionary in frames:
		painter.draw_set_transform_matrix(stage * _group_matrix(frame))
		_draw_message_window(frame.pose, painter)


# view を省くと画面（舞台の見え方）へ描く。物の出力の描画面へ描くときは描画面の変換を渡す。
func _draw_text_frames(frames: Array, painter: CanvasItem, view: Variant = null) -> void:
	if dialogue_hidden:
		return
	var stage: Transform2D = view if view is Transform2D else _stage_view()
	for frame: Dictionary in frames:
		painter.draw_set_transform_matrix(stage * _group_matrix(frame))
		var p: Dictionary = frame.pose
		var layout := _frame_layout(frame)
		var font: Font = layout.font
		var size_px: int = layout.size_px
		var limit: int = frame.visible_characters
		var end := String(p.text).length()
		if limit >= 0:
			if layout.boundaries == null:
				layout.boundaries = TextServerManager.get_primary_interface().string_get_character_breaks(p.text, "ja")
			var boundaries: PackedInt32Array = layout.boundaries
			if boundaries.is_empty():
				end = mini(limit, end)
			elif limit < boundaries.size():
				end = 0 if limit == 0 else boundaries[limit - 1]
		var ink: Color = p.color
		var edge: Color = p.outline_color
		var alpha := clampf(p.opacity, 0.0, 1.0)
		ink.a *= alpha
		edge.a *= alpha
		var thickness := TextStyle.outline(p)
		var left: bool = p.get("align", "center") == "left"
		var speaker: String = frame.get("speaker", "")
		if not speaker.is_empty():
			if layout.speaker != speaker:
				layout.speaker = speaker
				layout.speaker_width = _text_line_width(speaker, TEXT_SPEAKER_SIZE, font)
			var base_y: float = p.y + float(p.get("name_dy", -55.0))
			var name_pos := Vector2(p.x - float(layout.speaker_width) * 0.5, base_y)
			var plate: Color = p.get("name_plate_color", Color.TRANSPARENT)
			if left:
				name_pos = Vector2(p.x, base_y)
				if plate.a > 0.0:
					var name_box := Rect2(p.x, base_y - 33.0, float(layout.speaker_width) + 36.0, 46.0)
					var plate_color := plate
					plate_color.a *= alpha
					painter.draw_rect(name_box, plate_color)
					name_pos = name_box.position + Vector2(18.0, 33.0)
			_draw_text_line(speaker, name_pos, TEXT_SPEAKER_SIZE, thickness, ink, edge, painter, font)
		if frame.has("rich"):
			# 制御文字・文字毎に個別オブジェクト：文字ごとに並べて描く（cutscene_text_markup.gd）。
			_draw_rich_text(frame, painter, stage * _group_matrix(frame), ink, edge)
			continue
		var ratio: float = layout.ratio
		if ratio != 1.0:
			painter.draw_set_transform_matrix((stage * _group_matrix(frame)).scaled_local(Vector2.ONE * ratio))
		for i in layout.lines.size():
			var line: Dictionary = layout.lines[i]
			if end <= int(line.start):
				break
			var visible := String(p.text).substr(int(line.start), mini(int(line.end), end) - int(line.start))
			var pos := TextStyle.baseline(p, line, i, layout.lines.size(), text_step(p),
				font.get_ascent(size_px) * ratio, font.get_height(size_px) * ratio) / ratio
			var shadow := TextStyle.shadow(p)
			if shadow or p.get("decoration") == 6:
				var shade := edge
				if p.get("decoration") == 2:
					shade.a *= 0.5
				var corners := [Vector2(shadow, shadow)] if shadow else [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]
				for offset: Vector2 in corners:
					_draw_colored_line(visible, int(line.start), [], pos + offset, 0, shade, shade, painter, font, size_px, layout.extra)
			if frame.has("color_runs") or not is_zero_approx(layout.extra):
				_draw_colored_line(visible, int(line.start), frame.get("color_runs", []), pos, thickness, ink, edge, painter, font, size_px, layout.extra)
			else:
				_draw_text_line(visible, pos, size_px, thickness, ink, edge, painter, font)


# 制御文字のある本文を、文字ごとに置いた所へ描く。影・縁を先に全部描いてから文字を重ねる。
# 文字毎に個別オブジェクトなら、文字ごとのずれ（frame.glyph_moves）を文字の中心に掛ける。
func _draw_rich_text(frame: Dictionary, painter: CanvasItem, matrix: Transform2D, ink: Color, edge: Color) -> void:
	var p: Dictionary = frame.pose
	var placed := _rich_layout(frame, ink, edge)
	var limit: int = frame.visible_characters
	var moves: Array = frame.get("glyph_moves", [])
	var origin := Vector2(float(p.x), float(p.y))
	var drawn := []
	var shown := {}
	for glyph: Dictionary in placed.glyphs:
		if limit >= 0 and int(glyph.index) >= limit:
			continue
		shown[int(glyph.at)] = true
		var middle := TextMarkup.center(glyph)
		var spin := float(glyph.tr)
		var zoom := Vector2(float(glyph.tw), float(glyph.th))
		var fade := 1.0
		var shift := Vector2.ZERO
		if int(glyph.order) < moves.size():
			var move: Dictionary = moves[int(glyph.order)]
			shift = Vector2(float(move.x), float(move.y))
			var arrange: Array = move.get("arrange", [])
			if not arrange.is_empty():
				shift = Cuts.Moves.arranged(arrange, middle + shift) - middle
			spin += float(move.rotation)
			var aspect := float(move.get("aspect", 0.0)) / 100.0
			zoom *= float(move.scale) * Vector2(1.0 - maxf(aspect, 0.0), 1.0 + minf(aspect, 0.0))
			fade = float(move.opacity)
		if fade <= 0.0:
			continue
		drawn.append({"glyph": glyph, "fade": fade,
			"place": matrix * Transform2D(deg_to_rad(spin), zoom, 0.0, origin + middle + shift)})
	for outline in [true, false]:
		for item: Dictionary in drawn:
			var glyph: Dictionary = item.glyph
			painter.draw_set_transform_matrix(item.place)
			var font: Font = glyph.font
			var pixels: int = glyph.pixels
			var width := float(glyph.advance) / maxf(absf(float(glyph.tw)), 0.001)
			var at := Vector2(-width * 0.5, float(glyph.size) * TextMarkup.MIDDLE)
			var look := {"decoration": int(glyph.decoration), "text_size": float(glyph.size), "outline_size": float(glyph.outline)}
			var paint: Color = glyph.ink
			paint.a *= float(item.fade)
			var rim: Color = glyph.edge
			rim.a *= float(item.fade)
			if glyph.has("emoji"):
				# 絵文字は影・縁を付けず、文字の大きさを高さにして文字の中心に描く。色の印は掛けない。
				if not outline:
					var picture := _texture(String(glyph.emoji))
					if picture != null:
						var tall := float(glyph.size)
						painter.draw_texture_rect(picture, Rect2(-width * 0.5, -tall * 0.5, width, tall), false,
							Color(1.0, 1.0, 1.0, float(item.fade)))
				continue
			if outline:
				var shadow := TextStyle.shadow(look)
				if shadow or int(glyph.decoration) == 6:
					var shade := rim
					if int(glyph.decoration) == 2:
						shade.a *= 0.5
					var corners := [Vector2(shadow, shadow)] if shadow else [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]
					for offset: Vector2 in corners:
						painter.draw_string(font, at + offset, String(glyph.text), HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, shade)
				var thickness := TextStyle.outline(look)
				if thickness > 0 and rim.a > 0.0:
					painter.draw_string_outline(font, at, String(glyph.text), HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, thickness, rim)
			else:
				painter.draw_string(font, at, String(glyph.text), HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, paint)
				if glyph.strike:
					var from := Vector2(at.x, at.y - float(glyph.size) * 0.3)
					var to := from + Vector2(width, 0.0)
					if glyph.has("forward"):
						# 縦書きは文字の真ん中を縦に通す。
						from = Vector2(0.0, at.y - float(glyph.size) * 0.8)
						to = from + Vector2(0.0, float(glyph.size))
					painter.draw_line(from, to, paint, maxf(1.0, float(glyph.size) / 15.0))
	# ふりがな：まとまりの文字が全部出たら、小さく描く（横書きは上、縦書きは右側に縦）。
	painter.draw_set_transform_matrix(matrix)
	for ruby: Dictionary in placed.rubies:
		var owners: Array = placed.glyphs.filter(func(glyph: Dictionary) -> bool:
			return not glyph.has("emoji") and int(glyph.at) >= int(ruby.from) and int(glyph.at) < int(ruby.to))
		if owners.is_empty() or not owners.all(func(glyph: Dictionary) -> bool: return shown.has(int(glyph.at))):
			continue
		var first: Dictionary = owners[0]
		var pixels := maxi(1, roundi(float(first.size) * float(ruby.scale)))
		var font: Font = first.font
		var look := {"decoration": int(first.decoration), "text_size": float(pixels), "outline_size": float(first.outline) * float(ruby.scale)}
		var thickness := TextStyle.outline(look)
		var rim: Color = first.edge
		for place: Dictionary in TextMarkup.ruby_places(ruby, owners, font, pixels):
			var at: Vector2 = origin + place.at
			if thickness > 0 and rim.a > 0.0:
				painter.draw_string_outline(font, at, place.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, thickness, rim)
			painter.draw_string(font, at, place.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, first.ink)


# 文字ごとの置き場所を作る（本文・印・見た目が同じなら前に作ったものを使う）。
func _rich_layout(frame: Dictionary, ink: Color, edge: Color) -> Dictionary:
	var p: Dictionary = frame.pose
	var base := {"size": float(p.get("text_size", TEXT_FONT_SIZE)), "family": String(frame.get("font_family", "")),
		"bold": bool(p.get("bold", false)), "italic": bool(p.get("italic", false)), "decoration": int(p.get("decoration", -1)),
		"outline": float(p.get("outline_size", 0.0)), "gw": float(p.get("letter_spacing", 0.0)), "step": text_step(p),
		"anchor": int(p.get("anchor", -1)), "align": String(p.get("align", "center")), "width": float(p.get("line_width", 0.0)),
		"ink": ink, "edge": edge}
	var key := [String(p.text), frame.rich.marks, frame.get("color_runs", []), base, String(frame.get("font", ""))]
	var cached: Dictionary = _rich_layouts.get(frame.id, {})
	if cached.get("key") == key:
		return cached.placed
	var font_path := String(frame.get("font", ""))
	var placed := TextMarkup.layout(String(p.text), frame.rich.marks, frame.get("color_runs", []), base,
		func(family: String, bold: bool, italic: bool) -> Font: return _rich_font(font_path, family, bold, italic))
	_rich_layouts[frame.id] = {"key": key, "placed": placed}
	return placed


# 制御文字で選んだ書体（無い文字は物の書体で補う）。
func _rich_font(path: String, family: String, bold: bool, italic: bool) -> Font:
	var key := [path, family, bold, italic]
	if not _rich_fonts.has(key):
		_rich_fonts[key] = TextFace.styled(_dialogue_font(path), family, 0, bold, italic)
	return _rich_fonts[key]


# 本文の色の印（<#…>）で分けた区間ごとに色を変えて描く。縁取りを先に全部描いてから文字を重ねる。
func _draw_colored_line(line: String, first: int, runs: Array, pos: Vector2, thickness: int, ink: Color, edge: Color,
		painter: CanvasItem, font: Font, size_px: int, extra: float) -> void:
	var pieces := Cuts.Message.color_segments(line, first, runs, ink, edge)
	for outline in [true, false]:
		for piece: Dictionary in pieces:
			var at := pos + Vector2(TextFace.advance(line.left(piece.from), font, size_px, extra), 0.0)
			var words := line.substr(piece.from, piece.to - piece.from)
			var paint: Color = piece.edge if outline else piece.ink
			if not is_zero_approx(extra):
				if not outline or (thickness > 0 and paint.a > 0.0):
					TextFace.draw_spaced(painter, font, size_px, words, at, extra, thickness if outline else 0, paint)
			elif outline and thickness > 0 and paint.a > 0.0:
				painter.draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, thickness, paint)
			elif not outline:
				painter.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, paint)


# 選択画面の帯：見出しと項目（ふつうの見た目）を描く。止まって選ぶ動きは段階B。
# stage を省くと画面（舞台の見え方）へ描く。物の出力の描画面へ描くときは描画面の変換を渡す。
func _draw_choice_frames(frames: Array, painter: CanvasItem, stage: Variant = null) -> void:
	if frames.is_empty():
		return
	var view: Transform2D = stage if stage is Transform2D else _stage_view()
	for frame: Dictionary in frames:
		var p: Dictionary = Choice.filled_properties(frame.pose)
		var band_alpha := clampf(float(p.opacity), 0.0, 1.0)
		var shift := Vector2(float(p.x), float(p.y))
		var ink := Color(String(p.text_color))
		var title := String(p.title)
		if not title.is_empty():
			var title_size := roundi(float(p.title_size))
			var title_ink := ink
			title_ink.a *= band_alpha
			painter.draw_set_transform_matrix(view)
			_draw_centered_text(title, Vector2(float(p.title_x), float(p.title_y)) + shift, title_size, title_ink, painter)
		var entries: Array = frame.track.get("items", [])
		for entry_index in entries.size():
			var item := Choice.filled_item(entries[entry_index])
			var look: Dictionary = choice_look(frame.track, entry_index)
			var tint := Color(String(look.color))
			tint.a *= clampf(float(look.opacity), 0.0, 1.0) * band_alpha
			var center := Vector2(float(look.x), float(look.y)) + shift
			var scale := float(look.scale)
			painter.draw_set_transform_matrix(view * Transform2D(deg_to_rad(float(look.rotation)), Vector2(scale, scale), 0.0, center))
			var plate: Dictionary = item.plate
			if float(plate.width) > 0.0 and float(plate.height) > 0.0:
				var box := StyleBoxFlat.new()
				var fill := Color(String(plate.color))
				box.bg_color = Color(fill.r * tint.r, fill.g * tint.g, fill.b * tint.b, fill.a * tint.a)
				box.set_corner_radius_all(roundi(float(plate.radius)))
				painter.draw_style_box(box, Rect2(-float(plate.width) * 0.5, -float(plate.height) * 0.5, float(plate.width), float(plate.height)))
			if not String(item.image).is_empty():
				var texture: Texture2D = _texture(String(item.image))
				if texture != null:
					painter.draw_texture(texture, -texture.get_size() * 0.5, Color(1, 1, 1, tint.a))
			var label_ink := Color(ink.r * tint.r, ink.g * tint.g, ink.b * tint.b, ink.a * tint.a)
			_draw_centered_text(String(item.label), Vector2(float(item.text_dx), float(item.text_dy)), roundi(float(p.font_size)), label_ink, painter)


# 止まって選んでいる間のカーソルと決めた項目。見た目は ふつう→カーソル→選んだ と、
# 変わる先の見た目の補間と秒でなめらかに変わる（_choice_motion）。
var _choice_state := {}
var _choice_motion: ChoicePlay.Motion = null


func set_choice_state(state: Dictionary) -> void:
	if state == _choice_state and (state.is_empty() or _choice_motion == null \
			or _choice_track_hash == choice_frame(String(state.get("track", ""))).get("track", {}).hash()):
		return
	_choice_state = state.duplicate()
	if _choice_state.is_empty():
		_choice_motion = null
		set_process(_particle_map_projector.is_valid() and _pose.has("has_battle_particles"))
	else:
		var frame := choice_frame(String(_choice_state.get("track", "")))
		if frame.is_empty():
			_choice_motion = null
		else:
			# 帯の中身（見た目・項目）が編集で変わったら、動きを作り直して新しい値を使う。
			var track_hash: int = frame.track.hash()
			if _choice_motion == null or _choice_motion_track != String(_choice_state.track) \
					or _choice_track_hash != track_hash:
				_choice_motion = ChoicePlay.Motion.new(frame.track)
				_choice_motion_track = String(_choice_state.track)
				_choice_track_hash = track_hash
			var names: Array[String] = []
			for index in frame.track.get("items", []).size():
				names.append(_choice_look_name(index))
			_choice_motion.retarget(names)
			set_process(true)
	_redraw_choice()


var _choice_motion_track := ""
var _choice_track_hash := 0


func _redraw_choice() -> void:
	_redraw_band_outputs()
	_redraw_dialogue()


# 見た目の移り変わりを delta 秒進める（画面の更新と試験から呼ぶ）。
func advance_choice(delta: float) -> void:
	if _choice_motion == null:
		return
	_choice_motion.advance(delta)
	_redraw_choice()


func _choice_look_name(index: int) -> String:
	if index == int(_choice_state.get("selected", -1)):
		return "selected"
	return "hover" if index == int(_choice_state.get("cursor", -1)) else "normal"


# 項目 index の今の見た目（x・y・scale・rotation・opacity・color）。移り変わりの途中ならその時点の値。
func choice_look(track: Dictionary, index: int) -> Dictionary:
	if _choice_motion != null and _choice_state.get("track") == track.get("id") and index < _choice_motion.shown.size():
		return _choice_motion.shown[index]
	return Choice.filled_item(track.items[index]).looks.normal


# 今の画面にある選択画面の帯（track と、その時刻の設定 pose）。無ければ空。
func choice_frame(track_id: String) -> Dictionary:
	for frame: Dictionary in _pose.get("choices", []):
		if frame.track.get("id") == track_id:
			return {"track": frame.track, "pose": Choice.filled_properties(frame.pose)}
	return {}


# 画面上の点（グローバル座標）に当たる項目。無ければ -1。
# #1352：当たりは描いているのと同じ今の見た目（カーソルで動いた先・移り変わりの途中）で取る。
# prefer（今のカーソル）に当たっていればそれを優先する。
func choice_hit(track_id: String, global_point: Vector2, prefer := -1) -> int:
	var frame := choice_frame(track_id)
	if frame.is_empty():
		return -1
	var shown: Array = []
	if _choice_motion != null and _choice_state.get("track") == track_id:
		shown = _choice_motion.shown
	var local := get_global_transform_with_canvas().affine_inverse() * global_point
	return ChoicePlay.item_at(frame.track, frame.pose, _stage_view().affine_inverse() * local, shown, prefer)


# 画面の点（viewport の座標）を、スクリプトの画面の座標（舞台の中心が 0,0）にする（#2673 段階7）。
func stage_point(global_point: Vector2) -> Vector2:
	var local := get_global_transform_with_canvas().affine_inverse() * global_point
	return _stage_view().affine_inverse() * local - MID


# その点がシーンの枠の中で、窓の上にあるか。
func stage_inside(global_point: Vector2) -> bool:
	return Cuts.scene_rect(shot).has_point(stage_point(global_point) + MID) \
		and get_viewport().get_visible_rect().has_point(global_point)


# 文字の真ん中が pos に来るように描く（現在の変換のまま）。
func _draw_centered_text(line: String, pos: Vector2, size_px: int, ink: Color, painter: CanvasItem) -> void:
	var font := _default_text_font()
	var width := _text_line_width(line, size_px, font)
	var baseline := pos.y + font.get_ascent(size_px) * 0.5 - font.get_descent(size_px) * 0.5
	painter.draw_string(font, Vector2(pos.x - width * 0.5, baseline), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, ink)


# 会話の窓とテキストだけを隠し、立ち絵や背景は残す。
func set_dialogue_hidden(hidden: bool) -> void:
	dialogue_hidden = hidden
	_redraw_band_outputs()
	_redraw_upper_holders()
	_redraw_dialogue()
	for surface: SubViewport in _compositions.values():
		surface.get_child(0).set_dialogue_hidden(hidden)
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _glow_scene != null:
		_glow_scene.get_child(0).set_dialogue_hidden(hidden)
		_glow_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


# スキップを入れたフレームで、同じ台詞でも今の配置の声だけを消す。
func stop_message_voice(track: String, row: String, path: Array = []) -> void:
	var playback_id := "%d:%s%s" % [track.length(), track, row]
	var key: Variant = playback_id if path.is_empty() else path + [playback_id]
	if _playing.has(key):
		_stop_audio(key)


# 履歴を開いている間、演出の音と台詞を同じ時刻で止める。
func pause_dialogue_audio(paused: bool) -> void:
	for player: AudioStreamPlayer in _playing.values():
		player.stream_paused = paused
	# 響きも一緒に止める。
	for id: Variant in _audio_fx:
		var index := AudioServer.get_bus_index(_playing[id].bus) if _playing.has(id) else -1
		if _audio_fx[id].on and index > 0:
			AudioServer.set_bus_mute(index, paused)
	_script_sound_dialogue_paused = paused
	_apply_script_sound_pause()


# 編集した窓の色・角丸または画像を、テキストと同じ座標で描く。
func _draw_message_window(style: Dictionary, painter: CanvasItem) -> void:
	var opacity := clampf(float(style.get("opacity", 1.0)), 0.0, 1.0)
	if opacity <= 0.0:
		return
	var key := "%s|%s|%s|%s|%s|%s" % [style.image, style.color, style.border_color, style.radius, style.slice, opacity]
	if not _message_styles.has(key):
		if _message_styles.size() > 64:
			_message_styles.clear()
		var image: Texture2D = _texture(style.image) if not String(style.image).is_empty() else null
		var box: StyleBox
		if image != null:
			var skin := StyleBoxTexture.new()
			skin.texture = image
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				skin.set_texture_margin(side, minf(float(style.slice), (minf(image.get_width(), image.get_height()) - 1.0) * 0.5))
			skin.modulate_color = Color(1.0, 1.0, 1.0, opacity)
			box = skin
		else:
			var shape := StyleBoxFlat.new()
			var fill := _window_color(style.color)
			var edge := _window_color(style.border_color)
			fill.a *= opacity
			edge.a *= opacity
			shape.bg_color = fill
			shape.border_color = edge
			shape.set_border_width_all(3)
			shape.set_corner_radius_all(roundi(style.radius))
			box = shape
		_message_styles[key] = box
	painter.draw_style_box(_message_styles[key], Rect2(style.x, style.y, style.width, style.height))


# 窓の色は文字列でも Color（物の設定）でも受ける。
func _window_color(value: Variant) -> Color:
	return value if value is Color else Color.html(String(value))


# 書体を指定しない演出テキストと選択肢で、従来の書体を使う。
static func _default_text_font() -> SystemFont:
	if _text_font == null:
		_text_font = SystemFont.new()
		_text_font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	return _text_font


# 指定書体にない文字は、従来の書体で補う。
func _dialogue_font(path: String) -> Font:
	var fallback := _default_text_font()
	if path.is_empty():
		return fallback
	var resolved := Rig.image_path(SOURCE_BASE, path)
	if not _dialogue_fonts.has(resolved):
		_dialogue_fonts[resolved] = load_dialogue_font(resolved)
	return _dialogue_fonts[resolved]


# 書体ファイルを開き、足りない文字は従来の書体で補う。開けなければ従来の書体を返す（作品の検査と共通）。
static func load_dialogue_font(resolved: String) -> Font:
	var fallback := _default_text_font()
	if resolved.is_empty():
		return fallback
	var font := Cuts.Gpu.load_font(resolved)
	if font == null:
		return fallback
	font.fallbacks = [fallback]
	return font


# 本文が出そろったときの行位置を先に決め、途中まで表示しても文字が動かないようにする。
func _frame_layout(frame: Dictionary) -> Dictionary:
	var p: Dictionary = frame.pose
	return _text_layout(frame.id, p.text, roundi(p.line_width), frame.get("font", ""),
		frame.get("font_family", ""), TextFace.metrics(p))


static func text_step(p: Dictionary) -> float:
	return TEXT_LINE_SPACING + float(p.get("text_size", TEXT_FONT_SIZE)) - TEXT_FONT_SIZE + float(p.get("line_spacing", 0.0))


func _text_layout(id: String, body: String, width: int, font_path := "", family := "", metrics := TextFace.metrics({})) -> Dictionary:
	var size_px: int = metrics.size
	var spacing: int = metrics.spacing
	var cached: Dictionary = _text_layouts.get(id, {})
	var same_face: bool = cached.get("font_path") == font_path and cached.get("family") == family and cached.get("spacing") == spacing \
		and cached.metrics.bold == metrics.bold and cached.metrics.italic == metrics.italic
	if same_face and cached.get("body") == body and cached.get("width") == width and cached.get("metrics") == metrics:
		return cached
	var font: Font = cached.font if same_face else TextFace.styled(_dialogue_font(font_path), family, spacing, metrics.bold, metrics.italic)
	var lines := wrap_text_lines(body, width, font, metrics)
	var boundaries: Variant = cached.get("boundaries") if cached.get("body") == body else null
	var result := {"body": body, "width": width, "font_path": font_path, "font": font,
		"metrics":metrics, "ratio":metrics.ratio, "extra":metrics.extra, "family": family, "spacing": spacing, "size_px": size_px,
		"lines": lines, "boundaries": boundaries, "speaker": "", "speaker_width": 0.0}
	_text_layouts[id] = result
	return result


# 本文を改行と行幅で行に分ける。描画と作品の検査（枠に収まるか、#1198）で同じ分け方を使う。
static func wrap_text_lines(body: String, width: int, font: Font, metrics := TextFace.metrics({})) -> Array[Dictionary]:
	var size_px: int = metrics.size
	var lines: Array[Dictionary] = []
	var start := 0
	for paragraph: String in body.split("\n"):
		if width == 0 or paragraph.is_empty():
			lines.append({"start": start, "end": start + paragraph.length(), "width": font.get_string_size(paragraph, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x})
		elif not is_zero_approx(metrics.extra):
			TextFace.wrap_spaced(lines, paragraph, start, width / float(metrics.ratio), font, metrics)
		else:
			var shaped := TextParagraph.new()
			shaped.width = maxf(width / float(metrics.ratio), size_px)
			shaped.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
			shaped.add_string(paragraph, font, size_px, "ja")
			for i in shaped.get_line_count():
				var range_at := shaped.get_line_range(i)
				lines.append({"start": start + range_at.x, "end": start + range_at.y, "width": shaped.get_line_width(i)})
		start += paragraph.length() + 1
	for line in lines:
		if not is_zero_approx(metrics.extra):
			line.width = TextFace.advance(body.substr(line.start, line.end - line.start), font, size_px, metrics.extra)
		line.width *= metrics.ratio
	return TextStyle.vertical(lines, body, font, metrics) if metrics.vertical else lines


func _text_line_width(line: String, size_px: int, font: Font = null) -> float:
	if font == null:
		font = _default_text_font()
	return font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x


func _draw_text_line(line: String, pos: Vector2, size_px: int, thickness: int, ink: Color, edge: Color,
		painter: CanvasItem, font: Font) -> void:
	if thickness > 0 and edge.a > 0.0:
		painter.draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, thickness, edge)
	painter.draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, ink)


# 表情は動きの文書の見本から選ぶ。
func expression_options(source: String) -> Dictionary:
	return _variant_options(source, "expressions", "基本")


# 口の指定を解除すると元の表情へ戻る。
func mouth_options(source: String) -> Dictionary:
	return _variant_options(source, "mouths", "基本／解除")


func expression_motion_options(source: String) -> Dictionary:
	return _variant_options(source, "clips", "指定なし")


# 台本の選択欄と再生で同じ動きの文書を参照する。
func _variant_options(source: String, field: String, default_label: String) -> Dictionary:
	var options := {"": default_label}
	if source.ends_with(".json"):
		for id: String in _rig(source).get(field, {}):
			options[id] = id
	return options

# 枠は画面に固定する。立ち絵とカメラの動きは枠の中の絵にだけかける。
# 描画と切り出しで、立ち絵に同じ回転・倍率・位置を使う。
func _portrait_pose_transform(pose: Dictionary, camera: Transform2D) -> Transform2D:
	return camera * Cuts.draw_transform(pose) \
		* Transform2D(deg_to_rad(pose.rotation), Vector2.ONE * pose.scale, 0, Vector2(pose.x, pose.y))


func _draw_portrait(frame: Dictionary, view: Transform2D, camera: Transform2D, painter: CanvasItem) -> void:
	var p: Dictionary = frame.pose
	var pose_transform := _portrait_pose_transform(p, camera)
	if has_art(frame):
		var art := _frame_clip_art(frame)
		if not art.is_empty():
			var region: Rect2 = art.region
			painter.draw_set_transform_matrix(view * pose_transform)
			painter.draw_texture_rect_region(art.texture, Rect2(-art.foot, region.size), region,
				Color(1, 1, 1, clampf(p.opacity, 0, 1)))
		return
	var light := 1.0 - clampf(float(p.silhouette) / 100.0, 0.0, 1.0)
	# RGBだけを暗くする。絵の透明さや穴は描画元のまま残す。
	var ink := Color(light, light, light, clampf(p.opacity, 0, 1) * float(frame.get("trail_fade", 1.0)))
	var fitted_pose := view * pose_transform
	var settings: Dictionary = frame.get("portrait_frame", {})
	var has_frame: bool = settings.get("mode", "none") != "none"
	var is_trail := frame.has("trail_key")
	var limits := _area()
	if has_frame:
		limits = _draw_portrait_frame(settings, view, ink.a, painter, not is_trail)
	elif is_trail:
		painter.draw_set_transform_matrix(view)
	if not frame.has("troop"):
		_draw_portrait_figure(frame, pose_transform, fitted_pose, ink, limits, painter, has_frame or is_trail, {})
		return
	# 部隊は、奥の列から手前の順に同じ素材を人数分描く。
	for index in frame.troop.members.size():
		var local := Cuts.Troop.member_transform(frame.troop, index)
		_draw_portrait_figure(frame, pose_transform * local, fitted_pose * local, ink, limits, painter,
			has_frame or is_trail, {"clip": frame.troop.clip, "facing": frame.troop.facing,
				"time": Cuts.Troop.member_seconds(frame, index)})


# 立ち絵1人分。motion は部隊のときの動き・向き・秒数で、空なら帯の値を使う。
func _draw_portrait_figure(frame: Dictionary, pose_transform: Transform2D, fitted_pose: Transform2D, ink: Color,
		limits: Rect2, painter: CanvasItem, clipped: bool, motion: Dictionary) -> void:
	var p: Dictionary = frame.pose
	if not frame.source.ends_with(".json"):
		var image := _texture(frame.source)
		if image == null:
			return
		# 一枚絵は AviUtl2 の画像ファイルと同じく、X・Y が絵の中央。回転・拡大もそこが軸（中心X・Yで動かせる）。
		var pivot := image.get_size() * 0.5
		if clipped:
			var art := RigArt.part_geometry({"transform": pose_transform, "pivot": pivot}, image.get_size())
			_draw_clipped_image(image, art, limits, ink, painter)
		else:
			painter.draw_set_transform_matrix(fitted_pose)
			painter.draw_texture(image, -pivot, ink)
		return
	for pair: Array in _rig_parts(frame, motion):
		var part: Dictionary = pair[0]
		var image: Texture2D = pair[1]
		if clipped:
			var art := RigArt.part_geometry(part, image.get_size())
			var points: PackedVector2Array = art.points
			for i in points.size():
				points[i] = pose_transform * points[i]
			art.points = points
			_draw_clipped_image(image, art, limits, ink, painter)
		else:
			RigArt.draw_part(painter, part, image, fitted_pose, ink)


# ボーンの人物の、このコマで描く部品と画像の組（描く順）。粒の発生源の絵も同じ一覧から作る。
func _rig_parts(frame: Dictionary, motion: Dictionary) -> Array:
	var rig := _rig(frame.source)
	if rig.is_empty():
		return []
	var p: Dictionary = frame.pose
	var callback := Rig.sample(rig, motion.get("clip", p.clip), motion.get("time", p.get("clip_offset", frame.offset)),
		motion.get("facing", p.facing), null, p.expression, p.mouth, true,
		{"clip": p.get("expression_motion", ""), "progress": p.get("expression_progress", 0.0)}, Cuts.expression_axes(p, rig.get("clips", {})))
	var rig_path := Rig.image_path(SOURCE_BASE, frame.source)
	var pairs := []
	for part: Dictionary in callback.parts:
		var image := _texture(Rig.image_path(rig_path, part.image))
		if image == null and part.has("mouth_fallback") and not part.mouth_fallback.is_empty():
			image = _texture(Rig.image_path(rig_path, part.mouth_fallback))
			# 口の代わりに描く PNG と、その画像の支点を一緒に戻す。
			part.pivot = part.mouth_fallback_pivot
		if image != null:
			pairs.append([part, image])
	return pairs


# 画像を切り出さず、現在のコマの矩形だけを共通のテクスチャから描く。
var _figure_renderer := preload("cutscene_figure.gd").new()
# MMD のモデル（モデルファイルの物）を 3D で描く部品。モデルが出たときに初めて作る（#683・#1652）。
var _mmd_renderer: Node


func _mmd_objects() -> Node:
	if _mmd_renderer == null:
		_mmd_renderer = load("res://scripts/strategy/cutscene_mmd_object.gd").new()
		_mmd_renderer.name = &"MmdObjects"
		add_child(_mmd_renderer, false, Node.INTERNAL_MODE_BACK)
		_mmd_renderer.rendered.connect(_on_mmd_rendered)
	return _mmd_renderer


# モデルの 3D の絵が出来たら、モデルを描き写す面をもう一度描く（3D の絵は描く順の都合で1コマ遅れて出来る）。
func _on_mmd_rendered() -> void:
	for entry: Dictionary in _portrait_outputs.values():
		if not entry.get("frame", {}).has("model"):
			continue
		entry.painter.queue_redraw()
		if entry.surface != null:
			entry.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


# 絵を _frame_clip_art で作る物（コマ送り・動画・図形・3Dモデル）。
static func has_art(frame: Dictionary) -> bool:
	return frame.has("frame_clip") or frame.has("video_stream") or frame.has("figure") or frame.has("model")


func video_playback() -> RefCounted:
	if _videos == null:
		_videos = VideoPlayback.new(self)
	return _videos


# 場面から消えた動画の再生器だけを片付ける。続けて使う帯は、開き直さずにそのまま使う。
func _keep_videos() -> void:
	if _videos == null:
		return
	var ids := {}
	for track: Dictionary in shot.get("tracks", []):
		if track.get("video") is Dictionary and not String(track.video.get("stream", "")).is_empty():
			ids[String(track.id)] = true
	_videos.keep_only(ids)


# 動画は、帯の位置が同じでも描くコマが変われば描き直す。
func _video_signature(frame: Dictionary) -> Variant:
	var video: Dictionary = frame.get("video_stream", {})
	if video.is_empty():
		return null
	var fps := maxf(float(video.get("fps", 30.0)), 0.001)
	var at := VideoPlayback.time_in_video(float(frame.get("offset", 0.0)), float(video.get("duration", 0.0)), fps, bool(video.get("loop", false)))
	return [video, floori(at * fps + 0.000001)]


func _frame_clip_art(frame: Dictionary) -> Dictionary:
	if frame.has("figure"):
		return _figure_renderer.art(frame)
	if frame.has("model"):
		return _mmd_objects().art(frame)
	if frame.has("video_stream"):
		return video_playback().art(frame, _last_playing)
	var clip: Dictionary = frame.frame_clip
	var timing_key := [clip.frames, clip.fps, clip.get("durations_ms", []), clip.get("tags", {})]
	if not _frame_timings.has(timing_key):
		_frame_timings[timing_key] = FrameTiming.timing(clip, int(clip.frames))
	# 帯の開始時刻との差による丸め誤差で、コマの境目を一瞬遅らせない。
	var offset := snappedf(float(frame.offset), 0.000000001)
	var index := FrameTiming.frame_at(_frame_timings[timing_key], offset, frame.get("video_loop", true), frame.frame_tag)
	var sheet: bool = clip.images.size() == 1
	var path: String = clip.images[0 if sheet else index].source
	var texture := _texture(path)
	if texture == null:
		return {}
	var columns := int(clip.frames) if sheet else 1
	var size := Vector2(floorf(float(texture.get_width()) / columns), texture.get_height())
	if size.x < 1.0:
		return {}
	var foot: Array = clip.get("foot", [floorf(size.x * 0.5), size.y - 1.0])
	var region := Rect2(Vector2(index * size.x if sheet else 0.0, 0.0), size)
	return {"index":index, "texture":texture, "region":region, "foot":Vector2(foot[0], foot[1])}


# 枠を絵より先に描くので、上にはみ出す絵は枠の上辺にも重なる。
func _draw_portrait_frame(settings: Dictionary, view: Transform2D, opacity: float, painter: CanvasItem,
		show_outline := true) -> Rect2:
	var stage := _area()
	var box := stage.intersection(Rect2(settings.x, settings.y, settings.width, settings.height))
	painter.draw_set_transform_matrix(view)
	if show_outline:
		painter.draw_rect(box, Color(0.83, 0.88, 0.92, opacity * 0.85), false, 4.0)
	if settings.mode == "open_top":
		box.size.y += box.position.y
		box.position.y = 0
	return box


# 元の三角形を個別に切り、切り口まで画像内の位置を補間して絵を歪めない。
func _draw_clipped_image(image: Texture2D, art: Dictionary, limits: Rect2, tint: Color, painter: CanvasItem) -> void:
	var original_points: PackedVector2Array = art.points
	var original_uvs: PackedVector2Array = art.uvs
	var original_indices: PackedInt32Array = art.indices
	var bounds := Rect2(original_points[0], Vector2.ZERO)
	for point in original_points:
		bounds = bounds.expand(point)
	if not limits.intersects(bounds):
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	if limits.encloses(bounds):
		points = original_points
		uvs = original_uvs
		colors.resize(points.size())
		colors.fill(tint)
		indices = original_indices
	else:
		for i in range(0, original_indices.size(), 3):
			var triangle: Array[Vector4] = []
			for index in range(i, i + 3):
				var vertex := original_indices[index]
				var point := original_points[vertex]
				var uv := original_uvs[vertex]
				triangle.append(Vector4(point.x, point.y, uv.x, uv.y))
			triangle = _clip_edge(triangle, 0, limits.position.x, true)
			triangle = _clip_edge(triangle, 0, limits.end.x, false)
			triangle = _clip_edge(triangle, 1, limits.position.y, true)
			triangle = _clip_edge(triangle, 1, limits.end.y, false)
			if triangle.size() < 3:
				continue
			var first := points.size()
			for point in triangle:
				points.append(Vector2(point.x, point.y))
				uvs.append(Vector2(point.z, point.w))
				colors.append(tint)
			for offset in range(1, triangle.size() - 1):
				indices.append(first)
				indices.append(first + offset)
				indices.append(first + offset + 1)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(painter.get_canvas_item(), indices, points, colors, uvs,
			PackedInt32Array(), PackedFloat32Array(), image.get_rid())


# 凸多角形を軸に沿った一辺で切る。xyは画面の点、zwは元の画像の位置。
func _clip_edge(polygon: Array[Vector4], axis: int, edge: float, keep_after: bool) -> Array[Vector4]:
	if polygon.is_empty():
		return polygon
	var result: Array[Vector4] = []
	var previous: Vector4 = polygon.back()
	var was_inside: bool = previous[axis] >= edge if keep_after else previous[axis] <= edge
	for point in polygon:
		var inside: bool = point[axis] >= edge if keep_after else point[axis] <= edge
		if inside != was_inside:
			var weight: float = (edge - previous[axis]) / (point[axis] - previous[axis])
			result.append(previous.lerp(point, weight))
		if inside:
			result.append(point)
		previous = point
		was_inside = inside
	return result


# 素材を選び直す前に、読めるかを確かめる。読めなければ理由を返し、空なら使える。
# 立ち絵の動きの文書は既存の読み込み規則で、画像は実際に開いて確かめる。
static func asset_problem(kind: String, path: String) -> String:
	if kind != "background" and kind != "portrait":
		return ""
	var name := path.get_file()
	var extension := path.get_extension().to_lower()
	if kind == "portrait" and extension == "json":
		# JSON.parse_string は構文が不正だとエラーを記録するので、JSON インスタンスで静かに読む。
		var reader := JSON.new()
		var content := FileAccess.get_file_as_string(path)
		if reader.parse(content) != OK or not reader.data is Dictionary or not Rig.validate(reader.data).is_empty():
			return "「%s」は立ち絵の動きの文書として読めませんでした。動きの文書（JSON）か画像を選び直してください。" % name
		return ""
	if extension in IMAGE_EXTENSIONS:
		if extension == "png":
			if FrameClip.readable_png(path):
				return ""
		elif FileAccess.file_exists(path):
			var image := Image.new()
			if image.load(path) == OK and not image.is_empty():
				return ""
	return "「%s」は画像として読めませんでした。対応する画像を選び直してください。" % name


static func load_audio(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if ExternalAudio.handles(path):
		var decoded := ExternalAudio.decode(path, true)
		if not String(decoded.problem).is_empty():
			return null
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = NATIVE_AUDIO_RATE
		stream.stereo = true
		stream.data = decoded.pcm
		return stream
	if ResourceLoader.exists(path, "AudioStream"):
		return ResourceLoader.load(path, "AudioStream") as AudioStream
	if not FileAccess.file_exists(path):
		return null
	var header := _native_audio_header(path)
	if not header.is_empty():
		return _load_native_audio(path, header)
	match path.get_extension().to_lower():
		"wav": return AudioStreamWAV.load_from_file(path)
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
	return null


# 読める音の長さを調べる。追加形式は短い単位で最後まで読み、PCMを保持しない。
static func probe_audio_length(path: String, cancelled := Callable()) -> float:
	if ExternalAudio.handles(path):
		var decoded := ExternalAudio.decode(path, false, cancelled)
		return float(decoded.frames) / NATIVE_AUDIO_RATE if String(decoded.problem).is_empty() else -1.0
	var header := _native_audio_header(path)
	if not header.is_empty():
		var decoder := _open_native_audio(path, header)
		if decoder.is_empty():
			return -1.0
		var native: RefCounted = decoder.native
		var frames: int = decoder.frames
		while frames > 0:
			var block_size := mini(frames, NATIVE_AUDIO_BLOCK_FRAMES)
			var samples: PackedFloat32Array = native.call("render", block_size)
			if samples.size() != block_size * 2:
				return -1.0
			frames -= block_size
		return float(decoder.frames) / NATIVE_AUDIO_RATE if _native_audio_reached_end(decoder) else -1.0
	var stream := load_audio(path)
	return stream.get_length() if stream != null else -1.0


# RF64 は通常 .wav の名前でも保存される。
static func _native_audio_header(path: String) -> String:
	var extension := path.get_extension().to_lower()
	if extension == "wav":
		var input := FileAccess.open(path, FileAccess.READ)
		if input != null and input.get_buffer(4).get_string_from_ascii() == "RF64":
			return "RF64"
	return NATIVE_AUDIO_HEADERS.get(extension, "")


# 元音源の形式が読めても、配布したデコーダーがない場合は素材と区別して案内する。
static func missing_audio_decoder(path: String) -> bool:
	return ExternalAudio.handles(path) and not ExternalAudio.available()


# 音声の選択窓は、演出と会話・作品検査で同じ形式を表示する。
static func audio_file_filter() -> String:
	var patterns := PackedStringArray()
	for extension in AUDIO_EXTENSIONS:
		patterns.append("*." + extension)
	return ",".join(patterns) + " ; 音声"


# 元ファイルを既存のC++デコーダーで開き、この時点ではサンプルを展開しない。
static func _open_native_audio(path: String, header: String) -> Dictionary:
	var input := FileAccess.open(path, FileAccess.READ)
	if input == null or input.get_length() > NATIVE_AUDIO_MAX_INPUT_BYTES:
		return {}
	if input.get_buffer(4).get_string_from_ascii() != header:
		return {}
	input.seek(0)
	var native := ClassDB.instantiate("AudioNative") as RefCounted if ClassDB.class_exists("AudioNative") else null
	if native == null or not native.call("init", true, NATIVE_AUDIO_RATE):
		return {}
	if not native.call("load_bytes", path, input.get_buffer(input.get_length())):
		return {}
	input.close()
	var bus: int = native.call("bus", "decode", "")
	var voice: int = native.call("play", path, bus, {"stream": true})
	if voice < 0:
		return {}
	var seconds: float = native.call("voice_length", voice)
	if not is_finite(seconds) or seconds <= 0.0 or seconds > NATIVE_AUDIO_MAX_SECONDS:
		return {}
	var frames := roundi(seconds * NATIVE_AUDIO_RATE)
	if frames <= 0:
		return {}
	return {"native": native, "voice": voice, "frames": frames}


# ミキサーが無音で埋めた時間と、元音源を読めた時間を区別する。
static func _native_audio_reached_end(decoder: Dictionary) -> bool:
	var position: float = decoder.native.call("voice_position", decoder.voice)
	return position > 0.0 and position + 0.01 >= float(decoder.frames) / NATIVE_AUDIO_RATE


# C++の展開結果を短い単位で16ビットPCMへ渡す。WAVのヘッダーとデータはメモリだけに作る。
static func _load_native_audio(path: String, header: String) -> AudioStreamWAV:
	var decoder := _open_native_audio(path, header)
	if decoder.is_empty():
		return null
	var native: RefCounted = decoder.native
	var frames: int = decoder.frames
	var wave := "RIFF".to_ascii_buffer()
	wave.resize(8)
	wave.append_array("WAVEfmt ".to_ascii_buffer())
	wave.resize(36)
	wave.append_array("data".to_ascii_buffer())
	wave.resize(44)
	wave.encode_u32(16, 16)
	wave.encode_u16(20, 3)
	wave.encode_u16(22, 2)
	wave.encode_u32(24, NATIVE_AUDIO_RATE)
	wave.encode_u32(28, NATIVE_AUDIO_RATE * 8)
	wave.encode_u16(32, 8)
	wave.encode_u16(34, 32)
	var pcm := PackedByteArray()
	while frames > 0:
		var block_size := mini(frames, NATIVE_AUDIO_BLOCK_FRAMES)
		var samples: PackedFloat32Array = native.call("render", block_size)
		if samples.size() != block_size * 2:
			return null
		var byte_count := block_size * 8
		wave.resize(44)
		wave.encode_u32(4, 36 + byte_count)
		wave.encode_u32(40, byte_count)
		wave.append_array(samples.to_byte_array())
		var block := AudioStreamWAV.load_from_buffer(wave)
		if block == null or block.format != AudioStreamWAV.FORMAT_16_BITS:
			return null
		pcm.append_array(block.data)
		frames -= block_size
	if not _native_audio_reached_end(decoder):
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = NATIVE_AUDIO_RATE
	stream.stereo = true
	stream.data = pcm
	return stream


# 同じ素材時刻が続く分割の境目は、再生中の音声プレーヤーを使い続ける。
func _sync_audio(frames: Array, at: float, rewind := false, seek_audio := false) -> void:
	var mix: Dictionary = shot.get("audio_mix", {})
	var duck := float(mix.get("duck_music", 100.0)) / 100.0
	var attenuate_music := duck < 1.0 and float(mix.get("voice", 100.0)) > 0.0 and _voice_audible(frames)
	var bridge := get_node_or_null("/root/Bridge") if apply_player_audio_settings else null
	var active := {}
	for frame: Dictionary in frames:
		var stream := _audio_frame_stream(frame)
		if stream == null:
			if not rewind and not seek_audio and _audio_tail_continues(frame, at):
				active[frame.id] = _audio_origins[frame.id]
			continue
		var offset := _audio_frame_offset(frame, stream.get_length())
		if frame.get("message_voice", false) and offset >= stream.get_length():
			continue
		var rate := float(frame.get("video_rate",1.0))
		var origin := offset - float(frame.get("audio_clock", at)) * rate
		var source_jumped := absf(float(_audio_origins.get(frame.id, origin)) - origin) > 0.000001
		var wrapped: bool = source_jumped and _audio_loop_wrapped(frame, stream, float(_audio_origins[frame.id]) - origin)
		active[frame.id] = origin
		var chain: Array = frame.pose.get("audio_chain", [])
		if _playing.has(frame.id):
			var fx: Dictionary = _audio_fx.get(frame.id, {})
			var moved: bool = rewind or seek_audio or (source_jumped and not wrapped) or _playing[frame.id].stream != stream \
					or (not wrapped and _playing[frame.id].playing and absf(_playing[frame.id].get_playback_position() - offset) > 0.25)
			# 効果の中身が変わった・別の時刻へ移った帯は、前の響きごと作り直す。
			if chain != fx.get("chain", []) or (fx.get("on", false) and moved):
				_stop_audio(frame.id)
		var player: AudioStreamPlayer
		if _playing.has(frame.id):
			player = _playing[frame.id]
		else:
			player = AudioStreamPlayer.new()
			add_child(player)
			_playing[frame.id] = player
			if not chain.is_empty():
				_route_audio_effects(frame, player, chain, stream)
		_sync_audio_pan(frame, player)
		player.pitch_scale = rate
		if player.stream != stream:
			player.stream = stream
		var group: String = frame.get("track", {}).get("audio_group", "")
		var gain := float(frame.pose.volume) * (float(mix.get(group, 100.0)) / 100.0)
		if group == "music" and attenuate_music:
			gain *= duck
		var player_gain := 1.0
		if bridge != null and PLAYER_AUDIO_SETTINGS.has(group):
			player_gain = clampf(float(bridge.setting(PLAYER_AUDIO_SETTINGS[group], 100)), 0.0, 100.0) / 100.0
		# This is already our direct playback gain, not a Native/category-bus gain.
		player.volume_linear = maxf(0.0001, gain) * monitor_gain * player_gain
		if rewind or source_jumped or not player.playing or absf(player.get_playback_position() - offset) > 0.25:
			player.play(offset)
	for id in _playing.keys():
		if not active.has(id):
			_stop_audio(id)
	_audio_origins = active


# 定位を使う帯だけを一時バスに送り、既存の音量・出力先を使う。
func _sync_audio_pan(frame: Dictionary, player: AudioStreamPlayer) -> void:
	var amount := float(frame.pose.pan) / Cuts.AUDIO_PAN_LIMIT
	var mono: Variant = frame.pose.get("mono")
	var pullout := 0.0 if mono != null else 1.0
	var effect: AudioEffectPanner = _audio_panners.get(frame.id)
	if effect != null:
		var merge: AudioEffectStereoEnhance = _audio_monos.get(frame.id)
		if not is_equal_approx(effect.pan, amount) or (merge != null and not is_equal_approx(merge.pan_pullout, pullout)):
			# パナーは同じ値を別のスレッドのミックスで直接読む。
			AudioServer.lock()
			effect.pan = amount
			if merge != null:
				merge.pan_pullout = pullout
			AudioServer.unlock()
		return
	if amount == 0.0 and mono == null and frame.track.get("keys", {}).get("pan", []).is_empty():
		return
	_add_audio_bus(frame.id, player, amount, pullout, null)


# そのプレーヤーだけのバスを作る。順番は、効果→モノラル化→左右の定位。作れたら真。
# 後から効果を足すと Godot がバスの響きを作り直すので、必要な物は作るときに全部そろえる。
func _add_audio_bus(id: Variant, player: AudioStreamPlayer, amount: float, pullout: float, first: AudioEffect) -> bool:
	var bus := "CutscenePan_%d" % player.get_instance_id()
	while AudioServer.get_bus_index(bus) >= 0:
		bus += "_"
	var send := player.bus
	var index := AudioServer.bus_count
	# Godot 4.7.2では追加と送り先の更新が、内部でミックスを止めない。
	AudioServer.lock()
	AudioServer.add_bus()
	var added := AudioServer.bus_count > index
	if added:
		AudioServer.set_bus_send(index, send)
	AudioServer.unlock()
	if not added:
		return false
	# 改名・効果の登録・削除は Godot がロックを取る。
	AudioServer.set_bus_name(index, bus)
	if first != null:
		AudioServer.add_bus_effect(index, first)
	# モノラル化（左右をまとめる）を先に、定位を後に掛ける。モノラル化の無い音は左右をそのまま通す。
	var merge := AudioEffectStereoEnhance.new()
	merge.pan_pullout = pullout
	merge.time_pullout_ms = 0.0
	merge.surround = 0.0
	AudioServer.add_bus_effect(index, merge)
	_audio_monos[id] = merge
	var effect := AudioEffectPanner.new()
	effect.pan = amount
	AudioServer.add_bus_effect(index, effect)
	_audio_panners[id] = effect
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	player.bus = bus
	return true


# 効果を使う帯を、C++ の効果を先頭に置いたバスへ送る。使えないときは元の音の道のまま鳴らす。
func _route_audio_effects(frame: Dictionary, player: AudioStreamPlayer, chain: Array, stream: AudioStream) -> void:
	var on := false
	var native: AudioEffect = null
	if ClassDB.class_exists(audio_effect_class):
		native = ClassDB.instantiate(audio_effect_class) as AudioEffect
	if native != null and native.call(&"configure", chain, roundi(AudioServer.get_mix_rate())):
		var pullout := 0.0 if frame.pose.get("mono") != null else 1.0
		on = _add_audio_bus(frame.id, player, float(frame.pose.pan) / Cuts.AUDIO_PAN_LIMIT, pullout, native)
	_audio_fx[frame.id] = {"chain": chain.duplicate(true), "stream": stream, "on": on}
	if not on:
		_show_audio_effect_notice()


# 効果を使えないことを、画面に1回だけ出す。
func _show_audio_effect_notice() -> void:
	if _audio_effect_notice_shown:
		return
	_audio_effect_notice_shown = true
	var message := "音の効果を使えないため、元の音で鳴らしています"
	push_warning(message)
	var label := Label.new()
	label.name = "AudioEffectNotice"
	label.text = message
	label.position = Vector2(16, 16)
	label.z_index = 100
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	add_child(label)
	get_tree().create_timer(5.0).timeout.connect(label.queue_free)


# 素材が終わった後も、帯が続くあいだは効果の響きを残す。
func _audio_tail_continues(frame: Dictionary, at: float) -> bool:
	var fx: Dictionary = _audio_fx.get(frame.id, {})
	if not fx.get("on", false) or fx.chain != frame.pose.get("audio_chain", []) or _audio_loop_active(frame):
		return false
	var stream := _audio_source_stream(frame.source)
	if stream != fx.stream or float(frame.offset) < stream.get_length():
		return false
	var origin := float(frame.offset) - float(frame.get("audio_clock", at)) * float(frame.get("video_rate", 1.0))
	return absf(float(_audio_origins.get(frame.id, INF)) - origin) <= 0.000001


# 繰り返しの折り返しで素材の位置が戻っただけなら、響きは続ける。
func _audio_loop_wrapped(frame: Dictionary, stream: AudioStream, jump: float) -> bool:
	if not _audio_loop_active(frame):
		return false
	var span := stream.get_length() - audio_loop_start(frame.track)
	if span <= 0.0 or jump <= 0.0:
		return false
	var rest := fposmod(jump, span)
	return minf(rest, span - rest) < 0.001


# 保持していたプレーヤーと、そのプレーヤーだけの定位バスを解放する。
func _stop_audio(id: Variant) -> void:
	_release_player(id, _playing[id])
	_playing.erase(id)


func _release_player(id: Variant, player: AudioStreamPlayer) -> void:
	var fx: Dictionary = _audio_fx.get(id, {})
	_audio_fx.erase(id)
	var bus := player.bus
	var index := AudioServer.get_bus_index(bus)
	# 止めた直後の短いフェードが外へ出ないよう、効果のバスは先に消音する。
	if fx.get("on", false) and index > 0:
		AudioServer.set_bus_mute(index, true)
	player.stop()
	_audio_monos.erase(id)
	if _audio_panners.erase(id) and index > 0:
		if fx.get("on", false) and is_inside_tree():
			# すぐ消すとフェードが Master に流れるので、次のミックスの後で返す。
			var delay := maxf(0.08, AudioServer.get_time_to_next_mix() * 2.0)
			get_tree().create_timer(delay, true, false, true).timeout.connect(_remove_audio_bus.bind(bus))
		else:
			AudioServer.remove_bus(index)
	player.queue_free()


# 場面が閉じた後でも呼べるように static にする。
static func _remove_audio_bus(bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index > 0:
		AudioServer.remove_bus(index)


# ---- 台本の効果音（#2673 段階7e） ----
# 偽にした時は鳴っている音を一時停止する。
func set_script_sound(enabled: bool) -> void:
	script_sound = enabled
	_apply_script_sound_pause()


func stop_script_sounds(name := "") -> void:
	for id: String in _script_players.keys():
		if name.is_empty() or _script_players[id]["name"] == name:
			_release_script_sound(id)


# 別の場面を開く時：鳴りかけを止めて、覚えも消す。
func reset_script_sounds() -> void:
	stop_script_sounds()
	_forget_script_sounds()


func _forget_script_sounds() -> void:
	_script_sound_keys.clear()
	_script_sound_children.clear()


# 鳴っている（一時停止中を含む）数。
func script_sound_count() -> int:
	_prune_script_sounds()
	return _script_players.size()


func script_sound_paused_count() -> int:
	_prune_script_sounds()
	return _script_players.values().filter(func(entry: Dictionary) -> bool: return entry["player"].stream_paused).size()


func script_sound_gains() -> Array[float]:
	var result: Array[float] = []
	for entry: Dictionary in _script_players.values():
		result.append(entry["player"].volume_linear)
	return result


func _script_sound_paused() -> bool:
	return _script_sound_dialogue_paused or not script_sound


func _apply_script_sound_pause() -> void:
	for entry: Dictionary in _script_players.values():
		entry["player"].stream_paused = _script_sound_paused()


func _release_script_sound(id: String) -> void:
	_release_player(id, _script_players[id]["player"])
	_script_players.erase(id)


# 鳴り終わった物と、30 秒鳴った物を片づける。一時停止中は「鳴り終わった」と数えない。
func _prune_script_sounds() -> void:
	if _script_sound_paused():
		return
	for id: String in _script_players.keys():
		var entry: Dictionary = _script_players[id]
		if entry["age"] >= SCRIPT_SOUND_SECONDS or not entry["player"].playing:
			_release_script_sound(id)


func _advance_script_sounds(delta: float) -> void:
	if _script_players.is_empty() or _script_sound_paused():
		return
	for entry: Dictionary in _script_players.values():
		entry["age"] += delta
	_prune_script_sounds()


# 採時で集めた呼び出しを順に実行する。play は前の回に呼ばれていない鍵だけ。
func _sync_script_sounds(at: float, playing: bool) -> void:
	if _script_sound_presenting:
		return
	var moved := not is_equal_approx(at, _script_sound_time)
	_script_sound_time = at
	if not script_sound:
		if moved:
			stop_script_sounds()
			# 下見で止めて時刻を動かした後の再生では、条件が成り立つ所で改めて鳴らす。
			if editor_backdrop:
				_forget_script_sounds()
		return
	_apply_script_sound_pause()
	if _script_sound_dialogue_paused:
		return
	if not is_equal_approx(preview_speed, 1.0) or not _preview_solo.is_empty():
		stop_script_sounds()
		return
	_prune_script_sounds()
	for entry: Dictionary in _script_players.values():
		entry["player"].volume_linear = _script_sound_gain(entry["volume"])
	# 下見で止めたまま時刻を動かした回は、鳴りかけを止めて、呼び出しは覚えるだけにする。
	var scrubbed := editor_backdrop and moved and not playing
	if scrubbed:
		stop_script_sounds()
	var seen := {}
	for request: Dictionary in _script_sound_requests:
		if request["op"] == "stop":
			var before := _script_players.size()
			stop_script_sounds(request["name"])
			if _script_players.size() < before:
				_log_script_sound({"op": "stop", "name": request["name"]})
		elif not seen.has(request["key"]):
			seen[request["key"]] = true
			if not scrubbed and not _script_sound_keys.has(request["key"]):
				_start_script_sound(request)
	for key: String in _script_sound_held:
		if _script_sound_keys.has(key):
			seen[key] = true
	_script_sound_keys = seen


func _start_script_sound(request: Dictionary) -> void:
	var name: String = request["name"]
	var path := ScriptSound.resolve(name, request["shot"], request["outer"])
	var record := {"op": "skip", "name": name, "path": path, "volume": request["volume"], "pan": request["pan"],
		"speed": request["speed"], "reason": ""}
	var same := _script_players.values().filter(func(entry: Dictionary) -> bool: return entry["name"] == name).size()
	var stream: AudioStream = null
	if not path.is_empty():
		var length := _script_sound_length(path)
		if length > SCRIPT_SOUND_SECONDS:
			record["reason"] = "long"
		elif length >= 0.0:
			stream = _script_sound_stream(path)
	if stream == null and record["reason"] == "":
		record["reason"] = "missing"
	elif stream != null and (same >= SCRIPT_SOUND_NAME_LIMIT or _script_players.size() >= SCRIPT_SOUND_LIMIT):
		record["reason"] = "limit"
	if record["reason"] != "":
		if record["reason"] != "limit" and not _script_sound_warned.has(name) and _script_sound_warned.size() < 256:
			_script_sound_warned[name] = true
			push_warning("[スクリプト制御] 効果音を鳴らせません（%s）：%s" % [record["reason"], name.left(128)])
		_log_script_sound(record)
		return
	var player := AudioStreamPlayer.new()
	add_child(player)
	player.stream = stream
	player.pitch_scale = float(request["speed"]) / 100.0
	_script_sound_serial += 1
	var id := "script_sound:%d" % _script_sound_serial
	_sync_audio_pan({"id": id, "pose": {"pan": request["pan"]}, "track": {}}, player)
	player.volume_linear = _script_sound_gain(request["volume"])
	player.play()
	_script_players[id] = {"player": player, "name": name, "volume": request["volume"], "age": 0.0}
	record["op"] = "play"
	record["gain"] = player.volume_linear
	_log_script_sound(record)


# 呼び出しの大きさ × 場面の「効果音」× 下見の音量 ×（ゲームでは）プレイヤー設定の「効果音」。
func _script_sound_gain(volume: float) -> float:
	var mix: Dictionary = shot.get("audio_mix", {})
	var player_gain := 1.0
	var bridge := get_node_or_null("/root/Bridge") if apply_player_audio_settings else null
	if bridge != null:
		player_gain = clampf(float(bridge.setting(PLAYER_AUDIO_SETTINGS["sfx"], 100)), 0.0, 100.0) / 100.0
	return maxf(0.0001, volume / 100.0 * (float(mix.get("sfx", 100.0)) / 100.0)) * monitor_gain * player_gain


func _script_sound_length(path: String) -> float:
	var key := [path, FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0]
	if not _script_sound_lengths.has(key):
		var size := 0
		if FileAccess.file_exists(path):
			var file := FileAccess.open(path, FileAccess.READ)
			size = file.get_length() if file != null else 0
		var readable := size <= ScriptAssets.FILE_LIMIT and (FileAccess.file_exists(path) or ResourceLoader.exists(path))
		_script_sound_lengths[key] = probe_audio_length(path) if readable else -1.0
	return _script_sound_lengths[key]


# 繰り返しの指定があるファイルは、写しを作って切る。
func _script_sound_stream(path: String) -> AudioStream:
	if _script_sound_streams.has(path):
		return _script_sound_streams[path]
	var stream := load_audio(path)
	if stream is AudioStreamWAV and stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		stream = stream.duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif (stream is AudioStreamOggVorbis or stream is AudioStreamMP3) and stream.loop:
		stream = stream.duplicate()
		stream.loop = false
	_script_sound_streams[path] = stream
	return stream


func _log_script_sound(record: Dictionary) -> void:
	if script_sound_log.size() >= SCRIPT_SOUND_LOG_LIMIT:
		script_sound_log.pop_front()
	script_sound_log.append(record)


# 下見の音と同じ読み込み結果から帯の終点を調べる。
func audio_source_length(source: String) -> float:
	var stream := _audio_source_stream(source)
	return stream.get_length() if stream != null else 0.0


func _audio_source_stream(source: String) -> AudioStream:
	if source.is_empty():
		return null
	var path := Rig.image_path(SOURCE_BASE, source)
	if not _sounds.has(path):
		_sounds[path] = load_audio(path)
	return _sounds[path]


# ファイルが欠けたり素材の終わりを過ぎたりした台詞は、音楽の音量を変えない。
func _audio_frame_stream(frame: Dictionary) -> AudioStream:
	var stream := _audio_source_stream(frame.source)
	if stream == null:
		return null
	var length := stream.get_length()
	var offset := _audio_frame_offset(frame, length)
	return null if (offset < 0.0 and _audio_loop_active(frame)) or (length > 0.0 and offset >= length) else stream


# 背景用の音声帯だけを対象とし、台詞、映像の音、バッファには適用しない。
static func audio_loop_supported(track: Dictionary) -> bool:
	return track.get("kind") == "audio" and track.get("audio_group") != "voice" and not track.has("clear_audio_buffer")


# 分割前の素材時計を周期の基準にし、素材の開始指定から最後までを折り返す。
static func audio_loop_start(track: Dictionary) -> float:
	var source_clock: Array = track.get("source_clock", [])
	return float(source_clock[1]) if source_clock.size() == 2 else float(track.get("source_in", 0.0))


func _audio_loop_active(frame: Dictionary) -> bool:
	var track: Dictionary = frame.get("track", {})
	var setting: Variant = track.get("audio_loop", false)
	return setting is bool and setting and not frame.get("message_voice", false) and audio_loop_supported(track)


# 素材位置を動かすだけで、帯と待ちの時計は変えない。
func _audio_frame_offset(frame: Dictionary, length: float) -> float:
	var offset: float = frame.offset
	if not _audio_loop_active(frame):
		return offset
	var track: Dictionary = frame.track
	var start := audio_loop_start(track)
	if not is_finite(length) or length <= start or offset < start or offset >= Cuts._media_time(track, float(track.end)):
		return -1.0
	return start + fposmod(offset - start, length - start)


# 下見の消音・単独試聴を通過した親子すべての音から、鳴っている台詞を調べる。
func _voice_audible(frames: Array) -> bool:
	for frame: Dictionary in frames:
		if frame.get("track", {}).get("audio_group") == "voice" and float(frame.pose.volume) > 0.0 \
				and _audio_frame_stream(frame) != null:
			return true
	return false
