# 「スクリプト制御」の欄で変えた値（script_values）を Lua へ渡し、作品に保存する所の試験（#2673 段階5b）。
# 値が効くこと、無いときは今と同じこと、単独の効果帯、JSON の往復と型、壊れた値、複製・エイリアス・初期値、区切りを調べる。
extends SceneTree

# 編集画面を最初に読む（ほかを先に読むと、終了時に資源が残った知らせが出る）。
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Motion := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Context := preload("res://scripts/strategy/cutscene_effect_context.gd")
const Aliases := preload("res://scripts/strategy/cutscene_alias.gd")
const EffectAlias := preload("res://scripts/strategy/cutscene_effect_alias.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const Clipboard := preload("res://scripts/strategy/cutscene_band_clipboard.gd")

const TITLE := "スクリプト制御"
const MOVE := """--track@vx:X,-100,100,1
--track0:T,0,100,2
--check0:C,0
obj.ox = vx + obj.track0 + (obj.check0 and 1000 or 0)
obj.oy = obj.getvalue("track.vx")"""

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_applies()
	_without_values()
	_intended_changes()
	_effect_band()
	_json_roundtrip()
	_broken_values()
	_copies()
	await _defaults_and_reset()
	_json_types()
	_blocks()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _item(source: String, saved: Variant = null) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	if saved != null:
		item["script_values"] = saved
	return item


func _pose_of(item: Dictionary) -> Dictionary:
	var pose := {"x": 960.0, "y": 540.0}
	ScriptControl.apply(item, pose, 1.0, 4.0, 7)
	return pose


# 文の条件がすべて真かを確かめる。偽のときは実際の値をログに出す。
func _lua(source: String, saved: Variant, expression: String, expected: String, label: String) -> void:
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 1.0, 4.0, 7)
	if saved != null:
		values["script_values"] = saved
	var code := "%s\nlocal got = %s\nif got == %s then obj.ox = 1 else print(got) end" % [source, expression, var_to_str(expected)]
	var result := ScriptControl.run(code, values)
	_check(str(result.get("problem", "x")).is_empty() and float(result.get("ox", 0.0)) == 1.0,
		"%s %s" % [label, result.get("problem", "")])


func _applies() -> void:
	var item := _item(MOVE, {"vx": 5.0, "track0": 30.0, "check0": true})
	var pose := _pose_of(item)
	_check(pose.x == 960.0 + 5.0 + 30.0 + 1000.0 and pose.y == 545.0, "保存した値で物が動く %s" % pose)
	_check(item.script_values == {"vx": 5.0, "track0": 30.0, "check0": true}, "保存した値は書き換わらない")


func _without_values() -> void:
	var item := _item(MOVE)
	var before := item.duplicate(true)
	var pose := _pose_of(item)
	_check(pose.x == 960.0 + 1.0 + 2.0 and pose.y == 541.0, "値が無いと既定値 %s" % pose)
	_check(item == before and not item.has("script_values"), "鍵が増えない")
	_check(_pose_of(_item(MOVE, {})) == pose, "空の入れ物も既定値")


# 仕様の試験2の「意図した変化」。新しい方が期待値。
func _intended_changes() -> void:
	_lua("--select@s:S,A=3,B=4", null, "tostring(s)", "3", "select の既定を省くと最初の選択肢")
	_lua("--color@c:C,nil", null, "tostring(c)", "nil", "color の nil は未指定")
	_lua("--dialog:名,local v=7", null, "tostring(v)", "7", "dialog の local")
	_lua("""--string@a:A,甲
--text@b:B,乙
--font@c:C,丙
--figure@d:D,円
--folder@e:E
--colorlist@f:F,0xff0000,3
--color:0x00ff00
--file:
--param:g=8
--check1:H,1
--[[pixelshader@x:
]]
--track@z:Z,0,10,6""", null,
		"a..b..c..d..e..#f..color..file..g..tostring(obj.check1)..z", "甲乙丙円1652808true6.0",
		"今まで読まなかった書き方に既定値が入る")
	_check(_pose_of(_item("@一\nobj.ox = 1\n@二\nobj.ox = 2")).x == 961.0, "複数登録は最初の区切りが動く")


func _band(source: String, saved: Variant) -> Dictionary:
	var band := _item(source, saved)
	band.merge({"id": "band", "start": 0.0, "end": 4.0, "layer": 2}, true)
	return band


func _shot(effects: Array, band: Variant = null) -> Dictionary:
	var track := {"id": "word", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 540.0, "text": "霧"}}
	if not effects.is_empty():
		track["attached_effects"] = effects
	var tracks := [track]
	if band != null:
		tracks.append(band)
	return {"duration": 4.0, "layer_order": "free", "tracks": tracks}


func _band_pose(shot: Dictionary) -> Dictionary:
	var found := Cuts._band_effects(shot, 1.0, 4.0, {}, [])
	var pose := {"x": 960.0, "y": 540.0}
	Motion.apply("text", shot.tracks[0], pose, 1.0, 4.0, found.get("word", []), shot)
	return pose


