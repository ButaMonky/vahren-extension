# 戦略の演出画面とゲームで同じ時刻を使う。再生前の状態は読まず、時刻から全項目を求める。
extends RefCounted

const Motion := preload("cutscene_motion.gd")
const TimeCurve := preload("cutscene_time_curve.gd")
const Clock := preload("cutscene_clock.gd")

const Keyframes := preload("res://scripts/keyframes.gd")
const Bursts := preload("cutscene_particle_bursts.gd")
const Followups := preload("cutscene_particle_followups.gd")
const BoneEmitters := preload("cutscene_bone_emitter.gd")
const ParticleCollision := preload("cutscene_particle_collision.gd")
const ParticleSprites := preload("cutscene_particle_sprites.gd")
const Emission := preload("cutscene_emission_shapes.gd")
const Shake := preload("cutscene_camera_shake.gd")
const Moves := preload("cutscene_object_motion_effects.gd")
const Markup := preload("cutscene_text_markup.gd")
const ScriptControl := preload("cutscene_script_control.gd")
const ScriptSound := preload("cutscene_script_sound.gd")
const REGION_GRAYSCALE := "region_grayscale"
const REGION_DISTORTION := "region_distortion"
const REGION_GLOW := "region_glow"
const GLOW_MAX_TRACKS := 4
const GLOW_FIELDS := {
	"strength": ["強さ", 0.0, 300.0, 1.0],
	"radius": ["広がり", 1.0, 96.0, 1.0],
	"threshold": ["しきい値", 0.0, 100.0, 1.0],
	"feather": ["縁のぼかし", 0.0, 256.0, 1.0],
}
const DISTORTION_MAX_TRACKS := 4
const DISTORTION_FIELDS := {
	"amount": ["揺れの幅", 0.0, 96.0, 0.5],
	"wavelength": ["波の長さ", 8.0, 1024.0, 1.0],
	"rate": ["流れる速さ", -4.0, 4.0, 0.01],
	"angle": ["揺れる向き", -360.0, 360.0, 1.0],
	"feather": ["縁のぼかし", 0.0, 256.0, 1.0],
}
const PARTICLE := "particle"
const GPU_PARTICLE := "gpu_particle"
const Gpu := preload("cutscene_gpu_particles.gd")
# GPU粒子の帯が付いていける物（x・y が物の位置）。背景・窓は左上の座標なので外す（パーティクル拡張④）。
const GPU_ATTACH_KINDS := ["portrait", "frame_clip", "text", "particle", "composition"]
# 付いていく先の動きを調べる間隔（秒）。キーが MAX_KEYS を超えるときは間隔を広げる。
const GPU_ATTACH_STEP := 1.0 / 30.0
const GPU_OBJECT_PROBLEM := "部隊・動画などは、まだ発生源に選べません。一枚絵（PNG）かボーンの人物（.json）の立ち絵を選んでください。"
const PARTICLE_SPACES := {"camera": "演出カメラ", "screen": "画面に固定", "battle": "戦場の地点・マス"}
const CAMERA_SHAKE := "camera_shake"
const EMITTER_DEFAULT := {"rate": 18, "lifetime": 1.25, "angle": 0.0, "spread": 54.0,
	"speed": 240.0, "gravity": 130.0, "seed": 731, "wind_angle": 0.0, "wind_strength": 0.0, "drag": 0.0}
const EMITTER_FIELDS := {
	"rate": ["発生数（個/秒）", 1.0, 60.0, 1.0],
	"lifetime": ["粒が残る時間（秒）", 0.1, 4.0, 0.05],
	"angle": ["向き（上が0°）", 0.0, 360.0, 1.0],
	"spread": ["広がる角度（°）", 0.0, 180.0, 1.0],
	"speed": ["初速（px/秒）", 0.0, 1200.0, 1.0],
	"gravity": ["下向きの加速（px/秒²）", -1200.0, 1200.0, 1.0],
	"wind_angle": ["風向き（上が0°、右が90°）", 0.0, 360.0, 1.0],
	"wind_strength": ["風の強さ（px/秒²）", 0.0, 1200.0, 1.0],
	"drag": ["空気抵抗（毎秒）", 0.0, 10.0, 0.05],
	"seed": ["散り方の番号", 0.0, 65535.0, 1.0],
}
const PARTICLE_SIZE := Vector2(1.0, 256.0)
const PARTICLE_VARIATION_FIELDS := {"speed": "初速", "lifetime": "寿命", "size": "初期サイズ"}
const PARTICLE_VARIATION_LIMIT := 100.0
const _VARIATION_SPEED_SALT := 0x0160b14f
const _VARIATION_LIFETIME_SALT := 0x21b3a627
const _VARIATION_SIZE_SALT := 0x1495ab3d
const PARTICLE_LIFETIME_CHANNELS := {
	"size": ["大きさ", 0.0, 400.0, 100.0, "%"],
	"color": ["色", 0.0, 1.0, "#ffffffff", ""],
	"opacity": ["不透明度", 0.0, 100.0, 100.0, "%"],
	"rotation": ["回転", -1440.0, 1440.0, 0.0, "°"],
}
const PARTICLE_LIFETIME_MAX_KEYS := 32
const PARTICLE_ASPECT_MIN := 0.2
const COMPOSITION := "composition"
# グループ制御（AviUtl2 のオブジェクト制御）：下の段の物に、自分の位置・拡大率・回転・透明度を重ねる。
const GROUP_CONTROL := "group_control"
# 数値の範囲（名前、最小、最大、きざみ、単位）。対象レイヤー数の 0 は「下のレイヤー全て」。
const GROUP_FIELDS := {
	"x": ["X", -100000.0, 100000.0, 0.01, " px"],
	"y": ["Y", -100000.0, 100000.0, 0.01, " px"],
	"z": ["Z", -100000.0, 100000.0, 0.01, " px"],
	"rotation_x": ["X軸回転", -3600.0, 3600.0, 0.01, "°"],
	"rotation_y": ["Y軸回転", -3600.0, 3600.0, 0.01, "°"],
	"rotation": ["Z軸回転", -36000.0, 36000.0, 0.01, "°"],
	"scale": ["拡大率", 0.0, 100.0, 0.00001, " 倍"],
	"layers": ["対象レイヤー数", 0.0, 1000.0, 1.0, ""],
	"opacity": ["不透明度", 0.0, 1.0, 0.01, ""],
}
# Z の奥行きで見かけの大きさを変えるときの、画面までの距離（px）。
const GROUP_DEPTH_FOCUS := 1024.0
# 値ではなく描くときの行列でグループ制御を重ねる種類。
const GROUP_MATRIX_KINDS := ["text", "message_window", PARTICLE]
# レイヤー設定の X・Y が効くメディアオブジェクト。画面の色・範囲の効果・選択画面は対象にしない。
const LAYER_SHIFT_KINDS := ["background", "portrait", FRAME_CLIP, "text", "message_window", PARTICLE, GPU_PARTICLE,
	COMPOSITION, IMAGE_COMPOSITE]
# グループ制御が効く種類。選択画面・音・範囲の効果は対象にしない。
const GROUP_TARGET_KINDS := ["background", "portrait", FRAME_CLIP, "text", "message_window", PARTICLE, GPU_PARTICLE,
	COMPOSITION, "effect", IMAGE_COMPOSITE]
# 物の見出しの切り替え。camera＝カメラ制御の対象、link＝グループ制御の対象、
# light＝クリッピングオブジェクト、upper＝上のオブジェクトでクリッピング。
# 既定と違うときだけ、帯の "heading" に4つとも保存する。
const HEADING_DEFAULTS := {"camera": true, "link": true, "light": false, "upper": false}
const HEADING_CLIPPED_DEFAULTS := {"camera": false, "link": true, "light": false, "upper": true}
# カメラ制御（AviUtl2 のオブジェクト制御）：下の段の「カメラ制御の対象」の物を、カメラの座標と目標点で描く（#1563 O2）。
const CameraControl := preload("cutscene_camera_control.gd")
# モデルファイルに置いた MMD のモデルの置き方（#683・#1652）。
const MmdPlace := preload("cutscene_mmd_place.gd")
const CameraLights := preload("cutscene_camera_lights.gd")
const CAMERA_CONTROL := "camera_control"
const COMPOSITION_MAX_DEPTH := 4
const COMPOSITION_MAX_TRACKS := 512
const COMPOSITION_FIELDS := {
	"x": ["窓の中心 X（px）", -3840.0, 5760.0, 1.0, " px"],
	"y": ["窓の中心 Y（px）", -2160.0, 3240.0, 1.0, " px"],
	"scale": ["窓の拡大率", 0.05, 4.0, 0.01, " 倍"],
	"rotation": ["窓の回転（°）", -1440.0, 1440.0, 0.1, "°"],
}
const MASK_DEFAULTS := {"kind": "rectangle", "enabled": true, "invert": false,
	"x": 480.0, "y": 270.0, "width": 960.0, "height": 540.0, "feather": 0.0, "source": ""}
const MASK_CHANNELS := {
	"mask_x": Vector2(-1920, 3840), "mask_y": Vector2(-1080, 2160),
	"mask_width": Vector2(1, 3840), "mask_height": Vector2(1, 2160),
	"mask_feather": Vector2(0, 512),
}
const MASKABLE_KINDS := ["portrait", COMPOSITION]
const TRAIL_DEFAULT := {"count":0, "interval":0.1, "opacity":0.5}
const TRAIL_MAX_PER_TRACK := 4
const TRAIL_MAX_PER_SHOT := 12
const TRAIL_INTERVAL_MIN := 0.02
const TRAIL_INTERVAL_MAX := 1.0
# 合成モード（AviUtl2 の並び）。番号は合成の描画（cutscene_layer_blend.gdshader）の blend_mode と同じ。
# AviUtl2 にある オーバーレイ・比較(明)・比較(暗)・輝度・色差・陰影・明暗・差分 はまだ無い。
# 並びは AviUtl2 の合成モードと同じで、番号はシェーダーの au2_blend と合わせる（0 通常 … 12 差分）。
const LAYER_BLENDS := {"normal": "通常", "add": "加算", "subtract": "減算", "multiply": "乗算", "screen": "スクリーン",
	"overlay": "オーバーレイ", "lighten": "比較(明)", "darken": "比較(暗)", "luminance": "輝度", "chroma": "色差",
	"shadow": "陰影", "light_dark": "明暗", "difference": "差分"}
# 標準描画（AviUtl2 の「標準描画」）：映像を描く物すべてに同じ項目を持たせる。
# 保存は今までどおり properties / keys の数値で、足りない項目は既定値として扱う（保存の版は上げない）。
#  - x / y は種類ごとの元の基準点のまま（背景と窓は左上、一枚絵の立ち絵は絵の中央（AviUtl2 の画像ファイルと同じ）、
#    骨組みの立ち絵とコマ送りの絵は足元、テキストは文字の基準点）。
#  - rotation は Z軸回転、scale は拡大率（1＝等倍）、opacity は 1＝不透明。
#  - 項目の欄では AviUtl2 に合わせ、拡大率を %、透明度を 0〜100（100＝見えない）で見せる。
#  - 合成モードは項目ではなく帯の "blend"（キーを打てない）。
const STANDARD_DRAW_KINDS := ["background", "portrait", FRAME_CLIP, "text", "message_window", COMPOSITION, PARTICLE,
	IMAGE_COMPOSITE]
# AviUtl2 の標準描画の並び（縦横比の次が透明度、最後に合成モード）。
const STANDARD_DRAW_ORDER := ["x", "y", "z", "center_x", "center_y", "center_z",
	"rotation_x", "rotation_y", "rotation", "scale", "aspect", "opacity"]
# 項目の欄の名前・最小・最大・きざみ・単位。拡大率と透明度は欄に見せる値（% と 0〜100）の範囲。
const STANDARD_DRAW_FIELDS := {
	"x": ["X", -10000.0, 10000.0, 0.01, " px"],
	"y": ["Y", -10000.0, 10000.0, 0.01, " px"],
	"z": ["Z", -1000.0, 10000.0, 0.01, " px"],
	"center_x": ["中心X", -10000.0, 10000.0, 0.01, " px"],
	"center_y": ["中心Y", -10000.0, 10000.0, 0.01, " px"],
	"center_z": ["中心Z", -10000.0, 10000.0, 0.01, " px"],
	"rotation_x": ["X軸回転", -36000.0, 36000.0, 0.01, "°"],
	"rotation_y": ["Y軸回転", -36000.0, 36000.0, 0.01, "°"],
	"rotation": ["Z軸回転", -36000.0, 36000.0, 0.01, "°"],
	"scale": ["拡大率", 0.0, 10000.0, 0.01, "%"],
	"aspect": ["縦横比", -100.0, 100.0, 0.01, ""],
	"opacity": ["透明度", 0.0, 100.0, 0.01, ""],
}
# 今まで項目が無かった種類に足す既定値。保存の値はこれと同じ単位（拡大率は倍、不透明度は 0〜1）。
const STANDARD_DRAW_DEFAULTS := {"z": 0.0, "center_x": 0.0, "center_y": 0.0, "center_z": 0.0,
	"rotation_x": 0.0, "rotation_y": 0.0, "rotation": 0.0, "scale": 1.0, "aspect": 0.0, "opacity": 1.0}
# 保存の範囲（倍・0〜1）。今まであった項目（x・y・既存の scale と rotation）は従来の検査に任せる。
const STANDARD_DRAW_LIMITS := {"z": Vector2(-1000.0, 10000.0), "center_x": Vector2(-10000.0, 10000.0),
	"center_y": Vector2(-10000.0, 10000.0), "center_z": Vector2(-10000.0, 10000.0),
	"rotation_x": Vector2(-36000.0, 36000.0), "rotation_y": Vector2(-36000.0, 36000.0),
	"rotation": Vector2(-36000.0, 36000.0), "scale": Vector2(0.0, 100.0), "aspect": Vector2(-100.0, 100.0),
	"opacity": Vector2(0.0, 1.0)}
# 奥行き Z で見かけの大きさを変えるときの、画面までの距離（グループ制御と同じ）。
const STANDARD_DEPTH_FOCUS := 1024.0
const PARTICLE_BLENDS := {"normal": "通常", "add": "加算"}
const MASK_KINDS := ["rectangle", "ellipse", "png_alpha"]
const FrameClip := preload("cutscene_frame_clip.gd")
const MediaImport := preload("cutscene_media_import.gd")
const FIGURE_TYPES := ["背景", "円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"]
const FIGURE_FIELDS := {
	"figure_size": ["サイズ", 0.0, 4000.0, 1.0, 100.0],
	"figure_ratio": ["縦横比", -100.0, 100.0, 0.01, 0.0],
	"figure_line": ["ライン幅", 0.0, 4000.0, 1.0, 4000.0],
}
const Custom := preload("cutscene_custom_objects.gd")
const CustomDraw := preload("cutscene_custom_draw.gd")
const ParticleOutputDraw := preload("cutscene_particle_output_draw.gd")
const ScreenEffects := preload("cutscene_screen_effects.gd")
const FRAME_SOURCE_NAMES := {
	"frame_buffer": "フレームバッファ", "previous_object": "直前オブジェクト",
	ScreenEffects.PARTIAL: "部分フィルタ", ScreenEffects.SCAN: "走査線", ScreenEffects.EDGE: "周辺ボケ光量",
}
const FRAME_CLIP := "frame_clip"
# 直前オブジェクトの frame_source の種類。
const PREVIOUS_OBJECT := "previous_object"
# 作品の種類ではなく、描画順の中で前段を区切る内部の印。
const FRAME_BUFFER_DRAW := "frame_buffer_draw"
const Message := preload("cutscene_message.gd")
const LineMotion := preload("cutscene_line_motion.gd")
const Troop := preload("cutscene_troop.gd")
const Layers := preload("cutscene_layers.gd")
const Choice := preload("cutscene_choice.gd")
const Refs := preload("cutscene_reference.gd")  # 参照式（#1563）
const FilterObjects := preload("cutscene_filter_objects.gd")
const FilterChain := preload("cutscene_object_filter_chain.gd")
const AudioEffects := preload("cutscene_audio_effects.gd")
# 描けるシーンチェンジ（AviUtl2 の名前）。
const SCENE_CHANGES := FilterChain.SCENE_TITLES
# シーンチェンジの始まりと物の端がこの秒数（半コマ）以内なら、同じ境目とみなす。
const SCENE_CUT_SLACK := 0.5 / 60.0
# モーションブラーで重ねる絵の数の上限（描画面を一枚ずつ使うため）。
const MOTION_BLUR_MAX := 16
const KINDS := {
	FilterObjects.IMAGE: "フィルタオブジェクト", FilterObjects.AUDIO: "音声フィルタオブジェクト",
	FilterObjects.TRANSITION: "シーンチェンジ",
	FilterObjects.EFFECT: "フィルタ効果", FilterObjects.AUDIO_EFFECT: "音声フィルタ効果",
	"background": "背景", "portrait": "立ち絵", FRAME_CLIP: "コマ送りの絵", "camera": "カメラ", CAMERA_SHAKE: "カメラの揺れ", "text": "テキスト", "message_window": "窓", "choice": "選択画面",
	"audio": "音", "effect": "画面の色", REGION_GRAYSCALE: "一部を白黒にする",
	REGION_DISTORTION: "ゆがみ", REGION_GLOW: "発光", PARTICLE: "粒子", GPU_PARTICLE: "GPU粒子", COMPOSITION: "演出の参照",
	GROUP_CONTROL: "グループ制御", AUDIO_GROUP_CONTROL: "グループ制御(音声)",
	TIME_CONTROL_OBJECT: "時間制御(オブジェクト)", IMAGE_COMPOSITE: "画像合成(オブジェクト)",
	CAMERA_CONTROL: "カメラ制御",
}
const AUDIO_GROUPS := {"voice": "台詞", "music": "音楽", "sfx": "効果音"}
const AUDIO_MIX_FIELDS := ["voice", "music", "sfx", "duck_music"]
const FIGURE_OUTLINE_MAX := 24.0
const EXPRESSION_MOTION_CHANNELS := ["expression_motion", "gaze_motion", "blink_motion", "mouth_open_motion"]
const EXPRESSION_PROGRESS_CHANNELS := ["expression_progress", "gaze_progress", "blink_progress", "mouth_open_progress"]
const EXPRESSION_PARAMETERS_MAX := 12
const EXPRESSION_PARAMETER_NAME_MAX := 32
const CHANNELS := {
	FRAME_CLIP: {"x": 960.0, "y": 900.0, "scale": 6.0, "opacity": 1.0, "rotation": 0.0,
		"figure_outline_size": 0.0, "figure_outline_color": "#101820ff"},
	"background": {"x": 0.0, "y": 0.0, "scale": 1.0, "opacity": 1.0},
	"portrait": {"x": 960.0, "y": 900.0, "scale": 6.0, "opacity": 1.0, "rotation": 0.0,
		"clip": "idle", "expression": "", "mouth": "", "facing": "near", "silhouette": 0.0,
		"expression_motion": "", "expression_progress": 0.0,
		"gaze_motion": "", "gaze_progress": 0.0, "blink_motion": "", "blink_progress": 0.0,
		"mouth_open_motion": "", "mouth_open_progress": 0.0,
		"figure_outline_size": 0.0, "figure_outline_color": "#101820ff"},
	"camera": {"x": 960.0, "y": 540.0, "zoom": 1.0},
	CAMERA_SHAKE: {},
	"text": {"text": "", "x": 960.0, "y": 930.0, "opacity": 1.0, "align": "center",
		"text_size": 44.0, "letter_spacing": 0.0, "line_spacing": 0.0,
		"line_width": 0.0, "color": "#ffffffff", "outline_color": "#000000ff", "outline_size": 7.0,
		"reveal_speed": 0.0, "name_dy": -55.0, "name_plate_color": "#00000000"},
	"message_window": {"x": 160.0, "y": 768.0, "width": 1600.0, "height": 240.0, "radius": 12.0,
		"color": "#101828e8", "border_color": "#c8d4e0ff", "image": "", "slice": 24.0, "opacity": 1.0},
	"choice": {"x": 0.0, "y": 0.0, "opacity": 1.0},
	"audio": {"volume": 1.0, "pan": 0.0},
	COMPOSITION: {"opacity": 1.0, "x": 960.0, "y": 540.0, "scale": 1.0, "rotation": 0.0,
		"figure_outline_size": 0.0, "figure_outline_color": "#101820ff"},
	"effect": {"color": "#FFFFFF00", "opacity": 1.0},
	REGION_GRAYSCALE: {"strength": 100.0},
	REGION_DISTORTION: {"amount": 12.0, "wavelength": 80.0, "rate": 0.7, "angle": 0.0, "feather": 24.0},
	REGION_GLOW: {"strength": 100.0, "radius": 24.0, "threshold": 65.0, "feather": 16.0},
	GPU_PARTICLE: {"x": 960.0, "y": 540.0, "scale": 1.0, "opacity": 1.0},
	PARTICLE: {"x": 960.0, "y": 780.0, "size": 36.0, "opacity": 1.0, "color": "#ffd285ff"},
	GROUP_CONTROL: {"x": 0.0, "y": 0.0, "z": 0.0, "rotation_x": 0.0, "rotation_y": 0.0, "scale": 1.0, "opacity": 1.0, "rotation": 0.0, "layers": 0.0},
	AUDIO_GROUP_CONTROL: ObjectControl.AUDIO_GROUP_DEFAULTS,
	TIME_CONTROL_OBJECT: ObjectControl.TIME_DEFAULTS,
	IMAGE_COMPOSITE: ObjectControl.COMPOSITE_DEFAULTS,
	CAMERA_CONTROL: CameraControl.DEFAULTS,
}
const TEXT_FIELDS := {
	"text_size": ["サイズ", 1.0, 2048.0, 0.01, "px"],
	"letter_spacing": ["字間", -500.0, 500.0, 0.01, "px"],
	"line_spacing": ["行間", -500.0, 500.0, 0.01, "px"],
	"line_width": ["行幅", 0.0, 1920.0, 1.0, "px"],
	"outline_size": ["縁取りの太さ", 0.0, 24.0, 1.0, "px"],
	"reveal_speed": ["文字送りの速さ", 0.0, 120.0, 1.0, "文字/秒"],
	"name_dy": ["名前の縦の差", -300.0, 300.0, 1.0, "px"],
}
# 窓の数値の範囲（名前、最小、最大、きざみ、単位）。
const WINDOW_FIELDS := {
	"width": ["幅", 1.0, 1920.0, 1.0, "px"],
	"height": ["高さ", 1.0, 1080.0, 1.0, "px"],
	"radius": ["角の丸み", 0.0, 64.0, 1.0, "px"],
	"slice": ["画像の枠の幅", 0.0, 256.0, 1.0, "px"],
}
const TEXT_ALIGNS := {"center": "中央", "left": "左"}
# 本文・文字送り・揃え・名前の板はキーを打てない（一つの物の中で変わらない）。
const TEXT_NO_KEY := ["text", "reveal_speed", "align", "name_dy", "name_plate_color"]
const WINDOW_NO_KEY := ["radius", "color", "border_color", "image", "slice"]
const GROUP_NO_KEY := ["layers"]
const ARRAY_KEYS := {"background": "backgrounds", "portrait": "portraits", FRAME_CLIP: "portraits", "text": "texts", "message_window": "message_windows", "choice": "choices",
	"audio": "audio", "effect": "effects", REGION_GRAYSCALE: "grayscale_regions",
	REGION_DISTORTION: "distortion_regions", REGION_GLOW: "glow_regions", PARTICLE: "particles", GPU_PARTICLE: "gpu_particles"}
const LEGACY_KIND_RANK := {"background": 0, "portrait": 1, FRAME_CLIP: 1, COMPOSITION: 2,
	PARTICLE: 3, GPU_PARTICLE: 3, "effect": 4, REGION_DISTORTION: 5, REGION_GRAYSCALE: 6, REGION_GLOW: 7, "message_window": 8, "text": 8, "choice": 8}

const BACKGROUND_PAN_FOLLOW_MAX := 2.0
const CAMERA_ZOOM_MIN := 0.1
const CAMERA_ZOOM_MAX := 12.0
const AUDIO_PAN_LIMIT := 100.0
const EASINGS := ["linear", "in", "out", "inout", "step", "curve"]
const STAGE_SIZE := Vector2(1920, 1080)
const STAGE_RECT_LIMITS := {"x": Vector2(0, STAGE_SIZE.x - 1), "y": Vector2(0, STAGE_SIZE.y - 1),
	"width": Vector2(1, STAGE_SIZE.x), "height": Vector2(1, STAGE_SIZE.y)}
const SceneValues := preload("cutscene_scene_values.gd")
const GRAYSCALE_DEFAULT_RECT := {"x": 640.0, "y": 360.0, "width": 640.0, "height": 360.0}
const DISTORTION_DEFAULT_RECT := GRAYSCALE_DEFAULT_RECT
const GLOW_DEFAULT_RECT := DISTORTION_DEFAULT_RECT
const PORTRAIT_FRAME_MODES := {"none": "なし", "inside": "枠内", "open_top": "上にはみ出す"}
const PORTRAIT_FRAME_DEFAULT := {"mode": "none", "x": 470.0, "y": 210.0, "width": 980.0, "height": 650.0}
# 時間制御(オブジェクト)・画像合成(オブジェクト)（#1563 O2）。決まりは cutscene_object_control.gd。
const ObjectControl := preload("cutscene_object_control.gd")
const AUDIO_GROUP_CONTROL := ObjectControl.AUDIO_GROUP
const TIME_CONTROL_OBJECT := ObjectControl.TIME_CONTROL
const IMAGE_COMPOSITE := ObjectControl.IMAGE_COMPOSITE


# 曲線の0秒が演出全体のどこにあるか。帯からはみ出したキーもこの基準を保つ。
static func key_origin(track: Dictionary) -> float:
	return float(track.get("key_start", track.get("start", 0.0)))


static func _key_horizon(track: Dictionary) -> float:
	return maxf(float(track.get("key_duration", 0.0)), float(track.end) - key_origin(track))


