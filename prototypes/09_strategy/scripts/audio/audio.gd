# 音の窓口（オートロード「Audio」）。音を鳴らす重い処理は C++ の AudioNative（miniaudio）がする。
# ここは「どの曲をいつ鳴らすか」を決めて、C++ に頼むだけ（1秒に数回の指示なので軽い）。
#
#   曲（BGM）
#     play_music(id, {"sync": "bar", "fade": 1.2, "curve": "equal_power", "from": "start"})
#        sync：now（すぐ）・beat（次の拍）・bar（次の小節）・bars:4（4小節の区切り）・loop_end（ループの終わり）
#        from：start（頭から）・same（いまと同じ位置。同じ長さの別アレンジへ）・区間の名前（"サビ" など）・秒
#     stop_music({"fade": 2.0, "sync": "now"})
#     loop_section("サビ", {"mode": "jump" か "wait", "sync": "bar"})  … その区間だけを繰り返す
#     release_loop()                                                  … 繰り返しをやめて、曲の続きへ
#     set_music_speed(1.25)                                           … 速さ（音の高さも変わる）
#     stinger(id, {"sync": "beat"})                                   … 曲の上に短い曲（ジングル）を拍に合わせて重ねる
#     cue("battle_field")                                             … 場面の名前から曲を選ぶ（data/audio の cues）
#   歌（ユニットの技など）
#     play_song(id, {"music": "mute"/"duck"/"pause"/"none", "fade": 0.8})  … 歌のあいだ BGM を消し、終わったら戻す
#     mute_music(秒, {"fade": 0.5})
#   効果音
#     se(id, {"preset": "mini", "volume": 1.0, "speed": 1.0})        … プリセットのエフェクトを通して鳴らせる
#   バス（音の通り道）
#     set_bus_effects("BGM", [{"type": "reverb", ...}])  /  set_bus_preset("SE:mini", "mini")
extends Node

# JSON を読むだけなので、起動を重くする data_loader.gd ではなく小さな部品を使う。
const JsonFile := preload("res://scripts/common/json_file.gd")

const CURVES := {"linear": 0, "equal_power": 1, "s": 2, "db": 3}
const MIN_BGM_LOOP_SECONDS := 0.001
const BGM_LOOP_CROSSFADE := 0.015

var native = null                   # AudioNative（C++）
var offline := false                # 画面なしの確認のとき：音の装置を使わず、render() で書き出す
var cfg := {}
var tracks := {}
var sounds := {}
var cues := {}
var presets := {}
var roots := {}
var buses := {}                     # 名前 → 番号
var music := {}                     # いまの曲（Deck）
var _song := {}                     # いま歌っている歌
var _last_se := {}                  # 効果音の id → 最後に鳴らした時刻（連打しすぎない）
var _se_voices: Array[Array] = []   # 鳴っている効果音 [声の番号, id, 優先か, 優先度]（同時に鳴る数を抑える、#1852・#1872）
var _se_same := {}                  # id → 鳴っている数（_se_voices から数えた値。受け付けを軽くする、#1872）
var _se_counted := 0                # 全体の上限に数える音（台詞の声を除く）の数
var _se_pruned_frame := -1          # 終わった音を最後に外したコマ。1コマに1回だけ C++ に聞き直す
var _se_pri := {}                   # 登録の名前 → 自動の優先度（#1872）
var _se_low := -1                   # 一番優先度の低い音の _se_voices での位置（-1 は数え直しが要る）
# 同時に鳴る効果音の数（#1852・#1856）。多すぎると混ぜる計算が間に合わず、音がブツブツ途切れる。
#   全体：audio.json の "se_max_voices"（既定 100。原作には全体の上限は無い。作者が試して決める）。
#   同じ音：効果音ごとの "max_voices"（既定 5）。原作は context の sound_count（書かなければ 5）だけ
#   同じ音のバッファを用意し、全部鳴っていれば鳴らさない（研究リポジトリ §25）。
#   優先の音（台詞の声）は数に入れず、いつでも鳴らす（作者の決め事：声は無制限）。
const SE_MAX_VOICES := 100
const SE_MAX_SAME := 5
# 効果音の優先度（#1872、作者の決定：案 C）。
#   自動：音の大きさ（RMS）× 音量 × 長さ（秒。0.05〜4 に収める）。大きくて長い音ほど大事にする。
#   上書き：sounds の "se_priority"（数）。自動の値は小さな数（ふつうは 0.001〜1 くらい）。
#   全体の上限に達したとき、来た音の優先度が鳴っている音の一番低いものより高ければ、その音を短く消して入れ替える。
const SE_PRI_LEN_MIN := 0.05
const SE_PRI_LEN_MAX := 4.0
const SE_CUT_FADE := 0.03            # 入れ替えで消す音を消す速さ（秒）。いきなり切るとプツッと鳴る
var _rng := RandomNumberGenerator.new()
var missing: Array[String] = []     # 見つからなかったファイル（サウンドテストで表示）


