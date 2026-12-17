# 付加効果の選別だけを、本物の定義由来のレコードで確かめる。
# --standalone は小型環境用で、作品・画面・既存の定義スクリプトは起動しない。
extends SceneTree

const MODULE_PATH := "res://scripts/strategy/cutscene_preview_attached_selection.gd"
const FILTERS_PATH := "res://scripts/strategy/cutscene_filter_objects.gd"
const ATTACHED_PATH := "res://scripts/strategy/cutscene_attached_effects.gd"
const PHYSICAL_SINGLE := 0
const ONE_ENABLED := 1
const COLOR := &"色調補正"
const FADE := &"フェード"
const BLINK := &"点滅"
const ENTRANCE := &"点滅して登場"
const FLIP := &"反転"
const AUDIO := &"音量フェード"

# 単独モードに限り、6dのフィルタ定義と同じ形・既定値の固定レコードを使う。
const FIXTURE := {
	COLOR: ["effect_band", {"filter_00_01": 100.0, "filter_00_02": 100.0,
		"filter_00_03": 0.0, "filter_00_04": 0.0, "filter_00_05": 100.0, "filter_00_06": 100.0},
		{"飽和する": true, "色空間": "YUV"}],
	FADE: ["effect_band", {"effect_57_01": 0.5, "effect_57_02": 0.5}, {}],
	BLINK: ["effect_band", {"effect_75_01": 1.0, "effect_75_02": 50.0,
		"effect_75_03": 100.0, "effect_75_04": 75.0}, {}],
	ENTRANCE: ["effect_band", {"effect_67_01": 1.0, "effect_67_02": 1.0},
		{"点滅間隔を一定にする": false}],
	FLIP: ["effect_band", {}, {"上下反転": false, "左右反転": false, "輝度反転": false,
		"色相反転": false, "透明度反転": false}],
	AUDIO: ["audio_effect_band", {"filter_45_01": 0.5, "filter_45_02": 0.5}, {}],
}

var passed := 0
var failed := 0


# SceneTree の初期化が済んでから試験を始める。
func _initialize() -> void:
	_run.call_deferred()


# 実ランナーが拾う件数と、想定した失敗だけを明確に出す。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


