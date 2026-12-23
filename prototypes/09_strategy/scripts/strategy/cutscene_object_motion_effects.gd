# 物を動かす付加効果（振動・震える・振り子・弾む・反復移動、座標・拡大率・透明度・回転、
# 〜して登場の切り替え効果）を AviUtl2 と同じ式でかける。
# AviUtl2 ではどれも物の相対座標（ox・oy・oz）・回転・拡大率・縦横比・透明度を変えるだけなので、
# 絵を作り直さず、演出の採時（cutscene_sample.gd）で物の値（pose）を変えてから描く。
# 「画面外から登場」の方向ブラーのように、効果の中で別のフィルタを掛けるものは、
# その時刻に掛けるフィルタの並び（pose.object_effects）を作り、描画面のフィルタの並びがそれを使う。
extends RefCounted

# 画面外から登場で数が2以上のときに、物の写しを並べる内部の効果の名前（メニューには出ない）。
const ENTRY_COPIES := "画面外から登場(写し)"
# こちら独自の効果（#2673 段階7c）。AviUtl2 には無い。
const FOLLOW := "マウスに合わせて動く"
const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_filter_fields.gd")
const ScriptControl := preload("cutscene_script_control.gd")
const ScriptRender := preload("cutscene_script_render.gd")
const ScriptAssets := preload("cutscene_script_assets.gd")
const SceneValues := preload("cutscene_scene_values.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const ScriptInput := preload("cutscene_script_input.gd")

# シーンのフレームレートが分からないときの1秒のコマ数（AviUtl2 のコマで数える効果は、シーンのフレームレートで数える）。
const FPS := 60.0
# AviUtl2 の画面の大きさ（演出の舞台と同じ）。
const SCREEN := Vector2(1920.0, 1080.0)
# 足元を基準に描く種類（骨組みの立ち絵とコマ送りの絵。一枚絵の立ち絵は絵の中央が基準）。
# 起き上がって登場の「下の辺を軸に倒す」ずらしは、足元が基準なら回転だけで同じになる。
const FOOT_KINDS := ["portrait", "frame_clip"]
const TITLES := ["振動", "震える", "振り子", "弾む", "反復移動", "座標", "拡大率", "透明度", "回転",
	"画面外から登場", "ランダム方向から登場", "拡大縮小して登場", "ランダム間隔で落ちながら登場", "弾んで登場",
	"広がって登場", "起き上がって登場", "何処からともなく登場", "リール回転",
	"座標の拡大縮小(個別オブジェクト)", "座標の回転(個別オブジェクト)", "スクリプト制御", FOLLOW]
# 文字毎に個別オブジェクトのテキストで、1文字ずつに掛ける効果（物の値を変えるだけのもの）。
# ほかの効果（中で別のフィルタを掛ける登場・スクリプト制御など）は、今までどおりテキストの物全体に掛ける。
const GLYPH_TITLES := ["振動", "震える", "振り子", "弾む", "反復移動", "座標", "拡大率", "透明度", "回転",
	"拡大縮小して登場", "ランダム間隔で落ちながら登場", "弾んで登場", "広がって登場", "起き上がって登場",
	"座標の拡大縮小(個別オブジェクト)", "座標の回転(個別オブジェクト)"]
# 物を立体にして描く効果（描くのは cutscene_object_filter_chain.gd）。
const SOLIDS := ["立方体(カメラ制御)", "球体(カメラ制御)"]
# 複雑に振動の重ね方（本体の定数は資料に無いので、重ねた揺れが元の振幅に収まる値にした）。
const QUAKE_LAYER_WEIGHT := 0.5


# pose を効果の順に変える。age は物が出てからの秒数、length は物の長さ（秒）。
# bands はレイヤーに置いたフィルタ効果（直前の物に掛かる）で、物に付いた効果の後に掛ける。
# 中で別のフィルタを掛けたとき、またはレイヤーのフィルタ効果があるときだけ pose.object_effects（その時刻のフィルタの並び）を置く。
# glyph は文字毎に個別オブジェクトのとき：{"skip": true} なら1文字ずつに掛ける効果（GLYPH_TITLES）を飛ばす（物全体の分）。
# {"index": 番号} なら1文字ぶんだけを掛け（GLYPH_TITLES だけ）、ずらし（obj.index）に番号を使い、
# 座標の拡大縮小・座標の回転(個別オブジェクト)は文字の位置が要るので pose.glyph_arrange に入れて描く側へ渡す。
static func apply(kind: String, track: Dictionary, pose: Dictionary, age: float, length: float, bands: Array = [], shot: Dictionary = {},
		glyph: Dictionary = {}) -> void:
	var own: Variant = track.get("attached_effects", [])
	var items: Array = own.duplicate() if own is Array else []
	items.append_array(bands)
	if not glyph.is_empty():
		var per_glyph := glyph.has("index")
		items = items.filter(func(item: Variant) -> bool:
			return (_enabled(item) and String(item.filter_name) in GLYPH_TITLES) == per_glyph)
		if per_glyph:
			for item: Dictionary in items:
				if String(item.filter_name).ends_with("(個別オブジェクト)"):
					pose.get_or_add("glyph_arrange", []).append(item)
				else:
					var at: Variant = item.get("at")
					var span: Variant = item.get("span")
					_one(kind, item, pose, float(at) if at is float or at is int else age,
						float(span) if span is float or span is int else length,
						int(item.get("seed", hash(str(track.get("split_group", track.get("id", "")))))),
						{"index": int(glyph.index), "fps": scene_fps(shot)})
			return
	if items.is_empty():
		return
	var seed := hash(str(track.get("split_group", track.get("id", ""))))
	var replaced := []
	var nested := not bands.is_empty()
	# スクリプト制御に渡す帯の情報（帯の開始秒・段の番号（1 から）・付いている効果の並び）。
	var context := {"filters": items, "fps": scene_fps(shot)}
	# load("layer")・load("before") が段の並びを知るための作品（参照渡しで、コピーしない。#2673 2i）。
	if not shot.is_empty():
		context["shot"] = shot
	if track.get("start") is float or track.get("start") is int:
		context.start = float(track.start)
	if track.get("layer") is float or track.get("layer") is int:
		context.layer = int(track.layer) + 1
	# 帯の見出しの値（getoption("enable_camera")・("clipping_upper_object") の答え）。保存が無ければ既定
	# （読み込んだ画像のクリッピング帯は、クリッピングが入りカメラ制御の対象は切れている）。
	var clipped: bool = track.has("clip_base")
	var heading: Variant = track.get("heading")
	var camera := not clipped
	var upper := clipped
	if heading is Dictionary:
		if heading.get("camera") is bool:
			camera = heading.camera
		if heading.get("upper") is bool:
			upper = heading.upper
	context.options = {"enable_camera": camera, "clipping_upper_object": upper, "text_object": kind == "text"}
	# 下の絵を読める物は1コマ 4 個まで。数えるための鍵（その時刻|物の番号。Lua に渡す辞書なので鍵は String）を渡す（#2673 2h）。
	context.options["frame_key"] = "%d|%s" % [roundi((float(track.get("start", 0.0)) + age) * 10000.0), str(track.get("id", ""))]
	# obj.w・obj.h：物の元の画像の大きさ（測る道具 cutscene_script_assets.gd。測れない種類は 0 のまま）。
	ScriptRoot.sync()
	var measured := ScriptAssets.object_size(kind, track, pose)
	if measured != Vector2.ZERO:
		context.size = measured
	# スクリプト制御が frm に描いたあとの、後ろのフィルタ効果の扱い（AviUtl2 と同じ）：
	# 描いたら外す。obj.effect() を引数なしで呼んでいたら、描く段の前へ移す。slot は描く段の位置。
	var drop_later := false
	var slot := -1
	# スクリプト制御の順番（0 から）。効果の並びの上から数え、context["script_order"] に入れて渡す（画素の物の鍵、#2673 段階3a）。
	var script_order := 0
	# 効果で動かす前の位置。AviUtl2 の obj.ox・obj.oy（効果でずらした量）はここからの差。
	var origin := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0)))
	# マウスに合わせて動く：寄る時の元の場所と、遅れの覚えの鍵に使う番号。
	var center := follow_center(kind, pose, origin)
	var follow_count := 0
	# オブジェクト分割の後の個別オブジェクトの効果は、分けた破片ひとつずつの位置に掛ける（描くときに使う）。
	var split := -1
	for item: Variant in items:
		if _enabled(item) and String(item.filter_name) == "オブジェクト分割":
			replaced.append(item.duplicate())
			split = replaced.size() - 1
			nested = true
			continue
		if not _enabled(item) or String(item.filter_name) not in TITLES:
			if _enabled(item) and drop_later:
				continue
			if _enabled(item) and slot >= 0:
				replaced.insert(slot, item)
				slot += 1
				continue
			replaced.append(item)
			continue
		# レイヤーのフィルタ効果は自分の帯の時刻と長さ・乱数の種で動く。
		var at: Variant = item.get("at")
		var span: Variant = item.get("span")
		if String(item.filter_name).ends_with("(個別オブジェクト)"):
			if split >= 0:
				replaced[split].get_or_add("arrange", []).append(item)
			else:
				_arrange(item, pose, origin)
			continue
		if String(item.filter_name) == "スクリプト制御":
			context["script_order"] = script_order
			script_order += 1
		if String(item.filter_name) == FOLLOW:
			context["follow_center"] = center
			# 効果帯は帯の種（split_group か id から作った値）、付けた効果は物と何個目か。
			if item.has("group"):
				# グループ制御の効果は同じ写しが何個もの物に掛かるので、物ごとに別の覚えにする。
				context["follow_key"] = "group:%d#%d|%s" % [int(item.seed), follow_count,
					track.get("split_group", track.get("id", ""))]
				follow_count += 1
			elif item.has("band"):
				context["follow_key"] = "band:%d" % int(item.seed)
			else:
				context["follow_key"] = "%s#%d" % [track.get("split_group", track.get("id", "")), follow_count]
				follow_count += 1
		var extra := _one(kind, item, pose, float(at) if at is float or at is int else age,
			float(span) if span is float or span is int else length, int(item.get("seed", seed)), context)
		for stage_at in extra.size():
			if extra[stage_at] is Dictionary and extra[stage_at].get("filter_name") == ScriptRender.TITLE:
				if bool(extra[stage_at].script_draw.get("effect_all", false)):
					slot = replaced.size() + stage_at
				else:
					drop_later = true
		replaced.append_array(extra)
		nested = nested or not extra.is_empty()
	# 立方体・球体(カメラ制御)は、物の X軸・Y軸回転を立体の向きとして使い、平らな物としては回さない。
	for i in replaced.size():
		var item: Variant = replaced[i]
		if item is Dictionary and _enabled(item) and String(item.filter_name) in SOLIDS:
			var solid: Dictionary = item.duplicate()
			solid.turn = Vector2(float(pose.get("rotation_x", 0.0)), float(pose.get("rotation_y", 0.0)))
			replaced[i] = solid
			pose.rotation_x = 0.0
			pose.rotation_y = 0.0
			nested = true
	if nested:
		pose.object_effects = replaced