func _effect_band() -> void:
	var shot := _shot([], _band(MOVE, {"vx": 5.0}))
	_check(Cuts.validate(shot).is_empty(), "効果帯の形 %s" % Cuts.validate(shot))
	var pose := _band_pose(shot)
	_check(pose.x == 960.0 + 7.0 and pose.y == 545.0, "単独の効果帯でも保存した値が効く %s" % pose)
	var items: Array = Cuts._band_effects(_shot([], _band(MOVE, null)), 1.0, 4.0, {}, []).get("word", [])
	_check(items.size() == 1 and not items[0].has("script_values"), "値の無い帯の項目には鍵が無い")


func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


func _json_roundtrip() -> void:
	var saved := {"vx": 5.0, "track0": 30, "check0": true}
	var shot := _shot([_item(MOVE, saved)], _band(MOVE, {"vx": 9.0}))
	var loaded: Dictionary = _json(shot)
	_check(Cuts.validate(loaded).is_empty(), "読み戻した作品の検査 %s" % Cuts.validate(loaded))
	_check(loaded.tracks[0].attached_effects[0].script_values.keys().size() == saved.size(), "読み戻しても値がある")
	_check(_pose_of(loaded.tracks[0].attached_effects[0]) == _pose_of(shot.tracks[0].attached_effects[0]),
		"読み戻しても同じに効く")
	_check(_band_pose(loaded) == _band_pose(shot), "読み戻した効果帯も同じに効く")


func _broken_values() -> void:
	var plain := _pose_of(_item(MOVE))
	for saved: Variant in [5, "vx", [1, 2], {"vx": {"a": 1}, "track0": [1], "check0": "yes"},
			{"vx": null, "track0": "30", "@": 3, "@x": 5}]:
		var item := _item(MOVE, saved)
		var shot: Dictionary = _json(_shot([item]))
		_check(Cuts.validate(shot).is_empty(), "壊れた値でも読み込める %s" % str(saved))
		_check(_pose_of(item) == plain and _pose_of(shot.tracks[0].attached_effects[0]) == plain, "既定値で動く %s" % str(saved))
	_check(_pose_of(_item(MOVE, {"vx": 9999.0})).y == 640.0, "範囲外は収める")
	var blocks := "@一\n--track@v:V,0,10,1\nobj.ox = v"
	_check(_pose_of(_item(blocks, {"@": "一", "@一": 5})).x == 961.0, "@名前 が辞書でないと既定値")


func _copies() -> void:
	var saved := {"vx": 5.0}
	var shot := _shot([_item(MOVE, saved.duplicate())], _band(MOVE, saved.duplicate()))
	var copied := Clipboard.duplicate_bands(shot, {"word": true, "band": true}, "word", false)
	_check(str(copied.get("problem", "x")).is_empty() and _count_saved(copied.get("shot", {}), saved) == 4, "帯の複製")
	var pasted := Clipboard.paste(shot, Clipboard.capture(shot, {"word": true, "band": true}), 4.0)
	_check(str(pasted.get("problem", "x")).is_empty() and _count_saved(pasted.get("shot", {}), saved) == 4,
		"帯の貼り付け %s" % pasted.get("problem", ""))
	var split := Cuts.split_parts(shot.tracks[0], 2.0, "half")
	split.append_array(Cuts.split_parts(shot.tracks[1], 2.0, "half_band"))
	_check(_count_saved({"tracks": split}, saved) == 4, "帯の切り分け")
	var old_directory := Aliases.directory
	var old_labels := Aliases.label_file
	Aliases.directory = "user://s5_values_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	Aliases.label_file = Aliases.directory.path_join("labels.cfg")
	var problem := Aliases.save("帯の試し", "", Clipboard.capture(shot, {"word": true, "band": true}))
	var bands := Aliases.load_bands(Aliases.path_for("帯の試し"))
	_check(problem.is_empty() and _count_saved({"tracks": bands}, saved) == 2, "帯のエイリアス %s" % problem)
	problem = Aliases._store("効果の試し", EffectAlias.EXTENSION, "", {"effect": shot.tracks[0].attached_effects[0]}, {})
	var entries := EffectAlias.registered()
	_check(problem.is_empty() and entries.size() == 1 and entries[0].effect.get("script_values") == saved
		and Attached.valid([entries[0].effect]), "フィルタ効果のエイリアス %s" % problem)
	for file: String in DirAccess.get_files_at(Aliases.directory):
		DirAccess.remove_absolute(Aliases.directory.path_join(file))
	DirAccess.remove_absolute(Aliases.directory)
	Aliases.directory = old_directory
	Aliases.label_file = old_labels


# 帯と帯に付けた効果のうち、保存した値が saved と同じものの数。
func _count_saved(shot: Dictionary, saved: Dictionary) -> int:
	var count := 0
	for track: Dictionary in shot.get("tracks", []):
		for item: Dictionary in [track] + track.get("attached_effects", []):
			if item.get("script_values") == saved:
				count += 1
	return count


