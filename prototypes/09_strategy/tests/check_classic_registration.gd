extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)

func _initialize() -> void:
	var b := BattleNative.new()
	var t := b.add_unit_type({})
	var a := b.add_classic_part({"func": 2})
	var skill := b.add_classic_skill(a)
	check(b.set_unit_type_classic_skill(t,skill,0,0),"初期登録")
	var dest := b.add_classic_part({"func": 2})
	check(b.set_classic_part_next(a,0,PackedInt32Array([dest])),"固定部品を追加")
	check(not b.set_classic_part_next(a,0,PackedInt32Array([dest+1])),"未追加の番号を拒否")
	check(b.set_unit_type_classic_skill(t,skill,0,0),"再登録")
	var lua := b.add_classic_lua_graph("temporary",[{"func": 2}],[])
	check(lua == dest+1 and b.set_classic_part_next(a,0,PackedInt32Array([lua])),"一時部品を接続")
	check(b.set_unit_type_classic_skill(t,skill,0,0),"一時部品あり")
	b.begin(3196)
	check(not b.set_unit_type_classic_skill(t,skill,0,0),"一時部品の消滅後に再検査")
	check(not b.set_unit_type_classic_skill(t,skill,0,0),"拒否後も再検査")
	check(b.set_classic_part_next(a,0,PackedInt32Array([dest])),"接続の修復")
	check(b.set_unit_type_classic_skill(t,skill,0,0),"修復後の登録")
	check(b.set_classic_part_next(dest,0,PackedInt32Array([a])),"循環参照を許可")
	check(b.set_unit_type_classic_skill(t,skill,0,0),"循環後の登録")
	print("check_classic_registration: ",failures," failed")
	quit(int(failures>0))