# 元の素材や曲線を作り直す必要がないよう、二つの帯に同じ曲線と別々の読み始めを持たせる。
static func split_track(shot: Dictionary, index: int, at: float, new_id: String) -> Dictionary:
	var problem := validate(shot)
	if not problem.is_empty():
		return {"shot": {}, "problem": problem}
	var tracks: Array = shot.tracks
	if index < 0 or index >= tracks.size():
		return {"shot": {}, "problem": "分割するトラックを選んでください。"}
	var original: Dictionary = tracks[index]
	if not is_finite(at) or at <= float(original.start) or at >= float(original.end):
		return {"shot": {}, "problem": "トラックの開始と終了の間で分割してください。"}
	if new_id.strip_edges().is_empty() or tracks.any(func(track: Dictionary) -> bool: return track.id == new_id):
		return {"shot": {}, "problem": "分割後のトラックには重複しないIDを指定してください。"}
	if original.has("followup") or shot.tracks.any(func(track: Dictionary) -> bool:
			return track.get("followup", {}).get("parent", "") == original.id):
		return {"shot": {}, "problem": "粒子連鎖で使う帯は、連鎖の設定を外してから分割してください。"}
	if bone_emitter_uses(shot, original.id):
		return {"shot": {}, "problem": "粒子の発生に使う立ち絵は、粒子帯で骨の指定を外してから分割してください。"}
	if gpu_link_uses(shot, original.id):
		return {"shot": {}, "problem": "GPU粒子が使う帯は、発生源と付いていく先を外してから分割してください。"}
	var halves := split_parts(original, at, new_id)
	var left := halves[0]
	var right := halves[1]
	var output := shot.duplicate()
	var arranged := tracks.duplicate()
	arranged[index] = left
	arranged.insert(index + 1, right)
	output.tracks = arranged
	problem = validate(output)
	return {"shot": output if problem.is_empty() else {}, "problem": problem}


# 単独分割と範囲切り取りで素材時刻と曲線を共用。呼び出し側が分割位置と完成した場面を検査する。
static func split_parts(original: Dictionary, at: float, new_id: String) -> Array[Dictionary]:
	var left := original.duplicate(true)
	var right := original.duplicate(true)
	var origin := key_origin(original)
	var horizon := _key_horizon(original)
	var group: String = original.get("split_group", original.id)
	left.end = at
	right.id = new_id
	right.start = at
	left.split_group = group
	right.split_group = group
	left.key_duration = horizon
	right.key_duration = horizon
	left.key_start = origin
	right.key_start = origin
	if original.kind in ["audio", COMPOSITION]:
		right.source_in = _media_time(original, at)
		var clock: Array = original.get("source_clock", [float(original.start), float(original.get("source_in", 0.0))])
		right.source_clock = clock.duplicate(true)
	return [left, right]


# 埋め込んだ演出も含めて同じ形式で検査する。
static func validate(shot: Variant, allow_damaged_particle_images := false) -> String:
	var count: Array[int] = [0]
	return _validate(shot, 0, count, allow_damaged_particle_images)


# 同じ段に時間の異なる組を置ける。段内の挿入順を決めるときだけ時刻を無視する。
static func clipping_problem(shot: Dictionary, strict_order := false) -> String:
	var tracks: Array = shot.get("tracks", [])
	if not tracks.any(func(track: Dictionary) -> bool: return track.has("clip_base")):
		return ""
	var ordered := {"tracks": tracks.duplicate()}
	if Layers.layered(shot):
		Layers.sort(ordered)
	var bases := {}
	var drawing: Array[Dictionary] = []
	for track: Dictionary in ordered.tracks:
		if not track.has("clip_base"):
			if LEGACY_KIND_RANK.has(track.kind):
				bases[track.id] = drawing.size()
				if track.has("split_group"):
					bases[track.split_group] = drawing.size()
				drawing.append(track)
			continue
		var link: Variant = track.clip_base
		if not link is String or link.is_empty() or link == track.id or not bases.has(link):
			return "クリッピング帯は同じ場面の土台のすぐ手前に並べてください。"
		var index: int = bases[link]
		if not _supports_clip_stack(track) or not _supports_clip_stack(drawing[index]):
			return "クリッピングには、マスク・輪郭・残像のない通常合成の画像帯を使ってください。"
		for i in range(index + 1, drawing.size()):
			var other := drawing[i]
			if strict_order or (other.start < track.end and track.start < other.end):
				return "クリッピング帯は同じ場面の土台のすぐ手前に並べてください。"
	return ""


# クリッピングの描画面でそのまま扱える画像帯だけを受け付ける。
static func _supports_clip_stack(track: Dictionary) -> bool:
	var properties: Dictionary = track.get("properties", {})
	var keys: Dictionary = track.get("keys", {})
	return track.kind == "portrait" and track.get("blend", "normal") == "normal" \
		and not track.has("mask") and not track.has("trail") \
		and float(properties.get("figure_outline_size", 0.0)) <= 0.0 and not keys.has("figure_outline_size")


# 全体のトラック数も数え、幅広い枝に分けても上限を超えないようにする。
# 絵を描く帯だけを旧順位に並べ、音とカメラは元の段に置く。
static func upgrade_layer_order(shot: Dictionary, depth := 0) -> Dictionary:
	if depth > COMPOSITION_MAX_DEPTH or not shot.get("tracks") is Array:
		return shot
	var tracks: Array = shot.tracks
	var upgraded := tracks.duplicate()
	var needs_order := not shot.has("layer_order")
	if needs_order:
		var drawing: Array[Dictionary] = []
		for index in tracks.size():
			var track: Variant = tracks[index]
			if track is Dictionary and LEGACY_KIND_RANK.has(track.get("kind")):
				drawing.append({"index": index, "rank": LEGACY_KIND_RANK[track.kind]})
		var ranked := drawing.duplicate()
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.index < b.index if a.rank == b.rank else a.rank < b.rank)
		for index in drawing.size():
			upgraded[drawing[index].index] = tracks[ranked[index].index]
	var changed := needs_order
	for index in upgraded.size():
		var track: Variant = upgraded[index]
		if not track is Dictionary or track.get("kind") != COMPOSITION or not track.get("shot") is Dictionary:
			continue
		var child := upgrade_layer_order(track.shot, depth + 1)
		if not is_same(track.shot, child):
			var updated: Dictionary = track.duplicate()
			updated.shot = child
			upgraded[index] = updated
			changed = true
	if not changed:
		return shot
	var result := shot.duplicate()
	if needs_order:
		result.layer_order = "free"
	result.tracks = upgraded
	return result


static func _validate(shot: Variant, depth: int, count: Array[int], allow_damaged_particle_images: bool, list_depth := 0) -> String:
	if depth > COMPOSITION_MAX_DEPTH:
		return "演出の入れ子は%d段までです。" % COMPOSITION_MAX_DEPTH
	if not shot is Dictionary or not _num(shot.get("duration")) or float(shot.duration) <= 0.0:
		return "演出の長さを指定してください。"
	if not shot.get("tracks") is Array:
		return "演出のトラックがありません。"
	var order: Variant = shot.get("layer_order", "free")
	if not order is String or order != "free":
		return "演出のレイヤーの順番を確認してください。"
	if shot.has("editor_scenes"):
		var entries: Variant = shot.editor_scenes
		if not entries is Array or list_depth >= COMPOSITION_MAX_DEPTH:
			return "シーンリストを確認してください。"
		var ids := {}
		for entry: Variant in entries:
			if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty() or ids.has(entry.id):
				return "シーンのIDが空か重複しています。"
			ids[entry.id] = true
			var child: Variant = entry.get("shot")
			if not child is Dictionary or not child.get("scene_name") is String or not child.get("scene_settings", {}) is Dictionary:
				return "シーンの設定を確認してください。"
			# 一覧の独立面は再生上の入れ子を1段消費しない。
			var child_count: Array[int] = [0]
			var issue := _validate(child, 0, child_count, allow_damaged_particle_images, list_depth + 1)
			if not issue.is_empty():
				return issue
	var mix: Variant = shot.get("audio_mix", {})
	if not mix is Dictionary:
		return "演出の音量は区分ごとに指定してください。"
	for id: Variant in mix:
		var value: Variant = mix[id]
		if id not in AUDIO_MIX_FIELDS or not _num(value) or value < 0 or value > 100:
			return "演出の音量は、対応する区分に0〜100%で指定してください。"
	var marker_problem := _marker_problem(shot.get("markers", []), float(shot.duration))
	if not marker_problem.is_empty():
		return marker_problem
	var layer_problem := Layers.problem(shot)
	if not layer_problem.is_empty():
		return layer_problem
	count[0] += shot.tracks.size()
	if depth > 0 and count[0] > COMPOSITION_MAX_TRACKS:
		return "入れ子を含めたトラックは%d本までです。" % COMPOSITION_MAX_TRACKS
	var used := {}
	# GPU粒子の帯が参照する帯の有無を、並び順に関係なく調べるための一覧。
	var by_id := {}
	for track: Variant in shot.tracks:
		if track is Dictionary and track.get("id") is String:
			by_id[track.id] = track
	var groups := {}
	var trail_counts := {}
	var grayscale_seen := false
	var distortion_count := 0
	var glow_count := 0
	for track in shot.tracks:
		if not track is Dictionary or not track.get("id") is String or track.id.is_empty() or used.has(track.id):
			return "トラックのIDが空か重複しています。"
		if not track.get("locked", false) is bool or not track.get("name", "") is String:
			return "演出のレイヤーの鍵と名前を確認してください。"
		if track.has("heading") and not _valid_heading(track.heading):
			return "トラック「%s」の見出しの切り替え（カメラ制御の対象など）を確認してください。" % track.get("id")
		var kind: Variant = track.get("kind")
		var start: Variant = track.get("start")
		var end: Variant = track.get("end")
		if not KINDS.has(kind) or not _num(start) or not _num(end) or start < 0 or end <= start or end > shot.duration:
			return "トラック「%s」の種類、開始・終了時刻を確認してください。" % track.id
		if track.has("attached_effects") and not preload("cutscene_attached_effects.gd").valid(track.attached_effects):
			return "帯のフィルタ効果の設定を確認してください。"
		if kind in FilterObjects.KINDS and not FilterObjects.valid(track):
			return "フィルタの種類と設定を確認してください。"
		var key_start: Variant = track.get("key_start", start)
		var key_duration: Variant = track.get("key_duration", 0.0)
		if not _num(key_start) or float(key_start) > float(start) or not _num(key_duration) or float(key_duration) < 0.0:
			return "トラック「%s」の曲線の読み始めと長さを確認してください。" % track.id
		var horizon := _key_horizon(track)
		if not is_finite(horizon):
			return "トラック「%s」の曲線の長さは有限の数値で指定してください。" % track.id
		var group_id: Variant = track.get("split_group", track.id)
		if not group_id is String or group_id.is_empty():
			return "トラック「%s」の分割グループを確認してください。" % track.id
		var first_in_group := not groups.has(group_id)
		var group: Dictionary = groups.get(group_id, {"kind": kind, "spans": []})
		if group.kind != kind:
			return "分割グループ「%s」に種類の異なるトラックがあります。" % group_id
		group.spans.append([float(start), float(end)])
		groups[group_id] = group
		if not track.get("run_during_wait", false) is bool:
			return "クリック待ちの間の動きはチェックで指定してください。"
		if track.has("source_clock") and kind not in ["audio", COMPOSITION]:
			return "トラック「%s」には素材の読み始めを指定できません。" % track.id
		if track.has("clear_audio_buffer") and (kind != "audio" or not track.clear_audio_buffer is bool or track.get("source", "") != ""):
			return "オーディオバッファの種類とクリア設定を確認してください。"
		if kind == "audio" and not _valid_source_in(track):
			return "トラック「%s」の音を読み始める時刻を確認してください。" % track.id
		if track.has("audio_group") and (kind != "audio" or not AUDIO_GROUPS.has(track.audio_group)):
			return "トラック「%s」の音の区分を確認してください。" % track.id
		if not track.get("source", "") is String:
			return "トラック「%s」の素材名を確認してください。" % track.id
		if not Refs.problem(track).is_empty():
			return Refs.problem(track)
		if track.has("text_style") and (kind != "text" or not preload("cutscene_text_style.gd").valid(track.text_style)):
			return "文字装飾と揃えを確認してください。"
		if track.has("font_family") and (kind != "text" or not track.font_family is String):
			return "書体名を確認してください。"
		if track.has("font"):
			var font: Variant = track.font
			if kind != "text" or not font is String or font.is_empty() or not Gpu.font_path_valid(font):
				return "トラック「%s」の書体にはTTF・OTF・TTCを指定してください。" % track.id
		if kind == GPU_PARTICLE:
			var problem := Gpu.validate(track.get("gpu"))
			if not problem.is_empty():
				return "帯「%s」：%s" % [track.id, problem]
			var source := String(track.get("source", ""))
			if not Gpu.png_path(source) or (track.gpu.get("emitter", {}).get("kind") == "image" and source.is_empty()):
				return "帯「%s」の発生源にPNGを指定してください。" % track.id
			problem = _gpu_link_problem(track, by_id)
			if not problem.is_empty():
				return problem
		if track.has("pan_follow"):
			var follow: Variant = track.pan_follow
			if kind != "background" or not _num(follow) or follow < 0.0 or follow > BACKGROUND_PAN_FOLLOW_MAX:
				return "帯「%s」のカメラ追従は背景に 0〜200%% で指定してください。" % track.id
		if track.has("frame_source"):
			var frame_source: Variant = track.frame_source
			if kind != FRAME_CLIP or track.has("frame_clip") or track.has("video") or track.has("figure") \
					or track.has("model_object") or not frame_source is Dictionary or not (FRAME_SOURCE_NAMES.has(frame_source.get("type")) or Custom.Fields.NAMES.has(frame_source.get("type"))):
				return "描画元の種類を確認してください。"
			if Custom.Fields.NAMES.has(frame_source.type) and not Custom.valid(frame_source):
				return "カスタムオブジェクトの設定を確認してください。"
			if frame_source.type == ScreenEffects.PARTIAL and (not FIGURE_TYPES.has(frame_source.get("mask")) or not frame_source.get("fit") is bool or not frame_source.get("invert") is bool):
				return "部分フィルタのマスク設定を確認してください。"
			if frame_source.type == ScreenEffects.EDGE and not frame_source.get("adjust") is bool:
				return "周辺ボケ光量の縦横比補正を確認してください。"
			if frame_source.type == "frame_buffer" and (not frame_source.get("keep_alpha") is bool or not frame_source.get("clear_buffer") is bool):
				return "フレームバッファの設定を確認してください。"
		if track.has("particle_output"):
			var output: Variant = track.particle_output
			if kind != FRAME_CLIP or track.has("video") or track.has("frame_clip") or track.has("figure") \
					or track.has("model_object") or track.has("frame_source") or not output is Dictionary \
					or not output.get("camera") is bool or not output.get("values") is Dictionary:
				return "パーティクル出力の設定を確認してください。"
		if track.has("model_object"):
			if kind != FRAME_CLIP or track.has("video") or track.has("frame_clip") or track.has("figure"):
				return "モデルファイルと座標系の設定を確認してください。"
			# .obj（AviUtl2 と同じ）と MMD の PMX/PMD、MMD の動き（VMD）と物理。
			var model_problem := MmdPlace.validate_settings(track.model_object)
			if not model_problem.is_empty():
				return model_problem
		if track.has("figure"):
			var figure: Variant = track.figure
			if kind != FRAME_CLIP or track.has("video") or track.has("frame_clip") \
					or not figure is Dictionary or figure.get("type") not in FIGURE_TYPES or not figure.get("rounded") is bool:
				return "図形の種類と角の設定を確認してください。"
		if track.has("video"):
			var video: Variant = track.video
			if kind != FRAME_CLIP or not video is Dictionary or not video.get("file") is String \
					or not _num(video.get("position")) or video.position < 0.0 or not _num(video.get("speed")) \
					or video.speed < 1.0 or video.speed > 400.0 or not video.get("loop") is bool \
					or not video.get("audio") is bool or not video.get("sound","") is String \
					or not _num(video.get("duration",0.0)) or video.get("duration",0.0) < 0.0:
				return "動画ファイルの再生設定を確認してください。"
			if not valid_video_stream(video) or (not String(video.get("stream", "")).is_empty() and track.has("frame_clip")):
				return "動画ファイルの再生設定を確認してください。"
		if track.has("frame_clip"):
			var clip: Variant = track.frame_clip
			var tag: Variant = track.get("frame_tag", "")
			if kind != FRAME_CLIP or not FrameClip.valid(clip) or not tag is String \
					or (not tag.is_empty() and not clip.get("tags", {}).has(tag)):
				return "帯「%s」のコマ送り素材と区間を確認してください。" % track.id
		elif track.has("frame_tag"):
			return "帯「%s」の区間を使うコマ送り素材を選んでください。" % track.id
		if track.has("frame") and (kind != "portrait" or not _valid_portrait_frame(track.frame)):
			return "トラック「%s」の立ち絵の枠を確認してください。" % track.id
		if track.has("troop") and (kind != "portrait" or not Troop.problem(track).is_empty()):
			return "トラック「%s」の部隊の指定を確認してください。%s" % [track.id, Troop.problem(track)]
		if track.has("mask") and (kind not in MASKABLE_KINDS or not _valid_mask(track.mask)):
			return "トラック「%s」のマスクの種類・範囲・PNG素材を確認してください。" % track.id
		if track.has("trail"):
			if kind not in MASKABLE_KINDS or not valid_trail(track.trail):
				return "トラック「%s」の残像の本数・間隔・不透明度を確認してください。" % track.id
			if float(track.trail.opacity) > 0.0:
				trail_counts[group_id] = maxi(int(trail_counts.get(group_id, 0)), int(track.trail.count))
		if track.has("blend"):
			var modes: Dictionary = PARTICLE_BLENDS if kind == PARTICLE else LAYER_BLENDS
			if kind not in STANDARD_DRAW_KINDS or not track.blend is String or not modes.has(track.blend):
				return "トラック「%s」の合成方法を確認してください。" % track.id
		if track.has("space") or track.has("anchor"):
			var space: Variant = track.get("space", "camera")
			if (kind != PARTICLE or not space is String or not PARTICLE_SPACES.has(space)
					or (space == "battle" and not valid_particle_anchor(track.get("anchor")))
					or (space != "battle" and track.has("anchor"))):
				return "トラック「%s」の粒子の座標と戦場の地点を確認してください。" % track.id
		if track.has("bone_emitter") and (kind != PARTICLE or track.get("space", "camera") != "camera"
				or track.has("followup") or not BoneEmitters.valid(track.bone_emitter)):
			return "トラック「%s」の骨への付け方を確認してください。演出カメラ基準で、立ち絵の帯と骨を指定できます。" % track.id
		if kind == CAMERA_SHAKE and not Shake.valid(track.get("shake", {})):
			return "トラック「%s」の揺れの強さ・速さ・減衰を確認してください。" % track.id
		if kind == REGION_GRAYSCALE:
			if grayscale_seen and first_in_group:
				return "一部を白黒にするトラックは、一つの場面に一つだけ使えます。"
			if not track.get("enabled", true) is bool or not _valid_stage_rect(track.get("region")):
				return "トラック「%s」の白黒にする範囲を確認してください。" % track.id
			grayscale_seen = true
		if kind == REGION_DISTORTION:
			distortion_count += int(first_in_group)
			if distortion_count > DISTORTION_MAX_TRACKS:
				return "一部を波で揺らすトラックは、一つの場面に%d本まで使えます。" % DISTORTION_MAX_TRACKS
			if not track.get("enabled", true) is bool or not _valid_stage_rect(track.get("region")):
				return "トラック「%s」の波で揺らす範囲を確認してください。" % track.id
		if kind == REGION_GLOW:
			glow_count += int(first_in_group)
			if glow_count > GLOW_MAX_TRACKS:
				return "発光のトラックは、一つの場面に%d本まで使えます。" % GLOW_MAX_TRACKS
			if not track.get("enabled", true) is bool or not _valid_stage_rect(track.get("region")):
				return "トラック「%s」の発光範囲を確認してください。" % track.id
		if kind == PARTICLE:
			if not _valid_emitter(track.get("emitter")):
				return "トラック「%s」の粒子の設定を確認してください。" % track.id
			if not _valid_particle_variation(track.emitter.get("variation", {})):
				return "トラック「%s」の粒子のばらつきは、−100～100％の下限と上限で指定してください。" % track.id
			if track.emitter.has("emission") and not Emission.valid(track.emitter.emission):
				return "トラック「%s」の粒が出る範囲を確認してください。" % track.id
			if not _valid_particle_lifetime(track.emitter):
				return "トラック「%s」の粒の寿命の曲線か縦横比を確認してください。" % track.id
			if not track.emitter.get("sprite_tint", false) is bool:
				return "トラック「%s」の粒子画像の色の設定を確認してください。" % track.id
			if track.emitter.has("sprite"):
				var sprite: Variant = track.emitter.sprite
				var problem := ParticleSprites.validate(sprite)
				if not problem.is_empty() and (not allow_damaged_particle_images
						or ParticleSprites.repairable_image_problem(sprite).is_empty()):
					return "トラック「%s」の粒子画像　%s" % [track.id, problem]
			if not Bursts.valid(track.emitter):
				return "トラック「%s」の一斉発生のコマ・個数・周期を確認してください。" % track.id
			if not ParticleCollision.valid(track.emitter.get("colliders", [])):
				return "トラック「%s」の粒子の衝突形状・座標・反応を確認してください。" % track.id
		if kind == COMPOSITION:
			var problem := _composition_problem(track, depth, count, allow_damaged_particle_images, list_depth)
			if not problem.is_empty():
				return "トラック「%s」：%s" % [track.id, problem]
		var props: Variant = track.get("properties", {})
		var key_map: Variant = track.get("keys", {})
		if not props is Dictionary or not key_map is Dictionary:
			return "トラック「%s」の項目を確認してください。" % track.id
		if track.has("expression_parameters") and (kind != "portrait" or not _valid_expression_parameters(track.expression_parameters)):
			return "トラック「%s」の表情の項目には、重複しないIDと名前を指定してください。" % track.id
		if kind == Choice.KIND:
			var choice_problem := Choice.problem(track, shot.get("markers", []))
			if not choice_problem.is_empty():
				return choice_problem
		if kind == "text" or kind == "message_window":
			var object_problem := _text_object_problem(track, kind)
			if not object_problem.is_empty():
				return "トラック「%s」：%s" % [track.id, object_problem]
		var schema := _track_channels(track)
		if _video_audio_dormant(track):
			# 音声付きを切った後も音量・左右の値とキーは残す（付け直せば戻る）。
			schema.volume = 1.0
			schema.pan = 0.0
		for prop in props:
			if kind == Choice.KIND:
				break
			if not schema.has(prop) or not _value_matches(prop, props[prop], schema[prop], kind):
				return "トラック「%s」の値を確認してください。" % track.id
		for prop in key_map:
			# PNGへ切り替えた間も、形に戻すときのぼかしキーは保持する。
			var mask_key: bool = track.has("mask") and MASK_CHANNELS.has(prop)
			if (not schema.has(prop) and not mask_key) or not _keys_match(prop, key_map[prop], schema.get(prop, 0.0), horizon, kind, true):
				return "トラック「%s」のキーを確認してください。" % track.id
		if track.has("time_curves"):
			var curve_problem := TimeCurve.problem(track.time_curves, schema)
			if not curve_problem.is_empty():
				return "トラック「%s」：%s" % [track.id, curve_problem]
		used[track.id] = true
	var clip_problem := clipping_problem(shot)
	if not clip_problem.is_empty():
		return clip_problem
	var trails := 0
	for count_in_group: int in trail_counts.values():
		trails += count_in_group
	if trails > TRAIL_MAX_PER_SHOT:
		return "一つの場面の残像の上限は%d本です。" % TRAIL_MAX_PER_SHOT
	for id: String in groups:
		var spans: Array = groups[id].spans
		spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in range(1, spans.size()):
			if float(spans[i - 1][1]) > float(spans[i][0]):
				return "分割グループ「%s」のトラックが同じ時間に重なっています。" % id
	var overlap := Choice.overlap_problem(shot.tracks)
	if not overlap.is_empty():
		return overlap
	return particle_followup_plan(shot).problem


# 目印はそれぞれの演出自身の時間軸に属する。
static func _marker_problem(markers: Variant, duration: float) -> String:
	if not markers is Array:
		return "演出の目印は一覧で指定してください。"
	var stops := {}
	for index: int in markers.size():
		var marker: Variant = markers[index]
		if not marker is Dictionary:
			return "目印 %d の名前と時刻を指定してください。" % (index + 1)
		var name: Variant = marker.get("name")
		if not name is String or name.strip_edges().is_empty():
			return "目印 %d に名前を指定してください。" % (index + 1)
		var time: Variant = marker.get("time")
		if not _num(time) or float(time) < 0.0 or (float(time) > duration and marker.get("kind") != "memo"):
			return "目印「%s」の時刻は演出の開始から終了までの範囲で指定してください。" % name
		match marker.get("kind", "label"):
			"label", "memo":
				pass
			"stop":
				var wait: Variant = marker.get("preview_wait", 1.0)
				if not _num(wait) or float(wait) < 0.0 or float(wait) > 60.0:
					return "目印「%s」の下見の待ち時間は0〜60秒で指定してください。" % name
				if not marker.get("auto", false) is bool:
					return "目印「%s」の「自動で進む」は true か false で指定してください。" % name
				var auto_wait: Variant = marker.get("auto_wait", 3.0)
				if not _num(auto_wait) or float(auto_wait) < 0.0 or float(auto_wait) > 60.0:
					return "目印「%s」の自動で進むまでの秒数は0〜60秒で指定してください。" % name
				if stops.has(float(time)):
					return "同じ時刻にクリック待ちは1つだけ置けます。"
				stops[float(time)] = true
			_:
				return "目印「%s」の種類は ラベル か クリック待ち を指定してください。" % name
	return ""


