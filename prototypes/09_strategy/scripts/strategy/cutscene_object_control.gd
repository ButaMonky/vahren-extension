# AviUtl2 の「メディアオブジェクトを追加 > オブジェクト制御」のうち、
# グループ制御(音声)、時間制御(オブジェクト)、画像合成(オブジェクト) の決まり（#1563 O2）。
# 項目の定義、時刻の決め方と、まとめる範囲の計算を持つ。描くのは cutscene_sample.gd → cutscene_canvas.gd。
# このファイルは cutscene_sample.gd を読み込まない（読み込みが輪にならないように）。
extends RefCounted

const Layers := preload("cutscene_layers.gd")
const Motion := preload("cutscene_motion.gd")

const TIME_CONTROL := "time_control_object"
const IMAGE_COMPOSITE := "image_composite"
# 「位置」「コマ落ち」を数えるフレームの速さ（演出の時間目盛と同じ 60 フレーム/秒）。
const FPS := 60.0
# 項目（名前、最小、最大、きざみ、単位）。名前は本体の文字列にある名前。
# 音声グループは出力を持たない制御帯。実機の設定欄と同じ百分率で扱う。
const AUDIO_GROUP := "audio_group_control"
const AUDIO_GROUP_FIELDS := {
	"volume": ["音量", 0.0, 1000.0, 0.01, ""],
	"pan": ["左右", -100.0, 100.0, 0.01, ""],
	# 実機で負数と999999の保存を確認。整数の上下限は暫定。
	"layers": ["対象レイヤー数", -2147483648.0, 2147483647.0, 1.0, ""],
}
const AUDIO_GROUP_DEFAULTS := {"volume": 100.0, "pan": 0.0, "layers": 0.0}
# 並び・単位・範囲・既定は推定（未確認）。実機で確かめたらここだけ直す。
const TIME_FIELDS := {
	"position": ["位置", 0.0, 360000.0, 0.001, " フレーム"],
	"repeat": ["繰り返し", 0.0, 1.0, 1.0, ""],
	"frame_drop": ["コマ落ち", 0.0, 600.0, 1.0, " フレーム"],
	"layers": ["対象レイヤー数", 0.0, 1000.0, 1.0, ""],
}
const TIME_DEFAULTS := {"position": 0.0, "repeat": 0.0, "frame_drop": 0.0, "layers": 0.0}
# 一つの物の中で変わらない項目（キーを打てない）。
# コマ落ちもキーを打てない扱いにした（AviUtl2 で動かせる項目かは未確認）。この並びが欄の並びになる。
const TIME_NO_KEY := ["repeat", "frame_drop", "layers"]
const COMPOSITE_FIELDS := {
	"layers": ["対象レイヤー数", 0.0, 1000.0, 1.0, ""],
}
# 画像合成は標準描画の項目も持つ（cutscene_sample.gd の STANDARD_DRAW_KINDS）。
# X・Y は AviUtl2 と同じく画面の中央が 0。
const COMPOSITE_DEFAULTS := {"x": 0.0, "y": 0.0, "layers": 0.0}
const COMPOSITE_NO_KEY := ["layers"]
# 整数だけを受け付ける項目。
const WHOLE := ["repeat", "frame_drop", "layers"]
# 時間制御を掛けない種類。音と選択画面は時刻が戻ると鳴り直し・選び直しになるので、親の時刻のまま。
# 台詞（クリック待ち・話者・声のあるテキスト）も親の進行時計で進めるため掛けない（cutscene_sample.gd で判定）。
const TIME_EXEMPT_KINDS := ["audio", "choice", TIME_CONTROL]
# 画像合成の対象を決める見出しの切り替え。本体の文字列には「画像合成の対象」が見つからず、
# 「グループ制御の対象」を兼ねている可能性がある（未確認）。その場合はここを "link" に変える。
const COMPOSITE_TARGET_FLAG := "composite"
const COMPOSITE_TARGET_DEFAULT := true
# 画像合成の中へ一緒に持ち込む制御の物（範囲の中にあれば、まとめる前の物に効く）。
# カメラ制御も、範囲の中にあれば、まとめる前の物に効く（範囲の外の物には効かない）。
const INNER_CONTROL_KINDS := ["group_control", "camera_control", TIME_CONTROL]
# 演出全体に効くカメラ。まとめた絵の中でも同じカメラで描き、見た目を変えない。
const CAMERA_KINDS := ["camera", "camera_shake"]


# 種類ごとの項目の表。無い種類は空。
static func fields(kind: Variant) -> Dictionary:
	if kind == AUDIO_GROUP:
		return AUDIO_GROUP_FIELDS
	if kind == TIME_CONTROL:
		return TIME_FIELDS
	if kind == IMAGE_COMPOSITE:
		return COMPOSITE_FIELDS
	return {}


# 項目の名前・範囲。編集画面の欄の名前と横棒の範囲に使う。無いときは空の配列。
static func field(kind: Variant, prop: String) -> Array:
	return fields(kind).get(prop, [])


# 保存された値が範囲に入るか。項目でなければ null（ほかの検査に任せる）。
static func value_ok(kind: Variant, prop: String, value: Variant) -> Variant:
	var spec := field(kind, prop)
	if spec.is_empty():
		return null
	if not (value is float or value is int) or not is_finite(float(value)):
		return false
	if prop in WHOLE and float(value) != roundf(float(value)):
		return false
	return float(value) >= float(spec[1]) and float(value) <= float(spec[2])


# 置いたときの「位置」：物の頭から終わりまで 0 → 長さ（フレーム）の直線移動＝普通の速さ。
static func seed_track(track: Dictionary) -> void:
	if track.get("kind") != TIME_CONTROL:
		return
	var length := float(track.end) - float(track.start)
	var keys: Dictionary = track.get("keys", {})
	keys.position = [[0.0, 0.0, "linear"], [length, snappedf(length * FPS, 0.0001)]]
	track.keys = keys