# 個別オブジェクトの効果を、ずらした量 offset に順に掛けた後の位置（オブジェクト分割の破片の置き場所に使う）。
static func arranged(items: Array, offset: Vector2) -> Vector2:
	var pose := {"x": offset.x, "y": offset.y}
	for item: Dictionary in items:
		_arrange(item, pose, Vector2.ZERO)
	return Vector2(float(pose.x), float(pose.y))


# 座標の拡大縮小・座標の回転(個別オブジェクト)：効果でずらした量（obj.ox・obj.oy）を、中心から拡大・回転する。
# 文字を1文字ずつ分けない物では、物ひとつのずらした量に掛かる（AviUtl2 で個別オブジェクトでない物と同じ）。
static func _arrange(item: Dictionary, pose: Dictionary, origin: Vector2) -> void:
	var offset := Vector2(float(pose.get("x", 0.0)), float(pose.get("y", 0.0))) - origin
	var moved := offset
	if item.filter_name == "座標の拡大縮小(個別オブジェクト)":
		var center := Vector2(number(item, "effect_52_02"), number(item, "effect_52_03"))
		moved = center + (offset - center) * number(item, "effect_52_01") / 100.0
	else:
		var center := Vector2(number(item, "effect_53_02"), number(item, "effect_53_03"))
		moved = center + (offset - center).rotated(deg_to_rad(number(item, "effect_53_01")))
	_shift(pose, moved - offset)