func _ready() -> void:
	native = ClassDB.instantiate("AudioNative")
	if native == null:
		push_warning("AudioNative（C++ の音の部品）が読み込めません。音は鳴りません")
		return
	offline = DisplayServer.get_name() == "headless"
	if not native.init(offline, 48000):
		push_warning("音の装置を開けませんでした。音は鳴りません")
		native = null
		return
	reload_data()
	for b in cfg.get("buses", []):
		_bus(String(b["name"]), String(b.get("parent", "master")))
	apply_volumes()


func reload_data() -> void:
	cfg = JsonFile.read("res://data/audio/audio.json")
	if cfg == null:
		cfg = {}
	tracks = cfg.get("tracks", {}).duplicate(true)
	sounds = cfg.get("sounds", {}).duplicate(true)
	cues = cfg.get("cues", {}).duplicate(true)
	presets = cfg.get("presets", {}).duplicate(true)
	roots = cfg.get("roots", {}).duplicate(true)
	# 手元専用の設定（data/audio/local/*.json）を重ねる
	var dir := DirAccess.open("res://data/audio/local")
	if dir != null:
		var files := dir.get_files()
		files.sort()
		for f in files:
			if not f.ends_with(".json"):
				continue
			var d = JsonFile.read("res://data/audio/local/" + f)
			if d == null:
				continue
			for k in ["tracks", "sounds", "cues", "presets", "roots"]:
				var dst: Dictionary = get(k)
				for key in d.get(k, {}):
					dst[key] = d[k][key]
				for key in d.get(k, {}):
					if d[k][key] is Dictionary:
						d[k][key]["_from"] = "res://data/audio/local/" + f


func _process(_delta: float) -> void:
	if native == null:
		return
	native.update()
	# 歌が終わったら BGM を戻す
	if not _song.is_empty() and not native.voice_playing(int(_song["voice"])):
		_end_song()


# ---------- ファイルとバス ----------
func resolve(path: String) -> String:
	var p := path.replace("{project}", ProjectSettings.globalize_path("res://").trim_suffix("/"))
	for r in roots:
		p = p.replace("{%s}" % r, String(roots[r]).replace("{project}", ProjectSettings.globalize_path("res://").trim_suffix("/")))
	return p.simplify_path() if not p.begins_with("res://") else p


# ファイルを読んで C++ に登録する（1回だけ）。戻り値：登録の名前（だめなら ""）
func _load(path: String) -> String:
	var full := resolve(path)
	if native.has_data(full):
		return full
	var bytes := FileAccess.get_file_as_bytes(full)
	if bytes.is_empty():
		if not missing.has(full):
			missing.append(full)
			push_warning("音のファイルが見つかりません: " + full)
		return ""
	return full if native.load_bytes(full, bytes) else ""


func _bus(name: String, parent := "") -> int:
	if buses.has(name):
		return buses[name]
	if parent == "":
		# 「SE:mini」のような名前は、SE の子のバスにして、プリセットのエフェクトをかける
		parent = name.get_slice(":", 0) if name.contains(":") else "master"
	if parent != "master" and not buses.has(parent):
		_bus(parent)
	var b: int = native.bus(name, parent)
	buses[name] = b
	if name.contains(":"):
		set_bus_preset(name, name.get_slice(":", 1))
	return b


func set_bus_effects(name: String, fx: Array) -> void:
	if native != null:
		native.bus_effects(_bus(name), fx)


