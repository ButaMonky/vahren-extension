# スクリプト制御の require と、作品のフォルダの切り替え（#2673 段階6a）を確かめる。画面なし。
# 部品と画像は試験の中で一時フォルダ（user://）に作る。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const ScriptRoot := preload("res://scripts/strategy/cutscene_script_root.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
const ScenarioAssets := preload("res://scripts/strategy/scenario_assets.gd")
const ScriptRequire := preload("res://scripts/strategy/cutscene_script_require.gd")

const BUNDLED := "res://data/strategy"
const LIMIT := "命令数が多すぎます"

var passed := 0
var failed := 0
var home := ""
var work := ""
var made: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	home = ProjectSettings.globalize_path("user://script-require-%s" % Time.get_ticks_usec())
	work = home.path_join("work")
	DirAccess.make_dir_recursive_absolute(work.path_join("scripts/a"))
	Assets.root = work
	_basic()
	_names()
	_sandbox()
	_limits()
	_reload_and_module()
	await _cached()
	await _switching()
	_export()
	Assets.root = BUNDLED
	Assets.clear()
	_remove(home)
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _module(name: String, text: String) -> void:
	_write(work.path_join("scripts").path_join(name + ".lua"), text)


func _lua(source: String) -> Dictionary:
	return ScriptControl.run(source, ScriptControl.values_of({}, 0.0, 1.0, 0))


# 文が誤りにならず、obj.ox が expect。
func _ox(source: String, expect: float, label: String) -> void:
	var r := _lua(source)
	_check(r.problem == "" and r.ox == expect, "%s %s" % [label, [r.get("problem"), r.get("ox")]])


# require("name") が誤りになり、pcall で受けられる（文は続く）。
func _fails(name: String, label: String, needle := "") -> void:
	var r := _lua("local ok, why = pcall(require, %s); obj.ox = ok and 0 or 1; print(tostring(why))" % name)
	var said := str(r.get("logs", []))
	_check(r.problem == "" and r.ox == 1.0 and (needle.is_empty() or said.contains(needle)), "%s %s" % [label, [r.get("problem"), r.get("ox"), said]])


func _basic() -> void:
	_module("util", "count = (count or 0) + 1\nreturn {double = function(x) return x * 2 end}")
	_module("a/b", "return 7")
	_module("noreturn", "shared_value = 11")
	_module("seen", "return obj.time + rand(1, 1)")
	_ox("local u = require('util'); obj.ox = u.double(21)", 42.0, "部品の関数を呼べる")
	_ox("obj.ox = require('a.b')", 7.0, "require(\"a.b\") は scripts/a/b.lua")
	_ox("local a = require('util'); local b = require('util'); obj.ox = (a == b) and count or 0", 1.0, "2回目は同じ表で1回だけ動く")
	_ox("local v = require('noreturn'); obj.ox = (v == true) and shared_value or 0", 11.0, "return なしは true、大域は文から見える")
	_ox("obj.ox = require('seen')", 1.0, "部品は同じ囲い（obj・rand）")
	_ox("obj.ox = require('util').double(1)", 2.0, "次の回もまた動く")
	_ox("obj.ox = count or 0", 0.0, "前の回の大域は残らない")
	var text := ScriptControl.expand_text("<?mes(require('a.b'))?>", ScriptControl.values_of({}, 0.0, 1.0, 0))
	_check(text == "7", "テキストの <?…?> でも使える " + text)


func _names() -> void:
	_write(home.path_join("outside.lua"), "return 1")
	_write(work.path_join("top.lua"), "return 1")
	for name: String in ["''", "'..'", "'.util'", "'util.'", "'a..b'", "'../outside'", "'..\\\\outside'", "'/etc/passwd'",
			"'a/b'", "'a\\\\b'", "'res://data/strategy/x'", "'user://x'", "'C:x'", "'a:b'", "'a\\n'", "'a\\0b'",
			"('a'):rep(129)", "('a'):rep(100000)", "1", "nil", "{}"]:
		_fails(name, "断る名前: " + name)
	_fails("'top'", "scripts/ の外（作品の直下）は読まない", "ありません")
	_fails("'outside'", "作品のフォルダの外は読まない", "ありません")
	_fails("'work.top'", "scripts/ の外へは出られない", "ありません")