static func _enabled(item: Variant) -> bool:
	return item is Dictionary and str(item.get("kind")) == Filters.EFFECT and typeof(item.get("enabled")) == TYPE_BOOL \
		and item.enabled and item.get("filter_name") is String


# 振動・弾むなどのコマを数える1秒のコマ数。シーンのフレームレート（未設定は 60）。
static func scene_fps(shot: Dictionary) -> float:
	return FPS if shot.is_empty() else SceneValues.rate(shot)


# 一つの効果をかける。中で掛ける別のフィルタ（効果の帯と同じ形）を返す。
# context.fps はシーンのフレームレート（AviUtl2 と同じく、コマで数える効果はシーンのコマで数える）。
static func _one(kind: String, item: Dictionary, pose: Dictionary, age: float, length: float, seed: int, context: Dictionary = {}) -> Array:
	var rate := float(context.get("fps", FPS))
	var frame := floori(age * rate + 1e-6)
	match String(item.filter_name):
		"スクリプト制御":
			return ScriptControl.apply(item, pose, age, length, seed, context)
		FOLLOW:
			_follow(item, pose, context)
		"振動":
			var move := quake(Vector3(number(item, "effect_68_01"), number(item, "effect_68_02"), number(item, "effect_68_03")),
				number(item, "effect_68_04"), frame, bool(option(item, "ランダムに強さを変える")), bool(option(item, "複雑に振動")), seed)
			_shift(pose, Vector2(move.x, move.y), move.z)
		"震える":
			var shake := tremble(number(item, "effect_70_01"), number(item, "effect_70_02"), number(item, "effect_70_03"), age, frame, seed)
			_shift(pose, Vector2(shake.x, shake.y))
			_add(pose, "rotation", shake.z)
		"振り子":
			# ずらし：個別オブジェクトの番号（obj.index）ごとに揺れの時刻をずらす（同梱の台本と同じ式）。
			var index := float(context.get("index", 0))
			_add(pose, "rotation", sin((age * number(item, "effect_71_01") + index * number(item, "effect_71_03") / 50.0) * PI)
				* number(item, "effect_71_02"))
		"弾む":
			var step := floorf(10.0 / number(item, "effect_72_01") * rate) / rate
			var phase := fposmod(age / step + float(context.get("index", 0)) * number(item, "effect_72_04") / 100.0, 1.0) \
				if step > 0.0 else 0.0
			var l := (phase - 0.5) * 2.0
			_shift(pose, _toward(number(item, "effect_72_03")) * (1.0 - l * l) * number(item, "effect_72_02"))
		"反復移動":
			var reach := sin((age * number(item, "effect_73_01") + float(context.get("index", 0)) * number(item, "effect_73_04") / 5.0)
				* PI / 10.0) * number(item, "effect_73_02")
			_shift(pose, _toward(number(item, "effect_73_03")) * reach)
		"座標":
			_shift(pose, Vector2(number(item, "effect_86_01"), number(item, "effect_86_02")), number(item, "effect_86_03"))
		"拡大率":
			_zoom(pose, number(item, "effect_87_01") / 100.0, Vector2(number(item, "effect_87_02"), number(item, "effect_87_03")) / 100.0)
		"透明度":
			pose.opacity = float(pose.get("opacity", 1.0)) * (1.0 - number(item, "effect_88_01") / 100.0)
		"回転":
			_add(pose, "rotation_x", number(item, "effect_89_01"))
			_add(pose, "rotation_y", number(item, "effect_89_02"))
			_add(pose, "rotation", number(item, "effect_89_03"))
		"画面外から登場":
			return _from_outside(item, pose, age, length, seed)
		"ランダム方向から登場":
			return _from_random(item, pose, age, length, seed)
		"拡大縮小して登場":
			var t := entrance(number(item, "effect_61_01"), age, length)
			if t > 0.0:
				pose.opacity = cos(t * PI / 2.0)
				if bool(option(item, "加減速")):
					t *= t
				_zoom(pose, 1.0 + (number(item, "effect_61_02") - 100.0) * t / 100.0)
		"ランダム間隔で落ちながら登場":
			var time: float = number(item, "effect_62_01")
			var late := rand(0, 100, 0, 0, seed) * number(item, "effect_62_02") / 100.0
			var t := 0.0
			var fall: float = number(item, "effect_62_03")
			if time < 0.0:
				t = (time - age + length - late) / time
			elif time > 0.0:
				t = (time - age + late) / time
				fall = -fall
			if t > 0.0:
				if bool(option(item, "加減速")):
					t *= t
				pose.opacity = cos(t * PI / 2.0)
				_shift(pose, Vector2(0.0, fall * t))
		"弾んで登場":
			var time: float = number(item, "effect_63_01")
			var count: float = number(item, "effect_63_03")
			var unit := floorf(time * rate / count) * count / rate
			if unit != 0.0:
				var t := (time - age + length) / unit if unit < 0.0 else (time - age) / unit
				var side := -1.0 if unit < 0.0 else 1.0
				if t >= 0.0:
					var y := (fposmod(t * count, 1.0) - 0.5) * 2.0
					_shift(pose, Vector2(SCREEN.length() * t * side, -(1.0 - y * y) * number(item, "effect_63_02")))
		"広がって登場":
			var t := entrance(number(item, "effect_64_01"), age, length)
			if t > 0.0:
				pose.aspect = (-t * t if bool(option(item, "縦方向")) else t * t) * 100.0
		"起き上がって登場":
			var t := entrance(number(item, "effect_65_01"), age, length)
			if t >= 0.0:
				_add(pose, "rotation_x", -90.0 * rise(t, number(item, "effect_65_02")))
		"何処からともなく登場":
			return _from_nowhere(item, pose, age, length, frame, seed)
		"リール回転":
			return reel(item, age, length, rate)
	return []