func set_bus_preset(name: String, preset: String) -> void:
	set_bus_effects(name, presets.get(preset, []))


func set_bus_volume(name: String, vol: float, seconds := 0.1) -> void:
	if native != null:
		native.bus_volume(_bus(name), vol, seconds, CURVES["db"])


# 設定の音量（0〜100）をバスに入れる。耳の感じ方に合わせて2乗にする
func apply_volumes() -> void:
	if native == null:
		return
	var br = get_node_or_null("/root/Bridge")
	for b in cfg.get("buses", []):
		if b.has("setting") and br != null:
			var v := float(br.setting(String(b["setting"]), 80)) / 100.0
			set_bus_volume(String(b["name"]), v * v, 0.15)


func _curve(c) -> int:
	if c is int:
		return c
	return int(CURVES.get(String(c), 1))


# ---------- 曲の時刻（小節・拍） ----------
# 曲の位置は「始めた時刻と位置」から計算する（サンプル単位で正確）。速さやループを変えたら基準を置き直す
func _beat_len(tr: Dictionary) -> float:
	return 60.0 / float(tr.get("bpm", 120.0))


func _bar_len(tr: Dictionary) -> float:
	return _beat_len(tr) * float(tr.get("beats_per_bar", 4))


func bar_to_sec(tr: Dictionary, bar: float) -> float:
	return float(tr.get("offset", 0.0)) + bar * _bar_len(tr)


func _section(tr: Dictionary, name: String) -> Array:
	var s = tr.get("sections", {}).get(name, null)
	if s == null:
		return []
	return [bar_to_sec(tr, float(s[0])), bar_to_sec(tr, float(s[1]))]


# Bを過ぎてから始めた場合は、C++と同じく曲末で最初の周回に入る。
func _loop_end_from(deck: Dictionary, position: float) -> float:
	var end := float(deck["le"])
	return maxf(end, float(deck["len"])) if position > end else end


func _deck_pos(d: Dictionary, t: int) -> float:
	var sr: int = native.sample_rate()
	var start := float(d["pos"])
	var p := start + maxf(0.0, float(t - int(d["t"]))) / sr * float(d["speed"])
	if bool(d["loop"]) and t >= int(d["t"]):
		var boundary := _loop_end_from(d, start)
		var span := float(d["le"]) - float(d["lb"])
		if p >= boundary and span > 0.0:
			p = float(d["lb"]) + fmod(p - boundary, span)
	return p


func _rebase(d: Dictionary) -> void:
	var now: int = native.time()
	d["pos"] = _deck_pos(d, now)
	d["t"] = now


func music_position() -> Dictionary:
	if music.is_empty() or native == null:
		return {}
	var tr: Dictionary = music["track"]
	var p := _deck_pos(music, native.time())
	var beats := (p - float(tr.get("offset", 0.0))) / _beat_len(tr)
	var bpb := int(tr.get("beats_per_bar", 4))
	return {"sec": p, "bar": int(floor(beats / bpb)), "beat": posmod(int(floor(beats)), bpb), "beat_f": beats,
		"length": float(music["len"]), "loop": [music["lb"], music["le"]] if music["loop"] else [], "id": music["id"]}


# 次の区切りの時刻（エンジンの時刻、サンプル数）
func next_sync(sync: String, d: Dictionary = music) -> int:
	var now: int = native.time()
	if d.is_empty() or sync == "now":
		return now
	var sr: int = native.sample_rate()
	var tr: Dictionary = d["track"]
	var p := _deck_pos(d, now)
	var off := float(tr.get("offset", 0.0))
	var unit := _bar_len(tr)
	if sync == "beat":
		unit = _beat_len(tr)
	elif sync.begins_with("bars:"):
		unit = _bar_len(tr) * maxf(1.0, float(sync.substr(5)))
	var boundary: float
	if sync == "loop_end":
		boundary = _loop_end_from(d, p)
	elif sync == "end":
		boundary = float(d["len"])
	else:
		boundary = off + ceil((p - off) / unit + 0.0001) * unit
		if boundary - p < 0.03 / maxf(0.01, float(d["speed"])):
			boundary += unit      # 近すぎると間に合わないので、次の区切りへ
		if bool(d["loop"]) and boundary > _loop_end_from(d, p) + 0.0001:
			boundary = _loop_end_from(d, p)   # ループの終わりも区切りとして扱う
	return now + int((boundary - p) / maxf(0.01, float(d["speed"])) * sr)