# 編集欄には、帯の既存の項目に現在のマスクで使える基準値を足す。
static func channels_for(track: Dictionary) -> Dictionary:
	# 部分フィルタは標準描画を持たない。画面にはマスク側の数値だけを出す。
	if track.get("frame_source", {}).get("type") == ScreenEffects.PARTIAL:
		return ScreenEffects.defaults(ScreenEffects.PARTIAL)
	var kind: Variant = track.get("kind")
	var channels := _track_channels(track)
	if track.has("bone_emitter"):
		# 解除したときに戻せるよう、座標のキー自体は作品に残す。
		channels.erase("x")
		channels.erase("y")
	var mask: Variant = track.get("mask")
	if kind in MASKABLE_KINDS and mask is Dictionary:
		var shape: Variant = mask.get("kind", MASK_DEFAULTS.kind)
		for channel: String in MASK_CHANNELS:
			if shape == "png_alpha" and channel == "mask_feather":
				continue
			var field := channel.trim_prefix("mask_")
			channels[channel] = mask.get(field, MASK_DEFAULTS[field])
	for fixed: String in no_key_channels(kind):
		channels.erase(fixed)
	return channels


# キーを打てない項目（テキストの本文・文字送りなど）の一覧。
static func no_key_channels(kind: Variant) -> Array:
	if kind == "text":
		return TEXT_NO_KEY
	if kind == "message_window":
		return WINDOW_NO_KEY
	if kind in [GROUP_CONTROL, AUDIO_GROUP_CONTROL]:
		return GROUP_NO_KEY
	if kind == TIME_CONTROL_OBJECT:
		return ObjectControl.TIME_NO_KEY
	if kind == IMAGE_COMPOSITE:
		return ObjectControl.COMPOSITE_NO_KEY
	if kind == CAMERA_CONTROL:
		return CameraControl.NO_KEY
	return []


# 右の欄に並べる全項目：キーを打てる項目に、キーなしの項目も足す。
static func settings_for(track: Dictionary) -> Dictionary:
	var channels := channels_for(track)
	var all := _track_channels(track)
	for fixed: String in no_key_channels(track.get("kind")):
		channels[fixed] = all[fixed]
	if track.get("kind") == CAMERA_CONTROL:
		# カメラ制御は AviUtl2 の並び（目標レイヤーが目標Zの次）のまま見せる。
		var ordered := {}
		for prop: String in all:
			if channels.has(prop):
				ordered[prop] = channels[prop]
		return ordered
	return channels


# 読み込んだ画像のクリッピング（clip_base）は「上のオブジェクトでクリッピング」が既定で入る。
static func heading_defaults(track: Dictionary) -> Dictionary:
	return HEADING_CLIPPED_DEFAULTS if track.has("clip_base") else HEADING_DEFAULTS


# 保存した見出しの切り替えを既定に重ねて返す。描画と編集画面の両方がこれを読む。
static func heading_flags(track: Dictionary) -> Dictionary:
	var flags := heading_defaults(track).duplicate()
	var saved: Variant = track.get("heading")
	if saved is Dictionary:
		for key: String in flags:
			if saved.get(key) is bool:
				flags[key] = saved[key]
		# 画像合成の対象は、既定（対象にする）から変えたときだけ持つ。
		if saved.get(ObjectControl.COMPOSITE_TARGET_FLAG) is bool:
			flags[ObjectControl.COMPOSITE_TARGET_FLAG] = saved[ObjectControl.COMPOSITE_TARGET_FLAG]
	return flags