# 構文や環境の失敗、部品なしの意図RED、成功を外側から区別できる。
func _finish() -> void:
	print("付加効果の選別 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))


# 単独と本体の両方で共通の期待レコードを用意し、本体では実定義から生成して比べる。
func _fixtures(standalone: bool) -> Dictionary:
	var filters: Variant = null
	var attached: Variant = null
	if not standalone:
		if not ResourceLoader.exists(FILTERS_PATH) or not ResourceLoader.exists(ATTACHED_PATH):
			return {}
		filters = load(FILTERS_PATH)
		attached = load(ATTACHED_PATH)
		if filters == null or attached == null:
			return {}
	var fixtures := {}
	for title: StringName in FIXTURE:
		var row: Array = FIXTURE[title]
		var expected := {"kind": row[0], "enabled": true, "filter_name": String(title),
			"properties": row[1].duplicate(true), "filter_options": row[2].duplicate(true)}
		var record: Dictionary = expected
		if not standalone:
			record = {"kind": filters.kind_for(String(title), true), "enabled": true}
			filters.initialize(record, String(title))
			if record != expected or not attached.valid([record]):
				return {}
		var disabled := record.duplicate(true)
		disabled.enabled = false
		if not standalone and not attached.valid([disabled]):
			return {}
		fixtures[title] = [record, disabled]
	return fixtures


# どちらのモードでも、期待値を部品自身の戻り値から作らない。
func _expect(selector: Variant, policy: int, primary: StringName, secondary: StringName,
		items: Variant, expected: int, label: String) -> void:
	var observed: Variant = selector.find_index(items, policy, primary, secondary)
	_check(typeof(observed) == TYPE_INT and observed == expected, label)


# 元配列の同一性と保存値を別に照合する。別帯や姿勢へ書き込む処理ではない。
func _unchanged(selector: Variant, color: Dictionary, flip: Dictionary, audio: Dictionary) -> void:
	var entries := [flip.duplicate(true), color.duplicate(true), audio.duplicate(true)]
	var other := [color.duplicate(true)]
	var project := {"tracks": [{"id": "A", "attached_effects": entries},
		{"id": "B", "attached_effects": other}], "history": {"position": 8}}
	var pose := {"A": {"opacity": 0.5, "position": Vector2(100, 100)},
		"B": {"opacity": 0.5, "position": Vector2(200, 100)}}
	var before_project := project.duplicate(true)
	var before_pose := pose.duplicate(true)
	var original := entries.duplicate()
	var other_item: Dictionary = other[0]
	_expect(selector, ONE_ENABLED, COLOR, &"", entries, 1, "元の索引は1")
	_expect(selector, ONE_ENABLED, COLOR, &"", other, 0, "別帯は独立して索引0")
	_expect(selector, ONE_ENABLED, COLOR, &"", entries, 1, "再読で順と索引を保持")
	_check(entries.size() == original.size() and is_same(project.tracks[0].attached_effects, entries)
		and is_same(project.tracks[1].attached_effects, other) and other.size() == 1,
		"両配列自体を交換しない")
	_check(entries.size() == 3 and is_same(entries[0], original[0])
		and is_same(entries[1], original[1]) and is_same(entries[2], original[2])
		and other.size() == 1 and is_same(other[0], other_item),
		"先行・対象・後続・別帯の各辞書は元の実体")
	_check(project == before_project and pose == before_pose, "元の値・履歴・姿勢・別帯が不変")


# 指定モードで同じ選別契約を検査する。現行レンダラーや大元のBoardは読まない。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var standalone: bool = args.size() == 1 and args[0] == "--standalone"
	var version := Engine.get_version_info()
	var correct_version: bool = version.get("major", -1) == 4 and version.get("minor", -1) == 7 \
		and version.get("patch", -1) == 2 and version.get("status", "") == "stable"
	if (not args.is_empty() and not standalone) or not correct_version:
		print("SELECTOR_INFRA unexpected-arguments-or-version")
		quit(2)
		return
	var fixtures := _fixtures(standalone)
	if fixtures.size() != FIXTURE.size():
		print("SELECTOR_INFRA fixture-mismatch")
		quit(2)
		return
	print("SELECTOR_FIXTURE ", "standalone" if standalone else "official")
	if not FileAccess.file_exists(MODULE_PATH):
		_check(false, "SELECTOR_RED selector-module-absent")
		_finish()
		return
	var selector: Variant = load(MODULE_PATH)
	if selector == null:
		print("SELECTOR_INFRA selector-load-failed")
		quit(2)
		return
	var color: Dictionary = fixtures[COLOR][0]
	var color_off: Dictionary = fixtures[COLOR][1]
	var fade: Dictionary = fixtures[FADE][0]
	var blink: Dictionary = fixtures[BLINK][0]
	var entrance: Dictionary = fixtures[ENTRANCE][0]
	var flip: Dictionary = fixtures[FLIP][0]
	var flip_off: Dictionary = fixtures[FLIP][1]
	var audio: Dictionary = fixtures[AUDIO][0]
	var audio_off: Dictionary = fixtures[AUDIO][1]

	_expect(selector, PHYSICAL_SINGLE, COLOR, &"", [], -1, "物理0件")
	_expect(selector, PHYSICAL_SINGLE, COLOR, &"", [color], 0, "物理1件が一致")
	_expect(selector, PHYSICAL_SINGLE, COLOR, &"", [color_off], -1, "物理1件でもOFF")
	_expect(selector, PHYSICAL_SINGLE, FADE, &"", [fade], 0, "従来の物理1件Fade")
	_expect(selector, PHYSICAL_SINGLE, FADE, &"", [fade, flip_off], -1, "物理1件モードではOFFも個数に入る")
	_expect(selector, PHYSICAL_SINGLE, BLINK, ENTRANCE, [blink], 0, "通常点滅の第1名")
	_expect(selector, PHYSICAL_SINGLE, BLINK, ENTRANCE, [entrance], 0, "登場点滅の明示された第2名")
	_expect(selector, PHYSICAL_SINGLE, BLINK, ENTRANCE, [flip_off, entrance], -1, "登場点滅の物理1件制約")
	_expect(selector, PHYSICAL_SINGLE, BLINK, ENTRANCE, [fade], -1, "対象でない物理1件")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color_off, color], 1, "同名OFFが先でも元索引1")
	_expect(selector, ONE_ENABLED, COLOR, &"", [flip_off, color, audio_off], 1, "OFF前後は設定を保持し元索引1")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color, flip_off], 0, "OFFが後なら元索引0")
	_expect(selector, ONE_ENABLED, COLOR, &"", [audio_off, flip_off, color], 2, "音OFFを含む元索引2")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color, color.duplicate(true)], -1, "同名ON2件")
	_expect(selector, ONE_ENABLED, COLOR, &"", [flip, color], -1, "他種映像ONも全体で数える")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color, audio], -1, "実音量フェードの後置ON")
	_expect(selector, ONE_ENABLED, COLOR, &"", [audio, color], -1, "実音量フェードの先置ON")
	_expect(selector, ONE_ENABLED, COLOR, &"", [audio, color_off], -1, "他種だけON")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color_off, flip_off], -1, "全OFF")
	_expect(selector, ONE_ENABLED, COLOR, &"", {"item": color}, -1, "非配列")
	_expect(selector, ONE_ENABLED, COLOR, &"", [null, color], -1, "項目は辞書であること")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color, []], -1, "末尾の非辞書を無視しない")
	_expect(selector, 99, COLOR, &"", [color], -1, "未定義policy")
	_expect(selector, ONE_ENABLED, &"", COLOR, [color], -1, "第1名なしは不成立")
	var bad_name := color.duplicate(true)
	bad_name.filter_name = 7
	_expect(selector, ONE_ENABLED, COLOR, &"", [bad_name], -1, "名前の型が不正")
	var name_id := color.duplicate(true)
	name_id.filter_name = COLOR
	_expect(selector, ONE_ENABLED, COLOR, &"", [name_id], 0, "StringName も完全一致")
	for val: Variant in [0, 1, "false", null]:
		var invalid := flip_off.duplicate(true)
		invalid.enabled = val
		_expect(selector, ONE_ENABLED, COLOR, &"", [invalid, color], -1, "先頭の非bool: %s" % str(val))
		_expect(selector, ONE_ENABLED, COLOR, &"", [color, invalid], -1, "末尾の非bool: %s" % str(val))
	var missing := flip_off.duplicate(true)
	missing.erase("enabled")
	_expect(selector, ONE_ENABLED, COLOR, &"", [missing, color], -1, "enabled 欠落をOFF扱いしない")
	_expect(selector, ONE_ENABLED, COLOR, &"", [color, missing], -1, "末尾 enabled 欠落を無視しない")
	_unchanged(selector, color, flip_off, audio_off)
	_finish()