func _defaults_and_reset() -> void:
	var previous := Context.path
	Context.path = "user://s5_defaults_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	var saved := {"@": "一", "@一": {"v": 5.0}, "col": null, "list": [{"col": 1, "pos": 0.0}]}
	_check(Context._store(_item(MOVE, saved.duplicate(true)), true), "初期値を覚える")
	var added := {"kind": Filters.EFFECT, "enabled": true}
	Context.initialize(added, TITLE, Attached.valid)
	_check(added.get("script_values") == saved, "追加で覚えた値が入る %s" % str(added.get("script_values")))
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	board.edit_shot(_shot([_item(MOVE, {"vx": 9.0})]))
	board.select_track(0)
	await _settle()
	var item: Dictionary = board._current().attached_effects[0]
	Context._apply(board, item, Context.RESET)
	_check(item.get("script_values") == saved, "設定を初期化で覚えた値")
	_check(board.undo_edit() and board.shot.tracks[0].attached_effects[0].script_values == {"vx": 9.0}, "初期化を取り消す")
	_check(Context._store(_item(MOVE), true), "値の無い初期値を覚える")
	board.select_track(0)
	await _settle()
	item = board._current().attached_effects[0]
	Context._apply(board, item, Context.RESET)
	_check(not item.has("script_values"), "覚えた値が無ければ鍵を消す")
	_check(Context._store(_item(MOVE), false), "標準に戻す")
	added = {"kind": Filters.EFFECT, "enabled": true}
	Context.initialize(added, TITLE, Attached.valid)
	_check(not added.has("script_values"), "標準では鍵が無い")
	board.free()
	await _settle()
	DirAccess.remove_absolute(Context.path)
	Context.path = previous


# 画面の組み直しと遅れて呼ぶ処理が終わるまで待つ。
func _settle() -> void:
	for i in 6:
		await process_frame


# JSON を往復すると整数も小数になる。Lua には仕様 3.5 の型で渡る。
func _json_types() -> void:
	var source := """--check@n:N,0
--check@b:B,false
--select@s:S,A=1,B=2
--select@f:F,A=0.5,B=1.5
--select@w:W,A=x,B=y
--color@c:C,0x000000
--color@u:U,nil
--color@k:K,0xffffff,undefined
--color@m:M,0xffffff
--check0:Z,0
--value@p:P,{}
--track@t:T,0,10,1
--track0:L,0,10,1
--dialog:D/chk,d=0;E/col,e=0
--colorlist@list:L,0x000000,3,undefined
--string@name:S,甲"""
	var saved := {"n": true, "b": 1, "s": 2, "f": 1.5, "w": "y", "c": 16711680, "u": 255, "k": null, "m": null, "t": 5,
		"track0": 4, "check0": 1, "p": "{1,2.5}", "d": 1, "e": 65280,
		"list": [{"col": 255, "pos": 0}, {"col": null, "pos": 1}], "name": "乙"}
	var expression := "table.concat({tostring(n), tostring(b), tostring(s), tostring(f), w, tostring(c), tostring(u), " \
		+ "tostring(k), tostring(m), tostring(obj.check0), tostring(p[1]), tostring(p[2]), tostring(t), tostring(obj.track0), " \
		+ "tostring(d), tostring(e), tostring(#list), tostring(list[1].col), tostring(list[1].pos), " \
		+ "tostring(list[2].col), tostring(list[2].pos), name, math.type(t), math.type(obj.track0), math.type(list[1].pos), " \
		+ "math.type(list[2].pos), math.type(n), math.type(c)}, ' ')"
	# 数の書き方は LuaJIT（AviUtl2）と同じ（5.0 は "5"）。小数か整数かは math.type で確かめる。
	var expected := "1 true 2 1.5 y 16711680 255 nil 16777215 true 1 2.5 5 4 1 65280 2 255 0 nil 1 乙 float float float float integer integer"
	_lua(source, saved, expression, expected, "保存した値の型")
	_lua(source, _json(saved), expression, expected, "JSON を往復した後の型")


func _blocks() -> void:
	var source := "@一\n--track0:T,0,100,1\nobj.ox = obj.track0\n@二\n--track0:T,0,100,2\nobj.ox = obj.track0 + 100"
	var saved := {"track0": 50.0, "@一": {"track0": 30.0}, "@二": {"track0": 5.0}}
	var item := _item(source, saved)
	_check(_pose_of(item).x == 990.0, "区切りの選択が無ければ最初の区切りの値")
	saved["@"] = "二"
	_check(_pose_of(item).x == 1065.0, "切り替えた区切りの値")
	saved["@"] = "一"
	_check(_pose_of(item).x == 990.0, "戻すと値も戻る")
	saved["@"] = "無い"
	_check(_pose_of(item).x == 990.0, "無い名前は最初の区切り")
	_check(saved["track0"] == 50.0, "直下の値は消さない")
	var loaded: Dictionary = _json(item)
	loaded.script_values["@"] = "二"
	_check(_pose_of(loaded).x == 1065.0, "JSON の後の区切り")