static func _valid_heading(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if (not HEADING_DEFAULTS.has(key) and key != ObjectControl.COMPOSITE_TARGET_FLAG) or not value[key] is bool:
			return false
	return true


# 宣言した表情だけをタイムライン・下見・実行の共通の項目に足す。
static func _track_channels(track: Dictionary) -> Dictionary:
	if track.get("kind") in FilterObjects.KINDS:
		return FilterObjects.defaults(track.get("filter_name", ""))
	var channels: Dictionary = CHANNELS.get(track.get("kind"), {}).duplicate()
	# 標準描画の項目は、映像を描く種類すべてに同じものを足す（既にある項目の既定値は種類ごとのまま）。
	if track.get("kind") in STANDARD_DRAW_KINDS:
		for prop: String in STANDARD_DRAW_DEFAULTS:
			if not channels.has(prop):
				channels[prop] = STANDARD_DRAW_DEFAULTS[prop]
	if track.get("kind") == "portrait":
		for parameter: Dictionary in track.get("expression_parameters", []):
			channels[expression_motion_channel(parameter.id)] = ""
			channels[expression_progress_channel(parameter.id)] = 0.0
	if track.has("figure") or track.has("model_object") or track.has("frame_source") or track.has("particle_output"):
		channels.erase("figure_outline_size")
		channels.erase("figure_outline_color")
	var source: String = track.get("frame_source", {}).get("type", "")
	if ScreenEffects.PROPS.has(source):
		channels.merge(ScreenEffects.defaults(source))
	elif Custom.Fields.NAMES.has(source):
		channels.merge(Custom.defaults(source))
	if track.has("figure"):
		for field: String in FIGURE_FIELDS:
			channels[field] = FIGURE_FIELDS[field][4]
		channels.color = "#ffffffff"
	if track.has("particle_output"):
		# パーティクル出力の図形の大きさは設定欄（particle_output）が持つ。色だけは物の項目。
		channels.color = "#ffffffff"
	if video_has_audio(track):
		# 音声付きの動画ファイルは、AviUtl2 の標準再生と同じく音量（倍率）と左右も持つ。
		channels.volume = 1.0
		channels.pan = 0.0
	return channels


# 音声付きで鳴らす動画ファイルか（標準再生の音量・左右と、音声フィルタ効果が掛かる）。
static func video_has_audio(track: Dictionary) -> bool:
	var video: Variant = track.get("video")
	return track.get("kind") == FRAME_CLIP and video is Dictionary and video.get("audio") == true \
		and not String(video.get("sound", "")).is_empty()


# 音の無い動画帯か。音量・左右は作品に残っていても使わない。
static func _video_audio_dormant(track: Dictionary) -> bool:
	return track.get("kind") == FRAME_CLIP and track.get("video") is Dictionary and not video_has_audio(track)


# 表示名を変えても、動きのキーは同じIDで残る。
static func expression_motion_channel(id: String) -> String:
	return "face_%s_motion" % id


static func expression_progress_channel(id: String) -> String:
	return "face_%s_progress" % id


static func is_expression_motion_channel(prop: String) -> bool:
	return prop in EXPRESSION_MOTION_CHANNELS or (prop.begins_with("face_") and prop.ends_with("_motion"))


static func is_expression_progress_channel(prop: String) -> bool:
	return prop in EXPRESSION_PROGRESS_CHANNELS or (prop.begins_with("face_") and prop.ends_with("_progress"))


# 指定の動き・位置チャンネルを持つ軸を返す。固定の項目や未宣言の軸は空。
static func expression_parameter(track: Dictionary, prop: String) -> Dictionary:
	for parameter: Dictionary in track.get("expression_parameters", []):
		if prop == expression_motion_channel(parameter.id) or prop == expression_progress_channel(parameter.id):
			return parameter
	return {}


# IDは英小文字から始まり、英小文字・数字・下線の32文字まで。
static func _valid_expression_parameter_id(id: Variant) -> bool:
	if not id is String or id.is_empty() or id.length() > 32:
		return false
	for index: int in id.length():
		var code: int = id.unicode_at(index)
		if not (code >= 97 and code <= 122) and not (index > 0 and (code == 95 or (code >= 48 and code <= 57))):
			return false
	return true


# 名前は表に一意に表示する。宣言の並びは描画で重ねる順番。
static func _valid_expression_parameters(parameters: Variant) -> bool:
	if not parameters is Array or parameters.size() > EXPRESSION_PARAMETERS_MAX:
		return false
	var ids := {}
	var names := {}
	for parameter: Variant in parameters:
		if not parameter is Dictionary or not _valid_expression_parameter_id(parameter.get("id")):
			return false
		var name: Variant = parameter.get("name")
		if not name is String or name.is_empty() or name != name.strip_edges() or name.length() > EXPRESSION_PARAMETER_NAME_MAX:
			return false
		var normalized_name: String = name.to_lower()
		if ids.has(parameter.id) or names.has(normalized_name):
			return false
		ids[parameter.id] = true
		names[normalized_name] = true
	return true


# 有限の舞台座標を使う。PNGを選んだ場合は、透過を読む画像が必要。
static func _valid_mask(mask: Variant) -> bool:
	if not mask is Dictionary or not mask.get("enabled", true) is bool or not mask.get("invert", false) is bool:
		return false
	var kind: Variant = mask.get("kind", MASK_DEFAULTS.kind)
	var source: Variant = mask.get("source", "")
	if not kind is String or not kind in MASK_KINDS or not source is String:
		return false
	if kind == "png_alpha" and source.get_extension().to_lower() != "png":
		return false
	for channel: String in MASK_CHANNELS:
		var field := channel.trim_prefix("mask_")
		if not _valid_mask_number(channel, mask.get(field, MASK_DEFAULTS[field])):
			return false
	return true


# マスクの基準値とキーは同じ数値範囲を使う。
static func _valid_mask_number(channel: String, value: Variant) -> bool:
	var bounds: Vector2 = MASK_CHANNELS[channel]
	return _num(value) and value >= bounds.x and value <= bounds.y


static func _valid_source_in(track: Dictionary) -> bool:
	var source_in: Variant = track.get("source_in", 0.0)
	if not _num(source_in) or float(source_in) < 0.0:
		return false
	if not track.has("source_clock"):
		return true
	var clock: Variant = track.source_clock
	if not clock is Array or clock.size() != 2 or not _num(clock[0]) or not _num(clock[1]):
		return false
	var origin := float(clock[0])
	# 周回位置を保つために場面の前へ移した素材時計は、周回を解除しても使える。
	var embedded: bool = track.kind == COMPOSITION
	return (origin >= 0.0 or embedded) and origin <= float(track.start) and float(clock[1]) >= 0.0 \
		and is_finite((float(track.end) - origin) + float(clock[1]))


# 元と同じ順番で引き算と足し算を行い、分割後も小数時刻の境界が動かないようにする。
static func _media_time(track: Dictionary, at: float) -> float:
	if track.has("source_clock"):
		var clock: Array = track.source_clock
		return (at - float(clock[0])) + float(clock[1])
	return (at - float(track.start)) + float(track.get("source_in", 0.0))


# 参照の実在は作品側で確かめる。ここでは指定の形と埋め込んだ子を検査する。
static func _composition_problem(track: Dictionary, depth: int, count: Array[int],
		allow_damaged_particle_images: bool, list_depth := 0) -> String:
	if not _valid_source_in(track):
		return "入れ子の素材を読み始める時刻を確認してください。"
	if not track.get("loop", false) is bool:
		return "入れ子の繰り返しはチェックで指定してください。"
	if track.has("loop_end") and (not _num(track.loop_end) or float(track.loop_end) <= 0.0):
		return "入れ子の繰り返しの終点を確認してください。"
	if track.has("cast"):
		if not track.has("shot_ref"):
			return "出演者の差し替えは、演出を参照する帯にだけ付けられます。"
		var cast: Variant = track.cast
		if not cast is Dictionary or not cast.get("from") is String or not cast.get("source") is String:
			return "出演者の差し替えは、差し替える立ち絵と代わりの素材を指定してください。"
	if track.has("shot") == track.has("shot_ref"):
		return "入れ子は参照する演出か、埋め込んだ演出の片方を指定してください。"
	if track.has("shot"):
		var problem := _validate(track.shot, depth + 1, count, allow_damaged_particle_images, list_depth)
		if problem.is_empty() and track.get("loop", false):
			var length := float(track.shot.duration)
			if not _valid_composition_loop(track, length):
				return "入れ子の繰り返し範囲は元の演出の中に指定してください。"
		return problem
	var reference: Variant = track.shot_ref
	if not reference is Dictionary or reference.size() != 2:
		return "参照するイベントと演出のIDを指定してください。"
	var event_id: Variant = reference.get("event")
	var node_id: Variant = reference.get("node")
	if not event_id is String or event_id.strip_edges().is_empty() or not node_id is String or node_id.strip_edges().is_empty():
		return "参照するイベントと演出のIDを指定してください。"
	return ""


# 演出画面の座標で指定し、幅と高さは正の値に限る。
static func _valid_portrait_frame(value: Variant) -> bool:
	return value is Dictionary and PORTRAIT_FRAME_MODES.has(value.get("mode")) and _valid_stage_rect(value)


# 画面からはみ出した部分は描画時に切り、入力は見えている左上と正の寸法に限る。
static func _valid_stage_rect(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: String in STAGE_RECT_LIMITS:
		var bounds: Vector2 = STAGE_RECT_LIMITS[key]
		var number: Variant = value.get(key)
		if not _num(number) or number < bounds.x or number > bounds.y:
			return false
	return true


static func _num(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


# 地図に依存しない地点の書式。実在するかどうかは、取り込んだ地図で調べる。
static func valid_particle_anchor(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 1:
		return false
	if value.has("point"):
		var name: Variant = value.point
		return name is String and not name.is_empty() and name == name.strip_edges()
	var cell: Variant = value.get("cell")
	if not cell is Array or cell.size() != 2:
		return false
	for n: Variant in cell:
		if not _num(n) or n < 0 or n > 65535 or n != floorf(n):
			return false
	return true


# 発生数と散り方は整数、時間や速度は入力範囲の有限値だけにする。
static func _valid_emitter(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for item: String in EMITTER_FIELDS:
		var limits: Array = EMITTER_FIELDS[item]
		if item in ["wind_angle", "wind_strength", "drag"] and not value.has(item):
			continue
		var number: Variant = value.get(item)
		if not _num(number) or number < limits[1] or number > limits[2]:
			return false
		if item in ["rate", "seed"] and number != floorf(number):
			return false
	return true


# 増減率の対は、有限で下限と上限の順が正しい場合だけ保存する。
static func _valid_particle_variation(ranges: Variant) -> bool:
	if not ranges is Dictionary:
		return false
	for key: Variant in ranges:
		var pair: Variant = ranges[key]
		if not PARTICLE_VARIATION_FIELDS.has(key) or not pair is Array or pair.size() != 2:
			return false
		if (not _num(pair[0]) or not _num(pair[1]) or pair[0] < -PARTICLE_VARIATION_LIMIT
				or pair[1] > PARTICLE_VARIATION_LIMIT or pair[0] > pair[1]):
			return false
	return true


# 寿命に対する割合と、項目ごとの値域を舞台の時刻とは独立して検査する。
static func _valid_particle_lifetime(emitter: Dictionary) -> bool:
	var aspect: Variant = emitter.get("aspect", 1.0)
	var curves: Variant = emitter.get("lifetime_curves", {})
	if not _num(aspect) or aspect < PARTICLE_ASPECT_MIN or aspect > 1.0 or not curves is Dictionary:
		return false
	for prop: Variant in curves:
		if not PARTICLE_LIFETIME_CHANNELS.has(prop):
			return false
		var keys: Variant = curves[prop]
		var spec: Array = PARTICLE_LIFETIME_CHANNELS[prop]
		var value_kind := "color" if prop == "color" else "lifetime_number"
		if not keys is Array or keys.size() > PARTICLE_LIFETIME_MAX_KEYS \
				or not _keys_match(value_kind, keys, spec[3], 1.0, PARTICLE):
			return false
		if prop != "color":
			for key: Array in keys:
				if float(key[1]) < float(spec[1]) or float(key[1]) > float(spec[2]):
					return false
	return true


# 従来の表情の上に、視線・まばたき・口の順でキーを重ねる。
static func expression_axes(pose: Dictionary, clips: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(1, EXPRESSION_MOTION_CHANNELS.size()):
		var clip: String = pose.get(EXPRESSION_MOTION_CHANNELS[i], "")
		if not clip.is_empty():
			result.append({"clip": clip, "progress": pose.get(EXPRESSION_PROGRESS_CHANNELS[i], 0.0)})
	for parameter: Dictionary in pose.get("expression_parameters", []):
		var clip: String = pose.get(expression_motion_channel(parameter.id), "")
		if not clip.is_empty():
			result.append({"clip": clip, "progress": pose.get(expression_progress_channel(parameter.id), 0.0)})
	# 台詞に合わせた話し手の動き（#1173）は、動きの長さの間だけ一番上に重ねる。
	var line: Dictionary = pose.get("line_motion", {})
	var length := float(clips.get(line.get("clip", ""), {}).get("duration", 0.0))
	if length > 0.0 and float(line.seconds) <= length + 0.000001:
		result.append({"clip": line.clip, "progress": float(line.seconds) / length * 100.0})
	return result


static func is_color_channel(prop: String) -> bool:
	return prop in ["color", "outline_color", "figure_outline_color", "name_plate_color", "border_color"]


static func is_discrete_channel(prop: String, value: Variant) -> bool:
	return (value is String and not is_color_channel(prop)) or prop == "reveal_speed"


static func _value_matches(prop: String, value: Variant, example: Variant, kind: String) -> bool:
	if FilterObjects.Fields.NUMBERS.has(prop):
		var spec: Array = FilterObjects.Fields.NUMBERS[prop]
		return _num(value) and value >= spec[1] and value <= spec[2] and (spec[3] != 1.0 or value == roundf(value))
	if ScreenEffects.FIELDS.has(prop) or Custom.Fields.NUMBERS.has(prop):
		var field: Array = ScreenEffects.FIELDS.get(prop, Custom.Fields.NUMBERS.get(prop))
		return _num(value) and value >= field[1] and value <= field[2] and (field[3] != 1.0 or value == roundf(value))
	# 標準描画で足した項目は共通の範囲で調べる（合成の参照の位置・拡大率などは下の従来の範囲）。
	if kind in STANDARD_DRAW_KINDS and STANDARD_DRAW_LIMITS.has(prop) and not CHANNELS.get(kind, {}).has(prop):
		var bounds: Vector2 = STANDARD_DRAW_LIMITS[prop]
		return _num(value) and float(value) >= bounds.x and float(value) <= bounds.y
	if MASK_CHANNELS.has(prop):
		return _valid_mask_number(prop, value)
	if is_expression_progress_channel(prop):
		return _num(value) and value >= 0.0 and value <= 100.0
	if FIGURE_FIELDS.has(prop):
		var field: Array = FIGURE_FIELDS[prop]
		return _num(value) and value >= field[1] and value <= field[2]
	if prop == "figure_outline_size":
		return _num(value) and value >= 0.0 and value <= FIGURE_OUTLINE_MAX
	if prop == "figure_outline_color":
		return value is String and Color.html_is_valid(value)
	if kind == COMPOSITION:
		if prop == "opacity":
			return _num(value) and value >= 0.0 and value <= 1.0
		var limits: Array = COMPOSITION_FIELDS[prop]
		return _num(value) and value >= limits[1] and value <= limits[2]
	if kind == GROUP_CONTROL and GROUP_FIELDS.has(prop):
		var spec: Array = GROUP_FIELDS[prop]
		var whole: bool = prop != "layers" or float(value) == roundf(float(value))
		return _num(value) and whole and float(value) >= spec[1] and float(value) <= spec[2]
	var control: Variant = ObjectControl.value_ok(kind, prop, value)
	if control != null:
		return control
	if kind == CAMERA_CONTROL and CameraControl.FIELDS.has(prop):
		var spec: Array = CameraControl.FIELDS[prop]
		var whole: bool = prop not in CameraControl.WHOLE or float(value) == roundf(float(value))
		return _num(value) and whole and float(value) >= spec[1] and float(value) <= spec[2]
	if kind in [REGION_DISTORTION, REGION_GLOW]:
		var fields: Dictionary = DISTORTION_FIELDS if kind == REGION_DISTORTION else GLOW_FIELDS
		var limits: Array = fields[prop]
		return _num(value) and value >= limits[1] and value <= limits[2]
	if kind == "text" and TEXT_FIELDS.has(prop):
		var limits: Array = TEXT_FIELDS[prop]
		return _num(value) and float(value) >= limits[1] and float(value) <= limits[2]
	if kind == "message_window" and WINDOW_FIELDS.has(prop):
		var limits: Array = WINDOW_FIELDS[prop]
		return _num(value) and float(value) >= limits[1] and float(value) <= limits[2]
	if kind == "text" and prop == "align":
		return value is String and TEXT_ALIGNS.has(value)
	if kind in ["text", "message_window", "choice"] and prop == "opacity":
		return _num(value) and value >= 0.0 and value <= 1.0
	if kind == "audio" and prop == "pan":
		return _num(value) and absf(float(value)) <= AUDIO_PAN_LIMIT
	if prop == "size":
		return _num(value) and value >= PARTICLE_SIZE.x and value <= PARTICLE_SIZE.y
	if is_color_channel(prop):
		return value is String and Color.html_is_valid(value)
	if prop in ["strength", "silhouette"]:
		return _num(value) and value >= 0 and value <= 100
	if example is String:
		return value is String
	return _num(value)


static func _keys_match(prop: String, keys: Variant, example: Variant, duration: float, kind: String, motion := false) -> bool:
	if not keys is Array:
		return false
	var previous := -1.0
	for index in keys.size():
		var key: Variant = keys[index]
		if not key is Array or key.size() < 2 or key.size() > 4 or not _num(key[0]) or not _value_matches(prop, key[1], example, kind):
			return false
		var time := float(key[0])
		if time <= previous or time < 0.0 or time > duration:
			return false
		previous = time
		var ease: Variant = key[2] if key.size() >= 3 else "linear"
		if ease not in EASINGS:
			if not motion or ease not in Motion.METHODS or is_discrete_channel(prop, example):
				return false
			if index == keys.size() - 1 and ease not in Motion.ENDLESS:
				return false
			if ease in Motion.ENDLESS and not _num(key[1]):
				return false
			if not Motion.valid_settings(ease, key[3] if key.size() == 4 else null).is_empty():
				return false
		if prop == "reveal_speed" and key.size() >= 3 and ease != "step":
			return false
		if ease == "curve":
			if key.size() != 4 or not key[3] is Array or key[3].size() != 4:
				return false
			for handle in key[3]:
				if not _num(handle) or handle < 0.0 or handle > 1.0:
					return false
	return true


# カメラ帯の補間を、再生と全体下見の経路計算で揃える。
static func camera_at(track: Dictionary, at: float) -> Dictionary:
	var pose: Dictionary = CHANNELS.camera.duplicate()
	pose.merge(track.get("properties", {}), true)
	var key_time := at - key_origin(track)
	for channel: String in track.get("keys", {}):
		var keys: Array = track.keys[channel]
		if not keys.is_empty():
			pose[channel] = Motion.sample(keys, key_time, track.get("split_group", track.id), track.keys, channel, track)
	return pose


# 同じ動きの立ち絵を分割した右片は、台詞が指す元の帯と同じ顔を保つ。
static func _dialogue_pose_expression(shot: Dictionary, track: Dictionary, faces: Dictionary) -> Variant:
	var id: String = track.id
	if faces.has(id):
		return faces[id]
	var origin_id := String(track.get("split_group", ""))
	var source := String(track.get("source", ""))
	if origin_id.is_empty() or not faces.has(origin_id) or source.get_extension().to_lower() != "json":
		return null
	for origin: Dictionary in shot.get("tracks", []):
		if origin.id == origin_id and origin.kind == "portrait" and origin.get("split_group", "") == origin_id \
				and origin.get("source", "") == source:
			return faces[origin_id]
	return null


static func sample(shot: Dictionary, time: float, include_trails := true, origins: BoneEmitters.Origins = null, clock := {}) -> Dictionary:
	var duration := float(shot.get("duration", 0))
	var at := clampf(time, 0.0, duration)
	# フィルタオブジェクトは、それより上の段で描いた絵全体（AviUtl2 の「現在の描画バッファ」）に掛ける。
	# シーンチェンジも同じく、上の段の絵を前の場面から後の場面へ替える。
	# 一番下の段のものから、上の段をまとめた子画面にして先に描き、その子画面に効果を掛ける。
	var split := _filter_object_split(shot, at, duration, clock)
	if not split.is_empty():
		var outer := sample(split.outer, time, include_trails, origins, clock)
		var front := 0
		for composition: Dictionary in split.compositions:
			outer.order.insert(front, {"kind": COMPOSITION, "slot": outer.compositions.size(), "id": composition.id})
			outer.compositions.append(composition)
			front += 1
		return outer
	var result := {"backgrounds": [], "portraits": [], "texts": [], "message_windows": [], "choices": [], "audio": [], "effects": [],
		"grayscale_regions": [], "distortion_regions": [], "glow_regions": [], "particles": [], "gpu_particles": [], "compositions": [],
		"camera": CHANNELS.camera.duplicate(), "order": [], "order_is_free": shot.get("layer_order") == "free"}
	# 点滅などコマで数える効果は、シーンのフレームレートで数える（描く側の cutscene_object_alpha_effects.gd が読む）。
	if SceneValues.rate(shot) != SceneValues.RATE_DEFAULT:
		result.scene_fps = SceneValues.rate(shot)
	var camera_shake := Vector2.ZERO
	var has_followup := false
	var timeline := Clock.BirthTimeline.new(clock) if not clock.is_empty() else null
	var expressions := {}
	var wait_onsets := _message_onsets(clock, at)
	# 時間制御(オブジェクト)は下の段の物の時刻を変える。段の番号順に集めておく。
	var timing := ObjectControl.time_controls(shot)
	# グループ制御は下の段にだけ効く。先に今の時刻で効いているものを集める。
	var groups := _active_groups(shot, at, duration, clock, timing)
	# 画像合成(オブジェクト)：範囲の対象の物は、まとめた絵の中で描く（ここでは描かない）。
	var composites := _active_composites(shot, at, duration, timing)
	var composited := {}
	for entry: Dictionary in composites:
		composited.merge(entry.members)
	# カメラ制御も同じく、今の時刻で効いているものを先に集める。対象の奥行きは描く順の並べ替えに使う。
	# 時間制御の範囲にあるカメラ制御は変えた時刻で読む。画像合成の範囲の中のカメラ制御は、まとめた絵の中だけで効く。
	var cameras := _active_cameras(shot, at, duration, clock, timing, _composite_spans(composites))
	var camera_depths := {}
	# レイヤーに置いたフィルタ効果は、上の段で今出ている直前のメディアオブジェクトに掛ける（AviUtl2 の説明書どおり）。
	var bands := _band_effects(shot, at, duration, clock, timing)
	var audio_bands := _band_effects(shot, at, duration, clock, timing, true)
	var line_motions := {}
	# テキストの物は、出ている間だけ立ち絵の表情を替える（後の物が勝つ）。
	for track: Dictionary in shot.get("tracks", []):
		if track.kind == "text":
			var start := float(track.start)
			var end := float(track.end)
			var position := at if at >= start else float(wait_onsets.get(track.id, at))
			if position >= start and (position < end or (position == end and end >= duration)):
				expressions.merge(track.get("expressions", {}), true)
				LineMotion.collect(line_motions, track, at, clock)
	for track: Dictionary in shot.get("tracks", []):
		var start := float(track.start)
		var end := float(track.end)
		var kind: String = track.kind
		# バッファは音声ファイルとして再生しない。合成は後続。
		if track.has("clear_audio_buffer"):
			continue
		# 第1段階ではフィルタ帯の編集UIだけを扱う。
		if kind in FilterObjects.KINDS:
			continue
		if kind in [GROUP_CONTROL, AUDIO_GROUP_CONTROL, CAMERA_CONTROL, TIME_CONTROL_OBJECT, IMAGE_COMPOSITE] or composited.has(track.id):
			continue
		var position := at if at >= start else float(wait_onsets.get(track.id, at))
		var script_time := position  # 時間制御を掛ける前の台本の時刻
		var timed := not timing.is_empty() and _time_controlled(track)
		if timed:
			position = ObjectControl.map_time(timing, Layers.of(shot, track), at, duration)
		if position < start or position > end or (position == end and (end < duration or kind == COMPOSITION)):
			continue
		# 台詞は親の進行時計に合わせ、停止中に先の文字へ進まないようにする。
		var travel := position
		if not (kind == "text" and clock.has("scene") and track.get("run_during_wait", false) and Message.is_dialogue(track)):
			travel = Motion.key_time(track, position, clock)
		if kind == "camera":
			result.camera = camera_at(track, travel)
			continue
		var key_time := travel - key_origin(track)
		if kind == CAMERA_SHAKE:
			camera_shake += Shake.offset(track.get("shake", {}), key_time, _key_horizon(track),
				track.get("split_group", track.id))
			continue
		if kind in [REGION_GRAYSCALE, REGION_DISTORTION, REGION_GLOW] and not track.get("enabled", true):
			continue
		var pose := _track_pose(track, key_time)
		if kind == FRAME_CLIP and str(track.get("frame_source", {}).get("type", "")) == ScreenEffects.SCAN:
			# 走査線の X・Y は AviUtl2 と同じく画面の中央が 0（置いたときの値も 0）。舞台の座標（左上が 0）に直す。
			pose.x = STAGE_SIZE.x * 0.5 + float(pose.get("x", 0.0))
			pose.y = STAGE_SIZE.y * 0.5 + float(pose.get("y", 0.0))
		if CustomDraw.is_counter(track):
			# カウンター（カスタムオブジェクト）は、その時刻の数を文字にした文字の物として描く。
			track = CustomDraw.counter_track(track, pose, key_time)
			kind = "text"
			pose = _track_pose(track, key_time)
		var source: Variant = track.get("frame_source")
		if kind == FRAME_CLIP and source is Dictionary and source.get("type") == "frame_buffer":
			# 合成・制御中は従来と同じ順序にし、非表示の取込帯を深度やマスクの対象に加えない。
			if groups.is_empty() and cameras.is_empty() and timing.is_empty() and composites.is_empty():
				var captures: Array = result.get_or_add("frame_buffers", [])
				result.order.append({"kind":FRAME_BUFFER_DRAW, "slot":captures.size(), "id":track.id})
				captures.append({"id":track.id, "pose":pose, "source":source, "track":track})
			continue
		Refs.apply(shot, track, pose, position, clock)
		if kind == "audio":
			_audio_values(shot, track, pose, key_time, audio_bands)
		# グループ制御（入れ子は外側まで）の行列と、付けたフィルタ効果。効果は物の効果・レイヤーのフィルタ効果の後に掛ける。
		var group := {} if groups.is_empty() else group_effect(shot, track, groups)
		var own_bands: Array = bands.get(track.id, [])
		if group.has("effects"):
			own_bands = own_bands + group.effects
		if kind in STANDARD_DRAW_KINDS:
			# 物に付けた動きの効果（振動・〜して登場など）は、物の値を変えてから標準描画に渡す。
			# 文字毎に個別オブジェクトのテキストは、1文字ずつに掛ける効果を物全体には掛けない（_sample_text で文字ごとに掛ける）。
			Moves.apply(kind, track, pose, key_time, _key_horizon(track), own_bands, shot,
				{"skip": true} if individual_text(track) else {})
		if kind == "portrait":
			var face: Variant = _dialogue_pose_expression(shot, track, expressions)
			if face != null:
				pose.expression = face
			# 話し手の動きも、表情と同じ照合で同じ人物に効かせる。
			var motion: Variant = _dialogue_pose_expression(shot, track, line_motions)
			if motion != null:
				pose.line_motion = motion.value
		# 標準描画で足りない変形（中心・X/Y軸回転・縦横比・Z など）は、元の位置と変形を残したまま行列で重ねる。
		# カメラ制御の対象では、Z は 2D の拡大ではなくカメラから見た奥行きに使う。
		var lens := {} if cameras.is_empty() else camera_effect(shot, track, cameras)
		var depth_z := float(pose.get("z", 0.0))
		var extra := standard_extra(kind, pose if lens.is_empty() else CameraControl.flat(pose))
		if lens.is_empty():
			group = layer_shift(shot, track, group)
		if not group.is_empty():
			_apply_group(kind, pose, group)
		var outer: Transform2D = group.get("transform", Transform2D.IDENTITY)
		var full: Transform2D = group.get("full", outer)
		if (extra != Transform2D.IDENTITY or full != outer) and kind not in GROUP_MATRIX_KINDS:
			pose.draw_transform = group_draw_transform(outer, full, extra)
		var matrix := full * extra
		# MMD のモデルは本物の 3D で描くので、カメラを掛ける前の値を取っておく（グループ制御は値で重ねた後）。
		var model_pose := pose.duplicate() if kind == FRAME_CLIP and MmdPlace.handles(track) else {}
		if not lens.is_empty():
			# カメラはグループ制御と標準描画の外側（最後）に掛ける。
			var unlit: Transform2D = pose.get("draw_transform", Transform2D.IDENTITY)
			var seen := CameraControl.apply(kind, pose, lens.state, matrix, depth_z, CameraControl.options_of(track))
			# カメラ制御の光源：対象の物のフィルタの並びの最後に、光を当てる段を足す。
			CameraLights.attach(kind, track, pose, lens.state, unlit, str(lens.get("id", "")))
			matrix = seen.matrix
			camera_depths[track.id] = [lens.id, float(seen.depth)]
		if kind == COMPOSITION:
			var previous_frames: int = result.compositions.size()
			var branch: Dictionary = clock.get("scene", {}).get("branches", {}).get(track.id, {})
			_sample_composition(track, position, key_time, pose, result.compositions, branch)
			if result.compositions.size() > previous_frames:
				result.order.append({"kind": kind, "slot": previous_frames, "id": track.id})
				# シーンの子の音にも、この段のレイヤー設定の音量・左右を掛ける（鳴らすときに canvas が使う）。
				var heard := layer_audio(shot, track, {"volume": 1.0, "pan": 0.0})
				if heard.volume != 1.0 or heard.pan != 0.0:
					result.compositions.back().layer_audio = heard
			if include_trails and result.compositions.size() > previous_frames and track.has("trail"):
				_attach_trails(shot, track, position if timed else at, result.compositions.back())
		elif kind == FRAME_CLIP and source is Dictionary and source.get("type") == PREVIOUS_OBJECT:
			_add_previous_object(shot, track, at, duration, pose, result)
		else:
			var frame := {"id": track.id, "source": track.get("source", ""),
				"offset": key_time, "pose": pose, "track": track}
			if kind in GROUP_MATRIX_KINDS and (not group.is_empty() or extra != Transform2D.IDENTITY or not lens.is_empty()):
				frame.group_transform = matrix
			if kind == FRAME_CLIP and track.has("particle_output") and track.particle_output is Dictionary:
				# パーティクル出力：図形の絵を、配置の段（cutscene_particle_output_draw.gd）が粒の数だけ並べて描く。
				var output: Dictionary = track.particle_output
				var scene_fps := Moves.scene_fps(shot)
				frame["figure"] = ParticleOutputDraw.figure_of(output)
				frame["blend"] = ParticleOutputDraw.blend_of(output, LAYER_BLENDS, track.get("blend", "normal"))
				pose.merge(ParticleOutputDraw.figure_pose(output), true)
				var emitted: Array = [ParticleOutputDraw.placement(output, key_time, _key_horizon(track), scene_fps,
					hash(str(track.get("split_group", track.id))), roundi(key_origin(track) * scene_fps))]
				var rest: Variant = pose.get("object_effects", track.get("attached_effects", []))
				if rest is Array:
					emitted.append_array(rest)
				pose.object_effects = emitted
			elif kind == FRAME_CLIP and track.has("figure"):
				frame["figure"] = track.figure.duplicate()
				frame["blend"] = track.get("blend", "normal")
			elif kind == FRAME_CLIP and source is Dictionary and source.get("type") == ScreenEffects.SCAN:
				# 走査線：画面の大きさの絵に横線を並べ、物として置く（色は物の色、濃さは線の透明度）。
				frame["figure"] = {"type": "四角形", "rounded": false, "stripes": {"density": float(pose.get("scan_density", 40.0)) / 100.0,
					"width": float(pose.get("scan_width", 2.0)), "gap": float(pose.get("scan_gap", 0.0)), "screen": STAGE_SIZE}}
				frame["blend"] = track.get("blend", "normal")
			elif kind == FRAME_CLIP and CustomDraw.handles(track):
				# カスタムオブジェクト（集中線・星・雪・雨など）：図形にフィルタ効果を掛け、その絵を置いて描く。
				var path_track := track
				var layers := CustomDraw.prepare(track, pose, key_time, _key_horizon(track),
					hash(str(track.get("split_group", track.id))), func(t: float) -> Vector2:
						var past := _track_pose(path_track, t)
						return Vector2(float(past.get("x", 0.0)), float(past.get("y", 0.0))), Moves.scene_fps(shot))
				if layers.is_empty():
					continue
				frame["figure"] = layers[0].figure
				frame["blend"] = layers[0].get("blend", track.get("blend", "normal"))
				if layers.size() > 1:
					frame["custom_layers"] = layers.slice(1)
			elif kind == FRAME_CLIP and not model_pose.is_empty():
				# MMD のモデル：カメラ制御のカメラ（無ければ標準のカメラ）で 3D で描く絵を、2D の変形を掛けずに置く。
				var model_camera: Dictionary = lens.state if not lens.is_empty() else MmdPlace.standard_camera()
				frame["model"] = MmdPlace.frame_data(track, model_pose, key_time, model_camera)
				frame.pose = MmdPlace.flat_pose(pose, frame.model, float(model_pose.get("opacity", 1.0)))
				frame["blend"] = track.get("blend", "normal")
			elif kind == FRAME_CLIP and not String(track.get("video", {}).get("stream", "")).is_empty():
				# 取り込んだ動画は連番画像でなく、動画のまま描く（cutscene_video_playback.gd）。
				var video: Dictionary = track.video
				var rate := float(video.speed) / 100.0
				var offset := float(video.position) + key_time * rate
				frame.offset = offset
				frame["video_stream"] = {"stream": video.stream, "width": int(video.width), "height": int(video.height),
					"fps": float(video.fps), "duration": float(video.get("duration", 0.0)), "alpha": bool(video.get("alpha", false)),
					"loop": bool(video.loop), "rate": rate}
				if video.audio and not String(video.get("sound","")).is_empty():
					if video.loop and video.get("duration",0.0) > 0.0:
						offset = fposmod(offset,video.duration)
					result.audio.append({"id":track.id,"source":video.sound,"track":track,
						"offset":offset,"video_rate":rate,"pose":_video_audio_pose(shot, track, pose, key_time, audio_bands)})
				frame["blend"] = track.get("blend", "normal")
			elif kind == FRAME_CLIP:
				if not track.has("frame_clip"):
					continue
				if track.has("video"):
					var video: Dictionary = track.video
					var rate := float(video.speed) / 100.0
					var offset := float(video.position) + key_time * rate
					frame.offset = offset
					frame.video_loop = video.loop
					if video.audio and not String(video.get("sound","")).is_empty():
						if video.loop and video.get("duration",0.0) > 0.0:
							offset = fposmod(offset,video.duration)
						result.audio.append({"id":track.id,"source":video.sound,"track":track,
							"offset":offset,"video_rate":rate,"pose":_video_audio_pose(shot, track, pose, key_time, audio_bands)})
				frame["frame_clip"] = track.frame_clip
				frame["frame_tag"] = track.get("frame_tag", "")
				frame["blend"] = track.get("blend", "normal")
			elif kind == "portrait":
				frame["mask"] = _sample_mask(track, key_time)
				frame["blend"] = track.get("blend", "normal")
				# 停止中の編集でも前に描いた枠と比較できるよう、設定を写す。
				if track.has("frame"):
					frame["portrait_frame"] = track.frame.duplicate()
				if include_trails and track.has("trail"):
					_attach_trails(shot, track, position if timed else at, frame)
					if frame.has("trails"):
						result["has_portrait_trails"] = true
				if include_trails and _attach_motion_blur(shot, track, position if timed else at, frame, own_bands):
					result["has_portrait_trails"] = true
				Troop.apply(frame, track, travel, script_time, clock)
			elif kind == "text":
				_sample_text(track, frame, key_time, clock, position, result, own_bands, shot)
			elif kind == GPU_PARTICLE:
				_gpu_link_frame(shot, track, frame)
			elif kind == PARTICLE:
				if track.has("bone_emitter") and origins != null:
					var series := origins.resolve(shot, track)
					frame.bone_origin = series
					if series != null and timeline != null and (track.get("run_during_wait", false) or series.source.get("run_during_wait", false)):
						frame.bone_birth_clock = BoneEmitters.BirthClock.new(timeline, track)
						frame.bone_wait_history = timeline.completed_wait_signature(at)
				has_followup = has_followup or track.has("followup")
				if track.get("blend", "normal") == "add":
					frame.blend = "add"
					result["additive_particle_count"] = int(result.get("additive_particle_count", 0)) + 1
				var space: String = track.get("space", "camera")
				if not track.has("followup") and space != "camera":
					frame.space = space
					if space == "battle":
						result["has_battle_particles"] = true
						var anchor: Variant = track.get("anchor")
						frame.anchor = anchor.duplicate() if anchor is Dictionary else {}
			elif kind == "audio":
				_audio_place(track, frame, at)
			var items: Array = result[ARRAY_KEYS[kind]]
			if LEGACY_KIND_RANK.has(kind):
				result.order.append({"kind": kind, "slot": items.size(), "id": track.id})
			var extra_layers: Array = frame.get("custom_layers", [])
			frame.erase("custom_layers")
			items.append(frame)
			# カスタムオブジェクトの重ねた層（雲・水面）は、同じ物の写しとしてすぐ後ろに描く。
			for k in extra_layers.size():
				var layer: Dictionary = extra_layers[k]
				var copy := frame.duplicate()
				copy.id = "%s:層%d" % [track.id, k + 2]
				copy.pose = frame.pose.duplicate()
				copy.pose.merge(layer.pose, true)
				copy.pose.object_effects = layer.effects
				copy.figure = layer.figure
				copy.blend = layer.get("blend", frame.blend)
				if LEGACY_KIND_RANK.has(kind):
					result.order.append({"kind": kind, "slot": items.size(), "id": copy.id})
				items.append(copy)
	for entry: Dictionary in composites:
		_add_composite(shot, entry, groups, clock, result, cameras, camera_depths)
	_hide_wiped_objects(shot, at, duration, clock, wait_onsets, result)
	if has_followup:
		_sample_followups(shot, at, result, origins, clock, timeline)
	if camera_shake != Vector2.ZERO:
		result[CAMERA_SHAKE] = camera_shake
	if not camera_depths.is_empty():
		_sort_camera_targets(result, camera_depths, shot)
	_find_clip_masks(shot, result, groups, cameras, camera_depths)
	# 編集画面の「グリッド(カメラ制御)」「編集視点」が、下見と同じカメラを描くために読む（カメラ制御がある時だけ）。
	if not cameras.is_empty():
		result["camera_states"] = cameras.map(func(camera: Dictionary) -> Dictionary: return camera.state)
	_apply_audio_controls(shot, at, duration, clock, timing, result)
	return result


# 音の帯の値：音声フィルタ効果（音量フェード・音量調整・モノラル化）とレイヤー設定を重ねる。
static func _audio_values(shot: Dictionary, track: Dictionary, pose: Dictionary, key_time: float, bands: Dictionary) -> void:
	AudioEffects.apply(track, pose, key_time, _key_horizon(track), bands.get(track.id, []))
	layer_audio(shot, track, pose)


# 音の帯の鳴らす位置（素材の秒）と、分割した帯で共有する再生の名前。
static func _audio_place(track: Dictionary, frame: Dictionary, at: float) -> void:
	frame.offset = _media_time(track, at)
	if track.has("split_group"):
		frame.playback_id = track.split_group


# 場面の時刻 at で鳴っている音の帯（kind audio・有効なもの）を、画面の物を作らずに値だけ返す
# （スクリプトの getaudio 用。sample を呼ぶと回り込むので呼ばない）。
# 返す並びは {id, source, offset, volume, pan, mono（無ければ null）, track}。動画の音・台詞の声・入れ子の中の音は入れない。
static func sounding(shot: Dictionary, at: float) -> Array:
	var duration := float(shot.get("duration", 0))
	var now := clampf(at, 0.0, duration)
	var timing := ObjectControl.time_controls(shot)
	var bands := _band_effects(shot, now, duration, {}, timing, true)
	var result := {"audio": []}
	for track: Dictionary in shot.get("tracks", []):
		if track.kind != "audio" or track.has("clear_audio_buffer") or not track.get("enabled", true):
			continue
		var start := float(track.start)
		var end := float(track.end)
		if now < start or now > end or (now == end and end < duration):
			continue
		var key_time := Motion.key_time(track, now, {}) - key_origin(track)
		var pose := _track_pose(track, key_time)
		Refs.apply(shot, track, pose, now, {})
		_audio_values(shot, track, pose, key_time, bands)
		var frame := {"id": track.id, "source": track.get("source", ""), "offset": key_time, "pose": pose, "track": track}
		_audio_place(track, frame, now)
		result.audio.append(frame)
	_apply_audio_controls(shot, now, duration, {}, timing, result)
	var heard: Array = []
	for sound: Dictionary in result.audio:
		heard.append({"id": sound.id, "source": sound.source, "offset": sound.offset, "volume": float(sound.pose.get("volume", 1.0)),
			"pan": float(sound.pose.get("pan", 0.0)), "mono": sound.pose.get("mono"), "track": sound.track})
	return heard


# 音の制御：オーディオバッファとグループ制御(音声)を、上の段で鳴っている音（result.audio）に重ねる。
# オーディオバッファは、それより上の段の音をまとめた「今の音声バッファ」を読み、自分の音量・左右・音声フィルタ効果で鳴らす。
# 「オーディオバッファをクリア」なら上の段の音は消え、読んだ音だけが残る（上の段の音そのものに自分の値を掛ける）。
# クリアしなければ、上の段の音はそのまま鳴り、読んだ音が重なる（写しを足す）。段の番号順に、上のものから掛ける。
# グループ制御(音声)は、下の段の対象レイヤー数（0 なら下すべて）の音の音量・左右に重ね、付けた音声フィルタ効果も掛ける。
static func _apply_audio_controls(shot: Dictionary, at: float, duration: float, clock: Dictionary,
		timing: Array[Dictionary], result: Dictionary) -> void:
	var controls: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		var buffer: bool = track.get("kind") == "audio" and track.has("clear_audio_buffer")
		if not buffer and track.get("kind") != AUDIO_GROUP_CONTROL:
			continue
		if not track.get("enabled", true):
			continue
		var layer := Layers.of(shot, track)
		var local := at if timing.is_empty() else ObjectControl.map_time(timing, layer, at, duration)
		var start := float(track.start)
		var end := float(track.end)
		if local < start or local > end or (local == end and end < duration):
			continue
		var age := Motion.key_time(track, local, clock) - key_origin(track)
		var pose := _track_pose(track, age)
		var gain := {"volume": float(pose.get("volume", 1.0)), "pan": float(pose.get("pan", 0.0))}
		if not buffer:
			gain.volume = float(pose.get("volume", 100.0)) / 100.0
		AudioEffects.apply(track, gain, age, _key_horizon(track))
		controls.append({"track": track, "layer": layer, "buffer": buffer, "gain": gain,
			"range": maxi(0, int(pose.get("layers", 0.0)))})
	if controls.is_empty() or result.audio.is_empty():
		return
	controls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	var layer_of := {}
	for track: Dictionary in shot.get("tracks", []):
		layer_of[track.get("id")] = Layers.of(shot, track)
	# 音ごとの段。台詞の声など帯の無い音は、どの制御も掛けない。
	var heard: Array = []
	for sound: Dictionary in result.audio:
		var owner: Variant = sound.get("track", {}).get("id", sound.get("id"))
		heard.append({"sound": sound, "layer": int(layer_of.get(owner, -1))})
	var groups_seen: Array[Dictionary] = []
	for control: Dictionary in controls:
		var layer: int = control.layer
		var copies: Array = []
		# オーディオバッファ自身も音の物なので、上のグループ制御(音声)の対象なら、読んだ音にも掛かる。
		var outer_gain: Array[Dictionary] = []
		if control.buffer and heading_flags(control.track).link:
			for group: Dictionary in groups_seen:
				if layer > int(group.layer) and (int(group.range) == 0 or layer <= int(group.layer) + int(group.range)):
					outer_gain.append(group.gain)
		for entry: Dictionary in heard:
			var at_layer: int = entry.layer
			if at_layer < 0 or at_layer == layer:
				continue
			if control.buffer:
				if at_layer > layer:
					continue
				if bool(control.track.clear_audio_buffer):
					_mix_audio_gain(entry.sound, control.gain)
					for extra: Dictionary in outer_gain:
						_mix_audio_gain(entry.sound, extra)
					entry.layer = layer
				else:
					var copy: Dictionary = entry.sound.duplicate()
					copy.pose = (entry.sound.pose as Dictionary).duplicate()
					copy.id = "%s>%s" % [control.track.id, entry.sound.id]
					if entry.sound.has("playback_id"):
						copy.playback_id = "%s>%s" % [control.track.id, entry.sound.playback_id]
					_mix_audio_gain(copy, control.gain)
					for extra: Dictionary in outer_gain:
						_mix_audio_gain(copy, extra)
					copies.append({"sound": copy, "layer": layer})
			elif at_layer > layer and (control.range == 0 or at_layer <= layer + int(control.range)) \
					and heading_flags(entry.sound.get("track", {})).link:
				_mix_audio_gain(entry.sound, control.gain)
		for copy: Dictionary in copies:
			heard.append(copy)
			result.audio.append(copy.sound)
		if not control.buffer:
			groups_seen.append(control)


# 音1つの値（pose の volume 倍・pan -100〜100・mono）に、制御の値を重ねる。音の値は写してから変える（帯の値を変えない）。
static func _mix_audio_gain(sound: Dictionary, gain: Dictionary) -> void:
	var pose: Dictionary = (sound.get("pose", {}) as Dictionary).duplicate()
	pose.volume = float(pose.get("volume", 1.0)) * float(gain.volume)
	pose.pan = clampf(float(pose.get("pan", 0.0)) + float(gain.pan), -AUDIO_PAN_LIMIT, AUDIO_PAN_LIMIT)
	if gain.has("mono"):
		pose.mono = gain.mono
	if gain.has("audio_chain"):
		AudioEffects.append_chain(pose, gain.audio_chain)
	sound.pose = pose


# グループ制御の帯を今の時刻で読む。段の番号と、重ねる変形をまとめて返す。
static func _active_groups(shot: Dictionary, at: float, duration: float, clock: Dictionary,
		timing: Array[Dictionary] = []) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		if track.kind != GROUP_CONTROL:
			continue
		var start := float(track.start)
		var end := float(track.end)
		# 時間制御の範囲にあるグループ制御は、変えた時刻で読む。
		var local := at if timing.is_empty() else ObjectControl.map_time(timing, Layers.of(shot, track), at, duration)
		if local < start or local > end or (local == end and end < duration):
			continue
		var age := Motion.key_time(track, local, clock) - key_origin(track)
		var pose := _track_pose(track, age)
		var depth := GROUP_DEPTH_FOCUS / maxf(1.0, GROUP_DEPTH_FOCUS + float(pose.z))
		var scale := float(pose.scale) * depth
		var rotation := float(pose.rotation)
		# 画面の中央を原点とし、自分の位置を中心に回転・拡大する（AviUtl2 と同じ座標の取り方）。
		var transform := Transform2D(0.0, Vector2.ONE * depth, 0.0, STAGE_SIZE * 0.5) \
			* Transform2D(deg_to_rad(rotation), Vector2.ONE * float(pose.scale), 0.0, Vector2(pose.x, pose.y)) \
			* Transform2D(0.0, Vector2.ONE, 0.0, -STAGE_SIZE * 0.5)
		var group := {"id": track.id, "layer": Layers.of(shot, track), "range": maxi(0, int(pose.layers)),
			"transform": transform, "scale": scale, "rotation": rotation,
			"opacity": clampf(float(pose.opacity), 0.0, 1.0)}
		# X軸回転・Y軸回転：対象の物を、画面の中央（グループの原点）を支点に立体的に倒す。
		# 標準描画と同じく正面から見た平行投影（拡大率の後、Z軸回転の前に掛ける）。値で重ねられないので full に持つ。
		var tilt := group_tilt(float(pose.get("rotation_x", 0.0)), float(pose.get("rotation_y", 0.0)))
		if tilt != Transform2D.IDENTITY:
			group.full = transform * Transform2D(0.0, STAGE_SIZE * 0.5) * tilt * Transform2D(0.0, -STAGE_SIZE * 0.5)
		# グループ制御に付けたフィルタ効果は、対象の物それぞれに、物の効果の後で掛ける（AviUtl2 と同じ）。
		# 効果の時刻はグループ制御の帯の時刻（レイヤーに置いたフィルタ効果と同じ持ち方）。
		var effects := []
		var attached: Variant = track.get("attached_effects", [])
		if attached is Array:
			for item: Variant in attached:
				if item is Dictionary and str(item.get("kind")) == FilterObjects.EFFECT and item.get("enabled") == true:
					var copy: Dictionary = item.duplicate()
					copy.at = age
					copy.span = _key_horizon(track)
					copy.seed = hash(str(track.get("split_group", track.id)))
					copy.band = track.id
					copy.group = true
					effects.append(copy)
		if not effects.is_empty():
			group.effects = effects
		groups.append(group)
	return groups


# グループ制御の X軸回転・Y軸回転の行列（原点を支点に、正面から見た平行投影）。回転が無ければ単位行列。
static func group_tilt(degrees_x: float, degrees_y: float) -> Transform2D:
	if degrees_x == 0.0 and degrees_y == 0.0:
		return Transform2D.IDENTITY
	var a := deg_to_rad(degrees_x)
	var b := deg_to_rad(degrees_y)
	return Transform2D(Vector2(cos(b), 0.0), Vector2(sin(a) * sin(b), cos(a)), Vector2.ZERO)



# 時間制御(オブジェクト)を掛ける物か。音・選択画面・台詞は親の時刻のまま（時刻が戻ると鳴り直すため）。
static func _time_controlled(track: Dictionary) -> bool:
	var kind: Variant = track.get("kind")
	if kind in ObjectControl.TIME_EXEMPT_KINDS:
		return false
	return not (kind == "text" and Message.is_dialogue(track))


# 今の時刻で効いている画像合成(オブジェクト)と、その範囲・対象の物・まとめた絵の中の演出。
static func _active_composites(shot: Dictionary, at: float, duration: float, timing: Array[Dictionary]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		if track.get("kind") != IMAGE_COMPOSITE:
			continue
		var layer := Layers.of(shot, track)
		var local := at if timing.is_empty() else ObjectControl.map_time(timing, layer, at, duration)
		var start := float(track.start)
		var end := float(track.end)
		if local < start or local > end or (local == end and end < duration):
			continue
		found.append({"track": track, "layer": layer, "time": local})
	var layers: Array[int] = []
	for entry: Dictionary in found:
		layers.append(int(entry.layer))
	var result: Array[Dictionary] = []
	for entry: Dictionary in found:
		var span := ObjectControl.composite_span(shot, entry.layer, entry.track, layers)
		var inner := ObjectControl.composite_shot(shot, span, GROUP_TARGET_KINDS)
		entry.span = span
		entry.shot = inner.shot
		entry.shot["sound_scene"] = shot.get("sound_scene", shot)
		entry.shot["link_tracks"] = _link_tracks(shot)
		entry.members = inner.members
		result.append(entry)
	return result


# 今の時刻で効いているレイヤーのフィルタ効果を、掛ける物の ID ごとに段の順に並べる。
# 掛ける物は、効果の段より上で今出ている一番近いメディアオブジェクト（描く順で直前の物）。
# 間にある別のフィルタ効果は飛ばし、同じ物に上の段から順に重ねる。効果の値は自分の帯の時刻で読む。
# audio が真なら音の版：音声フィルタ効果を直前の音に、音声フィルタオブジェクトを上の段の音すべてに掛ける。
static func _band_effects(shot: Dictionary, at: float, duration: float, clock: Dictionary,
		timing: Array[Dictionary], audio := false) -> Dictionary:
	var band_kind := FilterObjects.AUDIO_EFFECT if audio else FilterObjects.EFFECT
	var media_kinds: Array = ["audio"] if audio else STANDARD_DRAW_KINDS
	var media := {}
	var bands: Array[Dictionary] = []
	var wholes: Array[Dictionary] = []
	var sounds: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		var kind: Variant = track.get("kind")
		# 音声付きの動画ファイルも音のメディアオブジェクト（直前の音声フィルタ効果が掛かる）。
		var heard := audio and video_has_audio(track)
		if kind != band_kind and kind not in media_kinds and not (audio and kind == FilterObjects.AUDIO) and not heard:
			continue
		if not track.get("enabled", true):
			continue
		var layer := Layers.of(shot, track)
		var local := at if timing.is_empty() else ObjectControl.map_time(timing, layer, at, duration)
		var start := float(track.start)
		var end := float(track.end)
		if local < start or local > end or (local == end and end < duration):
			continue
		if kind == band_kind:
			if FilterObjects.valid(track):
				bands.append({"track": track, "layer": layer, "time": local})
		elif kind == FilterObjects.AUDIO:
			if FilterObjects.valid(track):
				wholes.append({"track": track, "layer": layer, "time": local})
		else:
			if not media.has(layer):
				media[layer] = track.id
			sounds.append({"id": track.id, "layer": layer})
	var result := {}
	if bands.is_empty() and wholes.is_empty():
		return result
	bands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	var layers: Array = media.keys()
	layers.sort()
	for entry: Dictionary in bands:
		var target: Variant = null
		for layer: int in layers:
			if layer >= int(entry.layer):
				break
			target = media[layer]
		if target == null:
			continue
		result.get_or_add(target, []).append(_filter_item(entry.track, float(entry.time), clock))
	# 音声フィルタオブジェクトは、それより上の段で鳴っている音すべて（その時点の音声バッファ）に、下の段のものほど後に掛ける。
	wholes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	for entry: Dictionary in wholes:
		var item := _filter_item(entry.track, float(entry.time), clock)
		for sound: Dictionary in sounds:
			if int(sound.layer) < int(entry.layer):
				result.get_or_add(sound.id, []).append(item)
	return result


# 段に置いたフィルタ（フィルタ効果・フィルタオブジェクト）を、物に付けた効果と同じ形の項目にする。
# 値と経過秒は自分の帯の時刻で読む（at・span・seed は帯のもの）。
static func _filter_item(band: Dictionary, local: float, clock: Dictionary) -> Dictionary:
	var age := Motion.key_time(band, local, clock) - key_origin(band)
	var pose := _track_pose(band, age)
	var properties := {}
	# エコー・残響・音の高さはキーで変えない（値を変えるたびに響きが切れるため）。
	var fixed: bool = band.filter_name in AudioEffects.FIXED_TITLES
	for key: String in FilterObjects.defaults(band.filter_name):
		properties[key] = band.get("properties", {}).get(key) if fixed else pose.get(key, band.get("properties", {}).get(key))
	var audio: bool = band.get("kind") in [FilterObjects.AUDIO, FilterObjects.AUDIO_EFFECT]
	var item := {"kind": FilterObjects.AUDIO_EFFECT if audio else FilterObjects.EFFECT, "enabled": true,
		"filter_name": band.filter_name, "filter_options": band.filter_options, "properties": properties,
		"at": age, "span": _key_horizon(band), "seed": hash(str(band.get("split_group", band.id))), "band": band.id}
	# スクリプト制御の欄で変えた値（無い帯には鍵を作らない）。
	if band.has("script_values"):
		item["script_values"] = band["script_values"]
	return item


# 今の時刻で効いている一番下の段のフィルタオブジェクト（またはシーンチェンジ）で、場面を上下に分ける。
# inner（上の段の物）を子画面で描き、その絵に効果を掛ける。outer（下の段の物）はその上に描く。
# 音と選択画面は子画面に入れず outer で扱う。カメラは両方に入れる（子画面の中の物にも効くように）。
# 制御の物（グループ・カメラ・時間・音声グループ）は、下の段にも範囲が届くので outer にも残す。
static func _filter_object_split(shot: Dictionary, at: float, duration: float, clock: Dictionary) -> Dictionary:
	if shot.get("layer_order") != "free":
		return {}
	var tracks: Array = shot.get("tracks", [])
	if not tracks.any(func(track: Variant) -> bool:
			return track is Dictionary and (track.get("kind") in [FilterObjects.IMAGE, FilterObjects.TRANSITION] \
				or not buffer_reader(track).is_empty())):
		return {}
	var timing := ObjectControl.time_controls(shot)
	var chosen := {}
	var chosen_layer := -1
	var chosen_time := 0.0
	for track: Dictionary in tracks:
		var kind: Variant = track.get("kind")
		if not track.get("enabled", true):
			continue
		if buffer_reader(track).is_empty():
			if kind not in [FilterObjects.IMAGE, FilterObjects.TRANSITION] or not FilterObjects.valid(track):
				continue
			if not str(track.filter_name) in (FilterChain.SUPPORTED if kind == FilterObjects.IMAGE else SCENE_CHANGES):
				continue
		var layer := Layers.of(shot, track)
		var local := at if timing.is_empty() else ObjectControl.map_time(timing, layer, at, duration)
		if local < float(track.start) or local > float(track.end) or (local == float(track.end) and float(track.end) < duration):
			continue
		if layer > chosen_layer:
			chosen = track
			chosen_layer = layer
			chosen_time = local
	if chosen.is_empty():
		return {}
	var upper: Array = []
	var lower: Array = []
	for track: Dictionary in tracks:
		var kind: Variant = track.get("kind")
		var layer := Layers.of(shot, track)
		if kind in ObjectControl.CAMERA_KINDS:
			upper.append(track)
			lower.append(track)
		elif is_same(track, chosen):
			continue
		elif layer > chosen_layer or kind in FilterObjects.AUDIO_KINDS or kind in [AUDIO_GROUP_CONTROL, "choice"]:
			lower.append(track)
		else:
			upper.append(track)
			if kind in [GROUP_CONTROL, CAMERA_CONTROL, TIME_CONTROL_OBJECT]:
				lower.append(track)
	var inner := shot.duplicate()
	inner.tracks = upper
	# GPU粒子の発生源・付いていく先は、分ける前の台本の帯から探す。
	inner.link_tracks = _link_tracks(shot)
	# 子画面の中のスクリプトの getaudio は、元の場面の音の帯を読む（子画面には音の帯が無いため）。
	inner.sound_scene = shot.get("sound_scene", shot)
	var outer := shot.duplicate()
	outer.tracks = lower
	outer.link_tracks = _link_tracks(shot)
	var compositions: Array[Dictionary] = []
	if not buffer_reader(chosen).is_empty():
		compositions.append(_layer_composition(chosen.id, inner, at, _reader_filters(chosen, chosen_time, clock)))
		return {"outer": outer, "compositions": compositions}
	var item := _filter_item(chosen, chosen_time, clock)
	var before_filters: Array = []
	if str(item.filter_name) == FilterChain.SCENE_SCRIPT:
		var made := _scene_script(shot, chosen, item)
		if made.is_empty():
			# 文の誤りは切り替えず、後の場面をそのまま出す。
			compositions.append(_layer_composition(chosen.id, inner, at, []))
			return {"outer": outer, "compositions": compositions}
		item["script_draw"] = made.script_draw
		# 描く前の obj.effect は、物の絵（前の場面）に掛ける。
		before_filters = made.effects
	if chosen.kind == FilterObjects.TRANSITION:
		# 前の場面は描くだけで見せない子画面にし、後の場面の子画面の効果がそれを読む。
		var before := _scene_before(inner, float(chosen.start), float(chosen.end))
		item.before_id = "%s:before" % chosen.id
		compositions.append(_layer_composition(item.before_id, before, at, before_filters))
		compositions[0].hidden = true
	compositions.append(_layer_composition(chosen.id, inner, at, [item]))
	return {"outer": outer, "compositions": compositions}


# 自作の場面切替の文を動かす（#2673 段階6f）。item は帯の項目（at＝帯の時刻、span＝長さ）。
# 返す値は ScriptControl.apply_scene のもの（文の誤りは空の辞書）。
static func _scene_script(shot: Dictionary, track: Dictionary, item: Dictionary) -> Dictionary:
	var age := float(item.at)
	var span := float(item.span)
	var context := {"shot": shot, "start": float(track.get("start", 0.0)), "layer": Layers.of(shot, track) + 1, "filters": [],
		"options": {"enable_camera": false, "clipping_upper_object": false, "text_object": false,
			"scenechange": clampf(age / span, 0.0, 1.0) if span > 0.0 else 1.0,
			"frame_key": "%d|%s" % [roundi((float(track.get("start", 0.0)) + age) * 10000.0), str(track.get("id", ""))]}}
	return ScriptControl.apply_scene(item, age, span, int(item.seed), context)


# 直前オブジェクト：自分より上の段で今出ている一番近い物を、その物だけの子画面に描き、
# その絵を自分の標準描画（位置・拡大率・回転・透明度・合成モード）と自分のフィルタ効果で置く。
# 位置が既定（画面の中央が 0）なら元の物とぴったり重なる。元の物はそのまま残る。
# 元の物に効いているグループ制御・カメラ制御・時間制御とカメラは子画面にも入れ、同じ見た目にする。
# 元の物の音（動画の音など）は重ねて鳴らさない。
static func _add_previous_object(shot: Dictionary, track: Dictionary, at: float, duration: float, pose: Dictionary,
		result: Dictionary) -> void:
	var layer := Layers.of(shot, track)
	var found := {}
	var found_layer := -1
	for other: Dictionary in shot.get("tracks", []):
		if not other.get("enabled", true) or other.get("kind") not in GROUP_TARGET_KINDS or not buffer_reader(other).is_empty():
			continue
		var other_layer := Layers.of(shot, other)
		if other_layer >= layer or other_layer <= found_layer:
			continue
		var start := float(other.start)
		var end := float(other.end)
		if at < start or at > end or (at == end and end < duration):
			continue
		found = other
		found_layer = other_layer
	if found.is_empty():
		return
	var tracks: Array = []
	for member: Dictionary in shot.get("tracks", []):
		var kind: Variant = member.get("kind")
		if is_same(member, found) or kind in ObjectControl.CAMERA_KINDS \
				or (kind in ObjectControl.INNER_CONTROL_KINDS and Layers.of(shot, member) < found_layer):
			tracks.append(member)
	var filters: Array = []
	var listed: Variant = pose.get("object_effects", track.get("attached_effects", []))
	if listed is Array:
		for item: Variant in listed:
			if item is Dictionary and str(item.get("kind")) == FilterObjects.EFFECT and item.get("enabled") == true \
					and str(item.get("filter_name")) in FilterChain.SUPPORTED:
				filters.append(item)
	var slot: int = result.compositions.size()
	result.compositions.append({"id": track.id, "shot": {"duration": shot.get("duration", 0.0), "layer_order": "free", "tracks": tracks,
		"sound_scene": shot.get("sound_scene", shot), "link_tracks": _link_tracks(shot)},
		"time": at, "opacity": clampf(float(pose.get("opacity", 1.0)), 0.0, 1.0), "mask": {}, "blend": track.get("blend", "normal"),
		"placement": composition_placement(pose), "outline": {}, "filters": filters, "silent": true})
	result.order.append({"kind": COMPOSITION, "slot": slot, "id": track.id})


# 上の段までの絵（AviUtl2 の「現在の描画バッファ」）を読む物（部分フィルタ・周辺ボケ光量）の種類。違えば空。
static func buffer_reader(track: Dictionary) -> String:
	if track.get("kind") != FRAME_CLIP:
		return ""
	var source: Variant = track.get("frame_source")
	if source is Dictionary and str(source.get("type")) in [ScreenEffects.PARTIAL, ScreenEffects.EDGE]:
		return str(source.type)
	return ""


# 上の段をまとめた絵に掛ける効果の並び（部分フィルタ・周辺ボケ光量）。値は自分の帯の時刻 local で読む。
# 部分フィルタ：自分に付けたフィルタ効果を掛け、最後の段で図形の所だけ効果を掛けた絵に替える。
# 周辺ボケ光量：AviUtl2 の台本と同じ考え方で、絵をぼかして明るさを変え、真ん中を丸く抜いて元の絵の上に重ねる。
static func _reader_filters(track: Dictionary, local: float, clock: Dictionary) -> Array:
	var age := Motion.key_time(track, local, clock) - key_origin(track)
	var pose := _track_pose(track, age)
	Moves.apply(FRAME_CLIP, track, pose, age, _key_horizon(track))
	var source: Dictionary = track.frame_source
	var items: Array = []
	if source.type == ScreenEffects.PARTIAL:
		var listed: Variant = pose.get("object_effects", track.get("attached_effects", []))
		if listed is Array:
			for item: Variant in listed:
				if item is Dictionary and str(item.get("kind")) == FilterObjects.EFFECT and item.get("enabled") == true \
						and str(item.get("filter_name")) in FilterChain.SUPPORTED:
					items.append(item)
		if items.is_empty():
			return []
		items.append(_partial_step({"mask": str(source.get("mask", "円")), "invert": bool(source.get("invert", false)),
			"center": Vector2(float(pose.get("partial_x", 0.0)), float(pose.get("partial_y", 0.0))),
			"angle": float(pose.get("partial_rotation", 0.0)), "size": float(pose.get("partial_size", 100.0)),
			"ratio": float(pose.get("partial_ratio", 0.0)) / 100.0, "blur": float(pose.get("partial_blur", 0.0))}))
		return items
	# 周辺ボケ光量。舞台の大きさで、縦横比補正なら長い辺、そうでなければ縦横の平均を基準の長さにする。
	var w := STAGE_SIZE.x
	var h := STAGE_SIZE.y
	var base := (w + h) / 2.0
	var aspect := 0.0
	if bool(source.get("adjust", false)):
		base = maxf(w, h)
		aspect = h / w - 1.0 if w > h else 1.0 - w / h
	var reach := sqrt(w * w + h * h) * float(pose.get("edge_blur", 60.0)) / 10000.0
	if reach > 0.0:
		var shift := float(pose.get("edge_shift", 0.0))
		if shift > 0.0:
			items.append(_screen_effect("色ずれ", {"filter_20_01": reach * shift / 100.0, "filter_20_02": 90.0}))
		items.append(_screen_effect("ぼかし", {"filter_11_01": reach, "filter_11_03": float(pose.get("edge_strength", 8.0))},
			{"サイズ固定": true}))
	var light := float(pose.get("edge_light", 90.0))
	if light != 100.0:
		items.append(_screen_effect("色調補正", {"filter_00_01": light}))
	items.append(_partial_step({"mask": "円", "invert": true, "over": true,
		"level": clampf(float(pose.get("opacity", 1.0)), 0.0, 1.0),
		"center": Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0))),
		"size": base * float(pose.get("edge_radius", 100.0)) / 100.0, "ratio": aspect,
		"blur": base * float(pose.get("edge_border", 150.0)) / 400.0}))
	return items


# 画面効果の中で使うフィルタ効果1つ（物に付けた効果と同じ形）。項目に無い値は AviUtl2 の既定値。
static func _screen_effect(title: String, properties: Dictionary, options := {}) -> Dictionary:
	var values := FilterObjects.defaults(title)
	values.merge(properties, true)
	var chosen: Dictionary = FilterObjects.Fields.OPTIONS.get(title, {}).duplicate()
	chosen.merge(options, true)
	return {"kind": FilterObjects.EFFECT, "enabled": true, "filter_name": title, "properties": values, "filter_options": chosen}


# 部分フィルタの最後の段（cutscene_object_filter_chain.gd の PARTIAL_TITLE）。
static func _partial_step(part: Dictionary) -> Dictionary:
	return {"kind": FilterObjects.EFFECT, "enabled": true, "filter_name": FilterChain.PARTIAL_TITLE, "properties": {},
		"filter_options": {}, "partial": part}


static func _layer_composition(id: Variant, inner: Dictionary, at: float, filters: Array) -> Dictionary:
	return {"id": id, "shot": inner, "time": at, "opacity": 1.0, "mask": {}, "blend": "normal",
		"placement": Transform2D.IDENTITY, "outline": {}, "filters": filters, "filter_object": true}


# シーンチェンジの前の場面：始まる時より前から出ていた物だけを描く（説明書どおり、始まりをカットの境目に置く）。
# 始まる時にちょうど終わった物は、シーンチェンジの終わりまで延ばして続けて描く（動画なら再生が続く）。
static func _scene_before(inner: Dictionary, start: float, end: float) -> Dictionary:
	var tracks: Array = []
	for track: Dictionary in inner.tracks:
		if track.get("kind") in ObjectControl.CAMERA_KINDS:
			tracks.append(track)
			continue
		var from := float(track.start)
		var to := float(track.end)
		if from >= start - SCENE_CUT_SLACK or to < start - SCENE_CUT_SLACK:
			continue
		if to <= start + SCENE_CUT_SLACK and to < end:
			var longer := track.duplicate()
			longer.end = end
			tracks.append(longer)
		else:
			tracks.append(track)
	var before := inner.duplicate()
	before.tracks = tracks
	return before


# 画像合成の範囲（段の始めと終わり）の一覧。
static func _composite_spans(composites: Array[Dictionary]) -> Array[Vector2i]:
	var spans: Array[Vector2i] = []
	for entry: Dictionary in composites:
		spans.append(entry.span)
	return spans


# まとめた絵を「演出の参照」と同じ形の子画面として足し、範囲の最下位の段の位置で描く。
# まとめた絵には標準描画（位置・拡大率・回転・透明度・合成モード）と、上のグループ制御が掛かる。
# 対象の物は子画面の中で描くので、上のグループ制御は掛からない。
static func _add_composite(shot: Dictionary, entry: Dictionary, groups: Array[Dictionary], clock: Dictionary,
		result: Dictionary, cameras: Array[Dictionary] = [], camera_depths := {}) -> void:
	var track: Dictionary = entry.track
	if entry.members.is_empty():
		return
	var time := float(entry.time)
	var key_time := Motion.key_time(track, time, clock) - key_origin(track)
	var pose := _track_pose(track, key_time)
	Refs.apply(shot, track, pose, time, clock)
	Moves.apply(IMAGE_COMPOSITE, track, pose, key_time, _key_horizon(track))
	# 画像合成の X・Y は画面の中央が 0。子画面の中心の位置に直して、演出の参照と同じ計算に乗せる。
	pose.x = STAGE_SIZE.x * 0.5 + float(pose.x)
	pose.y = STAGE_SIZE.y * 0.5 + float(pose.y)
	# 上のカメラ制御は、中の物ではなく、まとめた絵（画像合成の物）に掛ける（説明書どおり）。
	# 中の物は子画面の中で描くので、ここで掛けるカメラは中の物には届かない。
	var lens := {} if cameras.is_empty() else camera_effect(shot, track, cameras)
	var depth_z := float(pose.get("z", 0.0))
	var extra := standard_extra(COMPOSITION, pose if lens.is_empty() else CameraControl.flat(pose))
	var group := {} if groups.is_empty() else group_effect(shot, track, groups)
	# グループ制御に付けた効果は、ほかの物と同じく自分の動きの後で、まとめた絵に掛ける。
	var filters: Array = []
	if group.has("effects"):
		var bare := track.duplicate()
		bare.erase("attached_effects")
		pose.erase("object_effects")
		Moves.apply(IMAGE_COMPOSITE, bare, pose, key_time, _key_horizon(track), group.effects, shot)
		filters = pose.get("object_effects", []).filter(func(item: Dictionary) -> bool:
			return item.get("enabled") == true and str(item.get("filter_name")) in FilterChain.SUPPORTED)
	if lens.is_empty():
		group = layer_shift(shot, track, group)
	if not group.is_empty():
		_apply_group(COMPOSITION, pose, group)
	var outer: Transform2D = group.get("transform", Transform2D.IDENTITY)
	var full: Transform2D = group.get("full", outer)
	if extra != Transform2D.IDENTITY or full != outer:
		pose.draw_transform = group_draw_transform(outer, full, extra)
	if not lens.is_empty():
		# カメラはグループ制御と標準描画の外側（最後）に掛ける。ほかの物と同じ順番。
		var seen := CameraControl.apply(COMPOSITION, pose, lens.state, full * extra, depth_z)
		camera_depths[track.id] = [lens.id, float(seen.depth)]
	var slot: int = result.compositions.size()
	result.compositions.append({"id": track.id, "shot": entry.shot, "time": time,
		"opacity": clampf(float(pose.opacity), 0.0, 1.0), "mask": {}, "blend": track.get("blend", "normal"),
		"placement": composition_placement(pose), "outline": {}, "filters": filters, "image_composite": true})
	# 範囲の最下位の段の物の後ろ（＝その段の位置）に並べる。
	var deepest: int = entry.span.y
	var layer_of := {}
	for member: Dictionary in shot.get("tracks", []):
		layer_of[member.id] = Layers.of(shot, member)
	var insert: int = result.order.size()
	while insert > 0 and int(layer_of.get(result.order[insert - 1].id, 0)) > deepest:
		insert -= 1
	result.order.insert(insert, {"kind": COMPOSITION, "slot": slot, "id": track.id})


# シーンの設定の値（解像度・背景色・フレームレート）は cutscene_scene_values.gd で読む。
static func scene_size(shot: Dictionary) -> Vector2:
	return SceneValues.size(shot)


static func scene_rect(shot: Dictionary) -> Rect2:
	return SceneValues.rect(shot)


static func scene_background(shot: Dictionary) -> Color:
	return SceneValues.background(shot)


static func scene_rate(shot: Dictionary) -> float:
	return SceneValues.rate(shot)


# レイヤー設定の X・Y を、グループ制御の外側の平行移動として重ねる。カメラ制御の対象には呼ばない。
# 段の全部のメディアオブジェクト（画像合成のまとめた絵も含む）が同じだけ動く。
static func layer_shift(shot: Dictionary, track: Dictionary, group: Dictionary) -> Dictionary:
	if track.kind not in LAYER_SHIFT_KINDS:
		return group
	var shift := Layers.offset(shot, Layers.of(shot, track))
	if shift == Vector2.ZERO:
		return group
	var result := group.duplicate() if not group.is_empty() \
		else {"transform": Transform2D.IDENTITY, "scale": 1.0, "rotation": 0.0, "opacity": 1.0}
	result.transform = Transform2D(0.0, shift) * Transform2D(result.transform)
	if result.has("full"):
		result.full = Transform2D(0.0, shift) * Transform2D(result.full)
	return result


# 動画の音の値：自分の音量・左右に、付けた音声フィルタ効果とレイヤーの音声フィルタ効果、レイヤー設定を重ねる。
static func _video_audio_pose(shot: Dictionary, track: Dictionary, pose: Dictionary, key_time: float, audio_bands: Dictionary) -> Dictionary:
	var sound := {"volume": float(pose.get("volume", 1.0)), "pan": clampf(float(pose.get("pan", 0.0)), -AUDIO_PAN_LIMIT, AUDIO_PAN_LIMIT)}
	AudioEffects.apply(track, sound, key_time, _key_horizon(track), audio_bands.get(track.id, []))
	return layer_audio(shot, track, sound)


# レイヤー設定の音量（％）と左右を音の値に重ねる。音量は掛け算、左右は足して -100〜100 に収める。
static func layer_audio(shot: Dictionary, track: Dictionary, pose: Dictionary) -> Dictionary:
	if not shot.has("layer_settings"):
		return pose
	var values := Layers.settings(shot, Layers.of(shot, track))
	pose.volume = float(pose.get("volume", 1.0)) * float(values.volume) / 100.0
	pose.pan = clampf(float(pose.get("pan", 0.0)) + float(values.pan), -100.0, 100.0)
	return pose


# 物の段より上にあり、対象レイヤー数の範囲に入るグループ制御を、近い順に重ねる。
# グループ制御の中にグループ制御があっても、外側から順に効く（入れ子）。
static func group_effect(shot: Dictionary, track: Dictionary, groups: Array[Dictionary]) -> Dictionary:
	if track.kind not in GROUP_TARGET_KINDS or not heading_flags(track).link:
		return {}
	var layer := Layers.of(shot, track)
	var hits: Array[Dictionary] = []
	for group: Dictionary in groups:
		var first: int = group.layer
		if first < layer and (group.range == 0 or layer <= first + int(group.range)):
			hits.append(group)
	if hits.is_empty():
		return {}
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.layer > b.layer)
	var result := {"transform": Transform2D.IDENTITY, "scale": 1.0, "rotation": 0.0, "opacity": 1.0}
	var full := Transform2D.IDENTITY
	var tilted := false
	var effects := []
	for group: Dictionary in hits:
		result.transform = group.transform * result.transform
		full = Transform2D(group.get("full", group.transform)) * full
		tilted = tilted or group.has("full")
		result.scale *= float(group.scale)
		result.rotation += float(group.rotation)
		result.opacity *= float(group.opacity)
		effects.append_array(group.get("effects", []))
	# full は X軸・Y軸回転も含めた本当の行列。transform（値で重ねる分）と違うときだけ持つ。
	if tilted:
		result.full = full
	if not effects.is_empty():
		result.effects = effects
	return result


# 値で重ねたグループ制御（outer）の内側で標準描画の残り（extra）が効き、X軸・Y軸回転（full と outer の差）も掛かる行列。
# 物は outer の分を値で動かしてあるので、full・extra を掛けてから outer の分を戻す。
static func group_draw_transform(outer: Transform2D, full: Transform2D, extra: Transform2D) -> Transform2D:
	if outer == Transform2D.IDENTITY:
		return full * extra
	if absf(outer.determinant()) <= 0.0:
		return extra
	return full * extra * outer.affine_inverse()


# 位置・拡大率・回転を持つ物は値に直接重ね、どの描き方でも同じ結果にする。
# テキスト・窓・粒子は描くときに行列（group_transform）を掛ける。
static func _apply_group(kind: String, pose: Dictionary, group: Dictionary) -> void:
	if pose.has("opacity"):
		pose.opacity = float(pose.opacity) * float(group.opacity)
	var transform: Transform2D = group.transform
	var scale := float(group.scale)
	var rotation := float(group.rotation)
	if kind in ["portrait", FRAME_CLIP, COMPOSITION, GPU_PARTICLE]:
		var point := transform * Vector2(pose.x, pose.y)
		pose.x = point.x
		pose.y = point.y
		pose.scale = float(pose.scale) * scale
		pose.rotation = float(pose.get("rotation", 0.0)) + rotation
	elif kind == "background":
		# 背景は左上の座標なので、絵の中心を動かしてから左上に戻す。
		var size := STAGE_SIZE * float(pose.scale)
		var center := transform * (Vector2(pose.x, pose.y) + size * 0.5)
		pose.scale = float(pose.scale) * scale
		var corner := center - STAGE_SIZE * float(pose.scale) * 0.5
		pose.x = corner.x
		pose.y = corner.y
		pose.rotation = float(pose.get("rotation", 0.0)) + rotation


# カメラ制御の帯を今の時刻で読み、段の順に並べる。対象の範囲は、下にある次のカメラ制御の直前まで。
# timing は時間制御(オブジェクト)の一覧。範囲にあるカメラ制御は、変えた時刻で値を読む（グループ制御と同じ）。
# inside は画像合成の範囲（段の始めと終わり）。その中のカメラ制御は、まとめた絵の中だけで効くので外す。
static func _active_cameras(shot: Dictionary, at: float, duration: float, clock: Dictionary,
		timing: Array[Dictionary] = [], inside: Array[Vector2i] = []) -> Array[Dictionary]:
	var cameras: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		if track.kind != CAMERA_CONTROL:
			continue
		var layer := Layers.of(shot, track)
		if inside.any(func(span: Vector2i) -> bool: return layer >= span.x and layer <= span.y):
			continue
		var local := at if timing.is_empty() else ObjectControl.map_time(timing, layer, at, duration)
		if not _shown_at(track, local, duration):
			continue
		var age := Motion.key_time(track, local, clock) - key_origin(track)
		var pose := _track_pose(track, age)
		cameras.append({"id": track.id, "layer": layer, "count": maxi(0, int(pose.layers)), "pose": pose, "track": track,
			"age": age})
	cameras.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.layer < b.layer)
	for index in cameras.size():
		var camera: Dictionary = cameras[index]
		var next_layer: int = cameras[index + 1].layer if index + 1 < cameras.size() else -1
		camera.last = CameraControl.range_end(camera.layer, camera.count, next_layer)
		var pose: Dictionary = camera.pose
		var target := Vector3(float(pose.target_x), float(pose.target_y), float(pose.target_z))
		# 目標レイヤー：その段で今出ている物の基準点を目標にし、目標X/Y/Z はそこからのずれとして足す（推定）。
		var aim: Variant = _layer_anchor(shot, int(pose.target_layer), at, duration, clock, timing)
		if aim is Vector3:
			target += aim
		# カメラ制御に付けたカメラの効果（手ぶれ・目標中心回転・目標サイズ固定視野角）とスクリプト制御も掛ける。
		camera.state = CameraControl.state(pose, target, camera.track, float(camera.age),
			{"shot": shot, "layer": camera.layer, "length": _key_horizon(camera.track)})
	return cameras


static func _shown_at(track: Dictionary, at: float, duration: float) -> bool:
	var start := float(track.start)
	var end := float(track.end)
	return not (at < start or at > end or (at == end and end < duration))


# 段 layer で今出ている物の基準点（3D）。グループ制御などは重ねない元の値で読む。無ければ null。
# 目標の段が時間制御の範囲にあれば、その物が描かれる時刻（変えた時刻）で読む。
static func _layer_anchor(shot: Dictionary, layer: int, at: float, duration: float, clock: Dictionary,
		timing: Array[Dictionary] = []) -> Variant:
	if layer <= 0:
		return null
	var local := at if timing.is_empty() else ObjectControl.map_time(timing, layer, at, duration)
	for track: Dictionary in shot.get("tracks", []):
		if Layers.of(shot, track) != layer or track.kind not in CameraControl.TARGET_KINDS or not _shown_at(track, local, duration):
			continue
		var pose := _track_pose(track, Motion.key_time(track, local, clock) - key_origin(track))
		return CameraControl.world_of(CameraControl.anchor_of(track.kind, pose), float(pose.get("z", 0.0)))
	return null


# 物の段が、カメラ制御の対象レイヤーの範囲に入っていれば、そのカメラを返す。範囲は重ならない。
# 画像合成(オブジェクト)のまとめた絵も対象になる（中の物の代わりに）。
static func camera_effect(shot: Dictionary, track: Dictionary, cameras: Array[Dictionary]) -> Dictionary:
	if (track.kind not in CameraControl.TARGET_KINDS and track.kind != IMAGE_COMPOSITE) or not heading_flags(track).camera:
		return {}
	if track.kind == PARTICLE and track.get("space", "camera") != "camera":
		return {}
	var layer := Layers.of(shot, track)
	for camera: Dictionary in cameras:
		if camera.layer < layer and layer <= int(camera.last):
			return camera
	return {}


# カメラ制御の対象は「対象レイヤーの最下位でまとめて描く」。遠い物から順に、範囲の一番下の物の位置へ並べ直す。
# 奥行きが同じ物は段の順のまま。並びを変えたら camera_sorted を立て、描画は帯ごとの重なり順を使う。
# 上のオブジェクトでクリッピングする物は、土台と同じ奥行きとして並べ、土台のすぐ後ろに残す
# （並べ替えで土台と離れると、切り抜きの組が作れなくなるため）。
static func _sort_camera_targets(result: Dictionary, depths: Dictionary, shot := {}) -> void:
	var order: Array = result.order
	var tracks := _tracks_by_id(shot)
	var by_camera := {}
	var depth_of := {}
	for index in order.size():
		var id: String = order[index].id
		var entry: Variant = depths.get(id)
		if entry == null:
			continue
		by_camera.get_or_add(entry[0], []).append(index)
		depth_of[id] = float(entry[1])
		if index == 0 or not tracks.has(id) or not heading_flags(tracks[id]).upper:
			continue
		var above: String = order[index - 1].id
		var previous: Variant = depths.get(above)
		if previous != null and previous[0] == entry[0] and tracks.has(above) \
				and Layers.of(shot, tracks[above]) == Layers.of(shot, tracks[id]) - 1:
			depth_of[id] = depth_of[above]
	var changed := false
	for camera: String in by_camera:
		var positions: Array = by_camera[camera]
		var members: Array = positions.map(func(i: int) -> Dictionary: return order[i])
		var sorted := members.duplicate()
		var rank := {}
		for i in sorted.size():
			rank[sorted[i].id] = i
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da: float = depth_of[a.id]
			var db: float = depth_of[b.id]
			return da > db if da != db else rank[a.id] < rank[b.id])
		var last: int = positions.back()
		for i in range(positions.size() - 1, -1, -1):
			order.remove_at(positions[i])
		var at := last - (positions.size() - 1)
		for i in sorted.size():
			order.insert(at + i, sorted[i])
		changed = changed or sorted != members or positions.back() - positions.front() != positions.size() - 1
	if changed:
		result.camera_sorted = true


static func _tracks_by_id(shot: Dictionary) -> Dictionary:
	var tracks := {}
	for track: Dictionary in shot.get("tracks", []):
		tracks[track.id] = track
	return tracks


# クリッピングオブジェクト（見出しの切り替え light）：その物の形で、すぐ下の段の物を切り抜く（その物自身は見えない）。
# - 続けた段に置いたクリッピングオブジェクトは、合わせて1つの形にする。
# - すぐ下の段がグループ制御・カメラ制御なら、その対象の全てを切り抜く（説明書どおり）。
# - すぐ下の段が画像合成なら、まとめた絵を切り抜く（中の物は子画面の中で描くので届かない）。
# 結果は clip_masks に {"masks": [形の物の id…], "targets": [切り抜く物の id…]} で入れる。描くのは cutscene_canvas.gd。
# 切り抜く相手が無いクリッピングオブジェクトは入れない（今まで通り普通に描く。未確認）。
static func _find_clip_masks(shot: Dictionary, result: Dictionary, groups: Array[Dictionary],
		cameras: Array[Dictionary], camera_depths: Dictionary) -> void:
	# 切り替えは既定と違うときだけ保存されるので、保存に light が無ければ何もしない（毎フレームの手間を省く）。
	if not shot.get("tracks", []).any(func(track: Dictionary) -> bool:
			var saved: Variant = track.get("heading")
			return saved is Dictionary and saved.get("light", false) == true):
		return
	var tracks := _tracks_by_id(shot)
	var masks: Array = []
	var drawn := {}
	for item: Dictionary in result.order:
		if item.kind == FRAME_BUFFER_DRAW:
			continue
		var track: Variant = tracks.get(item.id)
		if track == null:
			continue
		var layer := Layers.of(shot, track)
		if heading_flags(track).light:
			masks.append([layer, item.id])
		elif not drawn.has(layer):
			drawn[layer] = item.id
	if masks.is_empty():
		return
	masks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var runs: Array = []
	var stack: Array = []
	for index in masks.size():
		stack.append(masks[index][1])
		var layer: int = masks[index][0]
		if index + 1 < masks.size() and int(masks[index + 1][0]) == layer + 1:
			continue
		var targets := _clip_mask_targets(shot, tracks, result.order, layer + 1, drawn, groups, cameras, camera_depths)
		if not targets.is_empty():
			runs.append({"masks": stack, "targets": targets})
		stack = []
	if not runs.is_empty():
		result.clip_masks = runs


static func _clip_mask_targets(shot: Dictionary, tracks: Dictionary, order: Array, below: int, drawn: Dictionary,
		groups: Array[Dictionary], cameras: Array[Dictionary], camera_depths: Dictionary) -> Array:
	if drawn.has(below):
		return [drawn[below]]
	var targets: Array = []
	for group: Dictionary in groups:
		if int(group.layer) != below:
			continue
		var last: int = below + int(group.range) if int(group.range) > 0 else 1 << 30
		for item: Dictionary in order:
			var track: Variant = tracks.get(item.id)
			if track == null or targets.has(item.id):
				continue
			var layer := Layers.of(shot, track)
			var flags := heading_flags(track)
			if layer > below and layer <= last and track.kind in GROUP_TARGET_KINDS and flags.link and not flags.light:
				targets.append(item.id)
		return targets
	for camera: Dictionary in cameras:
		if int(camera.layer) != below:
			continue
		for item: Dictionary in order:
			var entry: Variant = camera_depths.get(item.id)
			if entry != null and entry[0] == camera.id and not targets.has(item.id):
				targets.append(item.id)
		return targets
	return targets


# ちょうど帯の開始で止まった台詞だけ、差し引きの丸めを元の台本時刻で補う。
static func _message_onsets(clock: Dictionary, at: float) -> Dictionary:
	var result := {}
	var path: Array = clock.get("scene_path", [])
	var depth := path.size()
	var parent_time := float(clock.get("scene_time", at))
	var roundoff := maxf(absf(parent_time), absf(at)) * 1e-15
	for stop: Dictionary in clock.get("message_waits", []):
		var address: Array = stop.path
		var arrival := float(stop.time)
		if address.size() < depth or address.slice(0, depth) != path or arrival > parent_time or parent_time - arrival > roundoff:
			continue
		var local := float(stop.scene_times[depth])
		if local <= at or local - at > roundoff:
			continue
		var id: String = stop.track if address.size() == depth else address[depth][0]
		result[id] = minf(local, float(result.get(id, INF)))
	return result


# テキストの物：物の始まりから文字を送り、名前・声も同じ物から出す。
static func _sample_text(track: Dictionary, frame: Dictionary, key_time: float, clock: Dictionary, at: float, result: Dictionary,
		bands: Array = [], shot: Dictionary = {}) -> void:
	var pose: Dictionary = frame.pose
	var body: String = pose.text
	# 本文の <?…?> は Lua の文として動かし、mes で足した文字に置き換える（文字送りの前に。#2673 段階2g）。
	if body.contains("<?"):
		body = _expand_script_text(track, pose, body, key_time, shot)
		pose.text = body
	var authored := float(pose.reveal_speed)
	var rate := _text_rate(track, body, authored, float(clock.get("text_speed", 1.0)))
	var words := Message.reveal_text(body, rate, maxf(key_time, 0.0), authored)
	# <c> で消した後は、次に消すまでの文字（今の一枚）だけを描く。
	var page := _text_page(words, maxf(key_time, 0.0))
	pose.text = String(words.text).substr(int(page.from), int(page.to) - int(page.from))
	if preload("cutscene_text_style.gd").default_plain(track):
		pose.decoration = 0
	for key: String in ["anchor", "decoration", "bold", "italic"]:
		if track.get("text_style", {}).has(key):
			pose[key] = track.text_style[key]
	# 本文の色の印（<#…>）は文字から外し、色の区間として描く側へ渡す。
	var colors := _page_runs(words.colors, page, true)
	if not colors.is_empty():
		frame["color_runs"] = colors
	# 見た目を変える制御文字（<s> <@> <p> ルビなど）や文字毎に個別オブジェクトは、文字ごとに並べて描く。
	var marks := _page_runs(words.marks, page, false)
	var individual := individual_text(track)
	if individual or Markup.needs_glyphs(marks):
		frame["rich"] = {"marks": marks}
	if individual:
		frame["glyph_moves"] = _glyph_moves(track, pose, body, rate, authored, key_time, page, bands, shot)
	var complete: bool = rate <= 0.0 or maxf(key_time, 0.0) + 0.000001 >= float(words.duration)
	var shown := int(words.visible) - int(page.chars)
	frame.visible_characters = -1 if complete or shown >= int(page.count) else maxi(shown, 0)
	# 今 <p> で待っているときは、そこまでの文字だけを見せる。
	var pause := -1
	var arrived: Variant = clock.get("message_wait", {})
	if arrived is Dictionary and arrived.get("text") == track.id and arrived.get("index") is int:
		pause = arrived.index
	if clock.has("scene"):
		# 同時に待つ台詞も、現在描く配置だけの <p> を使う。
		frame.path = clock.get("scene_path", [])
		frame.source_line = clock.scene.source
		frame.arrived = []
		for stop: Dictionary in clock.get("message_waits", []):
			if stop.track == track.id and stop.path == frame.path:
				frame.arrived.append(stop.index)
				pause = maxi(pause, stop.index)
	if pause >= 0 and pause < words.stops.size():
		var chars: int = int(words.stops[pause].chars) - int(page.chars)
		frame.visible_characters = -1 if chars >= int(page.count) or int(words.stops[pause].chars) >= int(words.count) else maxi(chars, 0)
	frame["speaker"] = track.get("speaker", "")
	frame["font"] = track.get("font", "")
	frame["font_family"] = track.get("font_family", "")
	# 遊ぶ画面が履歴・既読・オートに使う台詞の印（台詞の物だけ）。
	frame["dialogue"] = Message.is_dialogue(track)
	frame["line_id"] = Message.LINE_ID
	frame["voice"] = track.get("voice", "")
	frame["wait"] = "click" if not words.stops.is_empty() else "none"
	var voice: String = track.get("voice", "")
	if not voice.is_empty():
		var elapsed := float(clock.get("e", at))
		var offset := maxf(0.0, at - float(track.start))
		if clock.has("e"):
			offset = maxf(0.0, elapsed - Clock.BirthTimeline.new(clock).elapsed_on_arrival(float(track.start)))
		frame.voice_offset = offset
		result.audio.append({"id": track.id, "playback_id": "%d:%s%s" % [track.id.length(), track.id, Message.LINE_ID],
			"source": voice, "offset": offset, "audio_clock": elapsed,
			"message_voice": true, "line_id": Message.LINE_ID, "pose": CHANNELS.audio, "track": {"audio_group": "voice"}})


# 文字毎に個別オブジェクトのテキストか（テキストの設定の「文字毎に個別オブジェクト」）。
static func individual_text(track: Dictionary) -> bool:
	return track.get("kind") == "text" and bool(track.get("text_style", {}).get("individual", false))


# 今の時刻 now に見える一枚：{from, to（本文の位置）, chars（それより前の文字数）, count（一枚の文字数）}。
static func _text_page(words: Dictionary, now: float) -> Dictionary:
	var text := String(words.text)
	var page := {"from": 0, "to": text.length(), "chars": 0}
	for clear: Dictionary in words.get("clears", []):
		if now + 0.000001 >= float(clear.time):
			page.from = int(clear.at)
			page.chars = int(clear.chars)
		else:
			page.to = int(clear.at)
			break
	var part := text.substr(int(page.from), int(page.to) - int(page.from))
	page.count = TextServerManager.get_primary_interface().string_get_character_breaks(part, "ja").size() if not part.is_empty() else 0
	return page


# 本文の位置つきの印（色の区間や制御文字）を、今の一枚の位置に直す。
# 一枚より前の印のうち、見た目を続けて変えるもの（色・大きさ・書体など）は、一枚の頭に置き直す。
static func _page_runs(runs: Array, page: Dictionary, colors: bool) -> Array:
	if int(page.from) == 0 and int(page.to) >= 0 and runs.all(func(run: Dictionary) -> bool: return int(run.at) <= int(page.to)):
		return runs
	var result := []
	for run: Dictionary in runs:
		var at := int(run.at)
		if at > int(page.to):
			break
		var moved := run.duplicate()
		if at < int(page.from):
			if not colors and String(run.get("name", "")) in ["block", "ruby", "p", "comment", "&"]:
				continue
			moved.at = 0
			if colors and not result.is_empty():
				result.pop_back()
		else:
			moved.at = at - int(page.from)
		result.append(moved)
	return result


# 文字毎に個別オブジェクト：描く文字ごとに、1文字ずつに掛ける効果（振り子・弾むなど）でずれた量を決める。
# 文字の番号（obj.index）は描く文字だけを数える。文字が出てからの秒数で、登場の効果も1文字ずつ掛かる。
static func _glyph_moves(track: Dictionary, pose: Dictionary, body: String, rate: float, authored: float, key_time: float,
		page: Dictionary, bands: Array, shot: Dictionary) -> Array:
	var text := String(pose.text)
	var breaks := TextServerManager.get_primary_interface().string_get_character_breaks(text, "ja")
	var times := Message.char_times(body, rate, authored) if rate > 0.0 else PackedFloat32Array()
	var moves := []
	var start := 0
	var order := 0
	for i in breaks.size():
		var piece := text.substr(start, breaks[i] - start)
		start = breaks[i]
		if piece == "\n":
			continue
		var global := int(page.chars) + i
		var appear := float(times[global]) if global < times.size() else 0.0
		var one := {"x": 0.0, "y": 0.0, "z": 0.0, "rotation": 0.0, "scale": 1.0, "opacity": 1.0, "aspect": 0.0,
			"rotation_x": 0.0, "rotation_y": 0.0}
		Moves.apply("text", track, one, maxf(key_time - appear, 0.0), _key_horizon(track) - appear, bands, shot, {"index": order})
		moves.append({"x": float(one.x), "y": float(one.y), "rotation": float(one.rotation), "scale": float(one.scale),
			"opacity": clampf(float(one.opacity), 0.0, 1.0), "aspect": float(one.aspect), "arrange": one.get("glyph_arrange", [])})
		order += 1
	return moves


# テキストの物の本文の <?…?> を動かす。obj の値はそのテキストの物の値（時刻・コマ・段など）。
static func _expand_script_text(track: Dictionary, pose: Dictionary, body: String, key_time: float, shot: Dictionary = {}) -> String:
	var context := {"options": {"text_object": true, "sound_object": str(track.get("id", ""))}}
	# obj.frame などをシーンのフレームレートで数える。
	if not shot.is_empty():
		context.shot = shot
	if track.get("start") is float or track.get("start") is int:
		context.start = float(track.start)
	if track.get("layer") is float or track.get("layer") is int:
		context.layer = int(track.layer) + 1
	var text_seed := hash(str(track.get("split_group", track.get("id", ""))))
	var values := ScriptControl.values_of(pose, maxf(key_time, 0.0), _key_horizon(track), text_seed, context)
	return ScriptControl.expand_text(body, values)


# 遊ぶ人の「文字の速さ」を掛け、遅くして終わりに間に合わないときは速める。
static func _text_rate(track: Dictionary, body: String, authored: float, scale: float) -> float:
	return Message.text_rate(track, body, authored, scale)


# テキスト・窓の物の設定（話し手・声・表情・キーの不可）を確かめる。
static func _text_object_problem(track: Dictionary, kind: String) -> String:
	var no_key: Array = TEXT_NO_KEY if kind == "text" else WINDOW_NO_KEY
	for prop: Variant in track.get("keys", {}):
		if prop in no_key:
			return "「%s」にはキーを打てません。" % str(prop)
	if kind == "message_window":
		for stray: String in ["speaker", "voice", "expressions"]:
			if track.has(stray):
				return "窓に「%s」は付けられません。" % stray
		return ""
	if not track.get("speaker", "") is String or not track.get("voice", "") is String:
		return "話し手と声の指定を確認してください。"
	var wait_problem := Message.text_problem(track)
	if not wait_problem.is_empty():
		return wait_problem
	var faces: Variant = track.get("expressions", {})
	if not faces is Dictionary:
		return "表情の指定を確認してください。"
	for target: Variant in faces:
		if not target is String or not faces[target] is String:
			return "切り替える立ち絵と表情を確認してください。"
	var motion_problem := LineMotion.problem(track)
	if not motion_problem.is_empty():
		return motion_problem
	var body: Variant = track.get("properties", {}).get("text", "")
	if not body is String:
		return "本文を確認してください。"
	return ""


# ---- GPU粒子の帯の「舞台の物から出す」「物に付いていく」（パーティクル拡張②④） ----

# 発生源（emitter.kind = "object" の target）と付いていく先（attach.target）の帯のID。空は「選んでいない」。
static func gpu_link_ids(track: Dictionary) -> Dictionary:
	var gpu: Variant = track.get("gpu")
	var settings: Dictionary = gpu if gpu is Dictionary else {}
	var emitter: Variant = settings.get("emitter", {})
	var attach: Variant = settings.get("attach", {})
	var source := ""
	if emitter is Dictionary and emitter.get("kind") == "object":
		source = String(emitter.get("target", ""))
	var follow := String(attach.get("target", "")) if attach is Dictionary else ""
	return {"object": source, "attach": follow, "is_object": emitter is Dictionary and emitter.get("kind") == "object"}


# 参照先を探す帯の一覧。子画面に分けた台本は、分ける前の帯の一覧を link_tracks に持つ。
static func _link_tracks(shot: Dictionary) -> Array:
	return shot.get("link_tracks", shot.get("tracks", []))


# 一覧から ID の帯を探す。無ければ空の辞書。
static func _find_track(tracks: Array, id: String) -> Dictionary:
	for track: Dictionary in tracks:
		if track.get("id") == id:
			return track
	return {}


# 台本の検査：参照する帯が同じ場面にあり、自分自身でなく、付いていける種類かを確かめる。
static func _gpu_link_problem(track: Dictionary, by_id: Dictionary) -> String:
	var ids := gpu_link_ids(track)
	for role: String in ["object", "attach"]:
		var id: String = ids[role]
		if id.is_empty():
			continue
		var label := "発生源の帯" if role == "object" else "付いていく先の帯"
		if id == track.id:
			return "帯「%s」の%sに、自分自身は選べません。" % [track.id, label]
		if not by_id.has(id):
			return "帯「%s」の%s「%s」がありません。" % [track.id, label, id]
		var other: Dictionary = by_id[id]
		if other.get("kind") not in GPU_ATTACH_KINDS:
			return "帯「%s」の%sには、位置を持つ物（立ち絵・フレーム・テキスト・粒子・演出の参照）を選んでください。" % [track.id, label]
	return ""


# 帯を消すと参照が切れる。編集画面は、使われている帯を消せないようにする。
static func gpu_link_uses(shot: Dictionary, id: String) -> bool:
	return shot.get("tracks", []).any(func(track: Dictionary) -> bool:
		if track.get("kind") != GPU_PARTICLE:
			return false
		var ids := gpu_link_ids(track)
		return ids.object == id or ids.attach == id)


# 発生源にできる物か（一枚絵かボーンの人物の立ち絵）。問題が無ければ空の文字。
static func gpu_object_problem(track: Dictionary, target: Dictionary) -> String:
	if not gpu_link_ids(track).is_object:
		return ""
	if String(gpu_link_ids(track).object).is_empty():
		return "発生源にする帯を選んでください。"
	if target.is_empty():
		return "発生源の帯「%s」がありません。" % gpu_link_ids(track).object
	var source := String(target.get("source", ""))
	if target.get("kind") != "portrait" or target.has("troop") or source.get_extension().to_lower() not in ["png", "json"]:
		return GPU_OBJECT_PROBLEM
	return ""


# 再生の1コマ：GPU粒子の帯が参照する帯を、描く側（canvas）が粒を作り直すときに使えるよう付ける。
# target は発生源の絵（object）か付いていく先、follow は object の帯が別に指定した付いていく先。
static func _gpu_link_frame(shot: Dictionary, track: Dictionary, frame: Dictionary) -> void:
	var ids := gpu_link_ids(track)
	var id: String = ids.object if ids.is_object else ids.attach
	if id.is_empty() and not ids.is_object:
		return
	var tracks := _link_tracks(shot)
	var link := {"target": _find_track(tracks, id), "target_opacity": 1.0, "hiding": false}
	if ids.is_object and not String(ids.attach).is_empty():
		link["follow"] = _find_track(tracks, ids.attach)
	frame["gpu_link"] = link


# 描く側が「消えていく写しを出せるか」を答える（帯・発生源の帯・付いていく先の帯 → 真偽）。指定が無ければ出せるとみなす。
static var _gpu_copy_check := Callable()


static func use_gpu_copy_check(check: Callable) -> void:
	_gpu_copy_check = check


# ワイプが始まった後は、発生源の立ち絵を描かない（GPU帯の中の「消えていく写し」が代わりに描く）。
# 帯が終わった後も、付ける先の人物は消えたままにする。写しの不透明度に、立ち絵のその時の不透明度を渡す。
static func _hide_wiped_objects(shot: Dictionary, at: float, duration: float, clock: Dictionary, waits: Dictionary,
		result: Dictionary) -> void:
	var tracks := _link_tracks(shot)
	for track: Dictionary in tracks:
		if track.get("kind") != GPU_PARTICLE or not track.get("gpu") is Dictionary:
			continue
		var ids := gpu_link_ids(track)
		var emitter: Variant = track.gpu.get("emitter", {})
		var wipe: Variant = emitter.get("wipe", {}) if emitter is Dictionary else {}
		if not ids.is_object or String(ids.object).is_empty() or not wipe is Dictionary or wipe.is_empty():
			continue
		var target := _find_track(tracks, ids.object)
		if not gpu_object_problem(track, target).is_empty():
			continue
		# 写しを出せないうちは、人物を消さない。
		var follow := {} if String(ids.attach).is_empty() else _find_track(tracks, ids.attach)
		if _gpu_copy_check.is_valid() and not _gpu_copy_check.call(track, target, follow):
			continue
		var band := {}
		for frame: Dictionary in result.gpu_particles:
			if frame.id == track.id and frame.has("gpu_link"):
				band = frame
		# ワイプが進む時刻（待ち・時間制御を適用した帯の中の秒）で判定し、写しと立ち絵の切り替えをそろえる。
		var offset: float = band.offset if not band.is_empty() \
			else _gpu_band_offset(shot, track, at, duration, clock, waits)
		if offset < float(wipe.get("start", 0.0)):
			continue
		# 立ち絵が別の子画面にあるときは、帯の値から不透明度を読む。
		var age := at - key_origin(target)
		var target_opacity := clampf(float(_track_pose(target, age).get("opacity", 1.0)), 0.0, 1.0)
		for portrait: Dictionary in result.portraits:
			if portrait.id == ids.object:
				# 同じ人物にワイプが2本あっても、隠す前の不透明度を使う。
				if not portrait.has("opacity_before_particles"):
					portrait["opacity_before_particles"] = clampf(float(portrait.pose.get("opacity", 1.0)), 0.0, 1.0)
				target_opacity = portrait.opacity_before_particles
				portrait.pose.opacity = 0.0
				portrait["hidden_by_particles"] = track.id
		if not band.is_empty():
			band.gpu_link.target_opacity = target_opacity
			band.gpu_link.hiding = true


# この場面に描く帯が無いとき（帯の終了後・別の子画面）の、GPU帯の中の時刻。始まる前は -INF。
static func _gpu_band_offset(shot: Dictionary, track: Dictionary, at: float, duration: float, clock: Dictionary,
		waits: Dictionary) -> float:
	var whole := shot.duplicate()
	whole.tracks = _link_tracks(shot)
	var start := float(track.start)
	var position := at if at >= start else float(waits.get(track.id, at))
	var timing := ObjectControl.time_controls(whole)
	if not timing.is_empty() and _time_controlled(track):
		position = ObjectControl.map_time(timing, Layers.of(whole, track), at, duration)
	if position < start:
		return -INF
	return Motion.key_time(track, position, clock) - key_origin(track)


# 付いていく先の帯の動き（その帯自身のキーだけ）を、GPU帯の時間の範囲で調べ、帯の元の道筋に足して position_keys にする。
# 帯の基準＝GPU帯の開始時の付ける先の姿勢。object の発生源は絵の帯の回転・拡大も帯に掛ける（絵の形に重ねる）。
# follow は object の帯に別の付いていく先があるときの帯（位置だけそちらに従う）。
# 戻り値：gpu（粒を作る設定）、anchor（帯の原点を置く舞台の行列。帯自身の回転・拡大より外側）、
# object（絵の左上を原点にするか）、source（発生源の PNG かボーンの人物の文書）、own_keys（帯の元の道筋）、problem（帯の問題）。
# object の帯には figure（帯の開始時の発生源の1コマ：source・pose・offset）も付ける。ボーンの人物の絵を作るのに使う。
static func gpu_linked(track: Dictionary, target: Dictionary, follow := {}) -> Dictionary:
	var gpu: Dictionary = track.get("gpu", {}).duplicate(true)
	var ids := gpu_link_ids(track)
	var own_keys: Array = gpu.get("position_keys", []) if gpu.get("position_keys") is Array else []
	var out := {"gpu": gpu, "anchor": Transform2D.IDENTITY, "object": bool(ids.is_object), "source": "",
		"own_keys": own_keys, "problem": gpu_object_problem(track, target)}
	var mover := target
	if ids.is_object and not String(ids.attach).is_empty() and ids.attach != target.get("id"):
		mover = follow
	if out.problem.is_empty() and not String(ids.attach).is_empty() and mover.is_empty():
		out.problem = "付いていく先の帯「%s」が、この場面の同じ範囲にありません。" % ids.attach
	if not out.problem.is_empty() or target.is_empty():
		return out
	if ids.is_object:
		out.source = String(target.get("source", ""))
	var attach: Dictionary = gpu.get("attach", {}) if gpu.get("attach") is Dictionary else {}
	var offset := Vector2.ZERO
	if not String(attach.get("target", "")).is_empty():
		offset = Vector2(float(attach.get("x", 0.0)), float(attach.get("y", 0.0)))
	var start := float(track.start)
	var end := float(track.end)
	var base := _track_pose(mover, start - key_origin(mover))
	var base_point := Vector2(float(base.get("x", 0.0)), float(base.get("y", 0.0)))
	var target_linear := Transform2D.IDENTITY
	if ids.is_object:
		var shape := _track_pose(target, start - key_origin(target))
		out["figure"] = {"source": out.source, "pose": shape, "offset": start - key_origin(target)}
		target_linear = Transform2D(deg_to_rad(float(shape.get("rotation", 0.0))), Vector2.ONE * float(shape.get("scale", 1.0)), 0.0, Vector2.ZERO)
	out.anchor = Transform2D(target_linear.x, target_linear.y, base_point + offset)
	# 舞台の動き → 帯の単位：付ける先（object のとき）と帯自身の、開始時の回転・拡大を戻す。
	var own := _track_pose(track, start - key_origin(track))
	var band_linear := Transform2D(deg_to_rad(float(own.get("rotation", 0.0))), Vector2.ONE * float(own.get("scale", 1.0)), 0.0, Vector2.ZERO)
	var linear := target_linear * band_linear
	if absf(linear.determinant()) < 1e-6:
		return out
	var to_band := linear.affine_inverse()
	var keys := []
	for local: float in _gpu_path_times(start - key_origin(track), end - key_origin(track), own_keys):
		var pose := _track_pose(mover, local + key_origin(track) - key_origin(mover))
		var moved := to_band.basis_xform(Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0))) - base_point)
		if not own_keys.is_empty():
			moved += Gpu.path_at(own_keys, local)[0]
		keys.append([local, clampf(moved.x, -100000.0, 100000.0), clampf(moved.y, -100000.0, 100000.0)])
	gpu["position_keys"] = keys
	return out


