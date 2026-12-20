# サウンドテスト：曲の切り替え（小節に合わせる）・区間の繰り返し・歌・効果音とプリセット・エフェクトを試し、
# 曲の bpm・最初の拍・区間を合わせて保存する画面。
extends Control

var au
var font := SystemFont.new()
var track_list := ItemList.new()
var song_list := ItemList.new()
var se_list := ItemList.new()
var sync_opt := OptionButton.new()
var curve_opt := OptionButton.new()
var fade_spin := SpinBox.new()
var song_mode := OptionButton.new()
var preset_opt := OptionButton.new()
var pos_label := Label.new()
var info_label := Label.new()
var lamp := ColorRect.new()
var metro := CheckButton.new()
var sec_box := HBoxContainer.new()
var bpm_spin := SpinBox.new()
var off_spin := SpinBox.new()
var sec_name := LineEdit.new()
var fx := {"speed": 1.0, "pitch": 0.0, "reverb": 0.0, "lpf": 20000.0}
var _pitch_was_adjusted := false
var _reverb_was_adjusted := false
var _lpf_was_adjusted := false
var _metro_next := -1
var _last_beat := -1
var _shown_track := ""

const SYNCS := [["now", "すぐ"], ["beat", "次の拍"], ["bar", "次の小節"], ["bars:4", "4小節の区切り"], ["loop_end", "ループの終わり"]]
const CURVES := [["equal_power", "等パワー（クロスフェード向き）"], ["linear", "直線"], ["s", "S字"], ["db", "dB（小さくするとき向き）"]]
const SONG_MODES := [["mute", "BGM を消す"], ["duck", "BGM を小さく"], ["pause", "BGM を止めて後で続き"], ["none", "BGM はそのまま"]]


func _ready() -> void:
	au = get_node("/root/Audio")
	font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 18
	theme = th
	# 1920×1080 の決まった並び。広い画面では真ん中に置く
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = ScreenFit.BASE
	position = ScreenFit.center_offset(self)
	get_viewport().size_changed.connect(func(): position = ScreenFit.center_offset(self))
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.1, 0.13)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := HBoxContainer.new()
	root.position = Vector2(20, 16)
	root.size = Vector2(1880, 1050)
	root.add_theme_constant_override("separation", 24)
	add_child(root)
	root.add_child(_col_music())
	root.add_child(_col_sections())
	root.add_child(_col_sounds())
	_fill_lists()
	_apply_fx()


func _exit_tree() -> void:
	au.set_bus_effects("BGM", [])     # 画面を出たら BGM のエフェクトを外す


func _col(w: int, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(w, 0)
	v.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	v.add_child(l)
	return v


func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _row(parent: Control, label: String, ctl: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctl)
	parent.add_child(h)


func _slider(parent: Control, label: String, mn: float, mx: float, step: float, val: float, cb: Callable) -> void:
	var s := HSlider.new()
	s.tooltip_text = "ドラッグ中に Shift を押すと細かく動かせます。右の数字をクリックして直接入力もできます"
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	var v := SpinBox.new()
	v.min_value = mn
	v.max_value = mx
	v.step = step
	v.value = val
	v.custom_minimum_size = Vector2(130, 0)
	s.share(v)            # つまみと数字の欄を同じ値にする（数字を打ち込んでも変えられる）
	s.value_changed.connect(func(x): cb.call(x))
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s)
	h.add_child(v)
	parent.add_child(h)


