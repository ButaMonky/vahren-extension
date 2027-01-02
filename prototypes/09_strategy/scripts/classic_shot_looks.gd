# 原作式の技の弾の見た目（#1689、docs/codex/tasks/CLASSIC-SKILL.md §3 段階4「見た目」）。
# 戦闘画面（battle_view.gd）と技のエディターの再生（classic_skill_playback*.gd）が同じ決まりで描くための部品。
#   - 部品の欄（image・anime・bright・color・rotate・alpha_butt・alpha_tip・flash・flash_image・shake・ground など）を
#     描きやすい形（style）に直す。
#   - C++ が返す弾の並び（get_classic_shots）には弾の名札（番号）が無いので、前の刻みの弾と今の弾を
#     「同じ部品・同じ撃ち手・近い所」で突き合わせて、弾ごとの経過時間・進んだ向き・出た弾・消えた弾を出す（Tracker）。
# 弾の位置・高さ・不透明度・向きは C++ の値（#1495 の get_classic_shot_looks）をそのまま使い、ここでは計算しない。
# 「仮」と書いた所は、原作の描き方をまだ確かめていない決め事（変えやすいように定数にした）。
extends RefCounted

const Blend := preload("res://scripts/classic_shot_blend.gd")
const SHOT_STRIDE := 8        # get_classic_shots：部品・x・y（マス）・向きx・向きy・幅・高さ（px）・撃った人
const LOOK_STRIDE := 4        # get_classic_shot_looks：地面からの高さ px・不透明度 0〜255・動きの型・drop の傾き（度）
const RAY_STRIDE := 8         # get_classic_shot_rays：射線があるか・出た所 x・y・α・R・G・B・force_ray
const ORIGINAL_FPS := 100.0   # 原作の 1 秒のコマの数の既定（#2129。決まりの vt.frames_per_sec が無いとき）
# 今の戦闘の原作の 1 秒のコマの数（#2129）。anime_interval・rotate・揺れ・光のコマはこの速さで数える。
# 原作の普段の戦闘は 25、高速は 100。戦闘を始めるとき set_original_fps で決まりから入れる。
static var original_fps := ORIGINAL_FPS
const MOVETYPE_DROP := 1
const MOVETYPE_THROW := 3     # C++ の CLASSIC_MOVE_THROW
const MOVETYPE_ARC := 4       # C++ の CLASSIC_MOVE_ARC
const PX_PER_TILE := 32.0     # 原作の 32px＝1マス
const ANIME_MAX := 64
# 画面の揺れ（原作 0x4E1643 → 0x4C3140、毎コマ 0x4C3F19）。shake の数は揺れる「コマの数」（原作の 1秒100コマ）。
#   幅はいつも 2px。揺れの向きは始めに 45〜135 度から乱数で決め、5 コマごとに逆へ返す。
#   揺れている間にまた揺れると、残り＝（残り÷5 の余り）＋新しいコマの数。
#   弾の出た所が、画面を内側へ 160px 縮めた枠の中のときだけ揺れる。
const SHAKE_ON_FRAMES := 30   # shake = on のコマの数（原作 0x59ADB5）
const SHAKE_MAX_FRAMES := 6000
const SHAKE_POWER_PX := 2.0   # 揺れの幅（原作 0x4E16B9 の push 2）。部品の shake_power（Ex の欄、#2103）で変えられる
const SHAKE_POWER_MAX := 64.0
const SHAKE_FLIP_FRAMES := 5  # 向きを返す間（原作 0x4C3F35）
const SHAKE_SCREEN_MARGIN := 160.0   # 画面の端からこれより内側に出た弾だけ揺らす（原作 0x4E1674）
const FLASH_SECONDS := 0.25   # 絵の無い光が消えるまで（仮）
const FLASH_FRAME_SECONDS := 0.04   # flash_image の1枚を出す長さ（既定の速さで 4 コマ。今の速さは flash_frame_seconds()）
const FLASH_FRAMES := 4.0          # flash_image の1枚を出すコマの数（原作の 4 コマ、仮）
const ANIME_INTERVAL_DEFAULT := 4   # anime_interval を書いていないときのコマ送りの間隔（原作 0x59EBB4）
const FLASH_ANIME_MAX := 32   # flash_anime の上限（原作 0x59EF9B）
const MATCH_TILES := 1.5      # 前の刻みの弾と同じ弾とみなす距離（マス）の基本
const MATCH_PX_PER_FRAME := 24.0   # 1コマにこれだけ進んでも同じ弾とみなす（px、仮）
# 突き合わせを軽くする（#1883）。予想の位置からこれ以内（マス）の前の弾があれば、それに決めて探すのをやめる。
# 弾の順は変わらないので、いちばん手前でほぼ同じ所にいる前の弾が相手。
const MATCH_EXACT_TILES := 0.05
# 1つの弾について調べる前の弾の数の上限。同じ撃ち手・同じ部品の弾が多いとき、全部調べると弾の数の2乗で重くなる。
const MATCH_LOOKAHEAD := 64

static var _textures := {}    # 絵のパス → Texture2D（読めなかったら null）

# 大きく広げた弾の絵の拡大のしかた（#2053）。決まりのデータ（rules.json）の
#   classic_shot_scale_filter：拡大のしかたの名前（SCALE_FILTERS のキー）。既定 "smooth"。
#   classic_shot_smooth_from：絵の何倍以上に広げたらそのしかたで描くか。既定 1.0。この倍率を超えて広げたときだけそのしかた（ちょうど等倍・縮小はドットのまま）。
#     原作は拡大のとき線形補間なので既定は 1.0。従来の「2倍から」に戻すなら 2.0 と書く。
# しかたを足すときは SCALE_FILTERS に名前と Godot の拡大の種類を足すだけでよい。
const SCALE_FILTERS := {
	"smooth": CanvasItem.TEXTURE_FILTER_LINEAR,    # 滑らかに（なめらかに補う。原作の大きく広がる演出に近い）
	"pixel": CanvasItem.TEXTURE_FILTER_NEAREST,    # 補わずにドットのまま
}
const SCALE_FILTER_DEFAULT := "smooth"
const SMOOTH_FROM_DEFAULT := 1.0
const SMOOTH_EPS := 0.0001    # 等倍とみなす幅（倍率が smooth_from + これを超えたら拡大とみなす）
static var scale_filter := SCALE_FILTER_DEFAULT
static var smooth_from := SMOOTH_FROM_DEFAULT
# 絵の無い弾と影（決まりのデータ。舞台に書けば舞台の値）：
#   classic_shot_blank："line"＝光の線で描く（既定）、"none"＝描かない（原作は絵の無い部品を描かない）。
#   classic_shot_shadow：浮いた弾の影を地面に描くか。既定 true（原作は描かない）。
const BLANK_STYLES := ["line", "none"]
static var blank_style := "line"
static var shadow := true
static var shake_scale := 1.0   # 画面の揺れの全体の倍率（決まり classic_shake_scale、#2103）
static var shake_by_str := 0.0  # 技の強さ（str の %）で揺れを強める度合い（決まり classic_shake_by_str、#2112。0 で切る）
static var _linear_frames := {}   # [絵, 1コマの四角] → CanvasTexture（隣のコマと混ざらないよう切り出した線形補間の絵）
static var _filtered := {}    # [絵, しかた] → CanvasTexture（拡大のしかたを付けた包み）