func _sandbox() -> void:
	var file := FileAccess.open(work.path_join("scripts/byte.lua"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([27, 76, 117, 97, 84, 0, 1, 2]))
	file.close()
	_fails("'byte'", "バイトコードは読まない", "バイトコード")
	_module("esc", "\u001bLua")
	_fails("'esc'", "先頭 0x1b は読まない", "バイトコード")
	_module("peek", "return (os == nil and io == nil and load == nil and package == nil and dofile == nil and loadfile == nil"
		+ " and loadstring == nil and debug == nil and _G == nil) and 1 or 0")
	_ox("obj.ox = require('peek')", 1.0, "部品の中でも os・io・load・package は nil")
	_ox("obj.ox = (package == nil and load == nil) and 1 or 0", 1.0, "文の中にも package は無い")


func _limits() -> void:
	_module("c1", "return require('c2')")
	_module("c2", "return require('c1')")
	_fails("'c1'", "循環", "循環")
	_module("self", "return require('self')")
	_fails("'self'", "自分の循環", "循環")
	for i in range(1, 10):
		_module("d%d" % i, "return require('d%d')" % (i + 1) if i < 9 else "return 1")
	_fails("'d1'", "9段", "8 段")
	_ox("obj.ox = require('d2')", 1.0, "8段は通る")
	for i in 33:
		_module("n%d" % i, "return 1")
	_ox("local s = 0; for i = 0, 31 do s = s + require('n' .. i) end; obj.ox = s", 32.0, "32個は通る")
	_ox("for i = 0, 31 do require('n' .. i) end; obj.ox = pcall(require, 'n32') and 0 or 1", 1.0, "33個目は誤り")
	_module("big", "return 1 --" + "x".repeat(65536))
	_fails("'big'", "64 KiB 超", "64 KiB")
	for i in 5:
		_module("m%d" % i, "return 1 --" + "x".repeat(60000))
	_ox("for i = 0, 3 do require('m' .. i) end; obj.ox = pcall(require, 'm4') and 0 or 1", 1.0, "合計 256 KiB 超")
	_module("broken", "return (")
	_fails("'broken'", "書き方の誤り")
	_ox("pcall(require, 'broken'); obj.ox = pcall(require, 'broken') and 0 or 1", 1.0, "誤りは2回目も誤り")
	_fails("'missing'", "無いファイル", "ありません")
	_module("throws", "error('boom')")
	_fails("'throws'", "部品の中の誤り", "boom")
	var r := _lua("require('missing'); obj.ox = 5")
	_check(str(r.problem).contains("ありません"), "受けなければ文の誤り " + str(r.problem))
	_module("spin", "while true do end")
	r = _lua("require('spin')")
	_check(str(r.problem).contains(LIMIT), "無限ループは命令数の上限 " + str(r.problem))
	r = _lua("pcall(require, 'spin'); obj.ox = 1")
	_check(str(r.problem).contains(LIMIT), "pcall でも握りつぶせない " + str(r.problem))
	_module("half", "for i = 1, 60000 do end return 1")
	for i in 12:
		_module("h%d" % i, "for i = 1, 60000 do end return 1")
	r = _lua("for i = 0, 11 do require('h' .. i) end")
	_check(str(r.problem).contains(LIMIT), "命令数は本体と合計で数える " + str(r.problem))
	_ox("obj.ox = require('half')", 1.0, "上限の後も次の文は動く")


func _reload_and_module() -> void:
	_module("live", "return 1")
	_ox("obj.ox = require('live')", 1.0, "書き換え前")
	_module("live", "return 2")
	_ox("obj.ox = require('live')", 2.0, "書き換えると次の回から新しい中身")
	_ox("local m = obj.module('x.mod2'); obj.ox = (m == nil) and 3 or 0", 3.0, "obj.module は nil で文は続く")
	var bom := FileAccess.open(work.path_join("scripts/bom.lua"), FileAccess.WRITE)
	bom.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]) + "return 4".to_utf8_buffer())
	bom.close()
	_ox("obj.ox = require('bom')", 4.0, "BOM 付きの UTF-8")


