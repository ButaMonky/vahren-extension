# 物（立ち絵・画像・図形）に付けた「フィルタ効果」（AviUtl2）を、描画面の絵に上から順にかける。
# 編集画面の下見とゲーム内の再生は同じ Canvas（cutscene_canvas.gd）を使うので、どちらでも同じに効く。
# 作り：子画面（SubViewport）を1段ずつつなぎ、前の段を次の段の中へ入れ子にする（内側から先に描かれる）。
# 値は AviUtl2 では物の画素で決まるので、物の拡大・回転（basis）を掛けて描画面の画素に直す。
extends RefCounted

const Fields := preload("cutscene_filter_fields.gd")
const Filters := preload("cutscene_filter_objects.gd")
const COLOR := preload("res://shaders/cutscene_object_filter_color.gdshader")
const SHADOW := preload("res://shaders/cutscene_object_filter_shadow.gdshader")
const BLUR := preload("res://shaders/cutscene_object_filter_blur.gdshader")
const BOX_BLUR := preload("res://shaders/cutscene_object_filter_box_blur.gdshader")
const UNDER := preload("res://shaders/cutscene_object_filter_under.gdshader")
const OUTLINE := preload("res://shaders/cutscene_object_filter_outline.gdshader")
const CLIP := preload("res://shaders/cutscene_object_filter_clip.gdshader")
const BORDER := preload("res://shaders/cutscene_object_filter_border.gdshader")
const STREAK := preload("res://shaders/cutscene_object_filter_streak.gdshader")
const LENS := preload("res://shaders/cutscene_object_filter_lens.gdshader")
const BRIGHT := preload("res://shaders/cutscene_object_filter_bright.gdshader")
const LIGHT := preload("res://shaders/cutscene_object_filter_light.gdshader")
const GLOW := preload("res://shaders/cutscene_object_filter_glow.gdshader")
const LAMP := preload("res://shaders/cutscene_object_filter_lamp.gdshader")
const SHARP := preload("res://shaders/cutscene_object_filter_sharp.gdshader")
const STROKE_X := preload("res://shaders/cutscene_object_filter_stroke_x.gdshader")
const STROKE := preload("res://shaders/cutscene_object_filter_stroke.gdshader")
const WARP := preload("res://shaders/cutscene_object_filter_warp.gdshader")
const MASK := preload("res://shaders/cutscene_object_filter_mask.gdshader")
const NOISE := preload("res://shaders/cutscene_object_filter_noise.gdshader")
const PARTIAL := preload("res://shaders/cutscene_object_filter_partial.gdshader")
const Figure := preload("cutscene_figure.gd")
const SCENE := preload("res://shaders/cutscene_scene_change.gdshader")
const Moves := preload("cutscene_object_motion_effects.gd")
const Pieces := preload("cutscene_scene_pieces.gd")
const Lights := preload("cutscene_camera_lights.gd")
const CustomDraw := preload("cutscene_custom_draw.gd")
const ParticleOutputDraw := preload("cutscene_particle_output_draw.gd")
const ScriptRender := preload("cutscene_script_render.gd")
# 自作の場面切替（#2673 段階6f）。文は採時で動かし、項目の script_draw を描き手（cutscene_script_render.gd）で描く。
const SCENE_SCRIPT := "スクリプト(シーンチェンジ)"
# 図形や破片をたくさん描くシーンチェンジ（シェーダーの種類 20〜22）。
const PIECE_TITLES := ["図形で隠す(シーンチェンジ)", "図形で隠す(放射)(シーンチェンジ)", "砕け散る(シーンチェンジ)"]
# 物の写し（や破片）を並べる効果。元の物は描かず、写しだけを描く。
# 画面外から登場で数が2以上のときの写し（中身は copy_offsets、物の画素）。
const ENTRY_COPIES := "画面外から登場(写し)"
# スクリプト制御の obj.draw などで描く段（中身は script_draw、描き方は cutscene_script_render.gd）。
const SCRIPT_COPIES := ScriptRender.TITLE
const COPY_TITLES := [ENTRY_COPIES, SCRIPT_COPIES, "円形配置", "ランダム配置", "砕け散る", "メッシュ変形", "立方体(カメラ制御)", "球体(カメラ制御)",
	"簡易変形(カメラ制御)", "オブジェクト分割", "粒子化", CustomDraw.TITLE, ParticleOutputDraw.TITLE]
# 粒子化で1つの物を分ける粒の数のめやす（多すぎると重いので、大きな物は粒を大きくする）。
const PARTICLE_COUNT := 6000.0
# 描けるシーンチェンジ。シーンチェンジ（13種類）の後は、AviUtl2 に付いている台本のもの（シェーダーの種類 13〜）。
const SCENE_TITLES := ["シーンチェンジ", "発光(シーンチェンジ)", "レンズブラー(シーンチェンジ)", "ドア(シーンチェンジ)",
	"起き上がる(シーンチェンジ)", "リール回転(シーンチェンジ)", "図形ワイプ(シーンチェンジ)", "ページめくり(シーンチェンジ)",
	"図形で隠す(シーンチェンジ)", "図形で隠す(放射)(シーンチェンジ)", "砕け散る(シーンチェンジ)", SCENE_SCRIPT]
# オフスクリーン描画：ここまでの物を画面の大きさの絵に描いたことにし、後の効果は画面の画素で掛ける。
const OFFSCREEN := "オフスクリーン描画"
# 部分フィルタ・周辺ボケ光量の最後の段（メニューには出ない内部の名前。子画面の効果の並びにだけ入れるので SUPPORTED には入れない）。
# 前の段までの効果を、図形の所だけ元の絵に混ぜる。
# 項目の partial に {mask（図形の名前）, center（物の画素）, angle（度）, size, ratio（-1〜1）, blur, invert, over, level} を持つ。
const PARTIAL_TITLE := "部分フィルタ(範囲)"
# 舞台（画面）の大きさ。オフスクリーン描画の後の物の範囲。
const SCREEN := Vector2(1920, 1080)
# AviUtl2 のカメラの距離（画面の奥行きの基準、舞台の画素）。
const CAMERA_DISTANCE := 1024.0
# シーンチェンジのコマ数を数えるときの1秒のコマ数。
const FRAMES_PER_SECOND := 60.0
# 1段で済む、形や画素の並びを変える効果。値は _shape で決める。
const SHAPED := {
	"反転": preload("res://shaders/cutscene_object_filter_flip.gdshader"),
	"クリッピング": preload("res://shaders/cutscene_object_filter_cut.gdshader"),
	"斜めクリッピング": preload("res://shaders/cutscene_object_filter_cut.gdshader"),
	"扇クリッピング": preload("res://shaders/cutscene_object_filter_cut.gdshader"),
	"モザイク": preload("res://shaders/cutscene_object_filter_mosaic.gdshader"),
	"ノイズ除去": preload("res://shaders/cutscene_object_filter_denoise.gdshader"),
	"エッジ抽出": preload("res://shaders/cutscene_object_filter_edge.gdshader"),
	"色ずれ": preload("res://shaders/cutscene_object_filter_shift.gdshader"),
	"凸エッジ": preload("res://shaders/cutscene_object_filter_bevel.gdshader"),
	Lights.PASS_TITLE: preload("res://shaders/cutscene_object_filter_camera_light.gdshader"),
	"ローテーション": WARP,
	"リサイズ": WARP,
	"画像ループ": WARP,
	"ミラー": WARP,
	"ラスター": WARP,
	"波紋": WARP,
	"極座標変換": WARP,
	"枠線": preload("res://shaders/cutscene_object_filter_frame.gdshader"),
	"領域拡張": WARP,
	"インターレース解除": WARP,
	"マスク": MASK,
	"ワイプ": MASK,
	"ノイズ": NOISE,
	"ノイズ(仮想バッファ)": NOISE,
	"粒子化": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	CustomDraw.TITLE: preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	ParticleOutputDraw.TITLE: preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"揺らぎ": NOISE,
	"ディスプレイスメントマップ": preload("res://shaders/cutscene_object_filter_displace.gdshader"),
	"万華鏡": preload("res://shaders/cutscene_object_filter_kaleido.gdshader"),
	"画像合成": preload("res://shaders/cutscene_object_filter_overlay.gdshader"),
	"簡易変形": preload("res://shaders/cutscene_object_filter_quad.gdshader"),
	# シーンチェンジは、場面の子画面（後の場面）に、前の場面の絵（項目の before）を合わせて描く。
	"シーンチェンジ": SCENE,
	"発光(シーンチェンジ)": SCENE,
	"レンズブラー(シーンチェンジ)": SCENE,
	"ドア(シーンチェンジ)": SCENE,
	"起き上がる(シーンチェンジ)": SCENE,
	"リール回転(シーンチェンジ)": SCENE,
	"図形ワイプ(シーンチェンジ)": SCENE,
	"ページめくり(シーンチェンジ)": SCENE,
	"図形で隠す(シーンチェンジ)": SCENE,
	"図形で隠す(放射)(シーンチェンジ)": SCENE,
	"砕け散る(シーンチェンジ)": SCENE,
	# 自作の場面切替は、後の場面も前の場面も描き手が描くので、段の絵は透明にする。
	SCENE_SCRIPT: preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"円形配置": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	ENTRY_COPIES: preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	SCRIPT_COPIES: preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"ランダム配置": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"砕け散る": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"メッシュ変形": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"立方体(カメラ制御)": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"球体(カメラ制御)": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"簡易変形(カメラ制御)": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
	"オブジェクト分割": preload("res://shaders/cutscene_object_filter_clear.gdshader"),
}
# 1段で済む、画素ごとの色の効果。
const SIMPLE := {
	"単色化": preload("res://shaders/cutscene_object_filter_mono.gdshader"),
	"拡張色設定": preload("res://shaders/cutscene_object_filter_fill.gdshader"),
	"拡張色調補正": preload("res://shaders/cutscene_object_filter_grade.gdshader"),
	"特定色域変換": preload("res://shaders/cutscene_object_filter_hue_key.gdshader"),
	"クロマキー": preload("res://shaders/cutscene_object_filter_hue_key.gdshader"),
	"カラーキー": preload("res://shaders/cutscene_object_filter_color_key.gdshader"),
	"ルミナンスキー": preload("res://shaders/cutscene_object_filter_luma_key.gdshader"),
	"グラデーションマップ": preload("res://shaders/cutscene_object_filter_gradient_map.gdshader"),
	"グラデーション": preload("res://shaders/cutscene_object_filter_gradient.gdshader"),
}

# 描画できるフィルタ効果の名前。ここに無いものは今は絵を変えない（順番は保つ）。
const SUPPORTED := ["色調補正", "ドロップシャドウ", "単色化", "拡張色設定", "拡張色調補正", "特定色域変換", "クロマキー",
	"カラーキー", "ルミナンスキー", "グラデーションマップ", "グラデーション",
	"ぼかし", "境界ぼかし", "方向ブラー", "放射ブラー", "レンズブラー", "拡散光", "発光", "グロー", "閃光", "ライト",
	"反転", "クリッピング", "斜めクリッピング", "扇クリッピング", "モザイク", "シャープ", "ノイズ除去", "エッジ抽出", "色ずれ",
	"凸エッジ", "縁取り", "ローテーション", "リサイズ", "画像ループ", "ミラー", "ラスター", "波紋", "極座標変換", "枠線",
	"領域拡張", "インターレース解除", "マスク", "ワイプ", "ノイズ", "揺らぎ", "ディスプレイスメントマップ", "万華鏡", "画像合成",
	"簡易変形", ENTRY_COPIES, SCRIPT_COPIES, "円形配置", "ランダム配置", "砕け散る", "メッシュ変形", "立方体(カメラ制御)", "球体(カメラ制御)",
	"簡易変形(カメラ制御)", "オブジェクト分割", Lights.PASS_TITLE, "ノイズ(仮想バッファ)", OFFSCREEN, "粒子化", CustomDraw.TITLE,
	ParticleOutputDraw.TITLE]
const DEINTERLACE := ["奇数", "偶数", "二重化"]
const SCENE_KINDS := ["クロスフェード", "暗転", "縮小回転", "回転", "押し出し", "スワップ", "ランダムライン", "スライド", "ホワイトアウト",
	"スライス", "放射ブラー", "キューブ回転", "ぼかし"]
const WIPE_KINDS := ["ワイプ(円)", "ワイプ(四角)", "ワイプ(星型)", "ワイプ(ハート)", "ワイプ(縦)", "ワイプ(横)", "ワイプ(時計)"]
const NOISE_BLENDS := ["アルファ値と乗算", "明るさと乗算", "RGB毎に乗算"]
const NOISE_TYPES := ["Type1", "Type2", "Type3", "Type4", "Type5", "Type6", "Type7", "Type8"]
# ノイズの種類ごとの模様の重ね数（本体の式は分からないので、種類ごとに細かさを変えて似せる）。
const NOISE_OCTAVES := [1, 2, 3, 4, 5, 6, 3, 4]
const DISPLACE_MODES := ["移動変形", "拡大変形", "回転変形"]
const PLACEMENTS := ["左寄せ[上]", "中央揃え[上]", "右寄せ[上]", "左寄せ[中]", "中央揃え[中]", "右寄せ[中]", "左寄せ[下]",
	"中央揃え[下]", "右寄せ[下]"]
const OVERLAY_BLENDS := ["色情報を上書き", "輝度をアルファ値として乗算", "輝度をアルファ値として上書き", "後方から合成", "前方から合成"]
const MIRROR_SIDES := ["上側", "下側", "左側", "右側"]
const SHIFT_KINDS := ["赤緑A", "赤青A", "緑青A", "赤緑B", "赤青B", "緑青B", "スペクトル"]
const COLOR_SPACES := ["YUV", "OKLAB"]
const INTERPOLATIONS := ["RGB", "OKLAB", "OKLCH", "OKLCH(+)", "OKLCH(-)"]
const GRADIENT_SHAPES := ["線形", "円形", "矩形", "凸形", "円錐形"]
const GRADIENT_BLENDS := ["通常", "加算", "減算", "乗算", "スクリーン", "オーバーレイ", "比較(明)", "比較(暗)", "輝度", "色差",
	"陰影", "明暗", "差分"]
const LENS_SHAPES := ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート", "背景"]
const GLOW_SHAPES := ["クロス(4本)", "クロス(6本)", "クロス(8本)", "クロス(10本)", "クロス(12本)", "ライン"]
const LUMA_KEY_MODES := ["暗い部分を透過", "明るい部分を透過", "明暗部分を透過", "明暗部分を透過(補間無し)", "基準部分を透過",
	"基準部分を透過(補間無し)"]