# 決まりのデータから拡大のしかたを読む。知らない名前・読めない数は既定に戻す。
static func configure(rules: Dictionary) -> void:
	var name := str(rules.get("classic_shot_scale_filter", SCALE_FILTER_DEFAULT))
	scale_filter = name if SCALE_FILTERS.has(name) else SCALE_FILTER_DEFAULT
	var from: Variant = rules.get("classic_shot_smooth_from", SMOOTH_FROM_DEFAULT)
	smooth_from = float(from) if (from is int or from is float) and is_finite(float(from)) and float(from) >= 1.0 else SMOOTH_FROM_DEFAULT
	var blank := str(rules.get("classic_shot_blank", "line"))
	blank_style = blank if blank in BLANK_STYLES else "line"
	var with_shadow: Variant = rules.get("classic_shot_shadow", true)
	shadow = with_shadow if with_shadow is bool else true
	# 画面の揺れの全体の倍率（#2103）。0 なら揺らさない。読めない値は 1。
	var scale_value: Variant = rules.get("classic_shake_scale", 1.0)
	shake_scale = clampf(float(scale_value), 0.0, 8.0) if (scale_value is int or scale_value is float) and is_finite(float(scale_value)) else 1.0
	# 技の強さで揺れを強める（#2112、Ex の仕組み・原作には無い）。0 なら原作どおり。読めない値は 0。
	var by_str: Variant = rules.get("classic_shake_by_str", 0.0)
	shake_by_str = clampf(float(by_str), 0.0, 10.0) if (by_str is int or by_str is float) and is_finite(float(by_str)) else 0.0


# 線形補間などの拡大のしかたで描く倍率か（smooth_from を超えて広げるとき。等倍ちょうどは false）。
static func is_smooth_scale(scale: float) -> bool:
	return scale > smooth_from + SMOOTH_EPS


# 描く絵を選ぶ。絵の smooth_from 倍を超えて広げるときは、決めたしかたで拡大する包み（CanvasTexture）を返す。
static func scaled_texture(tex: Texture2D, scale: float) -> Texture2D:
	if not is_smooth_scale(scale):
		return tex
	var key := [tex, scale_filter]
	var wrap: Variant = _filtered.get(key)
	if wrap == null:
		var canvas_tex := CanvasTexture.new()
		canvas_tex.diffuse_texture = tex
		canvas_tex.texture_filter = SCALE_FILTERS[scale_filter]
		_filtered[key] = canvas_tex
		wrap = canvas_tex
	return wrap


# 部品の欄を描く形にする。part が空なら「絵の無い弾」（今までどおりの光の線）になる。
# 飛ぶ向きに絵を回すか：d360＝on、または direct＝roll（原作 0x59D51A、#1976。classic_skill.gd の d360_on と同じ）。
static func _d360(part: Dictionary) -> bool:
	return _on(part.get("d360")) or str(part.get("direct", "")) == "roll"


# 静止した演出専用の伸縮画像。原作 0x54C57C〜712 の homing=on は撃ち手が支点。
# fix・hold は支点のずれを持つので除く。命中判定のある弾にも適用しない。
static func _stretch_from_owner(part: Dictionary) -> bool:
	if str(part.get("center", "")) != "end" or not _d360(part) or _int(part.get("damage"), 0) != -3:
		return false
	var homing: Variant = part.get("homing")
	if not ((homing is bool and homing) or str(homing) == "on" or (_number(homing) and float(homing) == 180.0)):
		return false
	var speed: Variant = part.get("speed", 0)
	# 伸縮部と固定長の光線を重ねる場合も、両方に同じ投影を使う。細長さは §39.4 に合わせる。
	var fixed_beam := _int(part.get("h"), 0) >= 2 * maxi(32, _int(part.get("w"), 32))
	return _number(speed) and float(speed) == 0.0 and (fixed_beam or _on(part.get("resize_h")) or _on(part.get("resize_y"))) \
			and not _on(part.get("rotate")) and _int(part.get("d360_adj"), 0) == 0


# 通常戦闘 §49.3。術者の画像中心を追う固定半径の演出だけを対象にする。
# 接触する本体・地面指定・半径が変わる円は、引き続き判定位置を投影する。
static func owner_ring_radius(part: Dictionary) -> float:
	if part.get("movetype") != "circle" or not _on(part.get("homing")) or not _on(part.get("center")):
		return 0.0
	if _int(part.get("damage"), 0) != -3 or part.has("ground") or _on(part.get("height")) or part.has("time"):
		return 0.0
	const Skill := preload("res://scripts/classic_skill.gd")
	var extra := Skill.yorozu_values(part.get("yorozu"))
	var radius: Variant = part.get("circle_radius", extra.get("radius", 0))
	if not _number(radius) or float(radius) <= 0.0 or float(radius) >= _int(part.get("range"), 0):
		return 0.0
	return float(radius)


# 戦場の軸は画面に対して45度。地形の縦縮小は乗せず、方向だけを回す。
static func ring_center(foot: Vector2, chip: Dictionary, offset: Vector2, radius: float) -> Vector2:
	var mid := Vector2(float(chip.w), float(chip.h)) * 0.5 - Vector2(float(chip.foot_x), float(chip.foot_y))
	return foot + mid + offset.rotated(PI * 0.25).normalized() * radius