# 付いていく道筋を調べる時刻（帯の中の秒）：1/30 秒ごとの時刻と、帯の元の道筋のキーの時刻。MAX_KEYS 個まで。
static func _gpu_path_times(first: float, last: float, own_keys: Array) -> Array[float]:
	var span := maxf(last - first, 0.0)
	var count := mini(int(ceilf(span / GPU_ATTACH_STEP)) + 1, maxi(2, Gpu.MAX_KEYS - own_keys.size()))
	var all: Array[float] = []
	for i in count:
		all.append(first + (span * float(i) / float(count - 1) if count > 1 else 0.0))
	for key: Array in own_keys:
		all.append(float(key[0]))
	all.sort()
	var times: Array[float] = []
	for t: float in all:
		if t >= 0.0 and t <= 36000.0 and (times.is_empty() or t - times.back() > 1e-6):
			times.append(t)
	if times.size() <= Gpu.MAX_KEYS:
		return times
	# 元の道筋のキーが多くて収まらないときは、全体を同じ間隔で調べ直す。
	var even: Array[float] = []
	for i in Gpu.MAX_KEYS:
		even.append(lerpf(times[0], times.back(), float(i) / float(Gpu.MAX_KEYS - 1)))
	return even


# この立ち絵を消すと発生元が失われるため、先に使用中の粒子帯を確認する。
static func bone_emitter_uses(shot: Dictionary, portrait_id: String) -> bool:
	return shot.get("tracks", []).any(func(track: Dictionary) -> bool:
		var link: Variant = track.get("bone_emitter")
		return link is Dictionary and link.get("portrait") == portrait_id)