# 元の場所（舞台の点）。背景と会話の窓は X・Y が左上なので絵の真ん中にする。画像合成の X・Y は画面の中央が 0。
# cutscene_sample.gd の種類の名前（循環して読み込めないので文字で比べる）。
static func follow_center(kind: String, pose: Dictionary, origin: Vector2) -> Vector2:
	match kind:
		"background":
			return origin + SCREEN * float(pose.get("scale", 1.0)) * 0.5
		"message_window":
			return origin + Vector2(float(pose.get("width", 0.0)), float(pose.get("height", 0.0))) * 0.5
		"image_composite":
			return origin + SCREEN * 0.5
	return origin


# マウスに合わせて動く：マウスの写しから目標のずらしを決め、今の位置に足す。写しが無ければ何もしない。
static func _follow(item: Dictionary, pose: Dictionary, context: Dictionary) -> void:
	var key := String(context.get("follow_key", ""))
	var snapshot := ScriptInput.current()
	if not snapshot.get("seen", false):
		ScriptInput.forget(key)
		return
	var held := String(option(item, "追う時"))
	var button := "left" if held == "左ボタンを押している間" else ("right" if held == "右ボタンを押している間" else "")
	var target := Vector2.ZERO
	if button.is_empty() or snapshot["buttons"][button]["down"]:
		var mouse := Vector2(float(snapshot["x"]), float(snapshot["y"]))
		if String(option(item, "動き方")) != "元の場所からずれる":
			mouse += SCREEN * 0.5 - Vector2(context.get("follow_center", SCREEN * 0.5))
		target = mouse * number(item, "own_follow_01") / 100.0
		var limit := Vector2(number(item, "own_follow_03"), number(item, "own_follow_04"))
		if limit.x > 0.0:
			target.x = clampf(target.x, -limit.x, limit.x)
		if limit.y > 0.0:
			target.y = clampf(target.y, -limit.y, limit.y)
		if not bool(option(item, "横に動く")):
			target.x = 0.0
		if not bool(option(item, "縦に動く")):
			target.y = 0.0
	_shift(pose, ScriptInput.follow(key, target, number(item, "own_follow_02")))