# #2532: A source-size fallback is not a request to restore a shrinking quad.
# Match native_part's nonzero alias precedence and ClassicResize's bounds.
static func _resize_setting(part: Dictionary, canonical: String, alias: String, fallback: float) -> float:
	var alternative: Variant = part.get(alias)
	if _number(alternative) and float(alternative) != 0.0:
		return float(alternative)
	var value: Variant = part.get(canonical)
	return float(value) if _number(value) else fallback


# 0: keep fallback; 1: positive at spawn and may collapse; 2: needs a positive sample first.
static func _collapse_mode(part: Dictionary, axis: String, alias: String) -> int:
	if _caster_image(part.get("image")):
		return 0
	var initial: Variant = part.get(axis, 32.0)
	var starts_zero := _number(initial) and float(initial) <= 0.0
	var key := "resize_" + axis
	var alternate := "resize_" + alias
	var step := _resize_setting(part, key, alternate, 0.0)
	if step == 0.0:
		return 0
	var limit := _resize_setting(part, key + "_max", alternate + "_max", -1.0)
	if limit > -1.0 and limit <= 0.0:
		return 0 if starts_zero else 1 # max is applied after min by native
	if _resize_setting(part, key + "_min", alternate + "_min", -1.0) > 0.0:
		return 0
	var reverse: Variant = part.get("resize_reverse")
	var reverses := _number(reverse) and roundi(float(reverse)) > 0
	if starts_zero:
		return 2 if reverses else 0
	return 1 if step < 0.0 or reverses else 0


static func style(part: Dictionary) -> Dictionary:
	var out := {
		"stretch_from_owner": _stretch_from_owner(part),
		"vt_ray_gradient": is_same(part.get("vt_ray_gradient"), true),
		"collapse_width": _collapse_mode(part, "w", "x"),
		"collapse_height": _collapse_mode(part, "h", "y"),
		"authored_zero_size": is_same(part.get("vt_authored_zero_size"), true) and not _caster_image(part.get("image")),
		"native_anime_clock": is_same(part.get("vt_native_anime_clock"), true),
		"drop_ground_anime_phase": _drop_ground_anime_phase(part),
		"ring_radius": owner_ring_radius(part),
		"image": "" if _caster_image(part.get("image")) else _path(part.get("image")),
		# image = @@：使った人のユニットの絵（チップ）を弾の絵にする（まとめ wiki の skill 構造体）。
		"caster_image": _caster_image(part.get("image")),
		"anime": clampi(_int(part.get("anime"), 1), 1, ANIME_MAX),
		# 書いていない・0 なら 4 コマ（原作 0x59EBAA〜0x59EBB4）。
		"anime_interval": maxi(1, ANIME_INTERVAL_DEFAULT if _int(part.get("anime_interval"), 0) == 0 else _int(part.get("anime_interval"), 0)),
		"bright": _on(part.get("bright")),
		"color": color_of(part.get("color")),
		"spin": 0.0,                 # 1コマ（原作）に回す角度（度）
		"face": _d360(part),   # 飛ぶ向きに絵を回す（direct＝roll も、#1976）
		# d360_adj（度）：d360 で回すとき足す角度（原作 +0x3B8、0x54D5C1）。原作は反時計回りが＋なので Ex では引く。
		"face_adj": float(part.get("d360_adj")) if _d360(part) and _number(part.get("d360_adj")) else 0.0,
		# 絶対角指定の静止画像は地面の投影で傾けない。対になる上下の絵が同じ軸に並ぶ。
		"fixed_face": _int(part.get("start_degree_type"),0) == 4 and not _on(part.get("speed")) and not _on(part.get("start_random_degree")),
		"fixed_angle": -deg_to_rad(float(part.get("start_degree",0))) if _number(part.get("start_degree")) else 0.0,
		"wave_face": _on(part.get("wave_rotate")),
		"alpha_butt": -1.0,
		"alpha_tip": -1.0,
		# flash（#1942、原作 0x551177・0x4DFBB0）：0 より大きいときだけ光る。大きさ (flash+1)×16 px、濃さ min(255, (flash+2)×32)。
		"flash": flash_amount(part.get("flash")) > 0,
		"flash_size": float(flash_amount(part.get("flash")) + 1) * 16.0,
		"flash_alpha": minf(255.0, float(flash_amount(part.get("flash")) + 2) * 32.0) / 255.0,
		"flash_image": _path(part.get("flash_image")),
		# flash_anime：flash_image のコマの数（名前0、名前1…を横に並べた絵）。省略は anime（原作 0x59EF84）。
		"flash_anime": clampi(absi(_int(part.get("flash_anime"), _int(part.get("anime"), 1))), 1, FLASH_ANIME_MAX),
		"shake": 0.0,
		"shake_on_drop_landing": shake_on_drop_landing(part),
		"shake_power": SHAKE_POWER_PX,
		"shake_str": 0.0,   # 技の強さ（str の % ÷ 100）。classic_shake_by_str で揺れを強めるのに使う（#2112）
		"ground": _on(part.get("ground")),
		"hude_ground_width": is_same(part.get("hude_ground_width"), true),
		"decorative_dimensions": is_same(part.get("vt_decorative_dimensions"), true),
		"omochi_draw_size": is_same(part.get("vt_omochi_draw_size"), true),
	}
	# 命中光の描画先加算は通常弾のテクスチャ加算と独立。黒指定時の従来の白補正も維持。
	if is_same(part.get("vt_misya_white_hit_flash"), true) or (out.bright and out.color == Color.BLACK and not String(out.image).is_empty()):
		out.flash_color = Color.WHITE
	# Resolved numbered artwork is absent; keep the skill and its other effects.
	out.skip_numbered_body = is_same(part.get("vt_missing_numbered_image"), true) \
			and _int(part.get("anime"), 0) > 0 and not out.caster_image \
			and not String(out.image).is_empty()
	out.caster_mirror_uv = out.caster_image and not out.face and is_same(part.get("vt_caster_mirror_uv"), true)
	Blend.apply(part, out)
	# bright は原作では画像の RGB に色を足してから通常のα合成（0x4C4295、#2251）。
	# 黒を足す場合は画像そのもの。黒を乗算して背景へ加算すると飛行中ずっと見えない。
	# 画像なしの線や色付きの加算は別の描画経路なのでここでは変えない。
	if out.bright and out.color == Color.BLACK and not String(out.image).is_empty():
		out.bright = false
		out.color = Color.WHITE
	# rotate：数なら1コマに回す角度（度、仮）。on なら飛ぶ向きに回す（d360 と同じ、仮）。
	var rotate: Variant = part.get("rotate")
	if _number(rotate):
		out.spin = float(rotate)
	elif _on(rotate):
		out.face = true
	# §38.1。回転矩形だけ、元画像の上辺と下辺に現在の不透明度の百分率を掛ける。
	# 未指定側は100%。原作式の連鎖では100超の指定も頂点色へ格納する時点まで残す。
	var butt: Variant = part.get("alpha_butt")
	var tip: Variant = part.get("alpha_tip")
	if _d360(part) and (_number(butt) or _number(tip)):
		var limit := 1000000 if is_same(part.get("vt_chain"), true) else 100
		out.alpha_butt = clampi(_int(butt, 100), 0, limit) / 100.0
		out.alpha_tip = clampi(_int(tip, 100), 0, limit) / 100.0
	# shake：数なら揺れるコマの数、on なら SHAKE_ON_FRAMES。
	var shake: Variant = part.get("shake")
	if _number(shake):
		out.shake = float(clampi(int(absf(float(shake))), 0, SHAKE_MAX_FRAMES))
	elif _on(shake):
		out.shake = float(SHAKE_ON_FRAMES)
	# shake_power（Ex の欄、#2103）：揺れの幅（px）。書かなければ原作と同じ 2。
	var power: Variant = part.get("shake_power")
	if _number(power):
		out.shake_power = clampf(absf(float(power)), 0.0, SHAKE_POWER_MAX)
	var strength: Variant = part.get("str")
	if strength is Dictionary and _number(strength.get("pct")):
		out.shake_str = clampf(absf(float(strength.pct)) / 100.0, 0.0, 100.0)
	return out