static func _origin(track: Dictionary) -> float:
	return float(track.get("key_start", track.get("start", 0.0)))


static func _defaults(kind: Variant) -> Dictionary:
	return TIME_DEFAULTS if kind == TIME_CONTROL else COMPOSITE_DEFAULTS


# 項目の値を、演出全体の時刻 t で読む（キーがあれば曲線、無ければ設定の値）。
static func value_at(track: Dictionary, prop: String, t: float) -> float:
	var keys: Array = track.get("keys", {}).get(prop, [])
	if keys.is_empty():
		return float(track.get("properties", {}).get(prop, _defaults(track.get("kind")).get(prop, 0.0)))
	return float(Motion.sample(keys, t - _origin(track), track.get("split_group", track.id), track.keys, prop, track))


static func layer_count(track: Dictionary) -> int:
	return maxi(0, int(track.get("properties", {}).get("layers", 0.0)))


# 演出の中の時間制御を、段の番号順（上から）に並べる。
static func time_controls(shot: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for track: Dictionary in shot.get("tracks", []):
		if track.get("kind") == TIME_CONTROL:
			result.append({"layer": Layers.of(shot, track), "range": layer_count(track), "track": track})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.layer < b.layer)
	return result


# 時間制御の物 1 つが、時刻 t を何秒として下の段に見せるか。物の区間の外では null（効かない）。
# - 位置：物の頭からの「何フレーム目」を見せるか。0→長さの直線移動で普通の速さ、一定なら止まる。
# - コマ落ち：N（2以上）なら、物の頭から N フレームごとにしか進まない（その間は止まる）。
# - 繰り返し：1 なら、位置の始め（物の頭の値）から終わり（物の終わりの値）の範囲を、普通の速さでくり返す。
# どれも AviUtl2 での細かい扱いは未確認（報告書に記録）。
static func shown_time(track: Dictionary, t: float, duration: float) -> Variant:
	var start := float(track.start)
	var end := float(track.end)
	if t < start or t > end or (t == end and end < duration):
		return null
	var elapsed := t - start
	var drop := roundi(value_at(track, "frame_drop", t))
	if drop >= 2:
		elapsed = floorf(elapsed * FPS / drop + 0.000001) * drop / FPS
	var frames := 0.0
	if int(track.get("properties", {}).get("repeat", 0.0)) == 1:
		var first := value_at(track, "position", start)
		var last := value_at(track, "position", end)
		var span := last - first
		frames = first if is_zero_approx(span) else first + signf(span) * fposmod(elapsed * FPS, absf(span))
	else:
		frames = value_at(track, "position", start + elapsed)
	return start + frames / FPS


# 段 layer の物が使う時刻。上の段の時間制御から順に掛ける（時間制御の中の時間制御は入れ子になる）。
static func map_time(controls: Array[Dictionary], layer: int, at: float, duration: float) -> float:
	var t := at
	for control: Dictionary in controls:
		var first: int = control.layer
		if first >= layer:
			break
		if int(control.range) > 0 and layer > first + int(control.range):
			continue
		var shown: Variant = shown_time(control.track, t, duration)
		if shown != null:
			t = clampf(float(shown), 0.0, duration)
	return t


# 画像合成の対象か（見出しの切り替え）。
static func composite_target(track: Dictionary) -> bool:
	var saved: Variant = track.get("heading")
	if saved is Dictionary and saved.get(COMPOSITE_TARGET_FLAG) is bool:
		return saved[COMPOSITE_TARGET_FLAG]
	return COMPOSITE_TARGET_DEFAULT


# 画像合成の範囲。active は今の時刻で効いている画像合成の物（段の番号つき）。
# 下に別の画像合成があればその直前まで。範囲の最後の段（＝最下位、まとめた絵を描く段）も返す。
static func composite_span(shot: Dictionary, layer: int, track: Dictionary, active_layers: Array[int]) -> Vector2i:
	var count := layer_count(track)
	var last := layer + count if count > 0 else Layers.LAYER_HARD_MAX
	for other: int in active_layers:
		if other > layer and other <= last:
			last = other - 1
	var deepest := layer
	for member: Dictionary in shot.get("tracks", []):
		var at := Layers.of(shot, member)
		if at > layer and at <= last:
			deepest = maxi(deepest, at)
	return Vector2i(layer + 1, mini(last, maxi(deepest, layer + 1)))


# まとめた絵の中で描く演出。対象の物・範囲の中の制御の物・カメラだけを、元の段のまま入れる。
# target_kinds はまとめられる種類（グループ制御の対象になる種類と同じ）。
static func composite_shot(shot: Dictionary, span: Vector2i, target_kinds: Array) -> Dictionary:
	var tracks: Array = []
	var members := {}
	for member: Dictionary in shot.get("tracks", []):
		var kind: Variant = member.get("kind")
		if kind in CAMERA_KINDS:
			tracks.append(member)
			continue
		var at := Layers.of(shot, member)
		if at < span.x or at > span.y:
			continue
		if kind in INNER_CONTROL_KINDS:
			tracks.append(member)
		elif kind in target_kinds and kind != IMAGE_COMPOSITE and composite_target(member):
			tracks.append(member)
			members[member.id] = true
	var inner := {"duration": shot.duration, "layer_order": "free", "tracks": tracks}
	# 中の物にも、それぞれの段のレイヤー設定（座標のずれ）を掛ける。
	if shot.has("layer_settings"):
		inner.layer_settings = shot.layer_settings
	return {"shot": inner, "members": members}