# ---------- 曲 ----------

# A/B区間は15 msでつなぐ。曲の設定で変更でき、0なら通常のループ。
func _loop_crossfade(track: Dictionary) -> float:
	var seconds: Variant = track.get("loop_crossfade", BGM_LOOP_CROSSFADE)
	if (seconds is float or seconds is int) and is_finite(float(seconds)):
		return maxf(0.0, float(seconds))
	return BGM_LOOP_CROSSFADE


# 秒単位のA/B点を再生と配布検査で同じ規則で判定する。
static func valid_loop_seconds(value: Variant) -> bool:
	if not value is Array or value.size() != 2:
		return false
	var first: Variant = value[0]
	var last: Variant = value[1]
	if not (first is int or first is float) or not (last is int or last is float):
		return false
	var begin := float(first)
	var end := float(last)
	# 最大のPCMサンプルレートでも、フレーム番号の整数範囲に入る秒数だけを渡す。
	var frame_limit := float(0x7fffffffffffffff) / float(0xffffffff)
	return begin >= 0.0 and end - begin > MIN_BGM_LOOP_SECONDS and end <= frame_limit


# 秒指定を優先し、従来の小節指定も受け付ける。曲長が分かった後は実際の周回範囲を返す。
func _music_loop_bounds(track: Dictionary, length := 0.0) -> PackedFloat64Array:
	var seconds: Variant = track.get("loop_seconds")
	if valid_loop_seconds(seconds):
		var begin := float(seconds[0])
		var end := float(seconds[1])
		if length > 0.0:
			end = minf(end, length)
			if end - begin <= MIN_BGM_LOOP_SECONDS:
				return PackedFloat64Array([-1.0, -1.0])
		return PackedFloat64Array([begin, end])
	if track.has("loop_bars"):
		return PackedFloat64Array([bar_to_sec(track, float(track.loop_bars[0])),
			bar_to_sec(track, float(track.loop_bars[1]))])
	return PackedFloat64Array([-1.0, -1.0])

func cue(name: String, opts := {}) -> void:
	if cues.has(name):
		play_music(String(cues[name]), opts)


func play_music(id: String, opts := {}) -> void:
	if native == null or not tracks.has(id):
		return
	var tr: Dictionary = tracks[id]
	if music.get("id") == id and music.get("track") == tr and not bool(opts.get("restart", false)):
		return
	var key := _load(String(tr["file"]))
	if key == "":
		return
	var defs: Dictionary = cfg.get("defaults", {})
	var sync := String(opts.get("sync", defs.get("sync", "bar")))
	var fade := float(opts.get("fade", defs.get("fade", 1.2)))
	var curve := _curve(opts.get("curve", defs.get("curve", "equal_power")))
	var at := next_sync(sync)
	# どこから始めるか
	var from = opts.get("from", "start")
	var start := 0.0
	if from is float or from is int:
		start = float(from)
	elif String(from) == "same" and not music.is_empty():
		start = _deck_pos(music, at)
	elif String(from) != "start":
		var sec := _section(tr, String(from))
		if not sec.is_empty():
			start = sec[0]
	var loop := bool(tr.get("loop", true))
	var bounds := _music_loop_bounds(tr)
	var old := music.duplicate()
	var fade_in := fade if not old.is_empty() else float(opts.get("fade_in", 0.0))
	var v: int = native.play(key, _bus("BGM"), {"start_at": at, "start_pos": start, "fade_in": fade_in, "curve": curve,
		"loop": loop, "loop_begin": bounds[0], "loop_end": bounds[1], "loop_crossfade": _loop_crossfade(tr),
		"volume": float(tr.get("volume", 1.0)), "speed": float(opts.get("speed", 1.0))})
	if v < 0:
		return
	var length: float = native.voice_length(v)
	var resolved := _music_loop_bounds(tr, length)
	if loop and resolved != bounds:
		native.voice_loop(v, true, resolved[0], resolved[1])
	var lb := resolved[0]
	var le := resolved[1]
	music = {"id": id, "track": tr, "voice": v, "t": at, "pos": start, "speed": float(opts.get("speed", 1.0)),
		"loop": loop, "lb": maxf(0.0, lb), "le": le if le > 0 else length, "len": length, "key": key}
	if not old.is_empty():
		native.voice_fade(int(old["voice"]), 0.0, fade, curve, at, true)