# 「赤,緑,青」（0〜255）を色にする。読めなければ白（色を変えない）。配列 [R, G, B] も読む。
# Omochi: only its drawn dimensions change.
static func omochi_dimensions(size: Vector2, active_frame: int) -> Vector2:
	var stock_steps := 0 if active_frame <= 0 else (active_frame - 1) / 3 + 1
	var old_side := float(64 + 64 * stock_steps)
	return size - Vector2(64, 64) if size == Vector2(old_side, old_side) and active_frame % 3 != 0 else size


# This decorative part has no hit or child. Only its painted extent changes.
static func decorative_dimensions(size: Vector2, active_frame: int) -> Vector2:
	if active_frame < 11 or active_frame > 40 or active_frame % 3 != 2:
		return size
	var stock_steps := (active_frame - 11) / 3 + 1
	var step := Vector2(6.0, 10.0)
	return size - step if size == Vector2(64.0, 107.0) + step * stock_steps else size


static func color_of(value: Variant) -> Color:
	var items: Array = []
	if value is String:
		for item: String in String(value).split(",", false):
			items.append(item.strip_edges())
	elif value is Array:
		items = value
	if items.size() < 3:
		return Color.WHITE
	var rgb := PackedFloat32Array()
	for k in 3:
		var item: Variant = items[k]
		if item is String and String(item).is_valid_float():
			item = float(item)
		if not _number(item):
			return Color.WHITE
		rgb.append(clampf(float(item), 0.0, 255.0) / 255.0)
	return Color(rgb[0], rgb[1], rgb[2])


# 色抜きした煙などは透明な画素に元の背景色が残る。拡大時の線形補間で
# 縁に混ざらないよう、読込時に一度だけ周辺の色を延ばす。元のPNGには書き戻さない。
# 半透明の階調を持つ演出は加工せず、透明・不透明の2値だけを対象にする。
static func _prepare_alpha_edges(image: Image) -> void:
	if image.detect_alpha() == Image.ALPHA_BIT:
		if ClassDB.class_has_method(&"TerrainNative", &"extend_sprite_edges"):
			if ClassDB.class_call_static(&"TerrainNative", &"extend_sprite_edges", image): return
		image.fix_alpha_edges()


# 絵を読む（PNG のパス。res://・user://・絶対パス）。読めない絵は null（光の線で描く）。1つのパスは1回だけ読む。
static func shot_texture_from_image(image: Image) -> ImageTexture:
	var result := ImageTexture.create_from_image(image)
	if result != null and ClassDB.class_has_method(&"TerrainNative", &"shot_coverage"):
		var tiles: PackedByteArray = ClassDB.class_call_static(&"TerrainNative", &"shot_coverage", image)
		if not tiles.is_empty():
			result.set_meta(&"_shot_tiles", tiles)
		if ClassDB.class_has_method(&"TerrainNative", &"shot_alpha_bits"):
			var bits: PackedByteArray = ClassDB.class_call_static(&"TerrainNative", &"shot_alpha_bits", image)
			if not bits.is_empty(): result.set_meta(&"_shot_alpha_bits", bits)
	return result


static func texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	if path.get_extension().to_lower() == "png" and FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null and not image.is_empty():
			_prepare_alpha_edges(image)
			tex = shot_texture_from_image(image)
	if tex == null:
		push_warning("原作式の技の弾の絵を読めません（光の線で描きます）：%s" % path)
	_textures[path] = tex
	return tex


static func forget_textures() -> void:
	_textures.clear()
	_linear_frames.clear()
	_filtered.clear()


# 原作の 1 秒のコマの数を、戦闘の決まり（rules.vt.frames_per_sec）から入れる（#2129）。無ければ既定の 100。
static func set_original_fps(rules: Dictionary) -> void:
	var vt: Variant = rules.get("vt")
	var fps: Variant = (vt as Dictionary).get("frames_per_sec") if vt is Dictionary else null
	original_fps = clampf(float(fps), 1.0, 1000.0) if (fps is int or fps is float) else ORIGINAL_FPS


# flash_image の1枚を出す長さ（秒）。今の速さで FLASH_FRAMES コマ。
static func flash_frame_seconds() -> float:
	return FLASH_FRAMES / original_fps


# 経過（秒）を原作のコマにする。
static func original_frames(seconds: float) -> int:
	return floori(seconds * original_fps + 1e-4)


# コマ送りの何枚目か（anime 枚を anime_interval コマずつ。最後まで行ったら最初に戻る）。
# Exact positive-drop profile: 10 descending updates, then grounded animation.
# Opt in separately from the generic native animation clock.
static func _drop_ground_anime_phase(part: Dictionary) -> bool:
	return is_same(part.get("vt_drop_ground_anime_phase"), true) and is_same(part.get("vt_native_anime_clock"), true) \
		and part.get("movetype") == "drop" and _number(part.get("speed")) and float(part.speed) == 10.0 \
		and _number(part.get("height")) and float(part.height) == 100.0 and _int(part.get("anime"), 1) == 10 \
		and _int(part.get("anime_interval"), 0) in [0, 4]