var root: SubViewport
var output: Texture2D
var _source: Node
var _source_home: Node
var _layout: Array = []
var _passes: Array[Dictionary] = []
var _viewports: Array[SubViewport] = []
var _values: Array = []
var _outer: SubViewport
# パターン画像などの絵を読む（Callable(path) -> Texture2D）。
var _loader: Callable
# 物の元の範囲（物の画素、元の絵の中心が原点）。分からなければ大きさ 0。
var _rect := Rect2()
# 物の絵の中心（物の原点から）。カメラ制御の光源で、物の画素を舞台の点へ写すのに使う。
var _center := Vector2.ZERO
# カメラ制御の光源の段の材質と、いま渡している影を落とす物の値（set_shadows）。
var _light_material: ShaderMaterial = null
var _shadow_values := []
# 今の段の効果をかける前の物の範囲。_apply が段ごとに入れ替える。
var _rect_now := Rect2()
# 物が出てからの秒数（ラスター・波紋など、時間で動く効果に使う）。
var _time := 0.0
# 物の長さ（秒。ワイプのアウトに使う）。
var _length := 0.0
# マスクとワイプの図形の絵（全部の物で共有する）。
static var _figures: RefCounted = null
# ワイプの図形が物を覆いきる大きさ（図形と縦横比ごと）。
static var _covers := {}
static var _figure_images := {}


# 物の帯に付いた、有効で描画できるフィルタ効果（上から順）。
# 動きの効果が中で別のフィルタ（画面外から登場の方向ブラーなど）を掛ける時刻は、
# 採時で作った並び（pose.object_effects）を使う。
static func effects(frame: Dictionary) -> Array:
	var track: Variant = frame.get("track", {})
	if not track is Dictionary:
		return []
	var pose: Variant = frame.get("pose", {})
	var items: Variant = pose.get("object_effects", track.get("attached_effects", [])) if pose is Dictionary \
		else track.get("attached_effects", [])
	if not items is Array:
		return []
	return items.filter(func(item: Variant) -> bool:
		return item is Dictionary and str(item.get("kind")) == Filters.EFFECT and typeof(item.get("enabled")) == TYPE_BOOL \
			and item.enabled and str(item.get("filter_name")) in SUPPORTED)


static func active(frame: Dictionary) -> bool:
	return not effects(frame).is_empty()


# 効果の経過秒と長さ。レイヤーに置いたフィルタ効果は、掛ける物ではなく自分の帯の時刻（at・span）で動く。
func _age(item: Dictionary) -> float:
	var at: Variant = item.get("at")
	return float(at) if at is float or at is int else _time


func _span(item: Dictionary) -> float:
	var span: Variant = item.get("span")
	return float(span) if span is float or span is int else _length


# 項目の値。保存に無いときは AviUtl2 の既定値。範囲の外は AviUtl2 と同じく範囲の端に収める。
static func number(item: Dictionary, key: String) -> float:
	var spec: Array = Fields.NUMBERS[key]
	var value: Variant = item.get("properties", {}).get(key)
	if (value is float or value is int) and is_finite(value):
		return clampf(float(value), float(spec[1]), float(spec[2]))
	return float(spec[4])


static func option(item: Dictionary, key: String) -> Variant:
	var options: Variant = item.get("filter_options", {})
	var fallback: Variant = Fields.OPTIONS.get(String(item.get("filter_name", "")), {}).get(key)
	if options is Dictionary and options.has(key) and typeof(options[key]) == typeof(fallback):
		return options[key]
	return fallback


# 「000000」の形の色。空や不正なら fallback。
static func color_of(text: Variant, fallback := Color.BLACK) -> Color:
	var hex := String(text).trim_prefix("#")
	if hex.length() != 6 or not hex.is_valid_hex_number():
		return fallback
	return Color.html("#" + hex)


# 空なら透明（AviUtl2 で色を指定しない状態）。
static func color_or_clear(text: Variant) -> Color:
	if text is Color:
		return text
	var hex := str(text).trim_prefix("#")
	if hex.is_empty():
		return Color(1, 1, 1, 0)
	return color_of(hex, Color(1, 1, 1, 0))


static func _choice(item: Dictionary, key: String, choices: Array) -> int:
	return maxi(choices.find(String(option(item, key))), 0)


# 段の並び（種類と「別オブジェクトで描画」だけ）。値だけが変わったときは作り直さない。
static func layout_of(items: Array) -> Array:
	var layout := []
	for item: Dictionary in items:
		var title := String(item.filter_name)
		var shape: Variant = false
		match title:
			"ドロップシャドウ":
				shape = bool(option(item, "影を別オブジェクトで描画"))
			"境界ぼかし":
				shape = bool(option(item, "透明度の境界をぼかす"))
		var fixed: Variant = option(item, "サイズ固定")
		layout.append([title, shape, fixed is bool and fixed])
	return layout


# source（描画面か、その外側の縁取りの子画面）を入れ子にし、効果をかけた絵を output に出す。
# 作り直したときは真。parent は一番外の子画面を置く所、home は外すときに source を戻す所。
# outline は縁取り {"surface", "alpha", "radius", "color"}。あれば先に縁取りを付けた絵へ効果をかける。
func sync(parent: Node, source: SubViewport, home: Node, items: Array, basis: Transform2D, outline := {},
		loader := Callable(), half_size := Vector2.ZERO, time := 0.0, length := 0.0, center := Vector2.ZERO) -> bool:
	_loader = loader
	_center = center
	_time = time
	_length = length
	_rect = Rect2(-half_size, half_size * 2.0)
	var layout := layout_of(items)
	layout.append(not outline.is_empty())
	var rebuilt := false
	if root == null or layout != _layout or not is_same(source, _source) or source.size != root.size:
		release()
		_build(parent, source, home, items, layout, outline)
		rebuilt = true
	if root.get_parent() != parent:
		root.get_parent().remove_child(root)
		parent.add_child(root)
	var values := _apply(items, basis, outline)
	if rebuilt or values != _values:
		_values = values
		arm()
	return rebuilt


# 外す。source を元の場所へ戻し、子画面を捨てる。
func release() -> void:
	# 描き手（スクリプト制御の段）が持つ子画面・絵の参照を先に捨てる。
	for pass_info: Dictionary in _passes:
		if pass_info.has("pieces") and is_instance_valid(pass_info.pieces) and pass_info.pieces.has_method("release"):
			pass_info.pieces.release()
	# 外の処理（縁取り）が先に source を持ち出していたら、そのままにする。
	if _source != null and is_instance_valid(_source) and _source_home != null and is_instance_valid(_source_home) \
			and root != null and is_instance_valid(root) and root.is_ancestor_of(_source):
		_source.get_parent().remove_child(_source)
		_source_home.add_child(_source)
	if root != null and is_instance_valid(root):
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.queue_free()
	root = null
	output = null
	_source = null
	_source_home = null
	_layout = []
	_passes.clear()
	_viewports.clear()
	_values = []
	_light_material = null
	_shadow_values = []