func stop_music(opts := {}) -> void:
	if native == null or music.is_empty():
		return
	var at := next_sync(String(opts.get("sync", "now")))
	native.voice_fade(int(music["voice"]), 0.0, float(opts.get("fade", 1.5)), _curve(opts.get("curve", "db")), at, true)
	music = {}


# 区間（"サビ" など）だけを繰り返す。
#   mode = "jump"：次の区切り（sync）で区間の頭へ飛んで、そこから繰り返す
#   mode = "wait"：飛ばずに、曲がその区間に来たら繰り返す（区間を過ぎていたら jump と同じ）
func loop_section(name: String, opts := {}) -> bool:
	if native == null or music.is_empty():
		return false
	var tr: Dictionary = music["track"]
	var sec := _section(tr, name)
	if sec.is_empty():
		return false
	var mode := String(opts.get("mode", "jump"))
	var now: int = native.time()
	var p := _deck_pos(music, now)
	if mode == "wait" and p < float(sec[1]) - 0.05:
		_rebase(music)
		native.voice_loop(int(music["voice"]), true, sec[0], sec[1])
		music["loop"] = true
		music["lb"] = sec[0]
		music["le"] = sec[1]
		return true
	# 新しい声を区間の頭から始め、ごく短く重ねてつなぐ（ブツッという音を出さない）
	var at := next_sync(String(opts.get("sync", "bar")))
	var xf := float(opts.get("fade", 0.03))
	var v: int = native.play(String(music["key"]), _bus("BGM"), {"start_at": at, "start_pos": sec[0], "fade_in": xf, "curve": CURVES["equal_power"],
		"loop": true, "loop_begin": sec[0], "loop_end": sec[1], "loop_crossfade": _loop_crossfade(tr),
		"volume": float(tr.get("volume", 1.0)), "speed": float(music["speed"])})
	if v < 0:
		return false
	native.voice_fade(int(music["voice"]), 0.0, xf, CURVES["equal_power"], at, true)
	music["voice"] = v
	music["t"] = at
	music["pos"] = sec[0]
	music["loop"] = true
	music["lb"] = sec[0]
	music["le"] = sec[1]
	return true


# 繰り返しをやめ、曲の本来のループ（ふつうは曲全体）に戻す。いまの位置からそのまま続く
func release_loop() -> void:
	if native == null or music.is_empty():
		return
	_rebase(music)
	var tr: Dictionary = music["track"]
	var bounds := _music_loop_bounds(tr, float(music["len"]))
	var lb := bounds[0]
	var le := bounds[1]
	var loop := bool(tr.get("loop", true))
	native.voice_loop(int(music["voice"]), loop, lb, le)
	music["loop"] = loop
	music["lb"] = maxf(0.0, lb)
	music["le"] = le if le > 0 else float(music["len"])


func set_music_speed(speed: float) -> void:
	if native == null or music.is_empty():
		return
	_rebase(music)
	music["speed"] = speed
	native.voice_speed(int(music["voice"]), speed)


func stinger(id: String, opts := {}) -> void:
	if native == null or not tracks.has(id):
		return
	var key := _load(String(tracks[id]["file"]))
	if key == "":
		return
	var at := next_sync(String(opts.get("sync", "beat")))
	native.play(key, _bus("STINGER"), {"start_at": at, "volume": float(tracks[id].get("volume", 1.0)), "loop": false})