# 何処からともなく登場：出始めの間、毎コマ物の近くのばらばらな位置に、ばらばらな透明度・縦横比・明るさで、
# 縦か横にぼかして描く。位置とぼかしの範囲は物の大きさの割合なので、描画面のフィルタの並びで画素に直す。
static func _from_nowhere(item: Dictionary, pose: Dictionary, age: float, length: float, frame: int, seed: int) -> Array:
	var t := entrance(number(item, "effect_66_01"), age, length)
	if t <= 0.0:
		return []
	var place := number(item, "effect_66_03")
	var blur := number(item, "effect_66_02")
	var move := Vector2(rand(-1000, 1000, 100, frame, seed), rand(-1000, 1000, 200, frame, seed)) / 1000.0 * place / 2.0
	pose.opacity = rand(0, 100, 300, frame, seed) / 100.0
	var squeeze := 0.5 + rand(0, 40, 500, frame, seed) / 100.0
	var spread := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(spread, "ぼかし")
	spread.properties.filter_11_01 = 0.0
	if rand(0, 1, 400, frame, seed) == 0:
		# 縦に縮めて、横にぼかす。
		pose.aspect = -squeeze * 100.0
		spread.properties.filter_11_02 = 90.0
		spread.of_size = {"filter_11_01": Vector2(blur, 0.0)}
		move.y /= 1.0 - squeeze
	else:
		pose.aspect = squeeze * 100.0
		spread.properties.filter_11_02 = -90.0
		spread.of_size = {"filter_11_01": Vector2(0.0, blur)}
		move.x /= 1.0 - squeeze
	var shift := _filter("クリッピング", {})
	shift.of_size = {"move": move}
	return [spread, _filter("色調補正", {"filter_00_01": float(rand(100, 200, 600, frame, seed))}), shift]