# ---------- 左：曲 ----------
func _col_music() -> VBoxContainer:
	var v := _col(640, "曲（BGM）")
	track_list.custom_minimum_size = Vector2(0, 260)
	v.add_child(track_list)
	for e in SYNCS:
		sync_opt.add_item(e[1])
	sync_opt.select(2)
	_row(v, "切り替える時", sync_opt)
	for e in CURVES:
		curve_opt.add_item(e[1])
	_row(v, "フェードの形", curve_opt)
	fade_spin.min_value = 0.0
	fade_spin.max_value = 10.0
	fade_spin.step = 0.1
	fade_spin.value = 1.2
	_row(v, "フェード（秒）", fade_spin)
	var h := HBoxContainer.new()
	v.add_child(h)
	_btn(h, "再生・切り替え", _play)
	_btn(h, "同じ位置で切り替え", func(): _play("same"))
	_btn(h, "止める", func(): au.stop_music({"fade": fade_spin.value, "sync": SYNCS[sync_opt.selected][0], "curve": CURVES[curve_opt.selected][0]}))
	_btn(h, "ジングルを拍に重ねる", func(): au.stinger("fanfare", {"sync": "beat"}))
	pos_label.add_theme_font_size_override("font_size", 40)
	var ph := HBoxContainer.new()
	lamp.custom_minimum_size = Vector2(40, 40)
	lamp.color = Color(0.2, 0.2, 0.2)
	ph.add_child(lamp)
	ph.add_child(pos_label)
	v.add_child(ph)
	metro.text = "メトロノーム（拍に合わせてクリック。bpm と最初の拍が合っているか確かめる）"
	v.add_child(metro)
	_slider(v, "速さ（高さも変わる）", 0.25, 3.0, 0.001, 1.0, func(x):
		fx["speed"] = x
		au.set_music_speed(x))
	_slider(v, "高さだけ（半音）", -24, 24, 0.01, 0, func(x):
		fx["pitch"] = x
		_pitch_was_adjusted = true
		_apply_fx())
	_slider(v, "リバーブ", 0.0, 1.0, 0.001, 0.0, func(x):
		fx["reverb"] = x
		_reverb_was_adjusted = true
		_apply_fx())
	_slider(v, "こもらせる（Hz）", 100, 20000, 1, 20000, func(x):
		fx["lpf"] = x
		_lpf_was_adjusted = true
		_apply_fx())
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.add_theme_font_size_override("font_size", 15)
	info_label.modulate = Color(0.75, 0.75, 0.75)
	v.add_child(info_label)
	_btn(v, "戻る", func(): get_tree().change_scene_to_file("res://scenes/strategy.tscn"))
	return v


# ---------- 真ん中：区間（サビ）と、曲の合わせ ----------
func _col_sections() -> VBoxContainer:
	var v := _col(560, "区間の繰り返し")
	var l := Label.new()
	l.text = "飛ぶ：次の区切りで区間の頭へ飛んで繰り返す\n待つ：曲がその区間に来たら繰り返す"
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.8, 0.8, 0.8)
	v.add_child(l)
	sec_box = HBoxContainer.new()
	var sc := VBoxContainer.new()
	sc.name = "Sections"
	v.add_child(sc)
	_btn(v, "繰り返しをやめて続きへ", func(): au.release_loop())
	v.add_child(HSeparator.new())
	var t := Label.new()
	t.text = "曲の合わせ（いま流れている曲）"
	t.add_theme_font_size_override("font_size", 22)
	v.add_child(t)
	bpm_spin.min_value = 40
	bpm_spin.max_value = 300
	bpm_spin.step = 0.01
	bpm_spin.value_changed.connect(func(x): _set_track("bpm", x))
	_row(v, "BPM", bpm_spin)
	off_spin.min_value = 0
	off_spin.max_value = 20
	off_spin.step = 0.001
	off_spin.value_changed.connect(func(x): _set_track("offset", x))
	_row(v, "最初の拍（秒）", off_spin)
	sec_name.text = "サビ"
	_row(v, "区間の名前", sec_name)
	var h := HBoxContainer.new()
	v.add_child(h)
	_btn(h, "いまの小節を始まりに", func(): _mark(0))
	_btn(h, "いまの小節の次を終わりに", func(): _mark(1))
	_btn(v, "保存（手元専用の設定ファイルへ）", func():
		var id := String(au.music.get("id", ""))
		info_label.text = ("保存しました：" + id) if id != "" and au.save_track(id) else "保存できませんでした（手元専用の設定にある曲だけ保存できます）")
	return v