# ---------- 歌 ----------
func play_song(id: String, opts := {}) -> void:
	if native == null or not tracks.has(id):
		return
	if not _song.is_empty():
		stop_song(0.2)
	var tr: Dictionary = tracks[id]
	var key := _load(String(tr["file"]))
	if key == "":
		return
	var defs: Dictionary = cfg.get("defaults", {})
	var fade := float(opts.get("fade", defs.get("song_fade", 0.8)))
	var mode := String(opts.get("music", "mute"))
	var s := {"mode": mode, "fade": fade}
	match mode:
		"mute", "duck":
			var level := 0.0 if mode == "mute" else float(opts.get("level", 0.25))
			s["duck"] = native.bus_duck(_bus("BGM"), level, fade, -1.0, fade, CURVES["db"])
		"pause":
			if not music.is_empty():
				s["resume"] = {"id": music["id"], "pos": _deck_pos(music, native.time()), "speed": float(music["speed"])}
				stop_music({"fade": fade})
	s["voice"] = native.play(key, _bus("VOICE"), {"fade_in": float(opts.get("fade_in", 0.0)), "volume": float(tr.get("volume", 1.0)), "loop": false})
	if opts.has("duration"):
		native.voice_stop(int(s["voice"]), native.time() + int(float(opts["duration"]) * native.sample_rate()), 0.5)
	_song = s


func stop_song(fade := 0.5) -> void:
	if _song.is_empty():
		return
	native.voice_stop(int(_song["voice"]), 0, fade)
	_end_song()


func _end_song() -> void:
	var s := _song
	_song = {}
	if s.has("duck"):
		native.bus_unduck(int(s["duck"]), float(s["fade"]))
	if s.has("resume"):
		play_music(String(s["resume"]["id"]), {"from": float(s["resume"]["pos"]), "sync": "now",
			"fade_in": float(s["fade"]), "restart": true, "speed": float(s["resume"]["speed"])})


func is_singing() -> bool:
	return not _song.is_empty()


# BGM をしばらく消す（ぶつ切りにせず、dB の形で下げて戻す）
func mute_music(seconds: float, opts := {}) -> void:
	if native == null:
		return
	var fade := float(opts.get("fade", 0.5))
	native.bus_duck(_bus("BGM"), float(opts.get("level", 0.0)), fade, seconds, float(opts.get("release", fade)), CURVES["db"])


# ---------- 効果音 ----------
# 原作式の技のカンマ区切りは、複合 ID ではなく効果音の候補。
func se_classic(value: String, opts := {}) -> int:
	var id := value.strip_edges()
	if id.is_empty() or id == "@":
		return -1
	# 登録済みの名前は、カンマを含む既存の別名でもそのまま使う。
	if sounds.has(id) or not id.contains(","):
		return se(id, opts)
	var choices := PackedStringArray()
	for item in id.split(",", false):
		var name := item.strip_edges()
		if name != "@" and sounds.has(name):
			choices.append(name)
	if choices.is_empty():
		return -1
	var selected := 0 if choices.size() == 1 else _rng.randi_range(0, choices.size() - 1)
	return se(choices[selected], opts)


func se(id: String, opts := {}) -> int:
	if native == null or not sounds.has(id):
		return -1
	var d: Dictionary = sounds[id]
	var now: int = native.time()
	if _last_se.has(id) and float(now - int(_last_se[id])) / native.sample_rate() < float(d.get("min_interval", 0.02)):
		return -1
	var priority := bool(opts.get("priority", false))
	var file := String(d["file"]) if d.has("file") else String(d["files"][_rng.randi() % (d["files"] as Array).size()])
	var key := _load(file)
	if key == "":
		return -1
	var pri := se_priority(id, key) * float(opts.get("volume", 1.0))
	if not se_room(id, priority, pri):
		return -1
	_last_se[id] = now
	var speed := float(opts.get("speed", 1.0))
	if d.has("speed_random"):
		speed *= _rng.randf_range(float(d["speed_random"][0]), float(d["speed_random"][1]))
	var bus := "SE"
	if opts.has("preset") and String(opts["preset"]) != "normal":
		bus = "SE:" + String(opts["preset"])
	elif opts.has("bus"):
		bus = String(opts["bus"])
	var voice: int = native.play(key, _bus(bus), {"volume": float(d.get("volume", 1.0)) * float(opts.get("volume", 1.0)), "speed": speed,
		"pan": float(opts.get("pan", 0.0)), "stream": false, "loop": bool(opts.get("loop", false))})
	if voice >= 0:
		_se_voices.append([voice, id, priority, pri])
		_se_same[id] = int(_se_same.get(id, 0)) + 1
		if not priority:
			_se_counted += 1
			if _se_low >= 0 and pri < float(_se_voices[_se_low][3]):
				_se_low = _se_voices.size() - 1
	return voice