static func anime_frame(look: Dictionary, age_seconds: float, activity := -1, z := -1.0) -> int:
	var count: int = look.anime
	if count <= 1:
		return 0
	if activity >= 0 and z >= 0.0 and look.get("drop_ground_anime_phase", false):
		if z > 0.0 or activity <= 10:
			return 0
		return 1 + floori(float(activity - 11) / 4.0) % 9
	var frames := activity if activity >= 0 and look.get("native_anime_clock", false) else original_frames(age_seconds)
	return (frames / int(look.anime_interval)) % count


static func hide_zero_size_body(look: Dictionary, size: Vector2) -> bool:
	return bool(look.get("authored_zero_size", false)) and (size.x <= 0.0 or size.y <= 0.0)


# 絵の中の、そのコマの四角（絵を横に anime 枚に分けた1枚、仮）。
static func frame_rect(look: Dictionary, tex_size: Vector2, age_seconds: float, activity := -1, z := -1.0) -> Rect2:
	var count: int = look.anime
	var width := tex_size.x / float(count)
	return Rect2(width * anime_frame(look, age_seconds, activity, z), 0.0, width, tex_size.y)


# 絵を回す角度（ラジアン）。face なら飛ぶ向き（画面の向き screen_heading）、spin なら経過で回す。
static func angle(look: Dictionary, screen_heading: Vector2, age_seconds: float, projected_hitbox_axis := Vector2.ZERO) -> float:
	if projected_hitbox_axis.length_squared() > 1e-8:
		# 原作移植用。既に補正された判定軸なので、補正角を二度足さない。
		return projected_hitbox_axis.angle() + PI / 2.0
	var a := 0.0
	if (look.face or look.wave_face) and screen_heading.length_squared() > 1e-8:
		# 原作の d360 の絵は「上（北）向き」に描く決まり（矢の名前の N、鞭や弾の縦長の絵。h が進む向きの長さ）。
		# 上向きの絵を進む向きへ向けるので 90 度足す（#2105）。
		a = screen_heading.angle() + PI / 2.0
		if look.face:
			if look.get("fixed_face", false):
				a = look.fixed_angle
			a -= deg_to_rad(float(look.get("face_adj", 0.0)))
	if look.spin != 0.0:
		a += deg_to_rad(float(look.spin) * original_frames(age_seconds))
	return a


# drop の弾は drop_degree だけ真上からずらした所から落ちてくる（見た目だけ、§2.3）。高さ z px の弾を描く所のずれ。
static func lift(z: float, movetype: int, drop_degree: float) -> Vector2:
	if movetype == MOVETYPE_DROP and drop_degree != 0.0:
		var d := deg_to_rad(drop_degree)
		return Vector2(sin(d), -cos(d)) * z
	return Vector2(0.0, -z)


# 投げる弾（throw・arc）の画面の向き（#2187、原作 0x54C0B0〜0x54C12C）。原作は毎コマ、前の位置から画面の上の
# 新しい位置への向きを絵の角度にするので、矢は弧に沿って上を向いて飛び、下を向いて落ちる。
# ground_per_px：地面を原作の 1px 進んだときの画面のずれ。climb：その間に上がる高さ px（get_classic_shot_looks の4つ目）。
# 高さ 1px は画面の上へ 1px（lift と同じ）。
static func throw_heading(ground_per_px: Vector2, climb: float) -> Vector2:
	var v := ground_per_px + Vector2(0.0, -climb)
	return v.normalized() if v.length_squared() > 1e-12 else ground_per_px


static func thrown(movetype: int) -> bool:
	return movetype == MOVETYPE_THROW or movetype == MOVETYPE_ARC


# drop の落ちてくる向き（画面）。まっすぐ落ちるなら真下。
static func fall_heading(drop_degree: float) -> Vector2:
	var d := deg_to_rad(drop_degree)
	return Vector2(-sin(d), cos(d))


# 角の不透明度は現在の8ビット値×百分率。丸めてから色の上位1バイトへ詰める。
# 例として225の200%は450の下位8ビット（194）。先に100%で切らない。
static func _edge_alpha(alpha: int, rate: float) -> float:
	var percent := roundi(rate * 100.0)
	return (int((alpha * percent + 50) / 100) & 255) / 255.0


# #2230: DAT-compatible rays fade in from the origin. Native EX rays keep draw_line.
static func ray_strip(start: Vector2, end: Vector2, tint: Color, width: float) -> Dictionary:
	var delta := end - start
	if delta.length_squared() <= 0.000001:
		return {}
	var edge := delta.orthogonal().normalized() * (width * 0.5)
	var root := Color(tint, 0.0)
	return {
		"points": PackedVector2Array([start + edge, start - edge, end - edge, end + edge]),
		"colors": PackedColorArray([root, root, tint, tint]),
	}


static func draw_ray(canvas: CanvasItem, start: Vector2, end: Vector2, tint: Color, width: float,
		antialiased: bool, vt_gradient: bool) -> void:
	if vt_gradient:
		var strip := ray_strip(start, end, tint, width)
		if not strip.is_empty():
			canvas.draw_polygon(strip.points, strip.colors)
	else:
		canvas.draw_line(start, end, tint, width, antialiased)


# 0x54D829。回転前の左上、右上、右下、左下の順。弾の現在の不透明度に掛け、8ビットに丸める。
static func gradient_colors(color: Color, look: Dictionary) -> PackedColorArray:
	var alpha := roundi(color.a * 255.0)
	var tip := Color(color, _edge_alpha(alpha, look.alpha_tip))
	var butt := Color(color, _edge_alpha(alpha, look.alpha_butt))
	return PackedColorArray([tip, tip, butt, butt])



class CopiedShotFrame extends Texture2DRD:
	# 終了時には静的なコマ一覧が残る。通常の破棄と同じ手順で描画機器より先に解放する。
	var canvas: WeakRef
	var owned: RID

	# 描画に使った場合は先にCanvasTextureの参照を外し、二重解放を避ける。
	func _notification(what: int) -> void:
		if what != NOTIFICATION_PREDELETE or not owned.is_valid(): return
		var rid := owned
		owned = RID()
		if canvas != null:
			var parent: CanvasTexture = canvas.get_ref()
			if parent != null and parent.diffuse_texture == self: parent.diffuse_texture = null
		texture_rd_rid = RID()
		var rd := RenderingServer.get_rendering_device()
		if rd != null: RenderingServer.call_on_render_thread(rd.free_rid.bind(rid))