# 再生側と試験は、同じ立ち絵の値と出生時刻のキャッシュを使う。
static func bone_origins(load_rig: Callable) -> BoneEmitters.Origins:
	return BoneEmitters.origins(load_rig, _bone_portrait_pose)


static func _bone_portrait_pose(portrait: Dictionary, at: float) -> Dictionary:
	var elapsed := at - key_origin(portrait)
	var pose := _track_pose(portrait, elapsed)
	pose.offset = elapsed
	var drivers := expression_axes(pose)
	if not pose.expression_motion.is_empty():
		drivers.push_front({"clip": pose.expression_motion, "progress": pose.expression_progress})
	pose.bone_expression_drivers = drivers
	return pose


# 本数は整数だけを許し、旧作品や無効化した帯は従来の描画へ渡す。

# 動画の欄。stream は元の動画（GoZen で読む）か、取り込みで作った .ogv。未指定（stream が無い・空）の動画帯も正しい。
static func valid_video_stream(video: Dictionary) -> bool:
	var stream: Variant = video.get("stream", "")
	if not stream is String:
		return false
	if stream.is_empty():
		return true
	var extension: String = stream.get_extension().to_lower()
	return (extension == "ogv" or (extension != "gif" and MediaImport.INPUT_FORMATS.has(extension))) \
		and _num(video.get("width")) and _num(video.get("height")) \
		and video.width >= 1 and video.height >= 1 and video.width <= 3840 and video.height <= 1920 \
		and _num(video.get("fps")) and video.fps > 0.0 and video.fps <= 1000.0 and video.get("alpha", false) is bool