# リール回転（AviUtl2 に付いているスクリプトと同じ考え方）。物の長さの間に、だんだん速く回ってだんだん止まる。
# 絵を縦（横回転なら横）に送って繰り返し、回る向きにぼかす。送る量とぼかしの範囲は物の大きさの割合。
static func reel(item: Dictionary, age: float, length: float, rate := FPS) -> Array:
	if length <= 0.0:
		return []
	var sideways := bool(option(item, "横回転"))
	var t := -cos(PI * clampf(age / length, 0.0, 1.0))
	var b := 1.0 - absf(t)
	b = 2.0 * b * b * number(item, "filter_48_02") / 100.0 / maxf(length * rate, 1.0)
	t = (t + 1.0) * (t + 1.0) - 1.0 if t < 0.0 else 1.0 - (1.0 - t) * (1.0 - t)
	var turns := number(item, "filter_48_01")
	if turns == 0.0:
		turns = -length * 2.0 if sideways else length * 2.0
	var whole := floorf(absf(turns) + 0.5)
	t *= whole
	b *= whole
	var sign := -1.0 if turns < 0.0 else 1.0
	var x := fposmod(t, 1.0)
	var loop := _filter("画像ループ", {})
	loop.of_size = {"effect_50_03": Vector2(sign * x, 0.0)} if sideways else {"effect_50_04": Vector2(0.0, sign * x)}
	var spread := _filter("ぼかし", {"filter_11_01": 0.0, "filter_11_02": 100.0 if sideways else -100.0})
	spread.filter_options["サイズ固定"] = true
	spread.of_size = {"filter_11_01": Vector2(b, 0.0) if sideways else Vector2(0.0, b)}
	return [loop, spread]


# 切り替え効果の進み具合 t（1 で始まり 0 で終わる）。時間が正なら出始め、負なら終わり際。時間 0 は -1（かけない）。
static func entrance(time: float, age: float, length: float) -> float:
	if time == 0.0:
		return -1.0
	if time < 0.0:
		return (time - age + length) / time
	return (time - age) / time


# 起き上がって登場の倒れ具合（0〜1、勢いで行き過ぎて揺れ戻る）。
static func rise(t: float, force: float) -> float:
	var count := force * 2.0 + 1.0
	if count <= 1.0:
		return t * t
	if t > 1.0 - 1.0 / count:
		return 1.0 - (1.0 - t) * count
	var s := t * count / (count - 1.0)
	return sin((s - 1.0) * (count - 1.0) * PI) * s * 0.4 / (1.0 + (1.0 - s) * 3.0)