# カメラ制御の光源の段に、影を落とす他の物を渡す（Lights.occluder_values の値）。光源の段が無ければ何もしない。
# 値か絵が変わったときと、さえぎる物の絵が描き直されるとき（redraw）は、次のコマでもう一回描く。
func set_shadows(parameters: Dictionary, redraw := false) -> bool:
	if _light_material == null:
		return false
	var row := []
	for key: String in parameters:
		var value: Variant = parameters[key]
		row.append(value.map(func(t: Variant) -> Variant: return t.get_rid() if t is Texture2D else t) if value is Array else value)
	var changed := row != _shadow_values
	if changed:
		_shadow_values = row
		for key: String in parameters:
			_light_material.set_shader_parameter(key, parameters[key])
	if changed or redraw:
		arm()
		# さえぎる物の絵はこのコマで描き直されるので、描き終えた後にもう一回描く。
		if not RenderingServer.frame_post_draw.is_connected(_rearm):
			RenderingServer.frame_post_draw.connect(_rearm, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	return changed


func _rearm() -> void:
	if root != null and is_instance_valid(root):
		arm()


# 次のコマで全段を一回描く。
func arm() -> void:
	for viewport: SubViewport in _viewports:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	# スクリプト制御の段が自前で持つ子画面（仮想バッファ）も描き直す。
	for pass_info: Dictionary in _passes:
		if pass_info.has("pieces") and is_instance_valid(pass_info.pieces) and pass_info.pieces.has_method("rearm"):
			pass_info.pieces.rearm()


func _build(parent: Node, source: SubViewport, home: Node, items: Array, layout: Array, outline: Dictionary) -> void:
	_source = source
	_source_home = home
	_layout = layout
	_outer = null
	var current: Texture2D = source.get_texture()
	if not outline.is_empty():
		# 縁取りの子画面（source）は透過を横に広げただけなので、色は描画面から読む。
		var stroke: Dictionary = _nest(OUTLINE, outline.surface)
		stroke.material.set_shader_parameter("outline_enabled", true)
		stroke.material.set_shader_parameter("outline_alpha", outline.alpha)
		_passes.append({"index": -1, "role": "outline", "material": stroke.material})
		current = stroke.viewport.get_texture()
	var deferred: Array[Texture2D] = []
	# 部分フィルタの段が混ぜる、効果を掛ける前の絵。
	var original := current
	for i in items.size():
		var item: Dictionary = items[i]
		var title := String(item.filter_name)
		if title == OFFSCREEN:
			# 段は作らない。後の段の物の画素を画面の画素に変える目印。
			continue
		if title == PARTIAL_TITLE:
			var mixed: Dictionary = _nest(PARTIAL, current)
			mixed.material.set_shader_parameter("original", original)
			_passes.append({"index": i, "role": "partial", "material": mixed.material})
			current = mixed.viewport.get_texture()
			continue
		if SIMPLE.has(title):
			var simple: Dictionary = _nest(SIMPLE[title], current)
			_passes.append({"index": i, "role": "simple", "material": simple.material})
			current = simple.viewport.get_texture()
			continue
		if SHAPED.has(title):
			var shaped: Dictionary = _nest(SHAPED[title], current)
			var info := {"index": i, "role": "shape", "material": shaped.material}
			if title == Lights.PASS_TITLE:
				_light_material = shaped.material
				_shadow_values = []
			if title in SCENE_TITLES:
				shaped.material.set_shader_parameter("after_scene", current)
			if title in PIECE_TITLES or title in COPY_TITLES or title == SCENE_SCRIPT:
				# 図形・破片・物の写しは、シェーダーで描いた絵の上に重ねて描く。
				var drawer: Control = ScriptRender.Drawer.new() \
					if title == SCRIPT_COPIES or title == SCENE_SCRIPT else Pieces.new()
				drawer.size = Vector2(_source.size)
				drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
				if drawer is Pieces:
					# 描画面の絵は透過を掛けた色で持つので、そのまま重ねる。普通の重ね方だと透過がもう一度掛かり、
					# 半透明の物の写し・破片が暗く薄くなる（縁も暗くなる）。頂点の色は Pieces が透過を掛けて渡す。
					var premultiplied := CanvasItemMaterial.new()
					premultiplied.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
					drawer.material = premultiplied
				if title == SCRIPT_COPIES or title == SCENE_SCRIPT:
					# 描き手は効果の鎖を preload しない（循環を避ける）。途中の effect を掛ける鎖と絵の読み込みを渡す。
					drawer.chain_script = get_script()
					drawer.loader = _loader
				shaped.viewport.add_child(drawer)
				info.pieces = drawer
				info.after = current
				info.scene_script = title == SCENE_SCRIPT
			_passes.append(info)
			current = shaped.viewport.get_texture()
			continue
		if title in ["ぼかし", "境界ぼかし", "方向ブラー", "放射ブラー", "レンズブラー", "拡散光", "発光", "グロー", "閃光", "ライト",
				"シャープ", "縁取り"]:
			current = _build_spread(i, title, current, layout[i])
			continue
		match title:
			"色調補正":
				var step: Dictionary = _nest(COLOR, current)
				_passes.append({"index": i, "role": "color", "material": step.material})
				current = step.viewport.get_texture()
			"ドロップシャドウ":
				var cast: Dictionary = _nest(SHADOW, current)
				_passes.append({"index": i, "role": "shadow", "material": cast.material})
				var across: Dictionary = _nest(BLUR, cast.viewport.get_texture())
				_passes.append({"index": i, "role": "spread_x", "material": across.material})
				var down: Dictionary = _nest(BLUR, across.viewport.get_texture())
				_passes.append({"index": i, "role": "spread_y", "material": down.material})
				if bool(layout[i][1]):
					# 影を別オブジェクトとして、後の効果をかけずに最後に下へ敷く。
					deferred.append(down.viewport.get_texture())
				else:
					var under: Dictionary = _nest(UNDER, current)
					under.material.set_shader_parameter("under", down.viewport.get_texture())
					current = under.viewport.get_texture()
	for shadow: Texture2D in deferred:
		var under: Dictionary = _nest(UNDER, current)
		under.material.set_shader_parameter("under", shadow)
		current = under.viewport.get_texture()
	root = _outer
	_outer = null
	parent.add_child(root)
	output = current


func _apply(items: Array, object_basis: Transform2D, outline: Dictionary) -> Array:
	var values := []
	var rects := _rects(items)
	var offscreen := _offscreen_index(items)
	# オフスクリーン描画の後は、画面の画素（画面の中心が原点）を物の画素として扱う。
	var screen := Transform2D(Vector2(float(_source.size.x) / SCREEN.x, 0.0), Vector2(0.0, float(_source.size.y) / SCREEN.y),
		Vector2(_source.size) * 0.5)
	for pass_info: Dictionary in _passes:
		var material: ShaderMaterial = pass_info.material
		var after_screen: bool = offscreen >= 0 and int(pass_info.index) > offscreen \
			and String(items[pass_info.index].filter_name) != Lights.PASS_TITLE
		var basis: Transform2D = screen if after_screen else object_basis
		var scale := sqrt(absf(basis.determinant()))
		var flat := Transform2D(basis.x, basis.y, Vector2.ZERO)
		_rect_now = rects[maxi(int(pass_info.index), 0)]
		var row := []
		if pass_info.role == "outline":
			row = [outline.radius, outline.color]
			material.set_shader_parameter("outline_radius_y", outline.radius)
			material.set_shader_parameter("outline_color", outline.color)
			values.append(row)
			continue
		var item := _sized(items[pass_info.index], _rect_now)
		if pass_info.role != "color" and pass_info.role != "shadow" and not String(pass_info.role).begins_with("spread"):
			var parameters := {}
			match String(pass_info.role):
				"simple":
					parameters = _simple(item, basis)
				"shape":
					parameters = _shape(item, basis)
				"partial":
					parameters = _space(basis)
					parameters.merge(partial_values(item))
				_:
					parameters = _spread(pass_info.role, item, basis)
			if pass_info.has("pieces"):
				var list: Array = parameters.get("pieces", [])
				parameters.erase("pieces")
				pass_info.pieces.size = Vector2(_source.size)
				if pass_info.get("scene_script", false):
					# 自作の場面切替の文では、物の絵（obj）が前の場面、下の絵（framebuffer）が後の場面。
					pass_info.pieces.show_pieces(list, pass_info.after, item.get("before"), null)
				else:
					pass_info.pieces.show_pieces(list, item.get("before"), pass_info.after, parameters.get("s_figure"))
				values.append(list)
			for key: String in parameters:
				material.set_shader_parameter(key, parameters[key])
			values.append(parameters)
			continue
		match String(pass_info.role):
			"color":
				row = [number(item, "filter_00_01"), number(item, "filter_00_02"), number(item, "filter_00_03"),
					number(item, "filter_00_04"), number(item, "filter_00_05"), number(item, "filter_00_06"),
					bool(option(item, "飽和する")), maxi(COLOR_SPACES.find(String(option(item, "色空間"))), 0)]
				for k in 6:
					material.set_shader_parameter(["brightness", "contrast", "gamma", "hue", "luminance", "saturation"][k], row[k])
				material.set_shader_parameter("clamp_steps", row[6])
				material.set_shader_parameter("space", row[7])
			"shadow":
				var offset := flat * Vector2(number(item, "effect_25_01"), number(item, "effect_25_02"))
				var shade := color_of(option(item, "影色"))
				row = [offset, shade, number(item, "effect_25_03") / 100.0]
				material.set_shader_parameter("offset", offset)
				material.set_shader_parameter("shadow_color", Vector3(shade.r, shade.g, shade.b))
				material.set_shader_parameter("density", row[2])
			"spread_x", "spread_y":
				var radius := number(item, "effect_25_04") * scale
				row = [radius]
				material.set_shader_parameter("direction", Vector2.RIGHT if pass_info.role == "spread_x" else Vector2.DOWN)
				material.set_shader_parameter("radius", radius)
		values.append(row)
	return values


# ぼかしと光の効果の段を作る。最後の絵を返す。
func _build_spread(i: int, title: String, current: Texture2D, shape: Array) -> Texture2D:
	var add := func(shader: Shader, read: Texture2D, role: String, extra := {}) -> Dictionary:
		var step: Dictionary = _nest(shader, read)
		for key: String in extra:
			step.material.set_shader_parameter(key, extra[key])
		_passes.append({"index": i, "role": role, "material": step.material})
		return step
	var base := current
	match title:
		"ぼかし":
			current = add.call(BOX_BLUR, current, "box_y").viewport.get_texture()
			current = add.call(BOX_BLUR, current, "box_x").viewport.get_texture()
		"境界ぼかし":
			var blurred: Texture2D = null
			if bool(shape[1]):
				blurred = add.call(BOX_BLUR, current, "box_y").viewport.get_texture()
				blurred = add.call(BOX_BLUR, blurred, "box_x").viewport.get_texture()
			current = add.call(BORDER, current, "border", {"blurred": blurred}).viewport.get_texture()
		"方向ブラー", "放射ブラー":
			current = add.call(STREAK, current, "streak").viewport.get_texture()
		"レンズブラー":
			current = add.call(LENS, current, "lens").viewport.get_texture()
		"シャープ":
			var smooth: Texture2D = add.call(BLUR, current, "blur_x").viewport.get_texture()
			smooth = add.call(BLUR, smooth, "blur_y").viewport.get_texture()
			current = add.call(SHARP, base, "sharp", {"blurred": smooth}).viewport.get_texture()
		"縁取り":
			var reach: Texture2D = add.call(STROKE_X, current, "stroke_x").viewport.get_texture()
			current = add.call(STROKE, base, "stroke", {"distance": reach}).viewport.get_texture()
		"拡散光", "ライト":
			var soft: Texture2D = add.call(BLUR, current, "blur_x").viewport.get_texture()
			soft = add.call(BLUR, soft, "blur_y").viewport.get_texture()
			if title == "ライト":
				current = add.call(LAMP, base, "lamp", {"blurred": soft}).viewport.get_texture()
			else:
				current = add.call(LIGHT, base, "light", {"glow": soft}).viewport.get_texture()
		"発光", "グロー", "閃光":
			var glow: Texture2D = add.call(BRIGHT, current, "bright").viewport.get_texture()
			if title == "グロー":
				glow = add.call(GLOW, glow, "glow").viewport.get_texture()
			if title == "閃光":
				glow = add.call(STREAK, glow, "streak").viewport.get_texture()
			else:
				glow = add.call(BLUR, glow, "blur_x").viewport.get_texture()
				glow = add.call(BLUR, glow, "blur_y").viewport.get_texture()
			current = add.call(LIGHT, base, "light", {"glow": glow}).viewport.get_texture()
	if bool(shape[2]):
		current = add.call(CLIP, current, "clip").viewport.get_texture()
	return current


# 境界ぼかしの横・縦の範囲（本体：範囲は四捨五入、縦横比が正なら縦、負なら横を (1−|比|) 倍にして切り捨て）。
static func _border_reach(whole: float, aspect: float) -> Vector2i:
	var r := roundi(whole)
	var ratio := aspect / 100.0
	var x := r
	var y := r
	if ratio > 0.0:
		y = maxi(int((1.0 - ratio) * r), 0)
	elif ratio < 0.0:
		x = maxi(int((1.0 + ratio) * r), 0)
	return Vector2i(x, y)


# 描画面と物の画素の行き来（object_space の include の値）。
func _space(basis: Transform2D) -> Dictionary:
	var inverse := basis.affine_inverse()
	return {"to_object_x": inverse.x, "to_object_y": inverse.y, "to_object_origin": inverse.origin,
		"from_object_x": basis.x, "from_object_y": basis.y, "from_object_origin": basis.origin,
		"rect_min": _rect_now.position, "rect_max": _rect_now.end}


# ぼかしと光の効果の段ごとの値。
func _spread(role: String, item: Dictionary, basis: Transform2D) -> Dictionary:
	var title := String(item.filter_name)
	var n := func(key: String) -> float: return number(item, key)
	var flat := Transform2D(basis.x, basis.y, Vector2.ZERO)
	var scale := sqrt(absf(basis.determinant()))
	# 縦横比（−100〜100）：正で縦を、負で横を短くする。
	var aspect_reach := func(r: float, aspect: float) -> Vector2:
		return Vector2(r * (1.0 + minf(aspect, 0.0) / 100.0), r * (1.0 - maxf(aspect, 0.0) / 100.0))
	var spread := 0.0
	var reach := Vector2.ZERO
	match title:
		"ぼかし":
			reach = aspect_reach.call(n.call("filter_11_01"), n.call("filter_11_02"))
		"境界ぼかし":
			reach = aspect_reach.call(n.call("effect_16_01"), n.call("effect_16_02"))
		"拡散光":
			spread = n.call("filter_19_02")
		"発光":
			spread = n.call("filter_17_02")
		"グロー":
			spread = n.call("filter_16_06")
		"ライト":
			spread = n.call("effect_21_02")
		"シャープ":
			spread = n.call("filter_27_02")
	if reach == Vector2.ZERO:
		reach = Vector2(spread, spread)
	var light_color := color_or_clear(option(item, "光色"))
	match role:
		"box_x", "box_y" when title == "境界ぼかし":
			# 本体：透明度を幅 2×範囲＋1 の箱で1回ずつぼかす。
			var parameters := _space(basis)
			var r: Vector2i = _border_reach(n.call("effect_16_01"), n.call("effect_16_02"))
			parameters.merge({"axis": 0 if role == "box_x" else 1, "radius_a": r.x if role == "box_x" else r.y,
				"radius_b": 0, "light_k": 0.0, "keep_edges": false})
			return parameters
		"box_x", "box_y":
			# 本体：範囲は四捨五入した整数。縦横比が正なら縦、負なら横を (1−|比|) 倍に（小数は切り捨て）。
			var whole: int = roundi(n.call("filter_11_01"))
			var ratio: float = n.call("filter_11_02") / 100.0
			var along := whole
			if role == "box_y" and ratio > 0.0:
				along = maxi(int((1.0 - ratio) * whole), 0)
			elif role == "box_x" and ratio < 0.0:
				along = maxi(int((1.0 + ratio) * whole), 0)
			var light: int = roundi(n.call("filter_11_03"))
			var parameters := _space(basis)
			parameters.merge({"axis": 0 if role == "box_x" else 1, "radius_a": along - along / 2, "radius_b": along / 2,
				"light_k": 1.0 + light * 0.15 if light >= 1 else 0.0, "keep_edges": bool(option(item, "サイズ固定"))})
			return parameters
		"blur_x", "blur_y":
			var axis: Vector2 = flat.x if role == "blur_x" else flat.y
			var r: float = reach.x if role == "blur_x" else reach.y
			return {"direction": axis.normalized() if axis.length() > 0.0 else Vector2.RIGHT, "radius": r * axis.length(),
				"light": n.call("filter_11_03") if title == "ぼかし" else 0.0,
				"halo": n.call("filter_17_04") / 20.0 if title == "発光" else 0.0}
		"border":
			var parameters := _space(basis)
			parameters.merge({"mode": 1 if bool(option(item, "透明度の境界をぼかす")) else 0,
				"reach": Vector2(_border_reach(n.call("effect_16_01"), n.call("effect_16_02")))})
			return parameters
		"streak":
			var parameters := _space(basis)
			var size_now := _rect_now.size
			var fixed := bool(option(item, "サイズ固定"))
			if title == "方向ブラー":
				# 本体：読む向きは (−sin, cos)×範囲、回数は 範囲 と物の対角線の短い方を切り上げて 5 以上。
				var a := deg_to_rad(n.call("filter_14_02"))
				var r: float = n.call("filter_14_01")
				var count := maxi(5, ceili(minf(size_now.length(), r))) if r > 0.0 else 0
				parameters.merge({"mode": 0, "step": Vector2(-sin(a), cos(a)) * r / maxf(count, 1),
					"count": count, "one_side": bool(option(item, "片方向のみ")),
					"bound": fixed and bool(option(item, "画像の領域外を境界色とする"))})
			elif title == "放射ブラー":
				# 本体：中心は物の中心＋(X, Y)。回数は、広がる分（物の大きさまで）の縦横の対角線で 10 以上。
				var amount: float = n.call("filter_13_01") / 100.0
				var middle := Vector2(n.call("filter_13_02"), n.call("filter_13_03"))
				var count := 0
				if amount > 0.0:
					var grow := 1.0 / (1.0 - amount)
					var at := size_now * 0.5 + middle
					var left := Vector2(mini(0, int(at.x - grow * at.x - 0.5)), mini(0, int(at.y - grow * at.y - 0.5)))
					var right := Vector2(maxi(int(size_now.x), int(at.x - (at.x - size_now.x) * grow + 0.5)) - size_now.x,
						maxi(int(size_now.y), int(at.y - (at.y - size_now.y) * grow + 0.5)) - size_now.y)
					var spread_px := Vector2(minf(maxf(-left.x, right.x), size_now.x), minf(maxf(-left.y, right.y), size_now.y))
					count = maxi(10, int(spread_px.length()))
				parameters.merge({"mode": 1, "center": middle, "amount": amount, "count": count, "bound": false})
			else:
				parameters.merge({"mode": 2, "center": basis * Vector2(n.call("filter_18_02"), n.call("filter_18_03")),
					"amount": 1.0, "bound": false})
			return parameters
		"lens":
			return {"radius": n.call("filter_12_01") * scale, "light": n.call("filter_12_02"),
				"shape": _choice(item, "形状", LENS_SHAPES)}
		"bright":
			var threshold := 0.0
			if title == "発光":
				threshold = n.call("filter_17_03") / 100.0
			elif title == "グロー":
				threshold = n.call("filter_16_04") / 100.0
			return {"threshold": threshold, "tint": light_color}
		"glow":
			var lines: int = [2, 3, 4, 5, 6, 1][_choice(item, "形状", GLOW_SHAPES)]
			return {"lines": lines, "angle": n.call("filter_16_03"), "length_px": n.call("filter_16_02") * scale,
				"ratio": n.call("filter_16_05"), "turn": rad_to_deg(flat.get_rotation())}
		"light":
			var strength := 1.0
			var mode := 0
			match title:
				"拡散光":
					strength = n.call("filter_19_01") / 100.0
					mode = 1
				"発光":
					strength = n.call("filter_17_01") / 100.0
				"グロー":
					strength = n.call("filter_16_01") / 100.0
					mode = 2 if bool(option(item, "光成分のみ")) else 0
				"閃光":
					strength = n.call("filter_18_01") / 100.0 * 2.0
					mode = 3 if String(option(item, "合成モード")) == "後方に合成" else 0
			return {"strength": strength, "mode": mode}
		"lamp":
			var lamp := color_of(option(item, "色"), Color.WHITE)
			return {"strength": n.call("effect_21_01") / 100.0, "ratio": n.call("effect_21_03"),
				"backlight": bool(option(item, "逆光")), "lamp": Vector3(lamp.r, lamp.g, lamp.b)}
		"clip":
			return _space(basis)
		"sharp":
			return {"strength": n.call("filter_27_01") / 100.0}
		"stroke_x":
			return {"radius": n.call("effect_23_01") * scale}
		"stroke":
			var parameters := _space(basis)
			var rim := color_of(option(item, "縁色"))
			var pattern := _image(option(item, "パターン画像"))
			parameters.merge({"radius": n.call("effect_23_01") * scale,
				"soft": n.call("effect_23_01") * n.call("effect_23_02") / 100.0 * scale,
				"tint": Vector3(rim.r, rim.g, rim.b), "use_pattern": pattern != null, "pattern": pattern,
				"pattern_size": pattern.get_size() if pattern != null else Vector2.ONE})
			return parameters
	return {}


# 形や画素の並びを変える1段の効果の値。
func _shape(item: Dictionary, basis: Transform2D) -> Dictionary:
	var n := func(key: String) -> float: return number(item, key)
	var flat := Transform2D(basis.x, basis.y, Vector2.ZERO)
	var scale := sqrt(absf(basis.determinant()))
	if String(item.filter_name) == SCENE_SCRIPT:
		return _script_scene(item, basis)
	if String(item.filter_name) in SCENE_TITLES:
		return _scene(item, scale)
	if String(item.filter_name) in COPY_TITLES:
		if item.filter_name == "砕け散る":
			var shards := _shatter_object(item, basis, _rect_now, Vector2(_source.size), _age(item))
			# 始まる前は元の物をそのまま描く（写しの段は元の絵を消すので、元の絵を一枚の破片として置く）。
			if shards.is_empty():
				shards = [{"source": "after", "points": PackedVector2Array([Vector2.ZERO, Vector2(_source.size.x, 0.0),
					Vector2(_source.size), Vector2(0.0, _source.size.y)]), "uvs": PackedVector2Array(FIGURE_UVS), "color": Color.WHITE}]
			return {"pieces": shards}
		if item.filter_name in ["立方体(カメラ制御)", "球体(カメラ制御)"]:
			return {"pieces": _solid(item, basis, _rect_now, Vector2(_source.size))}
		if item.filter_name == CustomDraw.TITLE:
			return {"pieces": CustomDraw.pieces(item, basis, _rect_now, Vector2(_source.size))}
		if item.filter_name == ParticleOutputDraw.TITLE:
			return {"pieces": ParticleOutputDraw.pieces(item, basis, _rect_now, Vector2(_source.size))}
		if item.filter_name == "粒子化":
			var grains := _particles(item, basis, _rect_now, Vector2(_source.size), _age(item))
			# 始まる前は元の物をそのまま描く（元の絵を一枚の粒として置く）。
			if grains.is_empty():
				grains = [{"source": "after", "points": PackedVector2Array([Vector2.ZERO, Vector2(_source.size.x, 0.0),
					Vector2(_source.size), Vector2(0.0, _source.size.y)]), "uvs": PackedVector2Array(FIGURE_UVS), "color": Color.WHITE}]
			return {"pieces": grains}
		if item.filter_name == "オブジェクト分割":
			return {"pieces": _split(item, basis, _rect_now, Vector2(_source.size))}
		if item.filter_name == "簡易変形(カメラ制御)":
			return {"pieces": _deform_3d(item, basis, _rect_now, Vector2(_source.size))}
		if item.filter_name == "メッシュ変形":
			return {"pieces": _mesh(item, basis, _rect_now, Vector2(_source.size))}
		if item.filter_name == SCRIPT_COPIES:
			return {"pieces": ScriptRender.pieces(item, basis, Vector2(_source.size), _rect_now)}
		return {"pieces": _copies(item, basis, Vector2(_source.size), _age(item))}
	var parameters := _space(basis)
	match String(item.filter_name):
		Lights.PASS_TITLE:
			# 光を当てる段。物の画素からカメラ前の舞台の点へ写すため、物の絵の中心（_center）を使う。
			parameters.merge(Lights.values(item, _center, float(_source.size.x) / Lights.STAGE.x))
		"反転":
			parameters.merge({"flip_x": bool(option(item, "左右反転")), "flip_y": bool(option(item, "上下反転")),
				"invert_luma": bool(option(item, "輝度反転")), "invert_hue": bool(option(item, "色相反転")),
				"invert_alpha": bool(option(item, "透明度反転"))})
		"クリッピング":
			var cut := _clip_edges(item)
			var kept := Rect2(_rect_now.position + Vector2(cut.z, cut.x), _rect_now.size - Vector2(cut.z + cut.w, cut.x + cut.y))
			parameters.merge({"mode": 0, "keep_min": kept.position, "keep_max": kept.end, "shift": _clip_shift(item)})
		"斜めクリッピング":
			parameters.merge({"mode": 1, "center": Vector2(n.call("filter_08_01"), n.call("filter_08_02")) + _rect_now.get_center(),
				"angle": n.call("filter_08_04"), "soft": n.call("filter_08_05"), "width": n.call("filter_08_06")})
		"扇クリッピング":
			var span: float = n.call("filter_09_05")
			var start: float = n.call("filter_09_04")
			if bool(option(item, "基準角を中央にする")):
				start -= span / 2.0
			parameters.merge({"mode": 2, "center": Vector2(n.call("filter_09_01"), n.call("filter_09_02")) + _rect_now.get_center(),
				"start": start, "span": span, "soft": n.call("filter_09_06")})
		"モザイク":
			parameters.merge({"size": n.call("filter_31_01"), "tile": bool(option(item, "タイル風"))})
		"ノイズ除去":
			return {"strength": n.call("filter_28_01") / 100.0, "range": n.call("filter_28_02") * scale,
				"threshold": n.call("filter_28_03") / 255.0 * 4.0}
		"エッジ抽出":
			var ink := color_of(option(item, "色"), Color.WHITE)
			return {"strength": n.call("filter_21_01") / 100.0 * 4.0, "threshold": n.call("filter_21_02") / 100.0,
				"tint": Vector3(ink.r, ink.g, ink.b), "luma_edge": bool(option(item, "輝度エッジを抽出")),
				"alpha_edge": bool(option(item, "透明度エッジを抽出")), "stride": maxf(scale, 1.0)}
		"色ずれ":
			var a := deg_to_rad(n.call("filter_20_02"))
			return {"offset": flat * (Vector2(sin(a), -cos(a)) * n.call("filter_20_01")),
				"kind": _choice(item, "色ずれの種類", SHIFT_KINDS), "strength": n.call("filter_20_03") / 100.0,
				"steps": n.call("filter_20_01")}
		"凸エッジ":
			var a := deg_to_rad(n.call("effect_26_03"))
			var toward := flat * Vector2(sin(a), -cos(a))
			return {"width": n.call("effect_26_01") * scale, "height": n.call("effect_26_02"),
				"light": toward.normalized() if toward.length() > 0.0 else Vector2.UP}
		"ローテーション":
			parameters.merge({"mode": 0, "quarter": roundi(n.call("filter_43_01"))})
		"リサイズ":
			parameters.merge({"mode": 1, "scale": _resize_scale(item, _rect_now), "nearest": bool(option(item, "補間なし"))})
		"画像ループ":
			var tiled := _loop_rect(item, _rect_now)
			parameters.merge({"mode": 2, "kept_min": tiled.position, "kept_max": tiled.end,
				"offset": Vector2(n.call("effect_50_03"), n.call("effect_50_04"))})
		"ミラー":
			var mirror := _mirror(item, _rect_now)
			parameters.merge({"mode": 3, "axis": mirror.axis, "kept_min": mirror.kept.position, "kept_max": mirror.kept.end,
				"copy_min": mirror.copy.position, "copy_max": mirror.copy.end, "line": mirror.line,
				"fade_edge": mirror.fade_edge, "fade_rate": mirror.fade_rate, "alpha": 1.0 - n.call("effect_56_01") / 100.0,
				"shift": mirror.shift})
		"ラスター":
			var reach: float = n.call("filter_23_01")
			var wave: float = n.call("filter_23_02")
			parameters.merge({"mode": 4, "vertical": bool(option(item, "縦ラスター")), "amplitude": reach if wave > 0.0 else 0.0,
				"wavelength": maxf(wave, 1.0), "phase": n.call("filter_23_04") * _age(item), "bias": n.call("filter_23_03") / 100.0,
				"random_amplitude": bool(option(item, "ランダム振幅"))})
		"波紋":
			var speed: float = n.call("filter_22_06")
			parameters.merge({"mode": 5, "center": _rect_now.get_center() + Vector2(n.call("filter_22_01"), n.call("filter_22_02")),
				"amplitude": n.call("filter_22_05") * 0.5, "wavelength": maxf(n.call("filter_22_04") * 2.0, 1.0),
				"front": speed * _age(item), "spreading": speed > 0.0 and not bool(item.get("ripple_filled", false)),
				"ripples": maxf(n.call("filter_22_07"), 0.0),
				"gap": maxf(n.call("filter_22_08"), 0.0), "swell": maxf(n.call("filter_22_09"), 0.0)})
		"極座標変換":
			var ring := _polar_radii(item, _rect_now)
			parameters.merge({"mode": 6, "kept_min": _rect_now.position, "kept_max": _rect_now.end, "inner": ring.x,
				"outer": ring.y, "turn": n.call("effect_33_03"), "swirl": n.call("effect_33_04")})
		"枠線":
			var frame := _frame_rect(item, _rect_now)
			var ink := color_of(option(item, "枠色"), Color.WHITE)
			var pattern := _image(option(item, "パターン画像"))
			parameters.merge({"outer_min": frame.position, "outer_max": frame.end, "line_width": maxf(n.call("effect_24_03"), 0.0),
				"corner": maxf(n.call("effect_24_04"), 0.0), "tint": Vector3(ink.r, ink.g, ink.b), "use_pattern": pattern != null,
				"pattern": pattern, "pattern_size": pattern.get_size() if pattern != null else Vector2.ONE})
		"領域拡張":
			var edges := _expand_edges(item)
			var grown := _expand_rect(item, _rect_now)
			parameters.merge({"mode": 7, "kept_min": grown.position, "kept_max": grown.end,
				"shift": Vector2(edges.z - edges.w, edges.x - edges.y) * 0.5, "fill": bool(option(item, "塗りつぶし"))})
		"インターレース解除":
			parameters.merge({"mode": 8, "field": _choice(item, "解除方法", DEINTERLACE)})
		"マスク":
			parameters.merge(_mask(item, _rect_now))
		"ワイプ":
			parameters.merge(_wipe(item, _rect_now, _age(item), _span(item)))
		"ノイズ", "ノイズ(仮想バッファ)":
			parameters.merge(_noise(item, _age(item)))
		"揺らぎ":
			parameters.merge(_sway(item, _age(item)))
		"ディスプレイスメントマップ":
			parameters.merge(_displace(item, _rect_now))
		"万華鏡":
			parameters.merge(_kaleido(item, _rect_now))
		"画像合成":
			parameters.merge(_overlay(item))
		"簡易変形":
			var corners := quad_corners(item, _rect_now)
			parameters.merge({"corner_a": corners[0], "corner_b": corners[1], "corner_c": corners[2], "corner_d": corners[3]})
	return parameters


# 簡易変形の四隅（左上・右上・右下・左下、物の画素）。座標は物の中心からの 8 個の数。
# 16 個なら、前の 8 個（始め）から後の 8 個（終わり）へ時間経過の割合で動かす。
# 座標が無いか数が合わなければ、元の物の四隅（形は変わらない）。
# シーンチェンジの値。経過は 0（前の場面）〜1（後の場面）。台本のものは、AviUtl2 に付いている台本と同じ考え方で
# 時刻から動きの量を決め、シェーダーで前と後の場面を重ねる。
func _scene(item: Dictionary, scale: float) -> Dictionary:
	var n := func(key: String) -> float: return number(item, key)
	var span := _span(item)
	var t := clampf(_age(item) / span, 0.0, 1.0) if span > 0.0 else 1.0
	var stage := Vector2(_source.size) / maxf(scale, 1e-6)
	var title := String(item.filter_name)
	var result := {"before": item.get("before"), "progress": t, "surface_size": Vector2(_source.size), "pixel_scale": scale,
		"seed": float(posmod(int(item.get("seed", 0)), 1000)), "s_camera": CAMERA_DISTANCE}
	match title:
		"シーンチェンジ":
			result.merge({"kind": maxi(SCENE_KINDS.find(String(option(item, "種類"))), 0),
				"angle": n.call("filter_32_02"), "count": n.call("filter_32_03"), "softness": n.call("filter_32_04"),
				"vertical": bool(option(item, "縦方向")), "reverse": bool(option(item, "反転")),
				"keep_aspect": bool(option(item, "縦横比固定"))})
		"発光(シーンチェンジ)", "レンズブラー(シーンチェンジ)":
			# 前半は前の場面を、後半は後の場面を使い、真ん中で一番強くする。
			var half := t * 2.0
			var late := half > 1.0
			if late:
				half = 2.0 - half
			var reach := stage.length() / 4.0
			if title == "発光(シーンチェンジ)":
				var strength := pow(half, 4.0)
				result.merge({"kind": 13, "s_late": late, "s_gain": (100.0 + n.call("filter_33_01") * strength) / 100.0,
					"s_glow": 0.5 * strength, "s_spread_radius": reach * scale})
			else:
				result.merge({"kind": 14, "s_late": late, "s_spread_radius": reach * half * half * scale})
		"ドア(シーンチェンジ)":
			var turn := PI * t / 2.0
			if not bool(option(item, "手前に開く")):
				turn = -turn * 1.5
			result.merge({"kind": 15, "s_swing": turn})
		"起き上がる(シーンチェンジ)":
			result.merge({"kind": 16, "s_swing": deg_to_rad(90.0 * rise_amount(1.0 - t, n.call("filter_36_01")))})
		"リール回転(シーンチェンジ)":
			result.merge(_reel(item, t, span))
		"図形ワイプ(シーンチェンジ)":
			result.merge(_figure_wipe(item, t, stage))
		"図形で隠す(シーンチェンジ)":
			result.merge(_hide_with_figures(item, t, span, stage, scale))
		"図形で隠す(放射)(シーンチェンジ)":
			result.merge(_burst_figures(item, t, span, stage, scale))
		"砕け散る(シーンチェンジ)":
			result.merge({"kind": 22, "pieces": _shatter(item, t, stage, scale, int(result.seed))})
		"ページめくり(シーンチェンジ)":
			result.merge({"kind": 19, "s_swing": PI * t, "s_page_depth": n.call("filter_42_02") / 100.0,
				"s_shade": (100.0 - n.call("filter_42_01") * (1.0 - absf(cos(PI * t)))) / 100.0})
	return result


# 自作の場面切替（段階6f）の描く四角：後の場面を全体に敷き、その上に文の描いたものを重ねる。
# 仮想バッファの描く回の入れ物は、描き手が読めるように先頭のままにする。
func _script_scene(item: Dictionary, basis: Transform2D) -> Dictionary:
	var surface := Vector2(_source.size)
	var pieces := ScriptRender.pieces(item, basis, surface, _rect_now)
	var below := {"source": "before", "points": PackedVector2Array([Vector2.ZERO, Vector2(surface.x, 0.0), surface,
		Vector2(0.0, surface.y)]), "uvs": PackedVector2Array(FIGURE_UVS), "color": Color.WHITE}
	pieces.insert(1 if not pieces.is_empty() and pieces[0].has("buffers") else 0, below)
	var span := _span(item)
	# progress は、文が同じ物を描き続けるコマでも描き直すための値。
	return {"pieces": pieces, "before": item.get("before"),
		"progress": clampf(_age(item) / span, 0.0, 1.0) if span > 0.0 else 1.0}


# 起き上がる：倒れた量（1＝寝ている、0＝立っている）。勢いが大きいほど起き上がった後に揺れる。
static func rise_amount(t: float, force: float) -> float:
	var steps := force * 2.0 + 1.0
	if steps <= 1.0:
		return t * t
	if t > 1.0 - 1.0 / steps:
		return 1.0 - (1.0 - t) * steps
	var u := t * steps / (steps - 1.0)
	return sin((u - 1.0) * (steps - 1.0) * PI) * u * 0.4 / (1.0 + (1.0 - u) * 3.0)


# リール回転：前と後の場面を縦（横回転なら横）に並べて回す。回る向きにぼかす。
static func _reel(item: Dictionary, t: float, span: float) -> Dictionary:
	var sideways := bool(option(item, "横回転"))
	var turn := -cos(PI * t)
	var blur := 1.0 - absf(turn)
	blur = 2.0 * blur * blur * number(item, "filter_37_02") / 100.0 / maxf(span * FRAMES_PER_SECOND, 1.0)
	turn = (turn + 1.0) * (turn + 1.0) - 1.0 if turn < 0.0 else 1.0 - (1.0 - turn) * (1.0 - turn)
	var spins := number(item, "filter_37_01")
	if spins == 0.0:
		spins = span * 2.0
		if sideways:
			spins = -spins
	var count := floorf(absf(spins) + 0.5)
	turn *= count
	blur *= count
	var step := fposmod(turn, 1.0)
	var way := -1.0 if spins < 0.0 else 1.0
	return {"kind": 17, "vertical": not sideways, "s_reel_first": turn >= 0.0, "s_reel_second": turn >= -1.0,
		"s_reel_offset": way * step, "s_reel_way": way, "s_reel_blur": blur}


# 図形ワイプ：画面を図形の大きさの升に分け、向きに沿って順に図形を大きくして後の場面を見せる。
static func _figure_wipe(item: Dictionary, t: float, stage: Vector2) -> Dictionary:
	var cell := maxf(number(item, "filter_38_01"), 5.0)
	var heading := deg_to_rad(number(item, "filter_38_02"))
	var a := sin(heading)
	var b := -cos(heading)
	var columns := ceilf(stage.x / cell)
	var rows := ceilf(stage.y / cell)
	var reach := 1.0
	if absf(a) > absf(b):
		reach = absf((columns + absf(rows * b / a)) / 2.0 / a)
	else:
		reach = absf((rows + absf(columns * a / b)) / 2.0 / b)
	return {"kind": 18, "s_cell": cell, "s_heading": Vector2(a, b), "s_reach": reach, "s_cells": Vector2(columns, rows),
		"s_zoom": number(item, "filter_38_03") / 100.0, "s_spin": number(item, "filter_38_04"),
		"s_spin_speed": number(item, "filter_38_05"), "s_delay": number(item, "filter_38_06") / 100.0,
		"s_figure": _figure_texture(String(option(item, "図形名")), Vector2.ONE)}


# 物の写しの並び（円形配置・ランダム配置）。写しは物の中心からの位置・回転・奥行き（物の画素）で置き、
# basis（物の画素→描画面の画素）で描画面の四角へ写す。奥行きはカメラの距離で小さくし、遠い物から描く。
static func _copies(item: Dictionary, basis: Transform2D, surface: Vector2, age: float) -> Array:
	var places := []
	var seed := posmod(int(item.get("seed", 0)), 1000)
	if item.filter_name == ENTRY_COPIES:
		for offset: Vector2 in item.get("copy_offsets", []):
			places.append([Vector3(offset.x, offset.y, 0.0), 0.0, 1.0])
	elif item.filter_name == "円形配置":
		var count := maxi(int(number(item, "effect_54_05")), 1)
		var flat := bool(option(item, "水平配置(カメラ制御)"))
		var flip := bool(option(item, "向き反転"))
		for i in range(1, count + 1):
			var r := ((i - (count + 1) / 2.0) * number(item, "effect_54_01") / 50.0 / count + number(item, "effect_54_03") / 180.0) * PI
			var x := sin(r) * number(item, "effect_54_02")
			var y := -cos(r) * number(item, "effect_54_02")
			var turn := rad_to_deg(r)
			if flip:
				y = -y
				turn = -turn
			var depth := 0.0
			var spin := 0.0
			var squash := 1.0
			if flat:
				depth = y
				y = number(item, "effect_54_04") * turn / 360.0
				if not bool(option(item, "回転無し")):
					squash = cos(deg_to_rad(turn))
			else:
				depth = number(item, "effect_54_04") * turn / 360.0
				if not bool(option(item, "回転無し")):
					spin = turn
			places.append([Vector3(x, y, depth), spin, squash])
	else:
		var count := int(number(item, "effect_55_01"))
		var half := number(item, "effect_55_02") / 2.0
		var speed := number(item, "effect_55_03")
		var spread := number(item, "effect_55_04")
		var deep := bool(option(item, "3D配置(カメラ制御)"))
		var tilted := bool(option(item, "ランダム角度"))
		for i in range(1, count + 1):
			var at := Vector3(_random(-1.0, 1.0, i, 10, seed), _random(-1.0, 1.0, i, 11, seed),
				_random(-1.0, 1.0, i, 12, seed) if deep else 0.0) * half
			if spread > 0.0:
				at += Vector3(_random(-1.0, 1.0, i, 20, seed), _random(-1.0, 1.0, i, 21, seed),
					_random(-1.0, 1.0, i, 22, seed) if deep else 0.0) * spread
			var spin := _random(0.0, 360.0, i, 32, seed) if tilted else 0.0
			var squash := 1.0
			if speed > 0.0:
				spin += age * _random(0.0, 3600.0, i, 42, seed) * speed / 100.0
			if deep and tilted and not bool(option(item, "カメラの方向を向く")):
				# 横を軸に回した分だけ細く見せる（奥行きのある回転の近い形）。
				squash = cos(deg_to_rad(_random(0.0, 360.0, i, 31, seed) + age * (_random(0.0, 3600.0, i, 41, seed) * speed / 100.0)))
			places.append([at, spin, squash])
	# 遠い（奥行きの大きい）物から描く。
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0].z > b[0].z)
	var back := basis.affine_inverse()
	var corners := [Vector2.ZERO, Vector2(surface.x, 0.0), surface, Vector2(0.0, surface.y)]
	var pieces := []
	for place: Array in places:
		var at: Vector3 = place[0]
		var depth := CAMERA_DISTANCE + at.z
		if depth <= 1.0:
			continue
		var near := CAMERA_DISTANCE / depth
		# 写しごとの拡大と不透明度（スクリプト制御の obj.draw だけが持つ）。この段の絵は透明度を掛けない色なので透明度だけ掛ける。
		var grow := float(place[3]) if place.size() > 3 else 1.0
		var fade := float(place[4]) if place.size() > 4 else 1.0
		var move := Transform2D(deg_to_rad(float(place[1])), Vector2(near * float(place[2]), near) * grow, 0.0, Vector2(at.x, at.y) * near)
		var whole := basis * move * back
		var points := PackedVector2Array()
		for corner: Vector2 in corners:
			points.append(whole * corner)
		pieces.append({"source": "after", "points": points, "uvs": PackedVector2Array(FIGURE_UVS),
			"color": Color(1.0, 1.0, 1.0, fade)})
	return pieces