# 効果音の優先度（#1872）。sounds の "se_priority" があればそれ。無ければ音の大きさ × 音量 × 長さ。
func se_priority(id: String, key := "") -> float:
	var d: Dictionary = sounds.get(id, {})
	if d.has("se_priority"):
		return float(d["se_priority"])
	if key == "":
		key = _load(String(d["file"]) if d.has("file") else String((d.get("files", [""]) as Array)[0]))
	if key == "":
		return 0.0
	if not _se_pri.has(key):
		var st: Dictionary = native.data_stats(key) if native.has_method(&"data_stats") else {}
		_se_pri[key] = float(st.get("rms", 0.1)) * clampf(float(st.get("length", 1.0)), SE_PRI_LEN_MIN, SE_PRI_LEN_MAX)
	return float(_se_pri[key]) * float(d.get("volume", 1.0))


# 終わった音を数えから外す。1コマに1回だけ（force なら今すぐ）。
func _se_prune(force := false) -> void:
	var frame := Engine.get_process_frames()
	if not force and frame == _se_pruned_frame:
		return
	_se_pruned_frame = frame
	var kept: Array[Array] = []
	_se_same.clear()
	_se_counted = 0
	for e: Array in _se_voices:
		if native.voice_playing(int(e[0])):
			kept.append(e)
			_se_same[e[1]] = int(_se_same.get(e[1], 0)) + 1
			if not bool(e[2]):
				_se_counted += 1
	_se_voices = kept
	_se_low = -1


# もう1つ効果音を鳴らしてよいか（#1852・#1872）。同じ id の数と全体の数を見る。
# 全体の上限に達していても、pri が鳴っている音（台詞の声を除く）の一番低いものより高ければ、その音を消して入れ替える。
func se_room(id: String, priority := false, pri := -1.0) -> bool:
	_se_prune()
	if priority:
		return true
	var d: Dictionary = sounds.get(id, {})
	if int(_se_same.get(id, 0)) >= int(d.get("max_voices", SE_MAX_SAME)):
		return false
	var limit := int(cfg.get("se_max_voices", SE_MAX_VOICES))
	if _se_counted < limit:
		return true
	if pri < 0.0:
		return false
	if _se_low < 0:
		var low_pri := INF
		for i in _se_voices.size():
			var e: Array = _se_voices[i]
			if not bool(e[2]) and float(e[3]) < low_pri:
				_se_low = i
				low_pri = float(e[3])
	var low := _se_low
	if low < 0 or pri <= float(_se_voices[low][3]):
		return false
	_se_low = -1
	var cut: Array = _se_voices[low]
	native.voice_stop(int(cut[0]), 0, SE_CUT_FADE)
	_se_voices.remove_at(low)
	_se_same[cut[1]] = int(_se_same.get(cut[1], 1)) - 1
	_se_counted -= 1
	return true


# 鳴っている効果音の数（確認用）。
func se_count() -> int:
	_se_prune(true)
	return _se_voices.size()


# ---------- 確認用 ----------
# 画面なしのとき、音を書き出す（PackedFloat32Array、左右交互）
func render(seconds: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = native.render(int(seconds * native.sample_rate()))
	native.update()
	_se_pruned_frame = -1   # 書き出しで時間が進んだので、次の受け付けで数え直す
	if not _song.is_empty() and not native.voice_playing(int(_song["voice"])):
		_end_song()
	return out


# 手元専用の曲の設定（bpm・offset・区間）を保存する
func save_track(id: String) -> bool:
	var tr: Dictionary = tracks.get(id, {})
	var src := String(tr.get("_from", ""))
	if src == "":
		return false
	var d = JsonFile.read(src)
	if d == null:
		return false
	var t2: Dictionary = tr.duplicate(true)
	t2.erase("_from")
	d["tracks"][id] = t2
	var f := FileAccess.open(src, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, " ", false))
	return true