# 振動（AviUtl2 本体の作り）。周期のコマ数ごとに向きが入れ替わる波（cos）で、X・Y・Z に振幅を掛ける。
# ランダムに強さを変えるなら、半周期ごとに軸ごとの 0〜1 の乱数を掛ける。
# 複雑に振動なら、周期を半分・重みを半分にした揺れを、周期が 1 コマ未満になるまで重ねる。
static func quake(amplitude: Vector3, period: float, frame: int, random_strength: bool, complex: bool, seed: int) -> Vector3:
	var span := maxi(int(period), 1)
	var total := Vector3.ZERO
	var weight := QUAKE_LAYER_WEIGHT if complex else 1.0
	var layer := 0
	while span >= 1:
		var turns := float(frame) / span
		var wave := cos(turns * PI)
		var strength := Vector3.ONE
		if random_strength:
			var block := floori(turns)
			strength = Vector3(_unit(seed, layer, block, 0), _unit(seed, layer, block, 1), _unit(seed, layer, block, 2))
		total += amplitude * strength * wave * weight
		if not complex:
			break
		span /= 2
		weight *= 0.5
		layer += 1
	return total


# 震える（AviUtl2 に付いているスクリプトと同じ考え方）。間隔 0 なら毎コマ乱数で、そうでなければ
# 間隔ごとの乱数の点をなめらかにつなぐ。戻り値は (X, Y, 回転)。
static func tremble(reach: float, angle: float, interval: float, age: float, frame: int, seed: int) -> Vector3:
	if interval == 0.0:
		return Vector3(rand(-roundi(reach), roundi(reach), 0, frame, seed), rand(-roundi(reach), roundi(reach), 1, frame, seed),
			rand(-roundi(angle), roundi(angle), 2, frame, seed))
	var t := age * 100.0 / interval
	var p := floori(t)
	t -= p
	var pick := func(axis: int, scale: float) -> float:
		var v := []
		for i in 4:
			v.append(rand(-1000, 1000, axis, p + i, seed) / 1000.0 * scale)
		return _catmull(t, v[0], v[1], v[2], v[3])
	return Vector3(pick.call(0, reach), pick.call(1, reach), pick.call(2, angle))


# 4 点の真ん中 2 点の間を t（0〜1）でなめらかにつなぐ。
static func _catmull(t: float, a: float, b: float, c: float, d: float) -> float:
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (-a + 3.0 * b - 3.0 * c + d) * t * t * t)


static func _from_outside(item: Dictionary, pose: Dictionary, age: float, length: float, seed: int) -> Array:
	var time := number(item, "effect_59_01")
	var t := entrance(time, age, length)
	if t <= 0.0:
		return []
	var angle := number(item, "effect_59_02")
	if bool(option(item, "ランダム方向")):
		angle = fposmod(angle + rand(0, 360, 0, 0, seed), 360.0)
	var diagonal := SCREEN.length()
	var blur := minf(diagonal / (absf(time) * 75.0), 100.0)
	var count := int(number(item, "effect_59_03"))
	if count >= 2:
		# 数が2以上なら、物を数だけ写し、それぞれ別の向き（等しい間隔、ランダム方向なら乱数）から同時に飛んでくる。
		# 写しの位置は物の画素で持つので、物の拡大率で割る。
		var zoom := maxf(float(pose.get("scale", 1.0)), 1e-3)
		var offsets := []
		for i in count:
			offsets.append(_toward(angle) * t * diagonal / zoom)
			if bool(option(item, "ランダム方向")):
				angle = fposmod(angle + rand(0, 360, 0, i + 1, seed), 360.0)
			else:
				angle = fposmod(angle + 360.0 / count, 360.0)
		var copies := _filter(ENTRY_COPIES, {})
		copies.copy_offsets = offsets
		var result := [copies]
		if blur >= 1.0:
			result.push_front(_filter("ぼかし", {"filter_11_01": blur * 0.25}))
		return result
	_shift(pose, _toward(angle) * t * diagonal)
	if blur < 1.0:
		return []
	return [_filter("方向ブラー", {"filter_14_01": blur, "filter_14_02": angle})]