# 決まった乱数（AviUtl2 の obj.rand と同じく、番号が同じなら同じ値）。
static func _random(low: float, high: float, a: int, b: int, seed: int) -> float:
	var mixed := hash([seed, a, b])
	return low + (high - low) * float(posmod(mixed, 1000003)) / 1000003.0


# 図形の色。色が空なら番号ごとに赤・緑・青の間の色を選ぶ（台本と同じ考え方）。
static func _figure_color(item: Dictionary, index: int, seed: int) -> Color:
	var text: Variant = option(item, "色")
	if text is String and not String(text).is_empty():
		return color_of(text, Color.WHITE)
	var c := (_random(0.0, 100.0, index, 0, seed) - 50.0) / 100.0
	if c < 0.0:
		return Color(0.0, floorf(cos(PI * c) * 255.0) / 255.0, floorf(sin(-PI * c) * 255.0) / 255.0)
	return Color(floorf(sin(PI * c) * 255.0) / 255.0, floorf(cos(PI * c) * 255.0) / 255.0, 0.0)


# 舞台の中心が原点の位置に、大きさ size の図形を回して置いた四隅（描画面の画素）。
static func _figure_quad(center: Vector2, size: float, turn_degrees: float, stage: Vector2, scale: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var turn := Transform2D(deg_to_rad(turn_degrees), center)
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		points.append((turn * (corner * size) + stage * 0.5) * scale)
	return points


const FIGURE_UVS := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
# 図形で隠す：最後の4つの図形の決まった位置（画面の大きさに対する割合）と、出る時刻のずれ。
const LAST_FIGURES_X := [-0.30, 0.30, 0.33, -0.33]
const LAST_FIGURES_Y := [-0.33, 0.33, -0.30, 0.30]
const LAST_FIGURES_DELAY := [0.0, 2.0, 1.0, 3.0]


# 図形で隠す：図形が向きに沿って流れてきて画面を隠し、隠れている間に後の場面へ替わる。
static func _hide_with_figures(item: Dictionary, t: float, span: float, stage: Vector2, scale: float) -> Dictionary:
	var seed := posmod(int(item.get("seed", 0)), 1000)
	var count := maxi(int(number(item, "filter_39_05")), 4)
	var time := 2.0 * t - 1.0
	var length := span * 2.0
	var heading := deg_to_rad(number(item, "filter_39_01"))
	var reach := stage.length()
	var flow := Vector2(reach * sin(heading), -reach * cos(heading))
	var zoom := number(item, "filter_39_02") / 100.0
	var pieces := []
	for i in count + 1:
		var share := float(i) / count
		share *= share
		var speed := 1.5 + share * length
		var place := Vector2.ZERO
		var size := 0.0
		var lag := 0.0
		if i + 4 > count:
			var k := count - i
			size = 3.0 * share
			place = Vector2(LAST_FIGURES_X[k] * stage.x, LAST_FIGURES_Y[k] * stage.y)
			speed += LAST_FIGURES_DELAY[k]
		else:
			size = 0.2 + 1.8 * share * share
			place = Vector2(_random(0.0, stage.x, i, 1000, seed) - stage.x / 2.0, _random(0.0, stage.y, i, 2000, seed) - stage.y / 2.0)
			lag = (_random(0.0, 100.0, i, 3000, seed) - 50.0) / 100.0
		var center := place + flow * speed * (time + lag)
		var turn := number(item, "filter_39_03") + number(item, "filter_39_04") * (time + lag)
		pieces.append({"source": "figure", "points": _figure_quad(center, reach / 4.0 * size * zoom, turn, stage, scale),
			"uvs": PackedVector2Array(FIGURE_UVS), "color": _figure_color(item, i, seed)})
	return {"kind": 20, "pieces": pieces, "s_figure": _figure_texture(String(option(item, "図形名")), Vector2.ONE)}


# 図形で隠す(放射)：画面の中央から図形が次々に飛び出して画面を隠し、隠れている間に後の場面へ替わる。
static func _burst_figures(item: Dictionary, t: float, span: float, stage: Vector2, scale: float) -> Dictionary:
	var seed := posmod(int(item.get("seed", 0)), 1000)
	var reach := stage.length()
	var speed := maxf(number(item, "filter_40_05") * span / 100.0, 1.0)
	var count := maxi(int(number(item, "filter_40_04") * span), 1)
	var zoom := number(item, "filter_40_01") / 100.0
	var pieces := []
	for i in count + 1:
		var share := 1.0 - float(i) / count
		var run := t * (speed + 1.0) - share * speed
		if run <= 0.0 or run >= 1.0:
			continue
		var size := 0.4 + 1.1 * sin(share * PI)
		var heading := deg_to_rad(_random(0.0, 360.0, i, 4000, seed))
		var center := Vector2(reach * sin(heading), -reach * cos(heading)) * run
		var turn := number(item, "filter_40_02") + number(item, "filter_40_03") * run
		pieces.append({"source": "figure", "points": _figure_quad(center, reach / 4.0 * size * zoom, turn, stage, scale),
			"uvs": PackedVector2Array(FIGURE_UVS), "color": _figure_color(item, i, seed)})
	return {"kind": 21, "pieces": pieces, "s_figure": _figure_texture(String(option(item, "図形名")), Vector2.ONE)}


# 砕け散る：前の場面を細かい破片に割り、中心から吹き飛ばして落とす。破片は 3D で回り、カメラから見た位置に描く。
static func _shatter(item: Dictionary, t: float, stage: Vector2, scale: float, seed: int) -> Array:
	var n := func(key: String) -> float: return number(item, key)
	var time: float = n.call("filter_41_11") * 1.6 * t
	var shards := _shards(stage, time, n.call("filter_41_01") * stage.y / 480.0, n.call("filter_41_06") * stage.y / 480.0,
		Vector3(n.call("filter_41_02"), n.call("filter_41_03"), n.call("filter_41_04")),
		[n.call("filter_41_05"), n.call("filter_41_07"), n.call("filter_41_08"), n.call("filter_41_09"), n.call("filter_41_10")], seed)
	var pieces := []
	for shard: Dictionary in shards:
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 4:
			var spot: Vector3 = shard.spots[k]
			points.append((Vector2(spot.x, spot.y) * CAMERA_DISTANCE / (CAMERA_DISTANCE + spot.z) + stage * 0.5) * scale)
			uvs.append(shard.flat[k] / stage)
		pieces.append({"source": "before", "points": points, "uvs": uvs, "color": Color.WHITE})
	return pieces


# 立方体・球体(カメラ制御)：物の絵を、立方体の6面それぞれ、または球の表面に貼って描く（AviUtl2 に付いている台本と同じ考え方）。
# 立体の向きは物の X軸・Y軸回転（item.turn、度）。Z軸回転と大きさ・位置は物の行列（basis）がそのまま掛ける。
# 奥行きはカメラの距離で小さくし、遠い面から描く（手前の面が上に重なる）。
static func _solid(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2) -> Array:
	var turn: Vector2 = item.get("turn", Vector2.ZERO)
	var spin := Basis.from_euler(Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), 0.0), EULER_ORDER_YXZ)
	var faces := []
	var reach := number(item, "effect_36_01" if item.filter_name == "立方体(カメラ制御)" else "effect_37_01")
	if item.filter_name == "立方体(カメラ制御)":
		for face: Array in CUBE_FACES:
			var corners := []
			for corner: Vector3 in face:
				corners.append(corner * reach)
			faces.append([corners, FIGURE_UVS])
	else:
		var rows := 50
		var columns := 50
		for y in rows:
			for x in columns:
				var corners := []
				var uvs := []
				for step: Vector2i in [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]:
					var ring := reach * sin(PI * step.y / rows)
					corners.append(Vector3(ring * sin(TAU * step.x / columns), -reach * cos(PI * step.y / rows),
						-ring * cos(TAU * step.x / columns)))
					uvs.append(Vector2(float(step.x) / columns, float(step.y) / rows))
				faces.append([corners, uvs])
	var middle := rect.get_center()
	var drawn := []
	for face: Array in faces:
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		var depth := 0.0
		var hidden := false
		for k in 4:
			var spot: Vector3 = spin * face[0][k]
			if CAMERA_DISTANCE + spot.z <= 1.0:
				hidden = true
				break
			depth += spot.z
			points.append(basis * (Vector2(spot.x, spot.y) * CAMERA_DISTANCE / (CAMERA_DISTANCE + spot.z) + middle))
			uvs.append(basis * (rect.position + face[1][k] * rect.size) / surface)
		if not hidden:
			drawn.append([depth, {"source": "after", "points": points, "uvs": uvs, "color": Color.WHITE}])
	drawn.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var pieces := []
	for entry: Array in drawn:
		pieces.append(entry[1])
	return pieces