# ---------- 右：歌と効果音 ----------
func _col_sounds() -> VBoxContainer:
	var v := _col(600, "歌（ユニットの技など）")
	song_list.custom_minimum_size = Vector2(0, 150)
	v.add_child(song_list)
	for e in SONG_MODES:
		song_mode.add_item(e[1])
	_row(v, "歌のあいだの BGM", song_mode)
	var h := HBoxContainer.new()
	v.add_child(h)
	_btn(h, "歌う", func():
		var i := song_list.get_selected_items()
		if not i.is_empty():
			au.play_song(String(song_list.get_item_metadata(i[0])), {"music": SONG_MODES[song_mode.selected][0]}))
	_btn(h, "歌（10秒だけ）", func():
		var i := song_list.get_selected_items()
		if not i.is_empty():
			au.play_song(String(song_list.get_item_metadata(i[0])), {"music": SONG_MODES[song_mode.selected][0], "duration": 10.0}))
	_btn(h, "歌を止める", func(): au.stop_song(0.8))
	_btn(v, "BGM を3秒だけ消す（なめらかに下げて戻す）", func(): au.mute_music(3.0, {"fade": 0.5}))
	v.add_child(HSeparator.new())
	var t := Label.new()
	t.text = "効果音"
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	v.add_child(t)
	se_list.custom_minimum_size = Vector2(0, 260)
	v.add_child(se_list)
	var keys: Array = au.presets.keys()
	keys.sort()
	keys.erase("normal")
	keys.insert(0, "normal")
	for k in keys:
		preset_opt.add_item(k)
	_row(v, "プリセット", preset_opt)
	_btn(v, "鳴らす（ダブルクリックでも）", _play_se)
	se_list.item_activated.connect(func(_i): _play_se())
	var l := Label.new()
	l.text = "プリセット：mini（ミニ化）・giant（巨大化）・cave（洞窟）・echo（やまびこ）・underwater（水中）・radio（無線）・far（遠く）。data/audio/audio.json で足せる"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.75, 0.75, 0.75)
	v.add_child(l)
	return v


func _fill_lists() -> void:
	var ids: Array = au.tracks.keys()
	ids.sort()
	for id in ids:
		var tr: Dictionary = au.tracks[id]
		var name := "%s　（%s・%s BPM）" % [tr.get("name", id), id, tr.get("bpm", "?")]
		if bool(tr.get("loop", true)):
			track_list.set_item_metadata(track_list.add_item(name), id)
		song_list.set_item_metadata(song_list.add_item(name), id)
	var sids: Array = au.sounds.keys()
	sids.sort()
	for id in sids:
		se_list.set_item_metadata(se_list.add_item(id), id)
	if au.tracks.is_empty():
		info_label.text = "曲がありません。data/audio/local/*.json に曲を書いてください"


func _play(from := "start") -> void:
	var i := track_list.get_selected_items()
	if i.is_empty():
		return
	au.play_music(String(track_list.get_item_metadata(i[0])), {"sync": SYNCS[sync_opt.selected][0], "fade": fade_spin.value,
		"curve": CURVES[curve_opt.selected][0], "from": from, "restart": true, "speed": fx["speed"]})


func _play_se() -> void:
	var i := se_list.get_selected_items()
	if not i.is_empty():
		au.se(String(se_list.get_item_metadata(i[0])), {"preset": preset_opt.get_item_text(preset_opt.selected)})


# 初期状態では未操作のFXをつながない。一度操作したFXは既存の順番で保持する。
# 操作して値を戻す場合はノードを外さず、処理列の作り直しを避ける。
func _apply_fx() -> void:
	var chain: Array = []
	var semitones := float(fx["pitch"])
	if _pitch_was_adjusted or semitones != 0.0:
		chain.append({"type": "pitch", "semitones": semitones})
	# 初期表示の上限値は未操作。利用者が設定した上限値はフィルターとして残す。
	if _lpf_was_adjusted:
		chain.append({"type": "lpf", "cutoff": float(fx["lpf"]), "order": 2})
	var wet := float(fx["reverb"])
	if _reverb_was_adjusted or wet != 0.0:
		chain.append({"type": "reverb", "room": 0.85, "wet": wet})
	au.set_bus_effects("BGM", chain)


func _set_track(key: String, v: float) -> void:
	if au.music.is_empty():
		return
	au.music["track"][key] = v


func _mark(which: int) -> void:
	var p: Dictionary = au.music_position()
	if p.is_empty():
		return
	var tr: Dictionary = au.music["track"]
	if not tr.has("sections"):
		tr["sections"] = {}
	var name := sec_name.text.strip_edges()
	var s: Array = tr["sections"].get(name, [0, 4])
	s[which] = int(p["bar"]) + which
	tr["sections"][name] = s
	_shown_track = ""