static func valid_trail(value: Variant) -> bool:
	if not value is Dictionary or value.size() != TRAIL_DEFAULT.size():
		return false
	var count: Variant = value.get("count")
	var interval: Variant = value.get("interval")
	var opacity: Variant = value.get("opacity")
	return (_num(count) and count == floorf(count) and count >= 0 and count <= TRAIL_MAX_PER_TRACK
		and _num(interval) and interval >= TRAIL_INTERVAL_MIN and interval <= TRAIL_INTERVAL_MAX
		and _num(opacity) and opacity >= 0.0 and opacity <= 1.0)


# 立ち絵の現在と過去で、動きや表情の切替、補間を共通にする。
static func _track_pose(track: Dictionary, key_time: float) -> Dictionary:
	var kind: String = track.kind
	var pose := _track_channels(track)
	pose.merge(track.get("properties", {}), true)
	var dormant := _video_audio_dormant(track)
	if dormant:
		pose.erase("volume")
		pose.erase("pan")
	if kind == "portrait" and track.has("expression_parameters"):
		pose.expression_parameters = track.expression_parameters
	for prop: String in track.get("keys", {}):
		if MASK_CHANNELS.has(prop) or (dormant and prop in ["volume", "pan"]):
			continue
		var keys: Array = track.keys[prop]
		if keys.is_empty():
			continue
		if is_discrete_channel(prop, pose[prop]):
			var previous := step_key(keys, key_time)
			if not previous.is_empty():
				pose[prop] = previous[1]
				if prop == "clip":
					pose["clip_offset"] = key_time - float(previous[0])
		else:
			pose[prop] = Motion.sample(keys, key_time, track.get("split_group", track.id), track.keys, prop, track)
	if pose.get("color") is String:
		pose["color"] = Color(pose.color)
	if pose.get("outline_color") is String:
		pose["outline_color"] = Color(pose.outline_color)
	if pose.get("figure_outline_color") is String:
		pose["figure_outline_color"] = Color(pose.figure_outline_color)
	for color_key: String in ["name_plate_color", "border_color"]:
		if pose.get(color_key) is String:
			pose[color_key] = Color(pose[color_key])
	return pose


# 同じ帯を分割しても、過去の指定時刻にある分割前半へ戻る。
static func _trail_source(shot: Dictionary, track: Dictionary, at: float) -> Dictionary:
	if at >= float(track.start):
		return track
	if track.has("split_group"):
		for earlier: Dictionary in shot.tracks:
			if (earlier.get("split_group") == track.split_group and earlier.kind == track.kind
					and at >= float(earlier.start) and at < float(earlier.end)):
				return earlier
	return {}


# 再生履歴を参照せず、過去の時刻・素材・マスクを古い順に並べる。
static func _attach_trails(shot: Dictionary, track: Dictionary, at: float, frame: Dictionary) -> void:
	var options: Variant = track.trail
	if not valid_trail(options) or options.count == 0 or options.opacity == 0.0:
		return
	var previous := []
	var count := int(options.count)
	for index in range(count, 0, -1):
		var when := at - float(options.interval) * index
		var source := _trail_source(shot, track, when)
		if source.is_empty():
			continue
		var fade := float(options.opacity) * float(count - index + 1) / float(count)
		var local := when - key_origin(source)
		var pose := _track_pose(source, local)
		# 過去の時刻の採時では効果音を集めない（#2673 段階7e）。
		var heard: Variant = ScriptSound.hold()
		Moves.apply(track.kind, source, pose, local, _key_horizon(source), [], shot)
		ScriptSound.restore(heard)
		# 残像も同じ時刻の標準描画で描く（グループ制御は今まで通り残像には掛けない）。
		var extra := standard_extra(track.kind, pose)
		if extra != Transform2D.IDENTITY:
			pose.draw_transform = extra
		var key := [track.id, index]
		if track.kind == COMPOSITION:
			var item := []
			_sample_composition(source, when, local, pose, item)
			if item.is_empty():
				continue
			item[0].trail_key = key
			item[0].opacity = float(item[0].opacity) * fade
			previous.append(item[0])
		else:
			var ghost := {"id": track.id, "source": source.get("source", ""), "offset":local, "pose":pose,
				"track": source, "mask":_sample_mask(source, local), "blend":source.get("blend", "normal"),
				"trail_key":key, "trail_fade":fade}
			if source.has("frame"):
				ghost.portrait_frame = source.frame.duplicate()
			previous.append(ghost)
	if not previous.is_empty():
		frame.trails = previous


# モーションブラー（AviUtl2）：少し前の時刻の物を重ねて、動いた跡をぼかす。間隔はコマ数（シーンのフレームレートで数える）、分解能は重ねる数。
# 残像を切ると、重ねた絵が同じ重さで混ざるように、古い物ほど濃く、今の物を薄く重ねる（下から k 番目を 1/k の濃さ）。
# 残像を入れると、今の物はそのままで、古い物ほど薄い跡を後ろに残す。重ねた絵は残像の仕組み（frame.trails）で描く。
static func _attach_motion_blur(shot: Dictionary, track: Dictionary, at: float, frame: Dictionary, bands: Array) -> bool:
	var found := {}
	var listed: Array = track.get("attached_effects", []).duplicate() if track.get("attached_effects") is Array else []
	listed.append_array(bands)
	for item: Variant in listed:
		if item is Dictionary and item.get("kind") == FilterObjects.EFFECT and item.get("enabled") == true \
				and item.get("filter_name") == "モーションブラー":
			found = item
	if found.is_empty():
		return false
	var count := clampi(int(Moves.number(found, "filter_15_02")), 1, MOTION_BLUR_MAX)
	var span := Moves.number(found, "filter_15_01") / Moves.scene_fps(shot)
	if span <= 0.0:
		return false
	var afterimage := bool(Moves.option(found, "残像"))
	var ghosts := []
	for index in range(count, 0, -1):
		var when := at - span * float(index) / count
		var source := _trail_source(shot, track, when)
		if source.is_empty():
			continue
		var local := when - key_origin(source)
		var pose := _track_pose(source, local)
		var heard: Variant = ScriptSound.hold()
		Moves.apply(track.kind, source, pose, local, _key_horizon(source), bands, shot)
		ScriptSound.restore(heard)
		var extra := standard_extra(track.kind, pose)
		if extra != Transform2D.IDENTITY:
			pose.draw_transform = extra
		var layer := count - index + 1
		var fade := 1.0 - float(index) / float(count + 1) if afterimage else 1.0 / float(layer)
		var ghost := {"id": track.id, "source": source.get("source", ""), "offset": local, "pose": pose,
			"track": source, "mask": _sample_mask(source, local), "blend": source.get("blend", "normal"),
			"trail_key": [track.id, "motion_blur", index], "trail_fade": fade}
		if source.has("frame"):
			ghost.portrait_frame = source.frame.duplicate()
		ghosts.append(ghost)
	if ghosts.is_empty():
		return false
	if not afterimage:
		frame.pose.opacity = float(frame.pose.get("opacity", 1.0)) / float(ghosts.size() + 1)
	var previous: Array = frame.get("trails", [])
	previous.append_array(ghosts)
	frame.trails = previous
	return true


# 分割済みの帯でも、繰り返し範囲は元の帯を読み始めた位置から求める。
static func composition_loop_start(track: Dictionary) -> float:
	if track.has("source_clock"):
		return float(track.source_clock[1])
	return float(track.get("source_in", 0.0))


static func _valid_composition_loop(track: Dictionary, length: float) -> bool:
	var finish := float(track.get("loop_end", length))
	return finish <= length and finish > composition_loop_start(track)


# 親の帯の有効範囲と、子の読み始めを描画・停止検索で共有する。
static func composition_window(track: Dictionary) -> Dictionary:
	var length := float(track.shot.duration)
	var begin := composition_loop_start(track) if track.get("loop", false) else 0.0
	var finish := float(track.get("loop_end", length)) if track.get("loop", false) else length
	var source_clock: Array = track.get("source_clock", [track.start, track.get("source_in", 0.0)])
	return {"start": float(track.start), "end": float(track.end), "origin": float(source_clock[0]),
		"source_in": float(source_clock[1]), "begin": begin, "finish": finish,
		"period": finish - begin if track.get("loop", false) else 0.0}


# 周回の境界は親時刻で比較し、割り算で生じた丸めずれを補う。
static func composition_cycle(window: Dictionary, at: float) -> int:
	var period: float = window.period
	if period <= 0.0:
		return 0
	var origin: float = window.origin
	var cycle := floori((at - origin) / period)
	if at < origin + cycle * period:
		return cycle - 1
	if at >= origin + (cycle + 1) * period:
		return cycle + 1
	return cycle


# 子の再生位置は親の帯から直接求める。繰り返す帯は範囲の頭へ戻る。
static func _sample_composition(track: Dictionary, at: float, key_time: float, pose: Dictionary, output: Array,
		branch := {}) -> void:
	var child: Variant = track.get("shot")
	if track.has("shot_ref") or not child is Dictionary or not _num(child.get("duration")) or not _valid_source_in(track):
		return
	var length := float(child.duration)
	var looping: bool = track.get("loop", false)
	var independent: bool = looping and track.get("run_during_wait", false) and not branch.get("sync", false)
	var sample_time := key_time + key_origin(track) if independent else at
	var local_time := _media_time(track, sample_time)
	var cycle := 0
	if branch.get("sync", false):
		var window: Dictionary = branch.window
		cycle = composition_cycle(window, sample_time)
		local_time = (sample_time - (float(window.origin) + cycle * float(window.period))) + float(window.source_in)
	elif looping and _valid_composition_loop(track, length):
		var begin := composition_loop_start(track)
		local_time = begin + fposmod(local_time - begin, float(track.get("loop_end", length)) - begin)
	if local_time >= 0.0 and local_time < length:
		var frame := {"id": track.id, "shot": child, "time": local_time, "opacity": clampf(float(pose.opacity), 0.0, 1.0),
			"mask": _sample_mask(track, key_time), "blend": track.get("blend", "normal"),
			"placement": composition_placement(pose), "outline": figure_outline(pose)}
		if track.has("split_group"):
			frame.playback_id = track.split_group
		if not branch.is_empty():
			frame.scene_branch = branch.node
			frame.scene_segment = [track.id, str(cycle) if looping else ""]
		if independent:
			frame.independent_clock = true
		output.append(frame)


# 色が透明な帯は、太さの設定が残っていても追加の描画面を使わない。
static func figure_outline(pose: Dictionary) -> Dictionary:
	var width := float(pose.get("figure_outline_size", 0.0))
	var color: Color = pose.get("figure_outline_color", Color.TRANSPARENT)
	return {"width": width, "color": color} if width > 0.0 and color.a > 0.0 else {}


# 子の座標を、子の中心を回転・拡大の支点として親の舞台へ写す。
static func composition_placement(pose: Dictionary) -> Transform2D:
	var result := Transform2D(deg_to_rad(float(pose.rotation)), Vector2.ONE * float(pose.scale),
		0.0, Vector2(pose.x, pose.y))
	result.origin -= result.basis_xform(STAGE_SIZE * 0.5)
	return draw_transform(pose) * result


# 項目の欄だけで単位を変える物か（保存は倍と 0〜1、欄は AviUtl2 と同じ % と透明度）。
static func shown_converted(kind: Variant, prop: String) -> bool:
	return prop in ["scale", "opacity"] and (kind in STANDARD_DRAW_KINDS or kind == GROUP_CONTROL)


# 項目の欄の名前。単位を変える項目は AviUtl2 の名前（拡大率・透明度）にする。
static func row_caption(kind: Variant, prop: String, fallback: String) -> String:
	return STANDARD_DRAW_FIELDS[prop][0] if shown_converted(kind, prop) else fallback


# 保存の値 → 欄に見せる値。拡大率は倍を %、透明度は 100 −（不透明度 × 100）。
static func shown_value(kind: Variant, prop: String, stored: float) -> float:
	if not shown_converted(kind, prop):
		return stored
	return stored * 100.0 if prop == "scale" else (1.0 - stored) * 100.0


# 欄に入れた値 → 保存の値。
static func stored_value(kind: Variant, prop: String, shown: float) -> float:
	if not shown_converted(kind, prop):
		return shown
	return shown / 100.0 if prop == "scale" else 1.0 - shown / 100.0