# オブジェクト分割：物を横・縦に分けた破片にする。破片ひとつずつが個別オブジェクトになり、
# 後に付いた個別オブジェクトの効果（item.arrange）は、破片の中心のずれ（物の中心から）を動かす。効果が無ければ元の絵のまま。
static func _split(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2) -> Array:
	var columns := int(number(item, "effect_51_01"))
	var rows := int(number(item, "effect_51_02"))
	var moves: Array = item.get("arrange", [])
	var middle := rect.get_center()
	var cell := rect.size / Vector2(columns, rows)
	var pieces := []
	for y in rows:
		for x in columns:
			var corner := rect.position + cell * Vector2(x, y)
			var center := corner + cell * 0.5 - middle
			var shift := Moves.arranged(moves, center) - center if not moves.is_empty() else Vector2.ZERO
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			for step: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)]:
				var spot := corner + cell * step
				points.append(basis * (spot + shift))
				uvs.append(basis * spot / surface)
			pieces.append({"source": "after", "points": points, "uvs": uvs, "color": Color.WHITE})
	return pieces


# 簡易変形(カメラ制御)：物の四隅（左上・右上・右下・左下）を「座標」の 3D の点（物の中心が原点の x,y,z を順に）へ動かし、
# 間を細かく分けて引き伸ばす。座標が 24 個なら前の 12 個から後の 12 個へ「時間経過」（％）で動かす。
# 奥行きはカメラの距離で小さくする（AviUtl2 に付いている台本と同じ考え方）。座標が合わなければ元の四隅のまま。
static func _deform_3d(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2) -> Array:
	var half := rect.size * 0.5
	var corners: Array[Vector3] = [Vector3(-half.x, -half.y, 0), Vector3(half.x, -half.y, 0), Vector3(half.x, half.y, 0),
		Vector3(-half.x, half.y, 0)]
	var text: Variant = option(item, "座標")
	if text is String:
		var found := []
		var pattern := RegEx.create_from_string("-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")
		for hit: RegExMatch in pattern.search_all(text):
			found.append(float(hit.get_string()))
		if found.size() == 12 or found.size() == 24:
			var share := number(item, "effect_39_01") / 100.0 if found.size() == 24 else 0.0
			for i in 4:
				var start := Vector3(found[i * 3], found[i * 3 + 1], found[i * 3 + 2])
				var finish := Vector3(found[i * 3 + 12], found[i * 3 + 13], found[i * 3 + 14]) if found.size() == 24 else start
				corners[i] = start.lerp(finish, share)
	var steps := int(number(item, "effect_39_02"))
	var middle := rect.get_center()
	var pieces := []
	for y in steps:
		for x in steps:
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			var hidden := false
			for step: Vector2 in [Vector2(x, y), Vector2(x + 1, y), Vector2(x + 1, y + 1), Vector2(x, y + 1)]:
				var u := step.x / steps
				var v := step.y / steps
				var spot: Vector3 = corners[0].lerp(corners[1], u).lerp(corners[3].lerp(corners[2], u), v)
				if CAMERA_DISTANCE + spot.z <= 1.0:
					hidden = true
					break
				points.append(basis * (Vector2(spot.x, spot.y) * CAMERA_DISTANCE / (CAMERA_DISTANCE + spot.z) + middle))
				uvs.append(basis * (rect.position + Vector2(u, v) * rect.size) / surface)
			if not hidden:
				pieces.append({"source": "after", "points": points, "uvs": uvs, "color": Color.WHITE})
	return pieces


