# 戦闘の巻き戻しの見た目（#1427 段階③・#1447、docs/codex/tasks/BATTLE-REWIND.md §4.4）。
#   計算側の知らせ {"type": "rewind", "seconds": n} を main.gd が受け取り、show_rewind(n) を呼ぶ。
#   画面全体に薄い青の膜（透明度 0.35 → 0、0.4秒）と、上部中央に「◀◀ 時が戻った」（1.2秒で消える）を出すだけ。
#   戻った秒数は文字に出さない（#1447：保存の時へ戻るので、秒数は技を使った時によって変わるため）。
#   時間は画面の時間（戦闘の速さに関係なく同じ長さ）。入力は受け取らない（mouse_filter は IGNORE）。
extends Control

const VEIL_COLOR := Color(0.35, 0.6, 1.0)
const VEIL_ALPHA := 0.35
const VEIL_SEC := 0.4
const TEXT_SEC := 1.2
const TEXT := "◀◀ 時が戻った"

var veil := ColorRect.new()
var label := Label.new()
var _veil_left := 0.0
var _text_left := 0.0


# 膜と文字を作る（最初は見えない）。
func _init() -> void:
	name = "BattleRewindEffect"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.name = "RewindVeil"
	veil.color = Color(VEIL_COLOR, 0.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	add_child(veil)
	label.name = "RewindText"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 120.0
	label.offset_bottom = 180.0
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.3))
	label.add_theme_constant_override("outline_size", 8)
	label.visible = false
	add_child(label)


# 巻き戻しの知らせを受けて、膜と文字を最初から出し直す。seconds は main.gd との受け渡しの形のために残す（文字には使わない）。
func show_rewind(_seconds := 0) -> void:
	label.text = TEXT
	_veil_left = VEIL_SEC
	_text_left = TEXT_SEC
	advance(0.0)


# 画面の時間を進める（_process から毎コマ。試験からも直接呼べる）。
func advance(delta: float) -> void:
	_veil_left = maxf(0.0, _veil_left - delta)
	_text_left = maxf(0.0, _text_left - delta)
	veil.visible = _veil_left > 0.0
	veil.color = Color(VEIL_COLOR, VEIL_ALPHA * _veil_left / VEIL_SEC)
	label.visible = _text_left > 0.0
	label.modulate.a = clampf(_text_left / 0.3, 0.0, 1.0)


# 出ている間だけ時間を進める。
func _process(delta: float) -> void:
	if _veil_left > 0.0 or _text_left > 0.0:
		advance(delta)


# 膜か文字が出ているか（試験用）。
func active() -> bool:
	return veil.visible or label.visible
