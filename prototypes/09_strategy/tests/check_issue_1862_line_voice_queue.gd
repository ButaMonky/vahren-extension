extends SceneTree
# 台詞の声を1人ずつ順に鳴らす列（#1862）。音は鳴らさず、鳴らした順と鳴っているかを手で動かして確かめる。
const Queue := preload("res://scripts/line_voice_queue.gd")

var failed := 0
var played: Array[String] = []
var alive := {}   # 声の番号 → 鳴っているか


func check(ok: bool, what: String) -> void:
	if ok:
		print("OK ", what)
	else:
		failed += 1
		print("NG ", what)


func _initialize() -> void:
	var q := Queue.new(func(v: String) -> int:
			played.append(v)
			alive[played.size() - 1] = true
			return played.size() - 1,
		func(n: int) -> bool: return bool(alive.get(n, false)))
	q.add(1, "a1")
	check(played == ["a1"], "空なら、すぐ鳴らす")
	q.add(2, "b1")
	q.add(3, "c1")
	check(played.size() == 1 and q.waiting_count() == 2, "鳴っている間は、ほかの人の声を待たせる（同時に鳴らさない）")
	q.add(1, "a2")
	check(q.waiting_count() == 2 and played.size() == 1, "鳴っている人の新しい声は足さない")
	q.add(2, "b2")
	check(q.waiting_count() == 2, "待っている人の新しい声は、待っている声と入れ替える（2人目を足さない）")
	q.add(4, "d1")
	q.add(5, "e1")
	check(q.waiting_count() == Queue.MAX_WAITING, "待てるのは %d 人まで" % Queue.MAX_WAITING)
	q.update()
	check(played.size() == 1, "鳴っている間は次へ進まない")
	alive[0] = false
	q.update()
	check(played == ["a1", "b2"] and q.speaking_unit() == 2, "鳴り終わったら、待っていた次の人（入れ替えた声）を鳴らす")
	alive[1] = false
	q.update()
	alive[2] = false
	q.update()
	check(played == ["a1", "b2", "c1", "d1"], "待った順に1人ずつ鳴らす")
	alive[3] = false
	q.update()
	check(q.speaking_unit() == -1 and q.waiting_count() == 0, "全部鳴り終われば空")
	var q2 := Queue.new(func(_v: String) -> int: return -1, func(_n: int) -> bool: return false)
	q2.add(1, "x")
	check(q2.speaking_unit() == -1 and q2.waiting_count() == 0, "鳴らせない声（登録の無い声）は列に残らない")
	q.add(9, "")
	check(q.speaking_unit() == -1, "声の無い台詞は何もしない")
	q.add(7, "g1")
	q.add(8, "h1")
	q.clear()
	check(q.speaking_unit() == -1 and q.waiting_count() == 0, "やり直しで列を空にする")
	print("failed ", failed)
	quit(1 if failed > 0 else 0)