# 立方体の6面（中心が原点、辺の半分が 1）。手前（-Z）・奥・下・上・右・左。
const CUBE_FACES := [
	[Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1)],
	[Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1)],
	[Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
	[Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(1, -1, 1)],
	[Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)],
	[Vector3(-1, -1, 1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, 1, 1)],
]


# メッシュ変形：物を格子に分け、格子点を「座標」（物の中心が原点の x,y を左上から順に）へ動かして引き伸ばす。
# 格子のひと升はさらに細かく分け、升の中は四隅から双線形に決める（AviUtl2 に付いている台本と同じ考え方）。
# 座標の数が格子点の数と合わなければ元の格子のまま。変形率で元の格子との間を取る。
static func _mesh(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2) -> Array:
	var columns := int(number(item, "filter_25_02"))
	var rows := int(number(item, "filter_25_03"))
	var share := number(item, "filter_25_04")
	var ratio := number(item, "filter_25_01") / 100.0
	var middle := rect.get_center()
	var home := []
	for y in rows:
		for x in columns:
			home.append(Vector2(rect.size.x * (float(x) / (columns - 1) - 0.5), rect.size.y * (float(y) / (rows - 1) - 0.5)))
	var moved := home.duplicate()
	var text: Variant = option(item, "座標")
	if text is String:
		var found := []
		var pattern := RegEx.create_from_string("-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")
		for hit: RegExMatch in pattern.search_all(text):
			found.append(float(hit.get_string()))
		if found.size() == home.size() * 2:
			for i in home.size():
				moved[i] = home[i].lerp(Vector2(found[i * 2], found[i * 2 + 1]), ratio)
	var across := ceili(share / columns)
	var down := ceili(share / rows)
	var pieces := []
	var place := func(point: Vector2) -> Vector2: return basis * (middle + point)
	var read := func(point: Vector2) -> Vector2: return basis * (rect.position + point) / surface
	for py in rows - 1:
		for px in columns - 1:
			var a: Vector2 = moved[px + py * columns]
			var b: Vector2 = moved[px + 1 + py * columns]
			var c: Vector2 = moved[px + 1 + (py + 1) * columns]
			var d: Vector2 = moved[px + (py + 1) * columns]
			for sy in down:
				for sx in across:
					var points := PackedVector2Array()
					var uvs := PackedVector2Array()
					for corner: Vector2 in [Vector2(sx, sy), Vector2(sx + 1, sy), Vector2(sx + 1, sy + 1), Vector2(sx, sy + 1)]:
						var u := corner.x / across
						var v := corner.y / down
						points.append(place.call(a.lerp(b, u).lerp(d.lerp(c, u), v)))
						uvs.append(read.call(Vector2(rect.size.x * (px + u) / (columns - 1), rect.size.y * (py + v) / (rows - 1))))
					pieces.append({"source": "after", "points": points, "uvs": uvs, "color": Color.WHITE})
	return pieces


# 物の砕け散る：物を破片に割って飛ばす。開始時間より前はそのまま描く（返す並びが空）。
static func _shatter_object(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2, age: float) -> Array:
	var n := func(key: String) -> float: return number(item, key)
	var step: float = n.call("effect_74_02")
	var time: float = age * step + n.call("effect_74_01") if step < 0.0 else age * step - n.call("effect_74_01")
	if time < 0.0 or not rect.has_area():
		return []
	var seed := posmod(int(item.get("seed", 0)), 1000)
	var shards := _shards(rect.size, time, n.call("effect_74_06"), n.call("effect_74_08"),
		Vector3(n.call("effect_74_03"), n.call("effect_74_04"), n.call("effect_74_05")),
		[n.call("effect_74_07"), n.call("effect_74_09"), n.call("effect_74_10"), n.call("effect_74_11"), n.call("effect_74_12")], seed)
	var middle := rect.get_center()
	var pieces := []
	for shard: Dictionary in shards:
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 4:
			var spot: Vector3 = shard.spots[k]
			points.append(basis * (Vector2(spot.x, spot.y) * CAMERA_DISTANCE / (CAMERA_DISTANCE + spot.z) + middle))
			uvs.append(basis * (shard.flat[k] + rect.position) / surface)
		pieces.append({"source": "after", "points": points, "uvs": uvs, "color": Color.WHITE})
	return pieces


# 粒子化（推定。AviUtl2 の式は本体にも付属の台本にも無い）。物を小さな粒に分け、起点から広がる波が届いた粒から飛ばす。
# 時間 = (経過 - 開始時間) × 再生速度。波は 速度 × 20 画素／秒で広がる。飛んだ粒は 角度（0 で上、右回り）の向きへ
# 粒子速度 × 200 画素／秒で進み、ゆがみで向きがばらけ、ゆらぎで横に揺れ、拡大速度で大きくなり、
# 1.5 秒で消える（ぼかしが大きいほど早く薄くなる）。始まる前（時間が 0 以下）は空を返す（元の物のまま描く）。
static func _particles(item: Dictionary, basis: Transform2D, rect: Rect2, surface: Vector2, age: float) -> Array:
	var n := func(key: String) -> float: return number(item, key)
	var time: float = (age - n.call("filter_49_01")) * n.call("filter_49_02")
	if time <= 0.0 or not rect.has_area():
		return []
	var cell := maxf(2.0, sqrt(rect.size.x * rect.size.y / PARTICLE_COUNT))
	var columns := maxi(1, ceili(rect.size.x / cell))
	var rows := maxi(1, ceili(rect.size.y / cell))
	var origin := rect.get_center() + Vector2(n.call("filter_49_03"), n.call("filter_49_04"))
	var wave: float = n.call("filter_49_05") * 20.0
	var heading := deg_to_rad(n.call("filter_49_06"))
	var pace: float = n.call("filter_49_07") * 200.0
	var growth: float = n.call("filter_49_08")
	var sway: float = n.call("filter_49_09")
	var bend: float = n.call("filter_49_10") / 100.0
	var soft: float = n.call("filter_49_11")
	var seed := posmod(int(item.get("seed", 0)), 1000)
	var pieces := []
	for y in rows:
		for x in columns:
			var corner := rect.position + Vector2(x, y) * cell
			var size := Vector2(minf(cell, rect.end.x - corner.x), minf(cell, rect.end.y - corner.y))
			var middle := corner + size * 0.5
			var delay := middle.distance_to(origin) / wave if wave > 0.0 else INF
			var flown := time - delay
			var shift := Vector2.ZERO
			var grow := 1.0
			var fade := 1.0
			if flown > 0.0:
				var r := [_grain_random(seed, x, y, 0), _grain_random(seed, x, y, 1), _grain_random(seed, x, y, 2),
					_grain_random(seed, x, y, 3)]
				var angle: float = heading + (float(r[0]) - 0.5) * bend * 1.6
				var forward := Vector2(sin(angle), -cos(angle))
				var side := Vector2(-forward.y, forward.x)
				shift = forward * pace * flown * (0.6 + 0.8 * float(r[1])) 					+ side * sin(flown * (2.0 + 3.0 * float(r[2])) * PI + float(r[3]) * TAU) * sway * 0.2 * minf(flown, 1.0)
				grow = 1.0 + growth * flown
				fade = clampf(1.0 - flown / 1.5 * (1.0 + soft / 50.0), 0.0, 1.0)
				if fade <= 0.0:
					continue
			var points := PackedVector2Array()
			var uvs := PackedVector2Array()
			for k: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
				points.append(basis * (middle + shift + k * size * grow))
				uvs.append(basis * (middle + k * size) / surface)
			pieces.append({"source": "after", "points": points, "uvs": uvs, "color": Color(1, 1, 1, fade)})
	return pieces


# 粒ごとの決まった乱数 0〜1。
static func _grain_random(seed: int, x: int, y: int, axis: int) -> float:
	return float(posmod(hash([seed, x, y, axis]), 10007)) / 10006.0


# 破片の並び。size は割る絵の大きさ（画素）。各破片の flat は元の角（左上が原点）、spots は飛んだ後の角（中心が原点の 3D）。
# motion は 速度・時間差・距離影響・ランダム回転・ランダム方向（AviUtl2 の欄の値）。カメラの後ろへ回った破片は除く。
static func _shards(size: Vector2, time: float, piece: float, gravity: float, focus: Vector3, motion: Array, seed: int) -> Array:
	piece = maxf(piece, 5.0)
	gravity *= 6.0
	var lag: float = motion[1] * 0.002
	var impact: float = motion[2] * 0.1
	var spin := floorf(motion[3] * 10.0)
	var scatter: float = motion[4] / 80.0
	var speed: float = motion[0] * 0.01 * sqrt(impact)
	var columns := clampi(int(size.x / piece), 2, maxi(int(size.x), 2))
	var rows := clampi(int(size.y / piece), 2, maxi(int(size.y), 2))
	var diagonal := size.length()
	var jitter := Vector2(size.x / columns / 2.3, size.y / rows / 2.3)
	var shards := []
	for y in rows:
		for x in columns:
			var corners := [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]
			var flat := PackedVector2Array()
			for corner: Vector2i in corners:
				var u := size.x * corner.x / columns
				var v := size.y * corner.y / rows
				# 角の揺らしは隣の破片と同じにする（すき間ができないように）。外周の角は揺らさない。
				if corner.x > 0 and corner.x < columns:
					u += _random(-jitter.x, jitter.x, corner.x, corner.y, seed)
				if corner.y > 0 and corner.y < rows:
					v += _random(-jitter.y, jitter.y, corner.x, corner.y + 1000, seed)
				flat.append(Vector2(u, v))
			var middle := (flat[0] + flat[1] + flat[2] + flat[3]) / 4.0
			var start := Vector3(middle.x - size.x / 2.0, middle.y - size.y / 2.0, 0.0)
			var away := start - focus
			var distance := away.length()
			var age := maxf(time - distance / diagonal * lag, 0.0)
			var angles := Vector3(_random(-spin, spin, x, y + 2000, seed), _random(-spin, spin, x, y + 3000, seed),
				_random(-spin, spin, x, y + 4000, seed)) * age / 100.0
			var turn := Basis.from_euler(angles, EULER_ORDER_XYZ)
			var weaken := 1.0 / (1.0 + distance * distance / (diagonal * diagonal) * impact)
			var push := away * weaken + Vector3(_random(-piece, piece, x, y + 4000, seed), _random(-piece, piece, x, y + 5000, seed),
				_random(-piece, piece, x, y + 6000, seed)) * scatter
			var center := start + push * speed * age + Vector3(0.0, age * age * gravity, 0.0)
			var spots := []
			var hidden := false
			for corner: Vector2 in flat:
				var spot := center + turn * Vector3(corner.x - middle.x, corner.y - middle.y, 0.0)
				if CAMERA_DISTANCE + spot.z <= 1.0:
					hidden = true
					break
				spots.append(spot)
			if not hidden:
				shards.append({"flat": flat, "spots": spots})
	return shards


static func quad_corners(item: Dictionary, rect: Rect2) -> PackedVector2Array:
	var middle := rect.get_center()
	var half := rect.size * 0.5
	var corners := PackedVector2Array([middle - half, middle + Vector2(half.x, -half.y), middle + half,
		middle + Vector2(-half.x, half.y)])
	var text: Variant = option(item, "座標")
	if not text is String:
		return corners
	var found := []
	var pattern := RegEx.create_from_string("-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")
	for hit: RegExMatch in pattern.search_all(text):
		found.append(float(hit.get_string()))
	if found.size() != 8 and found.size() != 16:
		return corners
	var share := number(item, "effect_38_01") / 100.0 if found.size() == 16 else 0.0
	for i in 4:
		var start := Vector2(found[i * 2], found[i * 2 + 1])
		var finish := Vector2(found[i * 2 + 8], found[i * 2 + 9]) if found.size() == 16 else start
		corners[i] = middle + start.lerp(finish, share)
	return corners


# ノイズ：模様を透明度（または明るさ・赤緑青ごと）に掛ける。強さが 200 以上かしきい値が 100 なら全部 0 を掛ける。
# ノイズ(仮想バッファ) も同じ模様で、項目の番号（effect_78_〜）と合成モードの既定（RGB毎に乗算）だけが違う。
static func _noise(item: Dictionary, age: float) -> Dictionary:
	var key := "effect_78_%02d" if String(item.get("filter_name", "")) == "ノイズ(仮想バッファ)" else "filter_30_%02d"
	var kind := _choice(item, "ノイズの種類", NOISE_TYPES)
	# Type7 は模様の大きさと流れる速さが半分になる。
	var slow := 0.5 if kind == 6 else 1.0
	var strength := number(item, key % 1) / 100.0
	var threshold := number(item, key % 8) / 100.0
	return {"mode": 0, "blend": _choice(item, "合成モード", NOISE_BLENDS), "strength": strength, "threshold": threshold,
		"cleared": strength >= 2.0 or threshold >= 1.0, "clock": age, "octaves": NOISE_OCTAVES[kind],
		"period": Vector2(number(item, key % 5), number(item, key % 6)) * slow,
		"drift": Vector2(number(item, key % 2), number(item, key % 3)) * slow,
		"change": number(item, key % 4), "swirl": number(item, key % 7),
		"seed_offset": _seed_offset(number(item, key % 9))}