# 6：作品のフォルダの切り替え。
# 段階6の仕上げ：読んだ部品は覚え、毎回ファイルを読み直さない。Lua には翻訳を覚えていない時だけ文字を渡す。
func _cached() -> void:
	_module("kept", "return 7")
	# 書いたばかり（FRESH_SECONDS 秒以内）は毎回読み直すので、時間を置く。
	OS.delay_msec(int(ScriptRequire.FRESH_SECONDS * 1000.0) + 1200)
	await process_frame
	var first := ScriptRequire.read("kept")
	var again := ScriptRequire.read("kept")
	_check(first.has("source") and is_same(first, again), "同じコマは読み直さない")
	await process_frame
	_check(is_same(ScriptRequire.read("kept"), first), "書き換えていなければ次のコマも読み直さない")
	var short := ScriptRequire.read("kept", false)
	_check(not short.has("source") and short.get("key") == first.key and short.get("size") == first.size, "文字を省いた形 %s" % short)
	_check(ScriptRequire.read("missing-one", false).has("problem"), "無い部品は省いた形でも理由を返す")
	for i in 3:
		_ox("obj.ox = require('kept')", 7.0, "覚えた部品を使う %d" % i)
	_module("kept", "return 8")
	await process_frame
	_ox("obj.ox = require('kept')", 8.0, "書き換えた次のコマは新しい中身")
	# 計る（記録だけ。合否にはしない）。
	var start := Time.get_ticks_usec()
	for i in 200:
		ScriptRequire.read("kept", false)
	print("require の読み（覚えあり）1回: %.3f ms" % ((Time.get_ticks_usec() - start) / 200000.0))


func _switching() -> void:
	var bridge: Node = root.get_node("Bridge")
	var scenario := work.path_join("シナリオ.json")
	_write(scenario, "{}")
	Assets.root = BUNDLED
	var core: RefCounted = preload("res://scripts/strategy/strategy_data.gd").make_core({})
	core.portable_work = {"path": scenario}
	bridge.core = core
	_check(Assets.root == work, "持ち出し作品の core で root がそのフォルダ " + Assets.root)
	_ox("obj.ox = require('a.b')", 7.0, "遊ぶ時にその作品の部品を読める")
	bridge.core = null
	_check(Assets.root == BUNDLED, "core が null で同梱 " + Assets.root)
	var plain: RefCounted = preload("res://scripts/strategy/strategy_data.gd").make_core({})
	bridge.core = plain
	_check(Assets.root == BUNDLED, "持ち出しでない core は同梱 " + Assets.root)
	bridge.core = null

	var editor := preload("res://scripts/strategy/strategy_map_editor.gd").new()
	editor.initial_data = preload("res://scripts/data_loader.gd").load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	_check(Assets.root == BUNDLED, "開いただけでは変わらない")
	editor.doc._portable_root = work
	_ox("obj.ox = require('a.b')", 7.0, "制作画面の _portable_root が run の時に反映される")
	_check(Assets.root == work, "root が作品のフォルダ " + Assets.root)

	# 同梱の素材：相対と res://data/strategy/… の絶対。同梱の外の res:// は断る。
	var shared := BUNDLED + "/world.png"
	_check(Assets.resolve("world.png") == shared, "相対の同梱の素材 " + Assets.resolve("world.png"))
	_check(Assets.resolve(shared) == shared, "絶対の同梱の素材")
	_check(Assets.image_size("world.png") != Vector2i.ZERO, "同梱の素材の大きさが測れる")
	for name: String in ["res://icon.png", "res://data/system/x.png", "res://data/strategy/../system/x.png", "res://data/strategy2/x.png",
			"../strategy/world.png", "user://x.png", ProjectSettings.globalize_path("res://data/system/x.png")]:
		_check(Assets.resolve(name).is_empty(), "断る: " + name)
	Image.create_empty(9, 5, false, Image.FORMAT_RGBA8).save_png(work.path_join("world.png"))
	_check(Assets.image_size("world.png") == Vector2i(9, 5), "作品にあれば作品の方")

	# run より前の obj.w・obj.h も今の作品の画像の大きさ。
	Image.create_empty(33, 17, false, Image.FORMAT_RGBA8).save_png(work.path_join("face.png"))
	Assets.root = BUNDLED
	var track := {"id": "p", "kind": "portrait", "source": "face.png", "start": 0.0, "end": 1.0,
		"attached_effects": [{"kind": Filters.EFFECT, "enabled": true, "filter_name": "スクリプト制御",
			"filter_options": {"スクリプト": "obj.ox = obj.w; obj.oy = obj.h"}}]}
	var pose := {"x": 0.0, "y": 0.0}
	Moves.apply("portrait", track, pose, 0.0, 1.0)
	_check(pose.x == 33.0 and pose.y == 17.0, "obj.w・obj.h が今の作品の画像 %s" % [pose])

	editor.doc._portable_root = ""
	_ox("obj.ox = 1", 1.0, "持ち出しでない作品")
	_check(Assets.root == BUNDLED, "空なら同梱 " + Assets.root)
	editor.doc._portable_root = work
	ScriptRoot.sync()
	editor.queue_free()
	await process_frame
	await process_frame
	_check(Assets.root == BUNDLED, "閉じると戻る " + Assets.root)
	Assets.root = work
	_ox("obj.ox = require('a.b')", 7.0, "閉じた後は root を直接替えた値のまま")


