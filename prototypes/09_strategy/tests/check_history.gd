# history.gd（元に戻す・やり直しの記録）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行：<godot> --headless --path prototypes/09_strategy --script res://tests/check_history.gd
# 全部通れば最後に「履歴の試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const History := preload("res://scripts/editor/history.gd")

var ok := 0
var ng := 0
var value := 0          # 試験で変える値
var log_lines: Array[String] = []
var changed_count := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


# 値を v にする（undo / redo から呼ばれる）
func set_value(v: int, tag: String) -> void:
	value = v
	log_lines.append(tag)


func on_changed() -> void:
	changed_count += 1


# 「値を from から to に変えた」という記録を足す（変更はもう済んでいる前提）
func push_change(h, label: String, from: int, to: int) -> void:
	value = to
	h.push(label, set_value.bind(from, "undo:" + label), set_value.bind(to, "redo:" + label))


func _init() -> void:
	var h = History.new()
	h.changed.connect(on_changed)

	# 空のとき
	check("空：元に戻せない", h.undo(), false)
	check("空：やり直せない", h.redo(), false)
	check("空：数", [h.undo_count(), h.redo_count()], [0, 0])
	check("空：名前", [h.undo_label(), h.redo_label()], ["", ""])

	# 足す・元に戻す・やり直す
	push_change(h, "A", 0, 1)
	push_change(h, "B", 1, 2)
	check("足した後の数", [h.undo_count(), h.redo_count(), value], [2, 0, 2])
	check("いちばん新しい名前", h.undo_label(), "B")
	check("元に戻す1", [h.undo(), value, h.undo_count(), h.redo_count()], [true, 1, 1, 1])
	check("やり直しの名前", h.redo_label(), "B")
	check("元に戻す2", [h.undo(), value, h.undo_count(), h.redo_count()], [true, 0, 0, 2])
	check("やり直す1", [h.redo(), value], [true, 1])
	check("やり直す2", [h.redo(), value, h.undo_count(), h.redo_count()], [true, 2, 2, 0])
	check("呼ばれた順", log_lines, ["undo:B", "undo:A", "redo:A", "redo:B"])

	# 新しく足すと、やり直しは消える
	h.undo()
	push_change(h, "C", 1, 5)
	check("足すとやり直しが消える", [h.undo_count(), h.redo_count(), h.undo_label()], [2, 0, "C"])

	# 上限：古いものから捨てる
	var h2 = History.new()
	h2.max_steps = 3
	for i in 5:
		push_change(h2, "S%d" % i, i, i + 1)
	check("上限で古いものを捨てる", [h2.undo_count(), h2.undo_label()], [3, "S4"])
	h2.undo(); h2.undo(); h2.undo()
	check("上限：3回で尽きる", [h2.undo(), value], [false, 2])

	# truncate：数を指定して新しい方を捨てる（台本の記録の取り消しで使う）
	var h3 = History.new()
	push_change(h3, "T0", 0, 1)
	var mark: int = h3.undo_count()
	push_change(h3, "T1", 1, 2)
	push_change(h3, "T2", 2, 3)
	h3.undo()
	value = 1               # 呼び出し側が自分で元の状態に戻した、という想定
	log_lines.clear()
	h3.truncate(mark)
	check("truncate 後の数", [h3.undo_count(), h3.redo_count(), h3.undo_label()], [1, 0, "T0"])
	check("truncate は関数を呼ばない", log_lines, [])
	check("truncate の後も元に戻せる", [h3.undo(), value], [true, 0])
	h3.truncate(10)
	check("今より大きい数の truncate は何もしない", h3.undo_count(), 0)

	# clear
	push_change(h, "D", 5, 6)
	h.clear()
	check("clear", [h.undo_count(), h.redo_count(), h.undo(), h.redo()], [0, 0, false, false])

	# changed の合図：push / undo / redo / clear / truncate のたびに1回（何も起きなかったときは出さない）
	var h4 = History.new()
	h4.changed.connect(on_changed)
	changed_count = 0
	push_change(h4, "E", 0, 1)   # 1
	h4.undo()                     # 2
	h4.undo()                     # 何も起きない
	h4.redo()                     # 3
	h4.redo()                     # 何も起きない
	h4.truncate(0)                # 4
	h4.clear()                    # 5
	check("changed の回数", changed_count, 5)

	# 元に戻す途中で、さらに記録を足そうとしても入らない（壊れないため）
	var h5 = History.new()
	var inner := func() -> void:
		value = 0
		h5.push("中", func() -> void: pass, func() -> void: pass)
	value = 1
	h5.push("外", inner, func() -> void: value = 1)
	h5.undo()
	check("元に戻す途中の push は無視", [h5.undo_count(), h5.redo_count()], [0, 1])

	h5.clear()

	print("履歴の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