# 保存の範囲 [最小, 最大, きざみ] を欄の範囲へ。透明度は向きが逆になるので入れ替える。
static func shown_limits(kind: Variant, prop: String, limits: Array[float]) -> Array[float]:
	if not shown_converted(kind, prop):
		return limits
	var a := shown_value(kind, prop, limits[0])
	var b := shown_value(kind, prop, limits[1])
	return [minf(a, b), maxf(a, b), 0.001 if kind == GROUP_CONTROL and prop == "scale" else 0.01]


# 標準描画で足した項目の保存の範囲 [最小, 最大, きざみ]。足した項目でなければ空。
static func standard_limits(kind: Variant, prop: String) -> Array[float]:
	if kind not in STANDARD_DRAW_KINDS or not STANDARD_DRAW_LIMITS.has(prop) or CHANNELS.get(kind, {}).has(prop):
		return []
	var bounds: Vector2 = STANDARD_DRAW_LIMITS[prop]
	return [bounds.x, bounds.y, 0.0001 if prop == "scale" else 0.01]


# 標準描画で足した変形（無ければ単位行列）。立ち絵・コマ送り・背景・演出の参照が使う。
static func draw_transform(pose: Dictionary) -> Transform2D:
	return pose.get("draw_transform", Transform2D.IDENTITY)


# AviUtl2 の標準描画の行列。物の基準点 pivot を原点とする「元の大きさの座標」を舞台へ写す。
# 順番：中心をずらす → 縦横比と拡大率 → X軸回転 → Y軸回転 → Z軸回転 → 位置 → Z の奥行き。
# X/Y軸回転は正面から見た平行投影（遠近の歪みは付けない）。中心Zは回転の支点の奥行き。
# 回転の向き（正の値でどちらへ倒れるか）と縦横比の向きは実機で未確認。
static func standard_matrix(pivot: Vector2, pose: Dictionary) -> Transform2D:
	var scale := float(pose.get("scale", 1.0))
	var aspect := clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0)
	var stretch := Vector2(1.0 - maxf(aspect, 0.0) / 100.0, 1.0 + minf(aspect, 0.0) / 100.0) * scale
	var center := Vector2(float(pose.get("center_x", 0.0)), float(pose.get("center_y", 0.0)))
	var depth_center := float(pose.get("center_z", 0.0)) * scale
	var a := deg_to_rad(float(pose.get("rotation_x", 0.0)))
	var b := deg_to_rad(float(pose.get("rotation_y", 0.0)))
	# 点 (u, v, -中心Z) を X軸、Y軸の順に回してから、奥行きを捨てて画面へ写す。
	var tilt := Transform2D(Vector2(cos(b), 0.0), Vector2(sin(a) * sin(b), cos(a)),
		Vector2(-depth_center * cos(a) * sin(b), depth_center * sin(a)))
	var z := float(pose.get("z", 0.0))
	var depth := STANDARD_DEPTH_FOCUS / maxf(1.0, STANDARD_DEPTH_FOCUS + z)
	var perspective := Transform2D(0.0, Vector2.ONE * depth, 0.0, STAGE_SIZE * 0.5) \
		* Transform2D(0.0, -STAGE_SIZE * 0.5)
	return perspective * Transform2D(deg_to_rad(float(pose.get("rotation", 0.0))), pivot) * tilt \
		* Transform2D(0.0, stretch, 0.0, Vector2.ZERO) * Transform2D(0.0, -center)


# 種類ごとの描き方が既に行う変形（位置・Z軸回転・拡大率）に、標準描画の残りを足す行列。
# 全部既定値なら単位行列を返し、今までと同じ描き方のままにする。
static func standard_extra(kind: String, pose: Dictionary) -> Transform2D:
	if kind not in STANDARD_DRAW_KINDS:
		return Transform2D.IDENTITY
	var native := kind in ["background", "portrait", FRAME_CLIP, COMPOSITION]
	var changed := false
	for prop: String in ["z", "center_x", "center_y", "center_z", "rotation_x", "rotation_y", "aspect"]:
		changed = changed or float(pose.get(prop, 0.0)) != 0.0
	if not native:
		changed = changed or float(pose.get("rotation", 0.0)) != 0.0 or float(pose.get("scale", 1.0)) != 1.0
	if not changed:
		return Transform2D.IDENTITY
	var pivot := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	if kind == "background":
		# 背景の x / y は左上。回転と拡大は絵の中心で行う。
		pivot += STAGE_SIZE * float(pose.get("scale", 1.0)) * 0.5
	elif kind == "message_window":
		pivot += Vector2(float(pose.get("width", 0.0)), float(pose.get("height", 0.0))) * 0.5
	var own := Transform2D.IDENTITY
	if native:
		own = Transform2D(deg_to_rad(float(pose.get("rotation", 0.0))), Vector2.ONE * float(pose.get("scale", 1.0)),
			0.0, pivot)
	else:
		own = Transform2D(0.0, pivot)
	if absf(own.determinant()) <= 0.0:
		return Transform2D.IDENTITY
	return standard_matrix(pivot, pose) * own.affine_inverse()


# マスクだけの曲線を親の帯の時刻で引く。PNGのぼかしは画像の透過を使う。
static func _sample_mask(track: Dictionary, offset: float) -> Dictionary:
	var saved: Variant = track.get("mask")
	if not saved is Dictionary or not saved.get("enabled", true):
		return {}
	var mask := MASK_DEFAULTS.duplicate()
	for field: String in mask:
		mask[field] = saved.get(field, mask[field])
	var key_map: Dictionary = track.get("keys", {})
	for channel: String in MASK_CHANNELS:
		var field := channel.trim_prefix("mask_")
		if mask.kind == "png_alpha" and channel == "mask_feather":
			mask[field] = 0.0
		else:
			var keys: Array = key_map.get(channel, [])
			mask[field] = float(mask[field]) if keys.is_empty() else Motion.sample(keys, offset, track.get("split_group", track.id), key_map, channel, track)
	return mask


# 表示先ごとに、同時に生きる粒を少し上回る数だけ出生を保存する。

# 粒子連鎖の深さと、現在時刻を求めるために調べる粒数の上限を返す。
static func particle_followup_plan(shot: Dictionary) -> Dictionary:
	return Followups.plan(shot.get("tracks", []), particle_longest_lifetime)


# 他の帯の描画が終わった後でも、子の横縦位置は出生時の親から求める。
static func _sample_followups(shot: Dictionary, at: float, result: Dictionary, origins: BoneEmitters.Origins,
		clock: Dictionary, timeline: Clock.BirthTimeline) -> void:
	var plan := particle_followup_plan(shot)
	var payloads := {}
	if plan.problem.is_empty():
		payloads = _followup_payloads(plan, at, shot, origins, clock, timeline)
	for frame: Dictionary in result.particles:
		if not frame.track.has("followup"):
			continue
		var payload: Dictionary = payloads.get(frame.id, {})
		frame.followup = payload
		if payload.has("key_time") and frame.offset != payload.key_time:
			frame.offset = payload.key_time
			frame.pose = _track_pose(frame.track, payload.key_time)
		frame.erase("space")
		frame.erase("anchor")
		if payload.get("space", "camera") != "camera":
			frame.space = payload.space
			if payload.space == "battle":
				frame.anchor = payload.anchor
				result["has_battle_particles"] = true


# 親の元の出生から追い、表示順とは独立に浅い段から新しい粒を作る。
static func _followup_payloads(plan: Dictionary, at: float, shot: Dictionary, origins: BoneEmitters.Origins,
		clock: Dictionary, timeline: Clock.BirthTimeline) -> Dictionary:
	var births := {}
	var states := {}
	var clocks := {}
	var times := {}
	for root: String in plan.roots:
		var track: Dictionary = plan.tracks[root]
		var schedule := BoneEmitters.BirthClock.new(timeline, track) if timeline != null else null
		var now := Motion.key_time(track, at, clock)
		clocks[root] = schedule
		times[root] = now
		var state := _followup_timed_state(track, schedule)
		states[root] = state
		var records := []
		var attached := track.has("bone_emitter")
		var series: BoneEmitters.Series = origins.resolve(shot, track) if attached and origins != null else null
		if not attached or series != null:
			var timed := {"emitter": track.emitter, "start": state.start, "end": state.end}
			for event: Array in Followups.root_births(timed, state.origin, now - float(plan.roots[root]), now):
				var point: Variant = null
				if attached:
					point = series.at(event[0]) if schedule == null else schedule.at(series, event[0])
				if not attached or point != null:
					records.append(_followup_birth(state, event[0], event[1], point))
		births[root] = records
	var payloads := {}
	var ends := {}
	for node: Dictionary in plan.ordered:
		var track: Dictionary = plan.tracks[node.id]
		var parent: Dictionary = plan.tracks[node.link.parent]
		var schedule: BoneEmitters.BirthClock = clocks[node.root]
		var now: float = times[node.root]
		var state := _followup_timed_state(track, schedule, true)
		states[node.id] = state
		var children := []
		var earliest := maxf(state.start, now - float(plan.windows[node.id]))
		var when_dying: bool = node.link.on == "death"
		var removals: Dictionary = ends.get(parent.id, {})
		if when_dying:
			ends[parent.id] = removals
		for record: Dictionary in births[parent.id]:
			var time: float = record.birth
			var pos: Vector2 = record.point
			if when_dying:
				if time + float(record.life) < earliest:
					continue
				if not removals.has(record.ordinal):
					removals[record.ordinal] = _followup_death(states[parent.id], record, minf(states[parent.id].end, now))
				var death: Dictionary = removals[record.ordinal]
				if death.is_empty() or float(death.time) >= states[parent.id].end:
					continue
				time = death.time
				pos = death.point
			if time < earliest or time >= state.end or time > now:
				continue
			for i in int(node.link.count):
				children.append(_followup_birth(state, time, Followups.child_ordinal(record.ordinal, i), pos))
		births[node.id] = children
		if at < float(track.start) or at > float(track.end):
			continue
		var root: Dictionary = plan.tracks[node.root]
		var payload := {"points":PackedVector3Array(), "ages":[], "sizes":[], "space":root.get("space", "camera"),
			"key_time":now - float(state.origin)}
		if payload.space == "battle":
			payload.anchor = root.anchor.duplicate()
		for record: Dictionary in children:
			var elapsed := now - float(record.birth)
			if elapsed >= float(record.life):
				continue
			var pos: Variant = _followup_position(state, record, elapsed)
			if pos == null:
				continue
			var age := elapsed / float(record.life)
			payload.points.append(Vector3(pos.x, pos.y, 1.0 - age))
			payload.ages.append(age)
			payload.sizes.append(record.scale)
		payloads[node.id] = payload
	return payloads


# 連鎖全体で根の時計を使い、子の帯の開始と終了もその時計に移す。
static func _followup_timed_state(track: Dictionary, schedule: BoneEmitters.BirthClock, child := false) -> Dictionary:
	var state := _followup_state(track)
	state.start = float(track.start) if schedule == null else schedule.band_time(float(track.start))
	state.end = float(track.end) if schedule == null else schedule.band_time(float(track.end))
	if child and schedule != null:
		state.origin = schedule.band_time(state.origin)
	return state


# 消す壁があるときは寿命より早い接触も調べ、同じ元粒の消滅を複数の子で使う。
static func _followup_death(state: Dictionary, record: Dictionary, end: float) -> Dictionary:
	var birth: float = record.birth
	var life: float = record.life
	var elapsed := minf(end - birth, life)
	if elapsed < life and not state.removes:
		return {}
	var contact := {}
	var point: Variant = _followup_position(state, record, elapsed, contact if state.removes else null)
	if not contact.is_empty():
		return {"time":birth + float(contact.time), "point":contact.point}
	return {"time":birth + life, "point":point} if elapsed >= life else {}


# 共通の粒子と同じ初速・重力・風・衝突を使う。段の中で共通な量は一度だけ求める。
static func _followup_state(track: Dictionary) -> Dictionary:
	var emitter: Dictionary = track.emitter
	var emission: Dictionary = emitter.get("emission", {})
	var acceleration := Vector2.DOWN * float(emitter.gravity)
	var wind := float(emitter.get("wind_strength", 0.0))
	if wind > 0.0:
		acceleration += Vector2.from_angle(deg_to_rad(float(emitter.get("wind_angle", 0.0)) - 90.0)) * wind
	var base: Dictionary = track.get("properties", {})
	var keys: Dictionary = track.get("keys", {})
	var segments := ParticleCollision.prepare(emitter.get("colliders", []))
	return {"emitter":emitter, "seed":int(emitter.seed), "origin":key_origin(track),
		"position":Vector2(base.get("x", CHANNELS.particle.x), base.get("y", CHANNELS.particle.y)),
		"key_x":keys.get("x", []), "key_y":keys.get("y", []),
		"track_id":track.get("split_group", track.id), "track":track,
		"removes":segments.any(func(segment: Dictionary) -> bool: return segment.response == "remove"),
		"acceleration":acceleration, "drag":float(emitter.get("drag", 0.0)),
		"direction":deg_to_rad(float(emitter.angle)) - PI * 0.5, "spread":deg_to_rad(float(emitter.spread)),
		"emission":emission, "axes":Emission.basis(emission) if not emission.is_empty() else Transform2D.IDENTITY,
		"segments":segments,
		"life_variation":particle_variation_range(emitter, "lifetime"),
		"speed_variation":particle_variation_range(emitter, "speed"),
		"size_variation":particle_variation_range(emitter, "size")}


static func _followup_birth(state: Dictionary, time: float, ordinal: int, parent_position: Variant = null) -> Dictionary:
	var emitter: Dictionary = state.emitter
	var seed: int = state.seed
	var point: Vector2 = state.position if parent_position == null else parent_position
	if parent_position == null:
		var at := time - float(state.origin)
		if not state.key_x.is_empty():
			point.x = Motion.sample(state.key_x, at, state.track_id, {"x": state.key_x, "y": state.key_y}, "x", state.track)
		if not state.key_y.is_empty():
			point.y = Motion.sample(state.key_y, at, state.track_id, {"x": state.key_x, "y": state.key_y}, "y", state.track)
	if not state.emission.is_empty():
		point += Emission.offset(state.emission, state.axes, ordinal, seed)
	var angle := float(state.direction) + (_particle_scatter(ordinal, seed) - 0.5) * float(state.spread)
	var speed := float(emitter.speed) * _variation_factor(state.speed_variation, ordinal, seed, _VARIATION_SPEED_SALT)
	return {"birth":time, "point":point, "velocity":Vector2.from_angle(angle) * speed, "ordinal":ordinal,
		"life":_particle_varied_lifetime(float(emitter.lifetime), state.life_variation, ordinal, seed),
		"scale":_variation_factor(state.size_variation, ordinal, seed, _VARIATION_SIZE_SALT)}


static func _followup_position(state: Dictionary, record: Dictionary, elapsed: float, removal: Variant = null) -> Variant:
	if state.segments.is_empty() and float(state.drag) == 0.0:
		return (record.point as Vector2) + (record.velocity as Vector2) * elapsed \
			+ (state.acceleration as Vector2) * (elapsed * elapsed * 0.5)
	return ParticleCollision.position(record.point, record.velocity, state.acceleration, elapsed, state.segments, state.drag, removal)


class ParticleBirths:
	var _snapshot: Array = []
	var _ordinals := PackedInt64Array()
	var _origins := PackedVector2Array()
	var _directions := PackedVector2Array()
	var _segments: Array = []

	# 編集画面では辞書の中身も変わるので、前回の設定を独立した写しと照合する。
	# 同じコマで出生や軌跡が変わったときは、描画側にも知らせる。
	func update_track(track: Dictionary, longest_lifetime := -1.0) -> bool:
		var emitter: Dictionary = track.emitter
		var window: float = emitter.lifetime if longest_lifetime < 0.0 else longest_lifetime
		var properties: Dictionary = track.get("properties", {})
		var keys: Dictionary = track.get("keys", {})
		var origin := Vector2(properties.get("x", CHANNELS.particle.x), properties.get("y", CHANNELS.particle.y))
		var current := [emitter, origin, keys.get("x", []), keys.get("y", []), window]
		if current == _snapshot:
			return false
		_snapshot = current.duplicate(true)
		_segments = ParticleCollision.prepare(emitter.get("colliders", []))
		var capacity := ceili(float(emitter.rate) * window) + 2
		_ordinals.resize(capacity)
		_ordinals.fill(-1)
		_origins.resize(capacity)
		_directions.resize(capacity)
		return true


# 粒子が生まれた時刻に発生位置を読み、再生履歴や戦闘の乱数なしで現在の座標を求める。
static func particle_points(frame: Dictionary, cache: ParticleBirths = null, ages: Variant = null,
		size_factors: Variant = null) -> PackedVector3Array:
	var track: Dictionary = frame.track
	if ages != null:
		ages.clear()
	if size_factors != null:
		size_factors.clear()
	if frame.has("followup"):
		var birth_data: Dictionary = frame.followup
		if ages != null:
			ages.assign(birth_data.get("ages", []))
		if size_factors != null:
			size_factors.assign(birth_data.get("sizes", []))
		var points: PackedVector3Array = birth_data.get("points", PackedVector3Array())
		var opacity := clampf(float(frame.pose.opacity), 0.0, 1.0)
		if opacity < 1.0:
			points = points.duplicate()
			for i in points.size():
				points[i].z *= opacity
		return points
	var attached := track.has("bone_emitter")
	var bone_origin: BoneEmitters.Series = frame.get("bone_origin")
	var birth_clock: BoneEmitters.BirthClock = frame.get("bone_birth_clock")
	if attached and bone_origin == null:
		return PackedVector3Array()
	var emitter: Dictionary = track.emitter
	var age: float = frame.offset
	var rate: float = emitter.rate
	var base_lifetime: float = emitter.lifetime
	var life_range := particle_variation_range(emitter, "lifetime")
	var speed_range := particle_variation_range(emitter, "speed")
	var size_range := particle_variation_range(emitter, "size") if size_factors != null else Vector2.ZERO
	var vary_lifetime := life_range != Vector2.ZERO
	var vary_speed := speed_range != Vector2.ZERO
	var vary_size := size_range != Vector2.ZERO
	var longest := maxf(0.1, base_lifetime * (1.0 + life_range.y * 0.01)) if vary_lifetime else base_lifetime
	var seed := int(emitter.seed)
	var first := maxi(0, floori((age - longest) * rate + 1e-7) + 1)
	var last := floori(age * rate + 1e-7)
	var points := PackedVector3Array()
	var regular := maxi(0, last - first + 1) if emitter.get("continuous", true) else 0
	var bursts: Array[Vector2i]
	if vary_lifetime:
		bursts = Bursts.living(emitter, age, longest, _varied_burst_is_alive.bind(age, base_lifetime, life_range, seed))
	else:
		bursts = Bursts.living(emitter, age)
	points.resize(regular + bursts.size())
	var pose: Dictionary = frame.pose
	var base: Dictionary = track.get("properties", {})
	var keys: Dictionary = track.get("keys", {})
	var key_x: Array = keys.get("x", [])
	var key_y: Array = keys.get("y", [])
	var origin := Vector2(base.get("x", CHANNELS.particle.x), base.get("y", CHANNELS.particle.y))
	var acceleration := Vector2.DOWN * float(emitter.gravity)
	var wind := float(emitter.get("wind_strength", 0.0))
	if wind > 0.0:
		acceleration += Vector2.from_angle(deg_to_rad(float(emitter.get("wind_angle", 0.0)) - 90.0)) * wind
	var drag := float(emitter.get("drag", 0.0))
	var half_acceleration := acceleration * 0.5
	var direction := deg_to_rad(float(emitter.angle)) - PI * 0.5
	var spread := deg_to_rad(float(emitter.spread))
	var opacity := clampf(float(pose.opacity), 0.0, 1.0)
	var speed := float(emitter.speed)
	var emission: Dictionary = emitter.get("emission", {})
	var shaped := not emission.is_empty()
	var axes := Emission.basis(emission) if shaped else Transform2D.IDENTITY
	var capacity := 0
	var segments: Array
	if cache == null:
		segments = ParticleCollision.prepare(emitter.get("colliders", []))
	else:
		cache.update_track(track, longest)
		capacity = cache._ordinals.size() if not attached else 0
		segments = cache._segments
	var born_from := key_origin(track) if attached else 0.0
	var live := 0
	for index in points.size():
		var i := first + index
		var birth := float(i) / rate
		if index >= regular:
			var event := bursts[index - regular]
			birth = float(event.x) / Bursts.FPS
			i = _burst_ordinal(event)
			# 一斉発生は毎秒の出生と別の番号を使い、連続発生のキャッシュを保つ。
			capacity = 0
		var elapsed := maxf(0.0, age - birth)
		var lifetime := base_lifetime
		if vary_lifetime:
			lifetime = _particle_varied_lifetime(base_lifetime, life_range, i, seed)
			if elapsed >= lifetime:
				continue
		var initial_speed := speed
		if vary_speed:
			initial_speed *= _variation_factor(speed_range, i, seed, _VARIATION_SPEED_SALT)
		var slot := i % capacity if capacity > 0 else 0
		var position: Vector2
		var heading: Vector2
		if capacity > 0 and cache._ordinals[slot] == i:
			position = cache._origins[slot]
			heading = cache._directions[slot]
		else:
			var angle := direction + (_particle_scatter(i, seed) - 0.5) * spread
			heading = Vector2.from_angle(angle)
			if attached:
				var when := born_from + birth
				var anchored: Variant = bone_origin.at(when) if birth_clock == null else birth_clock.at(bone_origin, when)
				if anchored == null:
					continue
				position = anchored
			else:
				position = origin
				if not key_x.is_empty():
					position.x = Motion.sample(key_x, birth, track.get("split_group", track.id), keys, "x", track)
				if not key_y.is_empty():
					position.y = Motion.sample(key_y, birth, track.get("split_group", track.id), keys, "y", track)
			if shaped:
				position += Emission.offset(emission, axes, i, seed)
			if capacity > 0:
				cache._ordinals[slot] = i
				cache._origins[slot] = position
				cache._directions[slot] = heading
		if segments.is_empty() and drag == 0.0:
			position += heading * (initial_speed * elapsed) + half_acceleration * (elapsed * elapsed)
		else:
			var resolved: Variant = ParticleCollision.position(position,
				heading * initial_speed, acceleration, elapsed, segments, drag)
			if resolved == null:
				continue
			position = resolved
		points[live] = Vector3(position.x, position.y, opacity * (1.0 - elapsed / lifetime))
		if ages != null:
			ages.append(clampf(elapsed / lifetime, 0.0, 1.0))
		if size_factors != null:
			size_factors.append(_variation_factor(size_range, i, seed, _VARIATION_SIZE_SALT) if vary_size else 1.0)
		live += 1
	if live < points.size():
		points.resize(live)
	return points


# 編集欄と描画で、保存していない項目は増減なしと扱う。
static func particle_variation_range(emitter: Dictionary, field: String) -> Vector2:
	var ranges: Variant = emitter.get("variation")
	if ranges is Dictionary:
		var pair: Variant = ranges.get(field)
		if pair is Array and pair.size() == 2 and _num(pair[0]) and _num(pair[1]):
			return Vector2(float(pair[0]), float(pair[1]))
	return Vector2.ZERO


# 生きている可能性のある出生を絞る。既定の範囲なら元の寿命を使う。
static func particle_longest_lifetime(emitter: Dictionary) -> float:
	var base: float = emitter.lifetime
	var life_range := particle_variation_range(emitter, "lifetime")
	return base if life_range == Vector2.ZERO else maxf(0.1, base * (1.0 + life_range.y * 0.01))


static func _variation_factor(bounds: Vector2, ordinal: int, seed: int, salt: int) -> float:
	return 1.0 + lerpf(bounds.x, bounds.y, _particle_scatter(ordinal ^ salt, seed)) * 0.01


static func _particle_varied_lifetime(base: float, bounds: Vector2, ordinal: int, seed: int) -> float:
	return maxf(0.1, base * _variation_factor(bounds, ordinal, seed, _VARIATION_LIFETIME_SALT))


# 毎秒の発生番号と重ならない、一斉発生の粒の番号。
static func _burst_ordinal(event: Vector2i) -> int:
	return -(event.x * Bursts.LIMIT + event.y + 2)


# 一斉発生の上限に入れる前に、粒ごとに残り時間を確かめる。
static func _varied_burst_is_alive(event: Vector2i, age: float, base: float, bounds: Vector2, seed: int) -> bool:
	return age - float(event.x) / Bursts.FPS < _particle_varied_lifetime(base, bounds, _burst_ordinal(event), seed)


# 大きさと帯への不透明度の倍率、回転の度数、縦横比を返す。旧来は寿命とともに薄まる。
static func particle_lifetime_look(emitter: Dictionary, age: float) -> Vector4:
	var at := clampf(age, 0.0, 1.0)
	var curves: Dictionary = emitter.get("lifetime_curves", {})
	var size: Array = curves.get("size", [])
	var opacity: Array = curves.get("opacity", [])
	var rotation: Array = curves.get("rotation", [])
	return Vector4(1.0 if size.is_empty() else float(Keyframes.sample(size, at)) * 0.01,
		1.0 - at if opacity.is_empty() else float(Keyframes.sample(opacity, at)) * 0.01,
		0.0 if rotation.is_empty() else float(Keyframes.sample(rotation, at)),
		float(emitter.get("aspect", 1.0)))


# 色は帯の色に掛けるので、旧作の色や時間で変わる帯の演出を保てる。
static func particle_lifetime_tint(emitter: Dictionary, age: float) -> Color:
	var curves: Dictionary = emitter.get("lifetime_curves", {})
	var keys: Array = curves.get("color", [])
	return Color.WHITE if keys.is_empty() else Keyframes.sample(keys, clampf(age, 0.0, 1.0))


# 生まれた順と散り方の番号から、扇の中の方向を一つ選ぶ。
static func _particle_scatter(index: int, seed_value: int) -> float:
	var bits := (index + seed_value * 65537) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	return float((bits >> 16) ^ bits) / 2147483648.0


static func step_key(keys: Array, time: float) -> Array:
	var result: Array = []
	for key: Array in keys:
		if float(key[0]) > time:
			break
		result = key
	return result