# 7：持ち出し。
func _export() -> void:
	var story: Dictionary = preload("res://scripts/data_loader.gd").load_json("res://data/strategy/city_workshop.json")
	var first := home.path_join("first")
	var result := ScenarioAssets.new().export_folder(first, story, _write_json)
	_check(result == OK, "初めての持ち出し")
	# 同梱に scripts/ が無ければ、写し先にも作らない。
	_check(DirAccess.dir_exists_absolute(first.path_join("scripts")) == DirAccess.dir_exists_absolute(BUNDLED + "/scripts"),
		"写し元が無ければ何もしない")
	var deep := "scripts/1/2/3/4/5/6/7/8"
	_write(first.path_join("scripts/util.lua"), "return 5")
	_write(first.path_join("scripts/a/b.lua"), "return 6")
	_write(first.path_join("scripts/memo.txt"), "x")
	_write(first.path_join(deep + "/in.lua"), "return 8")
	_write(first.path_join(deep + "/9/out.lua"), "return 9")
	# 作品の外を指すリンクはたどらない（リンクを作れる OS だけ）。
	var outside := home.path_join("outside")
	_write(outside.path_join("secret.lua"), "return 1")
	var linked := OS.get_name() != "Windows" and OS.execute("ln", ["-s", ProjectSettings.globalize_path(outside),
		ProjectSettings.globalize_path(first.path_join("scripts/ext"))]) == 0 \
		and OS.execute("ln", ["-s", ProjectSettings.globalize_path(outside.path_join("secret.lua")),
		ProjectSettings.globalize_path(first.path_join("scripts/link.lua"))]) == 0
	var data: Dictionary = preload("res://scripts/data_loader.gd").load_json(first.path_join(ScenarioAssets.FILE_NAME))
	var second := home.path_join("second")
	var assets := ScenarioAssets.new()
	result = assets.export_folder(second, data, _write_json, first)
	_check(result == OK, "作品からの持ち出し " + assets.problem)
	_check(FileAccess.file_exists(second.path_join("scripts/util.lua")) and FileAccess.file_exists(second.path_join("scripts/a/b.lua"))
		and FileAccess.file_exists(second.path_join(deep + "/in.lua")), "scripts/ の .lua がある")
	_check(not FileAccess.file_exists(second.path_join("scripts/memo.txt"))
		and not FileAccess.file_exists(second.path_join(deep + "/9/out.lua")), ".lua 以外と9段目は写さない")
	if linked:
		_check(not FileAccess.file_exists(second.path_join("scripts/ext/secret.lua"))
			and not FileAccess.file_exists(second.path_join("scripts/link.lua")), "リンクの先は写さない")
		OS.execute("rm", [ProjectSettings.globalize_path(first.path_join("scripts/ext")),
			ProjectSettings.globalize_path(first.path_join("scripts/link.lua"))])
	Assets.root = second
	_ox("obj.ox = require('util') * 10 + require('a.b')", 56.0, "持ち出した作品で require できる")
	var third := home.path_join("third")
	result = ScenarioAssets.new().export_folder(third, data, _fail_write, first)
	_check(result != OK and not DirAccess.dir_exists_absolute(third), "失敗したら scripts/ も消える")


func _write_json(path: String, value: Variant) -> Error:
	_write(path, JSON.stringify(value))
	return OK


func _fail_write(_path: String, _value: Variant) -> Error:
	return ERR_CANT_CREATE


func _remove(folder: String) -> void:
	for leaf: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(leaf))
	for leaf: String in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(leaf))
	DirAccess.remove_absolute(folder)