# 揺らぎ（AviUtl2 のスクリプトと同じく、幅の大きさの粒のノイズ（Type8）で、最大で強さの画素だけ絵をずらす）。
static func _sway(item: Dictionary, age: float) -> Dictionary:
	return {"mode": 1, "clock": age, "octaves": NOISE_OCTAVES[7], "period": Vector2.ONE * 50.0 / maxf(number(item, "effect_42_02"), 1.0),
		"drift": Vector2(number(item, "effect_42_04"), number(item, "effect_42_05")), "change": number(item, "effect_42_03"),
		"swirl": number(item, "effect_42_06"), "reach": Vector2.ONE * number(item, "effect_42_01"), "seed_offset": Vector2.ZERO}


static func _seed_offset(seed: float) -> Vector2:
	return Vector2(fposmod(seed * 12.9898, 997.0), fposmod(seed * 78.233, 991.0))


# ディスプレイスメントマップ：図形の濃い所だけ、ずらす・広げる・回す。
static func _displace(item: Dictionary, rect: Rect2) -> Dictionary:
	var invert := bool(option(item, "マップの反転"))
	var fit := bool(option(item, "元のサイズに合わせる"))
	var aspect := number(item, "filter_24_06") / 100.0
	var place := _figure_place(number(item, "filter_24_05"), aspect, number(item, "filter_24_07"), fit, rect)
	var still := {"mode": 0, "move": Vector2.ZERO, "invert": false, "figure_size": Vector2.ZERO}
	if (place.is_empty() and not invert) or (not fit and absf(aspect) >= 1.0):
		return still
	if place.is_empty():
		place = [Vector2.ZERO, Vector2.ZERO]
	var zoom := number(item, "filter_24_10") / 100.0
	var zoom_aspect := number(item, "filter_24_11") / 100.0
	return {"mode": _choice(item, "変形方法", DISPLACE_MODES), "invert": invert,
		"figure": _figure_texture(String(option(item, "マップの種類")), place[0]) if place[0].x >= 1.0 else null,
		"figure_size": place[0], "blur": place[1], "figure_clamp": bool(option(item, "マップの領域外を境界色とする")),
		"center": rect.get_center() + Vector2(number(item, "filter_24_01"), number(item, "filter_24_02")),
		"angle": deg_to_rad(number(item, "filter_24_04")),
		"move": Vector2(number(item, "filter_24_08"), number(item, "filter_24_09")),
		"zoom": zoom * Vector2(1.0 - maxf(zoom_aspect, 0.0), 1.0 + minf(zoom_aspect, 0.0)),
		"turn": deg_to_rad(number(item, "filter_24_12")), "edge_clamp": bool(option(item, "画像の領域外を境界色とする"))}


# 万華鏡の、元の絵から切り出す三角形・並べ方・新しい大きさ（AviUtl2 に付いているスクリプトと同じ）。
static func _kaleido_layout(item: Dictionary, rect: Rect2) -> Dictionary:
	var turn := deg_to_rad(number(item, "effect_40_04"))
	var length := number(item, "effect_40_03")
	var sides := int(floorf(number(item, "effect_40_05")))
	sides = clampi(sides - (sides & 1), 4, 50)
	var depth := clampi(int(floorf(number(item, "effect_40_06"))), 0, 50)
	var fixed := minf(number(item, "effect_40_07"), 4000.0)
	var apex := rect.get_center() + Vector2(number(item, "effect_40_01"), number(item, "effect_40_02"))
	var corner := func(angle: float) -> Vector2: return apex + Vector2(sin(angle), -cos(angle)) * length
	var leg := fixed / (depth + 1) / 2.0 if fixed > 0.0 else length
	var size := Vector2.ZERO
	if leg > 0.0:
		var tall := ceilf((depth + 1) * leg * cos(PI / sides)) * 2.0
		size = Vector2(tall if sides & 2 == 0 else ceilf((depth + 1) * leg) * 2.0, tall)
	var spin := turn if bool(option(item, "回転同期")) else 0.0
	var whole := size
	if spin != 0.0:
		# 回して置くので、回した後に収まる正方形にする。
		whole = Vector2.ONE * size.length()
	return {"corner0": apex, "corner1": corner.call(turn + PI * 5.0 / 6.0), "corner2": corner.call(turn + PI * 7.0 / 6.0),
		"sides": sides, "depth": depth, "leg": leg, "base": leg * sin(PI / sides) * 2.0, "out_size": size, "spin": spin,
		"rect": Rect2(rect.get_center() - whole * 0.5, whole)}


static func _kaleido(item: Dictionary, rect: Rect2) -> Dictionary:
	var layout := _kaleido_layout(item, rect)
	layout.erase("rect")
	layout.merge({"clip": bool(option(item, "領域外を透過")), "circle": bool(option(item, "円形マスク")),
		"guide": bool(option(item, "表示位置確認"))})
	return layout


# 画像合成：画像ファイルを物の範囲の中に重ねる。拡大率 0 か画像が無ければ何もしない。
func _overlay(item: Dictionary) -> Dictionary:
	var scale := number(item, "filter_26_04") / 100.0
	var picture := _image(option(item, "画像"))
	if scale <= 0.0 or picture == null:
		return {"blend": 0, "looped": false, "image_size": Vector2.ONE, "offset": Vector2.ONE * 1e7}
	var place := _choice(item, "配置", PLACEMENTS)
	return {"image": picture, "image_size": picture.get_size(), "scale": scale, "looped": bool(option(item, "ループ画像")),
		"anchor": Vector2(place % 3, place / 3) * 0.5, "offset": Vector2(number(item, "filter_26_01"), number(item, "filter_26_02")),
		"blend": _choice(item, "合成モード", OVERLAY_BLENDS)}


# 領域拡張の上・下・左・右（物の画素、整数）。
static func _expand_edges(item: Dictionary) -> Vector4:
	return Vector4(roundf(number(item, "effect_90_01")), roundf(number(item, "effect_90_02")),
		roundf(number(item, "effect_90_03")), roundf(number(item, "effect_90_04")))


# 領域拡張した後の範囲。AviUtl2 は画像を上下左右へ広げても物の中心を動かさないので、
# 広げた範囲は元の中心のまま大きくなり、中の絵は（左−右, 上−下）の半分だけずれる。
static func _expand_rect(item: Dictionary, rect: Rect2) -> Rect2:
	var edges := _expand_edges(item)
	var size := rect.size + Vector2(edges.z + edges.w, edges.x + edges.y)
	return Rect2(rect.get_center() - size * 0.5, size)


# マスク：図形を X・Y・回転・サイズ・縦横比で置き、ぼかして透明度に掛ける。
# サイズが 1 未満のとき（元のサイズに合わせないなら縦横比が ±100 のときも）は図形が無く、
# 反転していなければ全部消え、反転していればそのまま。
static func _mask(item: Dictionary, rect: Rect2) -> Dictionary:
	var invert := bool(option(item, "マスクの反転"))
	var fit := bool(option(item, "元のサイズに合わせる"))
	var place := _figure_place(number(item, "filter_10_05"), number(item, "filter_10_06") / 100.0,
		number(item, "filter_10_07"), fit, rect)
	if place.is_empty():
		return {"mode": 3, "level": 0.0, "invert": invert}
	return {"mode": 0, "figure": _figure_texture(String(option(item, "マスクの種類")), place[0]), "invert": invert,
		"level": 1.0, "figure_clamp": false,
		"center": rect.get_center() + Vector2(number(item, "filter_10_01"), number(item, "filter_10_02")),
		"angle": deg_to_rad(number(item, "filter_10_04")), "figure_size": place[0], "blur": place[1]}


# 部分フィルタの段の値（図形の絵・置き方・混ぜ方）。図形の大きさが無ければ、どこも混ぜない（反転なら全部）。
static func partial_values(item: Dictionary) -> Dictionary:
	var part: Dictionary = item.get("partial", {}) if item.get("partial") is Dictionary else {}
	var shape := String(part.get("mask", "円"))
	var result := {"invert": bool(part.get("invert", false)), "over": bool(part.get("over", false)),
		"level": clampf(float(part.get("level", 1.0)), 0.0, 1.0), "whole": shape == "背景"}
	var place := _figure_place(float(part.get("size", 100.0)), clampf(float(part.get("ratio", 0.0)), -1.0, 1.0),
		float(part.get("blur", 0.0)), false, Rect2())
	if result.whole:
		return result
	if place.is_empty():
		result.merge({"figure_size": Vector2.ZERO, "blur": Vector2.ZERO})
		return result
	result.merge({"figure": _figure_texture(shape, place[0]), "figure_clamp": false,
		"center": part.get("center", Vector2.ZERO) as Vector2, "angle": deg_to_rad(float(part.get("angle", 0.0))),
		"figure_size": place[0], "blur": place[1]})
	return result


# マスクとディスプレイスメントマップの図形の大きさとぼかし（物の画素）。図形が無ければ空。
# 図形はサイズ（縦横比が正なら横、負なら縦が縮む）で、ぼかしで外へ広がる。元のサイズに合わせるなら、
# ぼかしで広がった図形の絵ごと物の大きさへ伸ばす。
static func _figure_place(size: float, aspect: float, blur: float, fit: bool, rect: Rect2) -> Array:
	var figure := size * Vector2(1.0 - maxf(aspect, 0.0), 1.0 + minf(aspect, 0.0))
	if size < 1.0 or figure.x < 1.0 or figure.y < 1.0 or (fit and not rect.has_area()):
		return []
	var spread := Vector2.ONE * maxf(roundf(blur), 0.0)
	if fit:
		var scale := rect.size / (figure + spread * 2.0)
		figure *= scale
		spread *= scale
	return [figure, spread]


# ワイプの進み具合（0 で隠れ、1 でそのまま）と、そのときの反転。
# 出てからイン秒は 0→1、終わりのアウト秒は 1→0。両方にかかるときは小さい方を使う。
static func wipe_progress(item: Dictionary, age: float, length: float) -> Array:
	var progress := 1.0
	var reversed := false
	var fade_in := number(item, "effect_58_01")
	var fade_out := number(item, "effect_58_02")
	if fade_in > 0.0 and age < fade_in:
		progress = maxf(age / fade_in, 0.0)
		reversed = bool(option(item, "反転(イン)"))
	if fade_out > 0.0:
		var left := maxf((length - age) / fade_out, 0.0)
		if left < progress:
			progress = left
			reversed = bool(option(item, "反転(アウト)"))
	return [minf(progress, 1.0), reversed]


# ワイプ：図形が中心から広がって物が現れる（縦は上から、横は左から、時計は12時から右回り）。
# 反転なら、進み具合を逆にして、図形の外側が現れる。
static func _wipe(item: Dictionary, rect: Rect2, age: float, length: float) -> Dictionary:
	var state := wipe_progress(item, age, length)
	var progress: float = state[0]
	if progress >= 1.0 or not rect.has_area():
		return {"mode": 3, "level": 1.0, "invert": false}
	var reversed: bool = state[1]
	if reversed:
		progress = 1.0 - progress
	var blur := maxf(roundf(number(item, "effect_58_03")), 0.0)
	var kind := _choice(item, "ワイプの種類", WIPE_KINDS)
	var result := {"invert": reversed, "level": 1.0, "progress": progress, "blur": Vector2.ONE * blur}
	if kind >= 4:
		result.merge({"mode": 1 if kind < 6 else 2, "sweep_vertical": kind == 4})
		return result
	if progress <= 0.0:
		result.merge({"mode": 3, "level": 0.0})
		return result
	var shape: String = ["円", "四角形", "星型", "ハート"][kind]
	var covered := rect.grow(blur).size
	var keep := bool(option(item, "縦横比固定"))
	# 縦横比固定なら図形は正方形のまま広がり、外せば物の縦横比に伸びる。
	var base := Vector2.ONE * covered.y if keep else covered
	var full := _cover(shape, covered.x / covered.y if keep else 1.0)
	result.merge({"mode": 0, "figure": _figure_texture(shape, Vector2.ONE), "center": rect.get_center(), "angle": 0.0,
		"figure_size": base * full * progress})
	return result


# 図形の絵（白、縦横は dims の比）。毎コマ作り直さないよう、長い辺 1024 画素・縦横比 0.01 刻みにそろえる。
static func _figure_texture(kind: String, dims: Vector2) -> Texture2D:
	if _figures == null:
		_figures = Figure.new()
	var ratio := 0.0
	if dims.x >= dims.y:
		ratio = dims.y / maxf(dims.x, 1e-6) - 1.0
	else:
		ratio = 1.0 - dims.x / dims.y
	var art: Dictionary = _figures.art({"figure": {"type": "四角形" if kind == "背景" or kind.is_empty() else kind, "rounded": false},
		"pose": {"figure_size": 1024.0, "figure_ratio": snappedf(ratio, 0.01) * 100.0, "figure_line": 4000.0,
			"color": Color.WHITE}})
	return art.get("texture")


# 正方形の図形の絵を何倍にすれば、横 wide・縦 1 の四角（中心をそろえる）を覆いきるか。
static func _cover(kind: String, wide: float) -> float:
	var key := [kind, snappedf(wide, 0.01)]
	if _covers.has(key):
		return _covers[key]
	if not _figure_images.has(kind):
		var texture := _figure_texture(kind, Vector2.ONE)
		_figure_images[kind] = texture.get_image() if texture != null else null
	var image: Image = _figure_images[kind]
	var points := PackedVector2Array()
	for i in 33:
		var t := float(i) / 32.0 - 0.5
		points.append_array([Vector2(t * wide, -0.5), Vector2(t * wide, 0.5), Vector2(-0.5 * wide, t), Vector2(0.5 * wide, t)])
	var low := 0.0
	var high := 64.0
	for _step in 30:
		var middle := (low + high) * 0.5
		if image != null and _covers_all(image, points, middle):
			high = middle
		else:
			low = middle
	_covers[key] = high
	return high