static func _from_random(item: Dictionary, pose: Dictionary, age: float, length: float, seed: int) -> Array:
	var t := entrance(number(item, "effect_60_01"), age, length)
	if t <= 0.0:
		return []
	if bool(option(item, "加減速")):
		t *= t
	var spin := number(item, "effect_60_02")
	var r := t
	if rand(0, 1, 0, 0, seed) == 0:
		r = -r
	_add(pose, "rotation_x", rand(90, 360, 0, 0, seed) * r * spin)
	if rand(0, 1, 0, 1, seed) == 0:
		r = -r
	_add(pose, "rotation_y", rand(90, 360, 0, 1, seed) * r * spin)
	if rand(0, 1, 0, 2, seed) == 0:
		r = -r
	_add(pose, "rotation", rand(90, 360, 0, 2, seed) * r * spin * 2.0)
	# AviUtl2 のスクリプトは 0〜360 の乱数をそのまま（ラジアンとして）sin・cos に渡している。
	var heading := float(rand(0, 360, 0, 0, seed))
	var reach := SCREEN.length() * t
	_shift(pose, Vector2(sin(heading), -cos(heading)) * reach)
	_zoom(pose, 1.0 + t)
	var facing := absf(cos(deg_to_rad(float(pose.get("rotation_x", 0.0)) - 45.0)) * cos(deg_to_rad(float(pose.get("rotation_y", 0.0)) + 45.0)))
	var light := number(item, "effect_60_03")
	var level := 100.0
	if facing > 0.5:
		level = 100.0 + (facing - 0.5) * 2.0 * light
		if facing * facing > 0.9:
			level += (facing * facing - 0.9) * 20.0 * light
	else:
		level = 100.0 - (0.5 - facing) * 2.0 * light
	return [_filter("色調補正", {"filter_00_01": level})]


# 効果の中で掛ける別のフィルタ（効果の帯と同じ形）。
static func _filter(title: String, properties: Dictionary) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	return item


static func _toward(degrees: float) -> Vector2:
	var r := deg_to_rad(degrees)
	return Vector2(sin(r), -cos(r))


static func _shift(pose: Dictionary, offset: Vector2, depth := 0.0) -> void:
	pose.x = float(pose.get("x", 0.0)) + offset.x
	pose.y = float(pose.get("y", 0.0)) + offset.y
	if depth != 0.0:
		_add(pose, "z", depth)


static func _add(pose: Dictionary, key: String, value: float) -> void:
	if value != 0.0:
		pose[key] = float(pose.get(key, 0.0)) + value


# 拡大率を掛ける。axes は横・縦の倍率で、縦横比に直して重ねる。
static func _zoom(pose: Dictionary, factor: float, axes := Vector2.ONE) -> void:
	var aspect := clampf(float(pose.get("aspect", 0.0)), -100.0, 100.0) / 100.0
	var stretch := Vector2(1.0 - maxf(aspect, 0.0), 1.0 + minf(aspect, 0.0)) * axes
	var widest := maxf(stretch.x, stretch.y)
	pose.scale = float(pose.get("scale", 1.0)) * factor * widest
	if axes != Vector2.ONE:
		if widest <= 0.0:
			pose.aspect = 0.0
		elif stretch.x < stretch.y:
			pose.aspect = (1.0 - stretch.x / widest) * 100.0
		else:
			pose.aspect = -(1.0 - stretch.y / widest) * 100.0


# AviUtl2 の rand(最小, 最大, シード, コマ) と同じ使い方の、決まった乱数（整数）。
static func rand(low: int, high: int, salt: int, frame: int, seed: int) -> int:
	if high < low:
		return low
	var h := hash([seed, salt, frame])
	return low + posmod(h, high - low + 1)


static func _unit(seed: int, layer: int, block: int, axis: int) -> float:
	return float(posmod(hash([seed, layer, block, axis, 0x5eed]), 1000001)) / 1000000.0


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