# 画像を持ち帰らず、線形補間の対象になる1コマだけを転送する。
static func _copy_frame_on_gpu(tex: Texture2D, rect: Rect2i) -> Texture2D:
	if not (tex is ImageTexture) or tex.get_format() != Image.FORMAT_RGBA8 or not RenderingServer.is_on_render_thread():
		return null
	var rd := RenderingServer.get_rendering_device()
	if rd == null: return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null: return null
	var usage := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	if not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, usage):
		return null
	var src := RenderingServer.texture_get_rd_texture(tex.get_rid())
	if not src.is_valid(): return null
	var fmt := rd.texture_get_format(src)
	if fmt == null or fmt.width != tex.get_width() or fmt.height != tex.get_height(): return null
	if fmt.format != RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM or fmt.mipmaps != 1 or not (fmt.usage_bits & RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT):
		return null
	var target := RDTextureFormat.new()
	target.width = rect.size.x
	target.height = rect.size.y
	target.format = fmt.format
	target.usage_bits = usage
	target.add_shareable_format(fmt.format)
	target.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB)
	var out := rd.texture_create(target, RDTextureView.new())
	if not out.is_valid(): return null
	var err := rd.texture_copy(src, out, Vector3(rect.position.x, rect.position.y, 0), Vector3.ZERO, Vector3(rect.size.x, rect.size.y, 1), 0, 0, 0, 0)
	if err != OK:
		rd.free_rid(out)
		return null
	var frame := CopiedShotFrame.new()
	frame.owned = out
	frame.set_meta(&"_shot_frame_copy", true)
	if tex.has_meta(&"_shot_alpha_bits") and ClassDB.class_has_method(&"TerrainNative", &"shot_frame_coverage"):
		var coverage: PackedByteArray = ClassDB.class_call_static(&"TerrainNative", &"shot_frame_coverage", tex.get_meta(&"_shot_alpha_bits"), Vector2i(fmt.width,fmt.height), rect)
		if not coverage.is_empty(): frame.set_meta(&"_shot_tiles", coverage)
	tree.root.tree_exiting.connect(frame._notification.bind(NOTIFICATION_PREDELETE), CONNECT_ONE_SHOT)
	frame.texture_rd_rid = out
	return frame


# 絵を1枚描く（canvas の _draw の中で呼ぶ）。center は画面の位置、size は px（原作の幅・高さ）。
# アニメの横並びの1コマだけを切り出した線形補間の絵（隣のコマが縁に混ざらない）。切り出さなくてよいとき・できないときは null。
static func linear_frame_texture(tex: Texture2D, region: Rect2, scale: float) -> CanvasTexture:
	if scale_filter != "smooth" or not is_smooth_scale(scale):
		return null
	var rect := Rect2i(region)
	# 小数の領域は切り出すと1pxずれるので、従来の描き方に戻す。
	if Rect2(rect) != region or not rect.has_area() or Rect2i(Vector2i.ZERO, Vector2i(tex.get_size())) == rect \
			or not Rect2i(Vector2i.ZERO, Vector2i(tex.get_size())).encloses(rect):
		return null
	var key := [tex, rect]
	if not _linear_frames.has(key):
		var tile := _copy_frame_on_gpu(tex, rect)
		if tile == null:
			var image := tex.get_image()
			if image == null or image.is_empty():
				_linear_frames[key] = null
				return null
			tile = shot_texture_from_image(image.get_region(rect))
		var frame := CanvasTexture.new()
		frame.diffuse_texture = tile
		if tile is CopiedShotFrame: tile.canvas = weakref(frame)
		frame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_linear_frames[key] = frame
	return _linear_frames[key]


# Original ordinary @@ render: direction 4..7 uses horizontal UV remap 0x1032.
static func caster_mirror_for_heading(world_heading: Vector2) -> bool:
	if world_heading.length_squared() < 1e-10:
		return false
	var slot := floori(fposmod(atan2(-world_heading.x, -world_heading.y) + PI / 8.0, TAU) / (PI / 4.0)) & 7
	return slot >= 4


static func image_scale(mirror_x: bool) -> Vector2:
	return Vector2(-1.0 if mirror_x else 1.0, 1.0)


static func image_uvs(region: Rect2, tex_size: Vector2, mirror_x: bool) -> PackedVector2Array:
	var uv0 := region.position / tex_size
	var uv1 := region.end / tex_size
	var left_u := uv1.x if mirror_x else uv0.x
	var right_u := uv0.x if mirror_x else uv1.x
	return PackedVector2Array([Vector2(left_u, uv0.y), Vector2(right_u, uv0.y),
			Vector2(right_u, uv1.y), Vector2(left_u, uv1.y)])


static func draw_image(canvas: CanvasItem, tex: Texture2D, region: Rect2, center: Vector2, size: Vector2, rot: float,
		color: Color, look: Dictionary, mirror_x: bool = false) -> void:
	var half := size * 0.5
	var scale := maxf(absf(size.x) / maxf(region.size.x, 1.0), absf(size.y) / maxf(region.size.y, 1.0))
	var frame := linear_frame_texture(tex, region, scale)
	if frame != null:
		tex = frame
		region = Rect2(Vector2.ZERO, region.size)
	var draw_tex: Texture2D = tex if frame != null else scaled_texture(tex, scale)
	# 均一色の画像は矩形のまま送る。多数の連射で各弾の頂点配列と三角形分割を毎回作らない。
	if float(look.alpha_butt) == float(look.alpha_tip):
		if float(look.alpha_butt) >= 0.0:
			color.a = _edge_alpha(roundi(color.a * 255.0), look.alpha_butt)
		var rect := Rect2(center - half, size)
		if rot != 0.0 or mirror_x:
			canvas.draw_set_transform(center, rot, image_scale(mirror_x))
			rect.position = -half
		canvas.draw_texture_rect_region(draw_tex, rect, region, color, false, false)
		if rot != 0.0 or mirror_x:
			canvas.draw_set_transform(Vector2.ZERO)
		return
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	var uvs := image_uvs(region, tex.get_size(), mirror_x)
	var points := PackedVector2Array()
	for corner: Vector2 in corners:
		points.append(center + corner.rotated(rot))
	canvas.draw_polygon(points, gradient_colors(color, look), uvs, draw_tex)