func _refresh_sections() -> void:
	var sc: VBoxContainer = find_child("Sections", true, false)
	for c in sc.get_children():
		c.queue_free()
	if au.music.is_empty():
		return
	var tr: Dictionary = au.music["track"]
	var secs: Dictionary = tr.get("sections", {})
	for name in secs:
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = "%s（%d〜%d 小節）" % [name, int(secs[name][0]), int(secs[name][1])]
		l.custom_minimum_size = Vector2(220, 0)
		h.add_child(l)
		var n := String(name)
		_btn(h, "繰り返す（飛ぶ）", func(): au.loop_section(n, {"mode": "jump", "sync": SYNCS[sync_opt.selected][0]}))
		_btn(h, "繰り返す（待つ）", func(): au.loop_section(n, {"mode": "wait"}))
		sc.add_child(h)


func _process(_d: float) -> void:
	var p: Dictionary = au.music_position()
	if p.is_empty():
		pos_label.text = "（止まっています）"
		lamp.color = Color(0.2, 0.2, 0.2)
		return
	var tr: Dictionary = au.music["track"]
	var lp := ""
	if not (p["loop"] as Array).is_empty():
		lp = "　ループ %.1f〜%.1f 秒" % [p["loop"][0], p["loop"][1]]
	pos_label.text = "%d 小節 %d 拍　%.1f / %.1f 秒" % [int(p["bar"]) + 1, int(p["beat"]) + 1, p["sec"], p["length"]]
	info_label.text = "%s%s　｜　歌っている：%s　｜　見つからないファイル：%s" % [tr.get("name", p["id"]), lp, "はい" if au.is_singing() else "いいえ", au.missing]
	var beat_i := int(floor(float(p["beat_f"])))
	if beat_i != _last_beat:
		_last_beat = beat_i
		lamp.color = Color(1, 0.5, 0.2) if int(p["beat"]) == 0 else Color(0.9, 0.9, 0.4)
	else:
		lamp.color = lamp.color.lerp(Color(0.2, 0.2, 0.2), 0.15)
	if _shown_track != String(p["id"]):
		_shown_track = String(p["id"])
		bpm_spin.set_value_no_signal(float(tr.get("bpm", 120)))
		off_spin.set_value_no_signal(float(tr.get("offset", 0)))
		_refresh_sections()
	if metro.button_pressed:
		_schedule_click()


# メトロノーム：次の拍の時刻にクリックの音を予約する（サンプル単位で正確に鳴る）
func _schedule_click() -> void:
	var nat = au.native
	if not nat.has_data("__click"):
		nat.load_bytes("__click", _click_wav())
	var at: int = au.next_sync("beat")
	if at == _metro_next:
		return
	if float(at - nat.time()) / nat.sample_rate() < 0.15:
		_metro_next = at
		var p: Dictionary = au.music_position()
		var down := int(p["beat"]) == int(au.music["track"].get("beats_per_bar", 4)) - 1
		nat.play("__click", au._bus("SE"), {"start_at": at, "stream": false, "volume": 0.8, "speed": 1.5 if down else 1.0})


func _click_wav() -> PackedByteArray:
	var sr := 48000
	var n := 2400
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var env := exp(-float(i) / 300.0)
		var v := int(clampf(sin(TAU * 1500.0 * i / sr) * env * 0.8, -1.0, 1.0) * 32767)
		data.encode_s16(i * 2, v)
	var h := PackedByteArray()
	h.append_array("RIFF".to_ascii_buffer())
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, 36 + data.size())
	h.append_array(b)
	h.append_array("WAVEfmt ".to_ascii_buffer())
	var fmt := PackedByteArray()
	fmt.resize(20)
	fmt.encode_u32(0, 16)
	fmt.encode_u16(4, 1)
	fmt.encode_u16(6, 1)
	fmt.encode_u32(8, sr)
	fmt.encode_u32(12, sr * 2)
	fmt.encode_u16(16, 2)
	fmt.encode_u16(18, 16)
	h.append_array(fmt)
	h.append_array("data".to_ascii_buffer())
	b.encode_u32(0, data.size())
	h.append_array(b)
	h.append_array(data)
	return h
