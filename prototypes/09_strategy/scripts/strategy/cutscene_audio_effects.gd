# 音に掛ける音声フィルタ効果（AviUtl2 の 音量フェード・音量調整・モノラル化）。
# 音の帯に付いた効果、段に置いた音声フィルタ効果、音声フィルタオブジェクトを、上から順に音の値へ重ねる。
# 音量は pose.volume（倍）、左右は pose.pan（-100〜100）、モノラル化は pose.mono（比率 -1〜1）に入れる。
# エコー・残響・音の高さは、C++ の CutsceneAudioEffectNative に渡す形で pose.audio_chain に順番どおり並べる。
# 鳴らすとき（cutscene_canvas.gd の _sync_audio）が音量と左右を使い、モノラル化は音の通り道（バス）で左右をまとめる。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Fields := preload("cutscene_filter_fields.gd")

const TITLES := ["音量フェード", "モノラル化", "音量調整", "エコー", "残響", "音の高さ"]
# 値をキーで変えられない効果（値を変えるたびに響きが切れるため）。
const FIXED_TITLES := ["エコー", "残響", "音の高さ"]
const CHAIN_LIMIT := 16
const NATIVE_CLASS := &"CutsceneAudioEffectNative"
const PAN_LIMIT := 100.0


# items は効果の並び。レイヤーのものは自分の帯の時刻（at・span）を持つ。
static func apply(track: Dictionary, pose: Dictionary, age: float, length: float, extra: Array = []) -> void:
	var own: Variant = track.get("attached_effects", [])
	var items: Array = own.duplicate() if own is Array else []
	items.append_array(extra)
	if items.is_empty():
		return
	var gain := 1.0
	var pan := float(pose.get("pan", 0.0))
	for item: Variant in items:
		if not _enabled(item):
			continue
		var at: Variant = item.get("at")
		var span: Variant = item.get("span")
		var t := float(at) if at is float or at is int else age
		var whole := float(span) if span is float or span is int else length
		match String(item.filter_name):
			"音量フェード":
				gain *= fade(number(item, "filter_45_01"), number(item, "filter_45_02"), t, whole)
			"音量調整":
				gain *= number(item, "filter_47_01") / 100.0
				pan = clampf(pan + number(item, "filter_47_02"), -PAN_LIMIT, PAN_LIMIT)
			"モノラル化":
				pose.mono = number(item, "filter_46_01") / 100.0
			"エコー":
				append_chain(pose, [{"type": "echo", "delay": number(item, "own_echo_01"),
					"feedback": number(item, "own_echo_02") / 100.0, "wet": number(item, "own_echo_03") / 100.0, "dry": 1.0}])
			"残響":
				append_chain(pose, [{"type": "reverb", "room": number(item, "own_reverb_01") / 100.0,
					"damping": number(item, "own_reverb_02") / 100.0, "width": 1.0,
					"wet": number(item, "own_reverb_03") / 100.0, "dry": 1.0}])
			"音の高さ":
				var semitones := roundf(number(item, "own_pitch_01"))
				if semitones != 0.0:
					append_chain(pose, [{"type": "pitch", "semitones": semitones}])
	pose.volume = float(pose.get("volume", 1.0)) * gain
	pose.pan = pan


# 効果の列を後ろに足す。元の配列は変えない（制御の列は複数の音で共用するため）。
static func append_chain(pose: Dictionary, more: Array) -> void:
	var chain: Array = (pose.get("audio_chain", []) as Array).duplicate()
	chain.append_array(more)
	if chain.size() > CHAIN_LIMIT:
		chain.resize(CHAIN_LIMIT)
	pose.audio_chain = chain


# 設定欄の下に出す注意書き。効かない場合の理由もここに出す。
static func note(title: String) -> Label:
	var label := Label.new()
	label.name = "StoryAudioEffectNote"
	var lines := PackedStringArray(["この値は途中で変えられません。",
		"帯の終わりで音は終わります。響きを残したいときは帯を長くしてください。",
		"台詞の声の欄には効きません（声は音声の帯に置くと使えます）。"])
	if title == "音の高さ":
		lines[1] = "帯の終わりで音は終わります。0 のときは何も変わりません。"
	if not ClassDB.class_exists(NATIVE_CLASS):
		lines.append("音の効果の部品が無いため、元の音で鳴ります。")
	label.text = "\n".join(lines)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 122.0
	return label


# 音量フェード：始めの fade_in 秒で 0 から、終わりの fade_out 秒で 0 へ（帯の長さが足りなければ重ねて掛ける）。
static func fade(fade_in: float, fade_out: float, age: float, length: float) -> float:
	var gain := 1.0
	if fade_in > 0.0:
		gain *= clampf(age / fade_in, 0.0, 1.0)
	if fade_out > 0.0:
		gain *= clampf((length - age) / fade_out, 0.0, 1.0)
	return gain


static func _enabled(item: Variant) -> bool:
	return item is Dictionary and str(item.get("kind")) == Filters.AUDIO_EFFECT and typeof(item.get("enabled")) == TYPE_BOOL \
		and item.enabled and str(item.get("filter_name")) in TITLES


static func number(item: Dictionary, key: String) -> float:
	var spec: Array = Fields.NUMBERS[key]
	var value: Variant = item.get("properties", {}).get(key)
	if (value is float or value is int) and is_finite(value):
		return clampf(float(value), float(spec[1]), float(spec[2]))
	return float(spec[4])