# 加算で描く絵（bright）の材質。
static func additive_material() -> CanvasItemMaterial:
	var material := CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return material


static func shake_on_drop_landing(part: Dictionary) -> bool:
	return is_same(part.get("shake_on_drop_landing"), true) and String(part.get("movetype", "")) == "drop" and _number(part.get("speed")) and float(part.speed) > 0.0 and _number(part.get("height")) and float(part.height) > 0.0


# A disappeared shot is not a landing. Synchronize quietly on initialization,
# rewind or a replaced source so already-landed shots never replay their shake.
class DropLandingTracker:
	var _airborne := {}
	var _needs_sync := false

	func reset() -> void:
		_airborne.clear()
		_needs_sync = false

	func update(raw: PackedFloat32Array, rows: PackedFloat32Array, ids: PackedInt32Array, marked: Callable, quiet: bool) -> Array[int]:
		var result: Array[int] = []
		if raw.size() != ids.size() * SHOT_STRIDE or rows.size() != ids.size() * LOOK_STRIDE:
			_airborne.clear()
			_needs_sync = true
			return result
		var synchronized := not quiet and not _needs_sync
		_needs_sync = false
		var active := {}
		for i in ids.size():
			if not marked.call(int(raw[i * SHOT_STRIDE])):
				continue
			var ident := ids[i]
			var airborne := rows[i * LOOK_STRIDE] > 0.0
			if synchronized and not airborne and _airborne.get(ident, true):
				result.append(i)
			active[ident] = airborne
		_airborne = active
		return result


# 部品の揺れの幅（px、全体の倍率を掛ける前）。shake_power に、技の強さ × shake_by_str × 原作の幅を足す（#2112）。
# 例：shake_by_str 1 なら str 300% の技は 2 + 3 × 2 = 8 px。shake_by_str 0 なら shake_power のまま。
static func shake_power_of(look: Dictionary) -> float:
	var base := float(look.get("shake_power", SHAKE_POWER_PX))
	return clampf(base + shake_by_str * float(look.get("shake_str", 0.0)) * SHAKE_POWER_PX, 0.0, SHAKE_POWER_MAX)


# 揺れの幅（px）。shakes は [出た時刻（秒）, コマの数, 幅（省略は SHAKE_POWER_PX）] の並び（時刻の順）。
# now の時点で揺れていればその幅（全体の倍率 shake_scale を掛けたもの）。
static func shake_amount(shakes: Array, now: float) -> float:
	var state := Shake.new()
	var last := 0
	for row: Array in shakes:
		var at := roundi(float(row[0]) * original_fps)
		if at > roundi(now * original_fps):
			break
		state.advance(at - last)
		last = at
		state.start(int(row[1]), 0.5, float(row[2]) if row.size() > 2 else SHAKE_POWER_PX)
	state.advance(roundi(now * original_fps) - last)
	return state.power * shake_scale if state.remaining > 0 else 0.0


# 画面の揺れの今の様子（原作 0x4C3140・0x4C3F19）。
class Shake:
	var remaining := 0     # 残りのコマ
	var angle := 0.0       # 揺れの向き（ラジアン）
	var power := SHAKE_POWER_PX   # 揺れの幅（px）。揺れている間に強い揺れが来たら強いほうにする（Ex の決まり、#2103）

	# 揺れを始める。rand01 は 0〜1 の乱数（向きを決める。揺れている間は向きを変えない）。
	func start(frames: int, rand01: float, px: float = SHAKE_POWER_PX) -> void:
		if frames <= 0:
			return
		if remaining <= 0:
			angle = PI / 4.0 + clampf(rand01, 0.0, 1.0) * PI / 2.0
			power = px
		else:
			power = maxf(power, px)
		remaining = maxi(remaining, 0) % SHAKE_FLIP_FRAMES + frames

	# コマを進める。5 コマごとに向きを逆へ。
	func advance(frames: int) -> void:
		for i in clampi(frames, 0, remaining):
			remaining -= 1
			if remaining % SHAKE_FLIP_FRAMES == 0:
				angle = -angle

	# 今のずれ（px）。原作は四捨五入でなく 0.5 を足して 0 の側へ切る。
	func offset(scale: float = 1.0) -> Vector2:
		if remaining <= 0:
			return Vector2.ZERO
		var a := angle + PI / 2.0
		var px := power * scale   # scale は全体の倍率（shake_scale）
		return Vector2(int(cos(a) * px + 0.5), -int(sin(a) * px + 0.5))


static func _caster_image(value: Variant) -> bool:
	return value is String and String(value).strip_edges() == "@@"


static func _path(value: Variant) -> String:
	if not value is String:
		return ""
	var path := String(value).strip_edges()
	return "" if path == "@" else path


# flash の数（on は 1、数でなければ 0）。
static func flash_amount(value: Variant) -> int:
	if _number(value) or (value is String and String(value).is_valid_int()):
		return maxi(0, _int(value, 0))
	return 1 if _on(value) else 0


# 光が出ている長さ（秒）。絵があればコマの数だけ、無ければ FLASH_SECONDS。
static func flash_life(look: Dictionary) -> float:
	if String(look.get("flash_image", "")).is_empty():
		return FLASH_SECONDS
	return maxf(flash_frame_seconds(), float(look.get("flash_anime", 1)) * flash_frame_seconds())