static func _covers_all(image: Image, points: PackedVector2Array, scale: float) -> bool:
	var size := image.get_size()
	for point in points:
		var uv := point / scale + Vector2(0.5, 0.5)
		if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
			return false
		var pixel := Vector2i((uv * Vector2(size)).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
		if image.get_pixelv(pixel).a < 0.5:
			return false
	return true


# リサイズの横・縦の倍率。「ピクセル数でサイズ指定」なら X・Y は画素数。大きさは整数の画素にそろう。
static func _resize_scale(item: Dictionary, rect: Rect2) -> Vector2:
	if not rect.has_area():
		return Vector2.ONE
	var whole := number(item, "effect_35_01") / 100.0
	var each := Vector2(number(item, "effect_35_02"), number(item, "effect_35_03"))
	if bool(option(item, "ピクセル数でサイズ指定")):
		each = Vector2(roundf(each.x), roundf(each.y)) / rect.size
	else:
		each /= 100.0
	var size := (rect.size * each * whole).round().max(Vector2.ZERO)
	return size / rect.size


# 画像ループで並べた後の範囲（中心はそのまま）。
static func _loop_rect(item: Dictionary, rect: Rect2) -> Rect2:
	var count := Vector2(maxf(roundf(number(item, "effect_50_01")), 1.0), maxf(roundf(number(item, "effect_50_02")), 1.0))
	var size := rect.size * count
	return Rect2(rect.get_center() - size * 0.5, size)


# 極座標変換の内側と外側の半径（物の画素）。
static func _polar_radii(item: Dictionary, rect: Rect2) -> Vector2:
	var inner := maxf(number(item, "effect_33_01"), 0.0)
	return Vector2(inner, inner + (rect.size.x + rect.size.y) / 4.0 * number(item, "effect_33_02") / 100.0)


# 枠線の外側の四角（物の範囲を X・Y だけ広げたもの）。
static func _frame_rect(item: Dictionary, rect: Rect2) -> Rect2:
	var grow := Vector2(number(item, "effect_24_01"), number(item, "effect_24_02"))
	var frame := rect.grow_individual(grow.x, grow.y, grow.x, grow.y)
	return frame if frame.size.x > 0.0 and frame.size.y > 0.0 else Rect2()


# ミラー（AviUtl2 のスクリプトと同じ配置）。境目調整が正なら元と写しの間を開け、負なら境目の側を削ってから折り返す。
# 「中心の位置を変更」を外すと元の絵はその場に残り、付けると全体の中心が元の中心へ来る。
static func _mirror(item: Dictionary, rect: Rect2) -> Dictionary:
	var side := maxi(MIRROR_SIDES.find(String(option(item, "ミラーの方向"))), 0)
	var axis := 0 if side < 2 else 1
	# 上下なら y（添字 1）、左右なら x（添字 0）を動かす。
	var i := 1 if axis == 0 else 0
	var boundary := number(item, "effect_56_03")
	var length: float = rect.size[i]
	var cut := clampf(-boundary, 0.0, length)
	var gap := maxf(boundary, 0.0)
	var kept := rect
	var copy := rect
	var line := 0.0
	var fade_edge := 0.0
	if side % 2 == 1:
		# 下側・右側：境目は終わりの側。
		kept.size[i] = length - cut
		line = kept.end[i] + gap
		copy.position[i] = line + gap
		copy.size[i] = kept.size[i]
		fade_edge = rect.end[i]
	else:
		kept.position[i] += cut
		kept.size[i] = length - cut
		line = kept.position[i] - gap
		copy.size[i] = kept.size[i]
		copy.position[i] = line - gap - copy.size[i]
		fade_edge = rect.position[i]
	var whole := kept.merge(copy) if kept.size[i] >= 1.0 else Rect2()
	var shift := Vector2.ZERO
	if bool(option(item, "中心の位置を変更")) and whole.has_area():
		shift = rect.get_center() - whole.get_center()
	return {"axis": axis, "kept": kept, "copy": copy, "line": line, "fade_edge": fade_edge,
		"fade_rate": number(item, "effect_56_02") / 100.0 / maxf(length, 1.0), "shift": shift,
		"rect": Rect2(whole.position + shift, whole.size) if whole.has_area() else Rect2(rect.get_center(), Vector2.ZERO)}


# クリッピングの上・下・左・右（物の画素）。
static func _clip_edges(item: Dictionary) -> Vector4:
	return Vector4(maxf(number(item, "filter_07_01"), 0.0), maxf(number(item, "filter_07_02"), 0.0),
		maxf(number(item, "filter_07_03"), 0.0), maxf(number(item, "filter_07_04"), 0.0))


# 「中心の位置を変更」なら、残った部分の中心が元の中心へ来るように絵が動く。外していれば絵はその場に残る。
# 動きの効果が作ったクリッピングは、物の大きさに合わせた分（move）だけ絵を動かす。
static func _clip_shift(item: Dictionary) -> Vector2:
	var move: Variant = item.get("move", Vector2.ZERO)
	var shift: Vector2 = move if move is Vector2 else Vector2.ZERO
	if not bool(option(item, "中心の位置を変更")):
		return shift
	var cut := _clip_edges(item)
	return shift + Vector2(cut.w - cut.z, cut.y - cut.x) * 0.5


# 動きの効果（リール回転・何処からともなく登場など）が作った効果は、値の一部を物の大きさの割合で持つ（of_size）。
# 項目ごとの (横幅の割合, 高さの割合) を、その効果をかける前の物の大きさで画素に直して足す。
# 「move」は値の欄ではなく、クリッピングで絵を動かす量（横幅・高さの割合）。
static func _sized(item: Dictionary, rect: Rect2) -> Dictionary:
	var shares: Variant = item.get("of_size")
	if not shares is Dictionary:
		return item
	var resolved := item.duplicate(true)
	for key: String in shares:
		var share: Variant = shares[key]
		if key == "move" and share is Vector2:
			resolved.move = share * rect.size
		elif share is Vector2:
			resolved.properties[key] = float(resolved.properties.get(key, 0.0)) + share.x * rect.size.x + share.y * rect.size.y
	return resolved


# 効果ごとに、その効果をかける前の物の範囲。最後にすべてをかけた後の範囲も足す。
# ぼかしや光は広がった分だけ範囲が大きくなり（サイズ固定なら元のまま）、クリッピングは小さくなる。
# 最後のオフスクリーン描画の番号。無ければ -1。
static func _offscreen_index(items: Array) -> int:
	var found := -1
	for i in items.size():
		if String(items[i].get("filter_name", "")) == OFFSCREEN:
			found = i
	return found


func _rects(items: Array) -> Array:
	return grown_rect(items, _rect)


# 効果1つ（縁取りの外枠なし）のために _build が作る子画面の数（root を含む。#2673 段階4c）。
# 描けない効果・SUPPORTED に無い効果は 0。実際に画面の外で組んで数えるので、_build と食い違わない（種類ごとに覚える）。
static var _stage_counts := {}


static func stage_count(item: Dictionary) -> int:
	if item.is_empty() or not str(item.get("filter_name", "")) in SUPPORTED:
		return 0
	var key := str(layout_of([item]))
	if _stage_counts.has(key):
		return int(_stage_counts[key])
	var holder := Node.new()
	var source := SubViewport.new()
	source.size = Vector2i(8, 8)
	holder.add_child(source)
	var counter := new()
	counter._build(holder, source, holder, [item], layout_of([item]) + [false], {})
	var count: int = counter._viewports.size()
	counter.release()
	holder.free()
	_stage_counts[key] = count
	return count


# 効果の並びを順に掛けた時の、効果ごとの範囲（#2673 段階4a で static に出した。画面なしで呼べる）。
static func grown_rect(items: Array, start: Rect2) -> Array:
	var rects := []
	var rect := start
	for raw: Dictionary in items:
		rects.append(rect)
		if String(raw.get("filter_name", "")) == OFFSCREEN:
			rect = Rect2(-SCREEN * 0.5, SCREEN)
			continue
		if not rect.has_area():
			continue
		var item := _sized(raw, rect)
		var n := func(key: String) -> float: return number(item, key)
		var fixed: Variant = option(item, "サイズ固定")
		var grow := Vector2.ZERO
		match String(item.filter_name):
			"ぼかし":
				var r: float = n.call("filter_11_01")
				var aspect: float = n.call("filter_11_02")
				grow = Vector2(r * (1.0 + minf(aspect, 0.0) / 100.0), r * (1.0 - maxf(aspect, 0.0) / 100.0))
			"方向ブラー":
				var a := deg_to_rad(n.call("filter_14_02"))
				grow = (Vector2(sin(a), -cos(a)) * n.call("filter_14_01")).abs()
			"レンズブラー":
				grow = Vector2.ONE * n.call("filter_12_01")
			"拡散光":
				grow = Vector2.ONE * n.call("filter_19_02")
			"発光":
				grow = Vector2.ONE * n.call("filter_17_02") * (1.0 + 3.0 * n.call("filter_17_04") / 20.0)
			"グロー":
				grow = Vector2.ONE * maxf(n.call("filter_16_02"), n.call("filter_16_06"))
			"縁取り":
				grow = Vector2.ONE * n.call("effect_23_01")
			"ドロップシャドウ":
				if not bool(option(item, "影を別オブジェクトで描画")):
					var shadow := rect.grow(n.call("effect_25_04"))
					shadow.position += Vector2(n.call("effect_25_01"), n.call("effect_25_02"))
					rect = rect.merge(shadow)
			"クリッピング":
				var cut := _clip_edges(item)
				rect = Rect2(rect.position + Vector2(cut.z, cut.x), rect.size - Vector2(cut.z + cut.w, cut.x + cut.y))
				if rect.size.x <= 0.0 or rect.size.y <= 0.0:
					rect = Rect2(rect.position, Vector2.ZERO)
				rect.position += _clip_shift(item)
			"ローテーション":
				if absi(roundi(n.call("filter_43_01"))) % 2 == 1:
					rect = Rect2(rect.get_center() - Vector2(rect.size.y, rect.size.x) * 0.5, Vector2(rect.size.y, rect.size.x))
			"リサイズ":
				var size := rect.size * _resize_scale(item, rect)
				rect = Rect2(rect.get_center() - size * 0.5, size)
			"画像ループ":
				rect = _loop_rect(item, rect)
			"ミラー":
				rect = _mirror(item, rect).rect
			"ラスター":
				var reach: float = maxf(n.call("filter_23_01"), 0.0)
				if n.call("filter_23_02") > 0.0:
					rect = rect.grow_individual(0.0, reach, 0.0, reach) if bool(option(item, "縦ラスター")) \
						else rect.grow_individual(reach, 0.0, reach, 0.0)
			"極座標変換":
				var outer := _polar_radii(item, rect).y
				rect = Rect2(rect.get_center() - Vector2.ONE * outer, Vector2.ONE * outer * 2.0)
			"枠線":
				var frame := _frame_rect(item, rect)
				if frame.has_area():
					rect = rect.merge(frame)
			"領域拡張":
				rect = _expand_rect(item, rect)
			"万華鏡":
				rect = _kaleido_layout(item, rect).rect
			"簡易変形":
				var corners := quad_corners(item, rect)
				var bounds := Rect2(corners[0], Vector2.ZERO)
				for corner: Vector2 in corners:
					bounds = bounds.expand(corner)
				rect = bounds
		if not (fixed is bool and fixed):
			rect = rect.grow_individual(grow.x, grow.y, grow.x, grow.y)
	rects.append(rect)
	return rects


# 1段の色の効果の値。
func _simple(item: Dictionary, basis: Transform2D) -> Dictionary:
	var n := func(key: String) -> float: return number(item, key)
	match String(item.filter_name):
		"単色化":
			var tint := color_of(option(item, "色"), Color.WHITE)
			return {"strength": n.call("filter_03_01"), "tint": Vector3(tint.r, tint.g, tint.b),
				"keep_luma": bool(option(item, "輝度を保持する"))}
		"拡張色設定":
			return {"fill": Vector3(n.call("filter_06_01"), n.call("filter_06_02"), n.call("filter_06_03")) / 255.0}
		"拡張色調補正":
			var four := func(first: int) -> Vector4:
				return Vector4(n.call("filter_04_%02d" % first), n.call("filter_04_%02d" % (first + 1)),
					n.call("filter_04_%02d" % (first + 2)), n.call("filter_04_%02d" % (first + 3)))
			return {"luma_grade": four.call(1), "saturation_grade": four.call(5), "hue_offset": n.call("filter_04_09"),
				"red_grade": four.call(10), "green_grade": four.call(14), "blue_grade": four.call(18),
				"clamp_steps": bool(option(item, "飽和する")), "space": _choice(item, "色空間", COLOR_SPACES)}
		"特定色域変換", "クロマキー":
			var chroma: bool = String(item.filter_name) == "クロマキー"
			var prefix := "effect_27_" if chroma else "filter_05_"
			var key_text: Variant = option(item, "基準色" if chroma else "変換前の色")
			var key := color_of(key_text, Color.BLACK)
			var target := color_of(option(item, "変換後の色"), Color.WHITE) if not chroma else Color.WHITE
			# 基準の色が空のときは何も選ばない。
			var empty := String(key_text).strip_edges().is_empty()
			return {"mode": 1 if chroma else 0, "key_color": Vector3(key.r, key.g, key.b),
				"target_color": Vector3(target.r, target.g, target.b),
				"hue_range": -1.0 if empty else n.call(prefix + "01"), "saturation_range": -1.0 if empty else n.call(prefix + "02"),
				"edge": n.call(prefix + "03"), "color_fix": bool(option(item, "色彩補正")),
				"alpha_fix": chroma and bool(option(item, "透過補正"))}
		"カラーキー":
			var key_text: Variant = option(item, "基準色")
			var key := color_of(key_text, Color.BLACK)
			var empty := String(key_text).strip_edges().is_empty()
			return {"key_color": Vector3(key.r, key.g, key.b), "luma_range": -1.0 if empty else n.call("effect_29_01"),
				"chroma_range": -1.0 if empty else n.call("effect_29_02"), "edge": 0.0 if empty else n.call("effect_29_03")}
		"ルミナンスキー":
			return {"mode": _choice(item, "モード", LUMA_KEY_MODES), "reference": n.call("effect_28_01"),
				"range": n.call("effect_28_02")}
		"グラデーションマップ":
			var pattern := _image(option(item, "パターン画像"))
			return {"strength": n.call("filter_02_01"), "phase": n.call("filter_02_02"), "period": n.call("filter_02_03"),
				"interpolation": _choice(item, "色補間", INTERPOLATIONS),
				"dark_color": color_or_clear(option(item, "暗部色")), "light_color": color_or_clear(option(item, "明部色")),
				"use_pattern": pattern != null, "pattern": pattern, "loop": bool(option(item, "マップのループ"))}
		"グラデーション":
			var pattern := _image(option(item, "パターン画像"))
			var inverse := basis.affine_inverse()
			return {"strength": n.call("filter_01_01"), "center": Vector2(n.call("filter_01_02"), n.call("filter_01_03")),
				"angle": n.call("filter_01_05"), "width": n.call("filter_01_06"),
				"blend_mode": _choice(item, "合成モード", GRADIENT_BLENDS), "shape": _choice(item, "形状", GRADIENT_SHAPES),
				"interpolation": _choice(item, "色補間", INTERPOLATIONS),
				"start_color": color_or_clear(option(item, "開始色")), "end_color": color_or_clear(option(item, "終了色")),
				"use_pattern": pattern != null, "pattern": pattern,
				"to_object_x": inverse.x, "to_object_y": inverse.y, "to_object_origin": inverse.origin}
	return {}


func _image(path: Variant) -> Texture2D:
	var text := String(path).strip_edges() if path is String else ""
	if text.is_empty() or not _loader.is_valid():
		return null
	return _loader.call(text) as Texture2D


# 新しい段を作り、いまの一番外（無ければ元の面）を中へ入れる。読む絵は read。
func _nest(shader: Shader, read: Texture2D) -> Dictionary:
	var size := _source.size as Vector2i
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var inner: Node = _outer if _outer != null else _source
	if inner.get_parent() != null:
		inner.get_parent().remove_child(inner)
	viewport.add_child(inner)
	var rect := TextureRect.new()
	rect.texture = read
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.size = Vector2(size)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = shader
	rect.material = material
	viewport.add_child(rect)
	_viewports.append(viewport)
	_outer = viewport
	return {"viewport": viewport, "material": material}