static func _int(value: Variant, fallback: int) -> int:
	if _number(value):
		return int(value)
	if value is String and String(value).is_valid_int():
		return int(value)
	return fallback


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _on(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return value is String and String(value).strip_edges() == "on"


# 刻みごとの弾の並びを突き合わせて、弾ごとの経過・向きと、出た弾・消えた弾を出す。
# 弾の並びは作られた順（§2.2）で、消えた弾は抜け、新しい弾は後ろに足される。
# 同じ部品・同じ撃ち手の弾どうしを前から順に比べ、進み方から見て近い弾を同じ弾、飛ばした前の弾は消えたとみなす。
class Tracker:
	extends RefCounted
	# 今の弾（get_classic_shots と同じ順）：{"key": 部品と撃ち手, "pos": マス, "size": 幅・高さ px, "age": 秒,
	#   "heading": 進んだ向き（マス）, "velocity": 前の刻みからの速さ（マス/秒。次の刻みの見当に使う）}
	var shots: Array[Dictionary] = []
	var _ids := PackedInt32Array()      # 番号で突き合わせたときの弾の番号（#1883）
	var _raw := PackedFloat32Array()    # そのときの get_classic_shots
	var _age := PackedFloat32Array()    # そのときの弾の年（秒）
	var _heading := PackedVector2Array()   # そのときの進んだ向き
	var _by_id := false                 # 前の刻みを番号で突き合わせたか

	func reset() -> void:
		shots.clear()
		_ids = PackedInt32Array()
		_raw = PackedFloat32Array()
		_by_id = false

	# raw は get_classic_shots。elapsed は前に呼んでからの秒。
	# 戻り値：{"spawned": [今の並びの番号…], "vanished": [{"part", "owner", "pos"(マス), "size"(px), "index"(前の並びの番号)}…]}
	# ids（get_classic_shot_ids、#1883）を渡すと、位置で探さず弾の番号で突き合わせる（軽い）。
	func update(raw: PackedFloat32Array, elapsed: float, ids := PackedInt32Array()) -> Dictionary:
		if ids.size() * SHOT_STRIDE == raw.size() and (ids.size() > 0 or _by_id or shots.is_empty()):
			return _update_by_id(raw, elapsed, ids)
		_ids = PackedInt32Array()
		_by_id = false
		var spawned: Array[int] = []
		var vanished: Array[Dictionary] = []
		# 突き合わせの距離は既定の速さ（1 秒 100 コマ）で見積もる。遅い速さでは少し広く見るだけ（#2129）。
		var limit := MATCH_TILES + maxf(0.0, elapsed) * ORIGINAL_FPS * MATCH_PX_PER_FRAME / 32.0
		var old_by_key := {}
		for i in shots.size():
			var key: Vector2i = shots[i].key
			if not old_by_key.has(key):
				old_by_key[key] = []
			old_by_key[key].append(i)
		var cursor := {}
		var next: Array[Dictionary] = []
		for k in range(0, raw.size(), SHOT_STRIDE):
			var key := Vector2i(int(raw[k]), int(raw[k + 7]))
			var pos := Vector2(raw[k + 1], raw[k + 2])
			var row := {"key": key, "pos": pos, "size": Vector2(raw[k + 5], raw[k + 6]), "age": 0.0,
				"heading": Vector2(raw[k + 3], raw[k + 4]), "velocity": Vector2.ZERO}
			var olds: Array = old_by_key.get(key, [])
			var c: int = cursor.get(key, 0)
			# まだ突き合わせていない前の弾のうち、進み方から見ていちばん近いもの（順は変わらないので、それより前は消えた弾）
			var best := -1
			var best_distance := limit
			for j in range(c, mini(olds.size(), c + MATCH_LOOKAHEAD)):
				var old: Dictionary = shots[olds[j]]
				var guess: Vector2 = old.pos + old.velocity * elapsed
				var distance := guess.distance_to(pos)
				if distance < best_distance or (best < 0 and distance <= best_distance):
					best = j
					best_distance = distance
					if distance <= MATCH_EXACT_TILES:
						break
			if best >= 0:
				for j in range(c, best):
					vanished.append(_gone(key, olds[j]))
				var old: Dictionary = shots[olds[best]]
				row.age = float(old.age) + elapsed
				var moved: Vector2 = pos - old.pos
				row.heading = moved if moved.length_squared() > 1e-8 else old.heading
				row.velocity = moved / elapsed if elapsed > 0.0 else old.velocity
				cursor[key] = best + 1
			else:
				spawned.append(next.size())
			next.append(row)
		for key: Vector2i in old_by_key:
			var olds: Array = old_by_key[key]
			for j in range(int(cursor.get(key, 0)), olds.size()):
				vanished.append(_gone(key, olds[j]))
		shots = next
		return {"spawned": spawned, "vanished": vanished}

	# 弾の番号で突き合わせる（#1883）。前の刻みに同じ番号があれば同じ弾。
	# 弾ごとの辞書を作ると弾が多いとき重いので、年と向きは並びに持つ（shots は空のまま。age_of・heading_of で読む）。
	func _update_by_id(raw: PackedFloat32Array, elapsed: float, ids: PackedInt32Array) -> Dictionary:
		var spawned: Array[int] = []
		var vanished: Array[Dictionary] = []
		var old_index := {}
		for i in _ids.size():
			old_index[_ids[i]] = i
		var used := PackedByteArray()
		used.resize(_ids.size())
		var n := ids.size()
		var age := PackedFloat32Array()
		age.resize(n)
		var heading := PackedVector2Array()
		heading.resize(n)
		for i in n:
			var k := i * SHOT_STRIDE
			var j: int = old_index.get(ids[i], -1)
			if j >= 0:
				used[j] = 1
				var o := j * SHOT_STRIDE
				var moved := Vector2(raw[k + 1] - _raw[o + 1], raw[k + 2] - _raw[o + 2])
				age[i] = _age[j] + elapsed
				heading[i] = moved if moved.length_squared() > 1e-8 else _heading[j]
			else:
				spawned.append(i)
				heading[i] = Vector2(raw[k + 3], raw[k + 4])
		for j in _ids.size():
			if used[j] == 0:
				var o := j * SHOT_STRIDE
				vanished.append({"part": int(_raw[o]), "owner": int(_raw[o + 7]), "pos": Vector2(_raw[o + 1], _raw[o + 2]),
					"size": Vector2(_raw[o + 5], _raw[o + 6]), "index": j})
		shots.clear()
		_raw = raw
		_age = age
		_heading = heading
		_ids = ids
		_by_id = true
		return {"spawned": spawned, "vanished": vanished}

	# 並びの i 番目の弾の年（秒）と進んだ向き。番号で突き合わせたときも位置で突き合わせたときも読める。
	func age_of(i: int) -> float:
		if _by_id:
			return _age[i] if i < _age.size() else 0.0
		return float(shots[i].age) if i < shots.size() else 0.0

	func heading_of(i: int, fallback := Vector2.ZERO) -> Vector2:
		if _by_id:
			return _heading[i] if i < _heading.size() else fallback
		return shots[i].heading if i < shots.size() else fallback

	func _gone(key: Vector2i, index: int) -> Dictionary:
		var old: Dictionary = shots[index]
		return {"part": key.x, "owner": key.y, "pos": old.pos, "size": old.size, "index": index}
