# スクリプト制御の「画素の係」（#2673 段階3a）。画面なしで動く。
# obj.getpixel・putpixel・copypixel が読み書きする画素は、Lua の中ではなくここ（Godot 側・CPU）が持つ。
# Lua は pixel_open・pixel_read・pixel_put などを Callable として呼ぶだけ（cutscene_script_control.gd の DRIVER）。
#   1. バッファの番号：0＝obj、1＝frm、2＝tmp、3〜18＝cache、19＝multiobject の控え。
#   2. 1回の文の間の記憶（セッション）：バッファごとに「今の中身 cur」「差分 diff」「印 mask」を持つ。
#      cur は下地に差分を重ねた今の絵。diff は書いた所の色、mask は書いた所が 255。どれも RGBA8 の並び（透明度を掛けない色）。
#   3. 店（Store）：読み戻しの記憶（GPU にしか無い下地を前のコマの絵で補う）と、1コマに出せる差分の量の数え。
#      canvas ごとの店は 3c で作る。3a は既定の店だけ。
#   4. 差分の出し方：pixel_snapshot が番号（pic）を返し、finish() が {pic → hash} と {hash → 絵} を返す。
# 上限と決まりは docs/codex/tasks/ISSUE-2673-stage3-pixel.md の 3.3〜3.4・4.3。
extends RefCounted

const Assets := preload("cutscene_script_assets.gd")

# 1回の文で持てる画素の合計・店の1コマの合計・1つの絵の縦横の上限。
const PIXEL_LIMIT := 8388608
const SIDE_LIMIT := 4096
# 読み戻しの記憶の個数と、使われなかった物を捨てるまでのコマ数。
const STORE_ENTRIES := 16
const STORE_STALE_FRAMES := 120
# 描くコマごとに読み戻せる個数（画素の上限は PIXEL_LIMIT と同じ）。
const READ_COUNT_LIMIT := 8
# 同じ警告を覚えておく数の上限。
const WARN_LIMIT := 256
# 控え（multiobject 用）の番号。
const SAVE_SLOT := 19
# 受け渡し札の1回の文での枚数の上限。
const TOKEN_LIMIT := 8
const SLOT_COUNT := 20


# 1つのバッファの中身。
class Buf extends RefCounted:
	var w := 0
	var h := 0
	# 今の中身（下地に差分を重ねた絵）。
	var cur := PackedByteArray()
	var diff := PackedByteArray()
	var mask := PackedByteArray()
	# 前に差分を出してから書いたか。
	var dirty := false
	# 前に出した差分の番号（0 は無し）。
	var last_pic := 0
	# 上限に数えた画素の数（捨てるときに返す）。
	var cost := 0


# 読み戻しの記憶と1コマの枠の持ち主。canvas ごとに1つ持つ（3c）。
class Store extends RefCounted:
	# 鍵（文字） → {image, hash, pixels, used}。作った順に並ぶ（先頭が一番古い）。
	var memory := {}
	var pixels := 0
	# 新しい読み戻しが届いた印（3.6）。立った瞬間に landed を出す（canvas は _process が止まっていても採時し直せる）。
	var arrived := false
	signal landed
	# 1コマの枠：その時刻の印と、物の鍵 → 差分の画素の数。
	var frame_stamp := ""
	var frame_used := {}
	# 読み戻しを待っている物の鍵（pixel_open が 3 を返した物。届くか、読めないと決まるまで）。canvas の seek ごとに空にする。
	var pending := {}
	# 描くコマ（Engine.get_frames_drawn）ごとの読み戻しの枠：そのコマの番号・個数・画素の数。
	var read_frame := -1
	var read_count := 0
	var read_pixels := 0
	# 枠を超えたことを物ごとに1回だけ知らせる。
	var over_logged := {}

	static func key_of(object_key: String, index: int, w: int, h: int) -> String:
		return "%s|%d|%d|%d" % [object_key, index, w, h]

	# 読み戻した絵を覚える。中身が前と違えば「届いた」印を立てる。
	func remember(object_key: String, index: int, image: Image) -> void:
		if image == null or image.is_empty():
			return
		var rgba := image
		if rgba.get_format() != Image.FORMAT_RGBA8:
			rgba = image.duplicate()
			rgba.convert(Image.FORMAT_RGBA8)
		var key := key_of(object_key, index, rgba.get_width(), rgba.get_height())
		var content_hash := hash(rgba.get_data())
		var count := rgba.get_width() * rgba.get_height()
		pending.erase(key)
		if memory.has(key):
			if int(memory[key].hash) != content_hash:
				arrived = true
			pixels -= int(memory[key].pixels)
			memory.erase(key)
		else:
			arrived = true
		_sweep()
		while not memory.is_empty() and (memory.size() >= STORE_ENTRIES or pixels + count > PIXEL_LIMIT):
			var oldest: Variant = memory.keys()[0]
			pixels -= int(memory[oldest].pixels)
			memory.erase(oldest)
		memory[key] = {"image": rgba, "hash": content_hash, "pixels": count, "used": Engine.get_frames_drawn()}
		pixels += count
		if arrived:
			landed.emit()

	# 記憶の絵（無ければ null）。大きさが違えば「無い」。
	func lookup(object_key: String, index: int, w: int, h: int) -> Image:
		var key := key_of(object_key, index, w, h)
		if not memory.has(key):
			return null
		memory[key].used = Engine.get_frames_drawn()
		return memory[key].image

	# 120 コマ使われなかった物を捨てる。
	func _sweep() -> void:
		var now := Engine.get_frames_drawn()
		for key: Variant in memory.keys():
			if now - int(memory[key].used) > STORE_STALE_FRAMES:
				pixels -= int(memory[key].pixels)
				memory.erase(key)

	# 描き手が読み戻す前に聞く：このコマの枠（8 個・8,388,608 画素）に入るなら真（数に入れる）。
	# 入らなければ偽にして、待ちを外し、物ごとに1回ログを出す。
	func allow_read(object_key: String, index: int, w: int, h: int) -> bool:
		var now := Engine.get_frames_drawn()
		if read_frame != now:
			read_frame = now
			read_count = 0
			read_pixels = 0
		if read_count >= READ_COUNT_LIMIT or read_pixels + w * h > PIXEL_LIMIT:
			pending.erase(key_of(object_key, index, w, h))
			if not over_logged.has(object_key):
				if over_logged.size() >= WARN_LIMIT:
					over_logged.clear()
				over_logged[object_key] = true
				print("[スクリプト制御] 1コマに読み戻せる量（%d 個・%d 画素）を超えたので、この物の画素の読み戻しはしません" % [READ_COUNT_LIMIT, PIXEL_LIMIT])
			return false
		read_count += 1
		read_pixels += w * h
		return true

	# 読み戻しが届かないと決まった物（読む子画面が無い・読めない・大きさ違い）の待ちを外す。外さないと settled() が次の seek まで偽のまま。
	func fail(object_key: String, index: int, w: int, h: int) -> void:
		pending.erase(key_of(object_key, index, w, h))

	# 非同期で届いた読み戻し（RGBA8 の並び）。店（RefCounted）に束縛するので、描き手が先に解放されても安全。大きさが合わなければ待ちを外して捨てる。
	func receive(data: PackedByteArray, object_key: String, index: int, w: int, h: int) -> void:
		if w <= 0 or h <= 0 or data.size() != w * h * 4:
			fail(object_key, index, w, h)
			return
		remember(object_key, index, Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data))

	# 画面の大きさの絵（下の絵、3d）の非同期の読み戻し。from の大きさで届くので、w×h に最近傍で拡大・縮小してから覚える。
	func receive_scaled(data: PackedByteArray, object_key: String, index: int, from_w: int, from_h: int, w: int, h: int) -> void:
		if from_w <= 0 or from_h <= 0 or data.size() != from_w * from_h * 4:
			fail(object_key, index, w, h)
			return
		var image := Image.create_from_data(from_w, from_h, false, Image.FORMAT_RGBA8, data)
		if from_w != w or from_h != h:
			image.resize(w, h, Image.INTERPOLATE_NEAREST)
		remember(object_key, index, image)

	# 落ち着いたか：読み戻しを待っている物も、届いて採時し直す前の物も無い。
	func settled() -> bool:
		return pending.is_empty() and not arrived

	# 全部捨てる（canvas の present で呼ぶ）。
	func clear() -> void:
		memory.clear()
		pixels = 0
		arrived = false
		pending.clear()
		read_frame = -1
		read_count = 0
		read_pixels = 0
		over_logged.clear()
		frame_stamp = ""
		frame_used.clear()

	func count() -> int:
		return memory.size()


# 画面なしの試験と、canvas の外で採時したときに使う店。
static var _default_store: Store = null
# Cuts.sample の間だけ canvas が入れる店（無ければ既定）。
static var _use_store: Store = null

# ---- 1回の文の記憶（セッション） ----
static var _active := false
static var _key := ""
static var _stamp := ""
static var _store: Store = null
static var _slots: Array = []
static var _snaps := {}
static var _next_pic := 1
static var _used := 0
# 1文の中で札から入れた画素の合計（置き換えで _used が戻っても減らさない。仕事量の上限）。
static var _put_work := 0
static var _readbacks := 0
# 受け渡し札（getpixeldata、3e）：{data, w, h, fmt}。1回の文で TOKEN_LIMIT 枚まで。文の終わりで捨てる。
static var _tokens: Array = []
static var _touched := false
# 画素の記憶を作った回数（画素の関数を呼ばない文では増えない。試験用）。
static var _sessions_made := 0
# 出した警告（物の鍵＋種類で1回だけ。試験用に中身も見られる）。
static var _warned := {}
static var warnings: Array = []


# ---- 店 ----
static func default_store() -> Store:
	if _default_store == null:
		_default_store = Store.new()
	return _default_store


# canvas が自分の店を入れる（null で既定の店に戻す）。
static func use(store: Store) -> void:
	_use_store = store


# 今使っている店（canvas が use で入れた店。無ければ既定の店）。描き手に渡す段が覚える。
static func current_store() -> Store:
	return _use_store if _use_store != null else default_store()


# 試験用：物の鍵と番号で既定（今使っている）店の読み戻しの記憶に直接入れる。
static func remember(object_key: String, index: int, image: Image) -> void:
	var store := _use_store if _use_store != null else default_store()
	store.remember(object_key, index, image)


# 試験用：画素の係の状態を初期に戻す（既定の店・警告の記録・文の記憶）。
static func reset_for_tests() -> void:
	default_store().clear()
	_use_store = null
	_warned.clear()
	warnings.clear()
	_end_session()


# 画素の記憶を作った回数（試験用）。
static func sessions_made() -> int:
	return _sessions_made


# 今の文で開いているバッファの数（試験用）。
static func open_count() -> int:
	var n := 0
	for slot: Variant in _slots:
		if slot != null:
			n += 1
	return n


# ---- 文の始まりと終わり ----
# ScriptControl.run が Lua を動かす前に呼ぶ。記憶は最初の pixel_open で作る（ここでは覚えるだけ）。
static func begin(object_key: String, store: Store = null, stamp: String = "") -> void:
	_end_session()
	_active = true
	_key = object_key
	_stamp = stamp
	_store = store if store != null else (_use_store if _use_store != null else default_store())


# 文を閉じ、結果に載せる物を返す。必ず記憶を空にする。
# 返す形：{pics: {pic → hash}, dims: {pic → [w, h]}, tables: {hash → {image, mask, w, h}}, over: bool}。
# 画素の関数を使わなかった文では空の辞書を返す。
static func finish() -> Dictionary:
	var result := {}
	if _active and not _snaps.is_empty():
		result = _collect()
	_end_session()
	return result


static func _end_session() -> void:
	_active = false
	_key = ""
	_stamp = ""
	_store = null
	if _touched:
		_slots.clear()
		_snaps.clear()
		_next_pic = 1
		_used = 0
		_put_work = 0
		_readbacks = 0
		_tokens.clear()
		_touched = false


# 差分の絵を作り、1コマの枠に収まるか数える。
static func _collect() -> Dictionary:
	var pics := {}
	var dims := {}
	var tables := {}
	var total := 0
	for pic: int in _snaps:
		var snap: Dictionary = _snaps[pic]
		total += int(snap.w) * int(snap.h)
		var content := [snap.w, snap.h, hash(snap.diff), hash(snap.mask)]
		var content_hash := hash(content)
		# 32ビットの hash が重なっても別の絵を出さない：大きさ・バイト数が違えば hash をずらす。
		while tables.has(content_hash) and not _same_shape(tables[content_hash], snap):
			content_hash += 1
		if not tables.has(content_hash):
			tables[content_hash] = {"image": Image.create_from_data(int(snap.w), int(snap.h), false, Image.FORMAT_RGBA8, snap.diff),
				"mask": Image.create_from_data(int(snap.w), int(snap.h), false, Image.FORMAT_R8, snap.mask),
				"w": int(snap.w), "h": int(snap.h)}
		pics[pic] = content_hash
		dims[pic] = [int(snap.w), int(snap.h)]
	var over := false
	var store := _store
	if store != null:
		if store.frame_stamp != _stamp:
			store.frame_stamp = _stamp
			store.frame_used.clear()
		var others := 0
		for other: Variant in store.frame_used:
			if other != _key:
				others += int(store.frame_used[other])
		if others + total > PIXEL_LIMIT:
			over = true
			store.frame_used.erase(_key)
			_warn("frame", "1コマに出せる画素の絵の量を超えたので、この物の画素の書き込みは見えません")
		else:
			store.frame_used[_key] = total
	if over:
		return {"over": true, "pics": {}, "dims": {}, "tables": {}}
	return {"over": false, "pics": pics, "dims": dims, "tables": tables}


static func _same_shape(table: Dictionary, snap: Dictionary) -> bool:
	return int(table.w) == int(snap.w) and int(table.h) == int(snap.h)


# ---- 警告（物ごとに1回） ----
static func _warn(kind: String, text: String) -> void:
	var line := "%s|%s" % [_key, kind]
	if _warned.has(line):
		return
	if _warned.size() >= WARN_LIMIT:
		_warned.clear()
	_warned[line] = true
	if warnings.size() < 256:
		warnings.append(text)
	print("[スクリプト制御] ", text)


# Lua から：種類の番号で警告を出す（2＝途中の差分を出せない）。
static func pixel_warn(code: Variant) -> void:
	if int(code) == 2:
		_warn("midway", "画素の差分を途中で出せないので、文の最後にまとめます")


# ---- 座標・数の読み取り ----
# 座標の数（小数は切り捨て）。数でない・大きすぎるときは -1（範囲外と同じ）。
static func _coord(v: Variant) -> int:
	if v is int:
		return v
	if v is float:
		var f: float = v
		if f != f or absf(f) > 1.0e9:
			return -1
		return floori(f)
	return -1


static func _num(v: Variant, fallback: float) -> float:
	if v is int or v is float:
		var f: float = v
		if f != f:
			return fallback
		return f
	return fallback


static func _slot(idx: Variant) -> Buf:
	if not _touched:
		return null
	var i: int = idx
	if i < 0 or i >= _slots.size():
		return null
	return _slots[i]


# ---- 開く・捨てる・写す ----
# 下地を作る。戻り値：1＝CPU で作れた、2＝前のコマの読み戻しを使った、3＝読み戻しがまだ無い（透明）、0＝作れない。
static func pixel_open(idx: Variant, base: Variant, w: Variant, h: Variant) -> int:
	if not _active:
		return 0
	var i := int(idx)
	var width := _coord(w)
	var height := _coord(h)
	if i < 0 or i >= SLOT_COUNT or width < 1 or height < 1:
		return 0
	if width > SIDE_LIMIT or height > SIDE_LIMIT:
		_warn("open", "画素の関数で扱える絵は縦横 %d までです" % SIDE_LIMIT)
		return 0
	_prepare()
	if _slots[i] != null:
		pixel_drop(i)
	var cost := width * height * 2
	if _used + cost > PIXEL_LIMIT:
		_warn("open", "画素の関数で持てる量（%d 画素）を超えたので開けません" % PIXEL_LIMIT)
		return 0
	var kind := str(_at(base, 1))
	var status := 1
	var bytes := PackedByteArray()
	match kind:
		"clear":
			bytes = _clear_bytes(width, height, int(_num(_at(base, 4), -1.0)))
		"image":
			bytes = _fit(Assets.pixel_image(str(_at(base, 2))), width, height)
		"figure":
			var args := []
			for n in range(2, 8):
				args.append(_at(base, n))
			# 図形の引数は 0 から名前・色・大きさ・線の幅・角丸・縦横比（欠けた物は既定値になる）。
			bytes = _fit(Assets.pixel_figure(_figure_args(args)), width, height)
		"movie":
			bytes = _fit(Assets.pixel_movie(str(_at(base, 2)), _num(_at(base, 3), 0.0), int(_num(_at(base, 4), -1.0))), width, height)
		"gpu":
			var found: Image = _store.lookup(_key, _readbacks, width, height) if _store != null else null
			if found != null:
				status = 2
				bytes = found.get_data()
			else:
				status = 3
				if _store != null:
					_store.pending[Store.key_of(_key, _readbacks, width, height)] = true
				bytes = _clear_bytes(width, height, -1)
			_readbacks += 1
		_:
			bytes = _clear_bytes(width, height, -1)
	_make(i, width, height, bytes, cost)
	return status


# 図形の引数（Lua の表は欠けた所が null）を、Assets.figure_ref が読む形（数は float）にそろえる。
static func _figure_args(args: Array) -> Array:
	var result := []
	for k in args.size():
		var v: Variant = args[k]
		if k == 0:
			result.append(str(v) if v != null else "")
		elif v is int or v is float:
			result.append(v)
		else:
			break
	return result


static func _prepare() -> void:
	if not _touched:
		_touched = true
		_sessions_made += 1
		_slots.clear()
		_slots.resize(SLOT_COUNT)


static func _make(i: int, w: int, h: int, bytes: PackedByteArray, cost: int) -> void:
	var b := Buf.new()
	b.w = w
	b.h = h
	b.cur = bytes
	b.cost = cost
	if i != SAVE_SLOT:
		b.diff.resize(w * h * 4)
		b.mask.resize(w * h)
	_slots[i] = b
	_used += cost


# 色（0xRRGGBB、-1 なら透明）で埋めた RGBA8 の並び。
static func _clear_bytes(w: int, h: int, color: int) -> PackedByteArray:
	var image := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	if color >= 0:
		image.fill(Color(((color >> 16) & 255) / 255.0, ((color >> 8) & 255) / 255.0, (color & 255) / 255.0, 1.0))
	return image.get_data()


# 絵を w×h に合わせた RGBA8 の並びにする（左上を合わせて、はみ出しは切り、足りない所は透明）。null なら透明。
static func _fit(image: Image, w: int, h: int) -> PackedByteArray:
	if image == null or image.is_empty():
		return _clear_bytes(w, h, -1)
	if image.get_width() == w and image.get_height() == h:
		return image.get_data()
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var rect := Rect2i(0, 0, mini(w, image.get_width()), mini(h, image.get_height()))
	out.blit_rect(image, rect, Vector2i.ZERO)
	return out.get_data()


# Lua の表（配列か 1 からの番号を鍵にした辞書）の i 番目（1 から）。無ければ null。
static func _at(table: Variant, i: int) -> Variant:
	if table is Array:
		return table[i - 1] if i >= 1 and i <= table.size() else null
	if table is Dictionary:
		if table.has(i):
			return table[i]
		return table.get(float(i))
	return null


# バッファを捨てる。
static func pixel_drop(idx: Variant) -> void:
	var b := _slot(idx)
	if b == null:
		return
	_used -= b.cost
	_slots[int(idx)] = null


# 元（開いている）の今の中身を、先の下地にする。先の古い中身は捨てる。戻り値：1＝できた、0＝できない。
static func pixel_clone(dst: Variant, src: Variant) -> int:
	var from := _slot(src)
	if from == null:
		return 0
	var to := int(dst)
	if to < 0 or to >= SLOT_COUNT:
		return 0
	if _slots[to] != null:
		pixel_drop(to)
	var cost := from.w * from.h * (1 if to == SAVE_SLOT else 2)
	if _used + cost > PIXEL_LIMIT:
		_warn("open", "画素の関数で持てる量（%d 画素）を超えたので写せません" % PIXEL_LIMIT)
		return 0
	# Godot 4 の Packed 配列は参照で渡るので、写すときは複製する。
	_make(to, from.w, from.h, from.cur.duplicate(), cost)
	return 1


# 差分を出すとき：番号（pic、1 から）を返す。last が偽（文の途中）なら写しを取り、上限に入らなければ 0。
# 前に出してから書いていなければ写さず前と同じ番号を返す。last が真（文の最後）は上限に数えない。
static func pixel_snapshot(idx: Variant, last: Variant) -> int:
	var b := _slot(idx)
	if b == null or idx == SAVE_SLOT:
		return 0
	if not b.dirty and b.last_pic > 0 and _snaps.has(b.last_pic):
		return b.last_pic
	if not bool(last):
		var cost := b.w * b.h
		if _used + cost > PIXEL_LIMIT:
			return 0
		_used += cost
	var pic := _next_pic
	_next_pic += 1
	# Packed 配列は参照で渡るので、文の途中の写しは複製する（このあと書き足されても写しは変わらない）。
	# 文の最後は、このあと書かないのでそのまま渡す。
	if bool(last):
		_snaps[pic] = {"diff": b.diff, "mask": b.mask, "w": b.w, "h": b.h}
	else:
		_snaps[pic] = {"diff": b.diff.duplicate(), "mask": b.mask.duplicate(), "w": b.w, "h": b.h}
	b.dirty = false
	b.last_pic = pic
	return pic


# 前に出してから書いた所があるか（1＝ある）。開いていなければ 0。
static func pixel_pending(idx: Variant) -> int:
	var b := _slot(idx)
	return 1 if b != null and b.dirty else 0


# ---- 輪郭（#2673 段階7） ----
# 輪郭の点は、1回の呼び出しで合計この数まで。
const OUTLINE_POINT_LIMIT := 4096
# 輪郭を取れる絵の画素の数（画面いっぱいの絵まで。ざらざらの絵でも1回 0.2 秒ほどに収める）。
const OUTLINE_PIXEL_LIMIT := 1920 * 1080


# 不透明度が threshold（0〜254、既定 127）より濃い所を囲む線。戻り値：[[x1, y1, x2, y2, …], …]（絵の中心が 0,0）。
# tolerance：線を粗くまとめる幅（画素、0.5〜100、既定 1）。内側の穴の線は出ない。
# idx が負の時は、回数の上限を超えた知らせだけを出す。
static func pixel_outline(idx: Variant, threshold: Variant, tolerance: Variant) -> Array:
	if int(_num(idx, -1.0)) < 0:
		_warn("outline_calls", "outline.get は1回の文で 4 回までです")
		return []
	var b := _slot(idx)
	if b == null:
		return []
	if b.w * b.h > OUTLINE_PIXEL_LIMIT:
		_warn("outline_size", "outline.get で扱える絵は %d 画素（1920×1080）までです" % OUTLINE_PIXEL_LIMIT)
		return []
	var image := Image.create_from_data(b.w, b.h, false, Image.FORMAT_RGBA8, b.cur)
	var mask := BitMap.new()
	mask.create_from_image_alpha(image, clampf(_num(threshold, 127.0), 0.0, 254.0) / 255.0)
	var out := []
	var total := 0
	var half := Vector2(b.w, b.h) / 2.0
	for loop: PackedVector2Array in mask.opaque_to_polygons(Rect2i(0, 0, b.w, b.h), clampf(_num(tolerance, 1.0), 0.5, 100.0)):
		if total + loop.size() > OUTLINE_POINT_LIMIT:
			# 入り切らない線だけ飛ばし、後ろの小さい線は出す。
			_warn("outline_points", "輪郭の点は %d 個までです（入り切らない線は出ません）" % OUTLINE_POINT_LIMIT)
			continue
		total += loop.size()
		var flat := []
		for point: Vector2 in loop:
			flat.append(point.x - half.x)
			flat.append(point.y - half.y)
		out.append(flat)
	return out


# ---- 読む・書く ----
# 1画素（0xAARRGGBB、透明度を掛けない色）。範囲外は 0。開いていなければ -1。
static func pixel_read(idx: Variant, x: Variant, y: Variant) -> int:
	var b := _slot(idx)
	if b == null:
		return -1
	var xi := _coord(x)
	var yi := _coord(y)
	if xi < 0 or yi < 0 or xi >= b.w or yi >= b.h:
		return 0
	var p := (yi * b.w + xi) * 4
	return (b.cur[p + 3] << 24) | (b.cur[p] << 16) | (b.cur[p + 1] << 8) | b.cur[p + 2]


# 種類に合わせた値から 0xAARRGGBB を作って書く。type：1＝col、2＝rgb、3＝yc。blend：-1＝置き換え、0〜3。
# 戻り値：開いていなければ -1、範囲外なら 0、書いたら 1。
static func pixel_put(idx: Variant, x: Variant, y: Variant, type: Variant, a1: Variant, a2: Variant, a3: Variant,
		a4: Variant, blend: Variant) -> int:
	var b := _slot(idx)
	if b == null:
		return -1
	var xi := _coord(x)
	var yi := _coord(y)
	if xi < 0 or yi < 0 or xi >= b.w or yi >= b.h:
		return 0
	_store_pixel(b, yi * b.w + xi, _argb_of(int(type), a1, a2, a3, a4), int(blend))
	return 1


static func pixel_write(idx: Variant, x: Variant, y: Variant, argb: Variant, blend: Variant) -> int:
	var b := _slot(idx)
	if b == null:
		return -1
	var xi := _coord(x)
	var yi := _coord(y)
	if xi < 0 or yi < 0 or xi >= b.w or yi >= b.h:
		return 0
	_store_pixel(b, yi * b.w + xi, int(_num(argb, 0.0)), int(blend))
	return 1


# 読む先の1画素を書く先へ写す。どちらかが開いていなければ -1。
static func pixel_copy(dst: Variant, dx: Variant, dy: Variant, src: Variant, sx: Variant, sy: Variant, blend: Variant) -> int:
	var to := _slot(dst)
	var from := _slot(src)
	if to == null or from == null:
		return -1
	var dxi := _coord(dx)
	var dyi := _coord(dy)
	var sxi := _coord(sx)
	var syi := _coord(sy)
	if dxi < 0 or dyi < 0 or dxi >= to.w or dyi >= to.h:
		return 0
	var argb := 0
	if sxi >= 0 and syi >= 0 and sxi < from.w and syi < from.h:
		var p := (syi * from.w + sxi) * 4
		argb = (from.cur[p + 3] << 24) | (from.cur[p] << 16) | (from.cur[p + 1] << 8) | from.cur[p + 2]
	_store_pixel(to, dyi * to.w + dxi, argb, int(blend))
	return 1


# 型ごとの値を 0xAARRGGBB にする（4.2）。範囲外の値は範囲に収める。
static func _argb_of(type: int, a1: Variant, a2: Variant, a3: Variant, a4: Variant) -> int:
	var r := 0
	var g := 0
	var bl := 0
	var a := 255
	if type == 2:
		r = clampi(roundi(_num(a1, 0.0)), 0, 255)
		g = clampi(roundi(_num(a2, 0.0)), 0, 255)
		bl = clampi(roundi(_num(a3, 0.0)), 0, 255)
		a = clampi(roundi(_num(a4, 255.0)), 0, 255)
	elif type == 3:
		# yc の逆変換（r・g・b は 0〜255。y 0〜4096、cb・cr −2048〜2048、a 0〜4096）。
		var k := 255.0 / 4096.0
		var y := _num(a1, 0.0) * k
		var cb := _num(a2, 0.0) * k
		var cr := _num(a3, 0.0) * k
		r = clampi(roundi(y + 1.402 * cr), 0, 255)
		g = clampi(roundi(y - 0.344136 * cb - 0.714136 * cr), 0, 255)
		bl = clampi(roundi(y + 1.772 * cb), 0, 255)
		a = clampi(roundi(_num(a4, 4096.0) * k), 0, 255)
	else:
		var c := clampi(int(_num(a1, 0.0)), 0, 0xffffff)
		r = (c >> 16) & 255
		g = (c >> 8) & 255
		bl = c & 255
		a = clampi(roundi(clampf(_num(a2, 1.0), 0.0, 1.0) * 255.0), 0, 255)
	return (a << 24) | (r << 16) | (g << 8) | bl


# 合成（4.3）して今の中身と差分に書く。blend：-1＝置き換え、0＝通常、1＝加算、2＝減算、3＝乗算。
static func _store_pixel(b: Buf, i: int, argb: int, blend: int) -> void:
	var p := i * 4
	var sa := (argb >> 24) & 255
	var sr := (argb >> 16) & 255
	var sg := (argb >> 8) & 255
	var sb := argb & 255
	if blend >= 0 and blend <= 3:
		var da := b.cur[p + 3]
		var fa := sa / 255.0
		var dr: float = b.cur[p] / 255.0
		var dg: float = b.cur[p + 1] / 255.0
		var db: float = b.cur[p + 2] / 255.0
		var s := Vector3(sr, sg, sb) / 255.0
		var d := Vector3(dr, dg, db)
		var out := Vector3.ZERO
		var oa := float(da)
		if blend == 0:
			var ga := da / 255.0
			var total := fa + ga * (1.0 - fa)
			if total <= 0.0:
				sr = 0
				sg = 0
				sb = 0
				oa = 0.0
			else:
				out = (s * fa + d * ga * (1.0 - fa)) / total
				oa = total * 255.0
		elif blend == 1:
			out = d + s * fa
		elif blend == 2:
			out = d - s * fa
		else:
			out = Vector3.ONE * (1.0 - fa) + s * fa
			out = Vector3(d.x * out.x, d.y * out.y, d.z * out.z)
		if oa > 0.0 or blend != 0:
			sr = clampi(roundi(out.x * 255.0), 0, 255)
			sg = clampi(roundi(out.y * 255.0), 0, 255)
			sb = clampi(roundi(out.z * 255.0), 0, 255)
		sa = clampi(roundi(oa), 0, 255)
	b.cur[p] = sr
	b.cur[p + 1] = sg
	b.cur[p + 2] = sb
	b.cur[p + 3] = sa
	b.diff[p] = sr
	b.diff[p + 1] = sg
	b.diff[p + 2] = sb
	b.diff[p + 3] = sa
	b.mask[i] = 255
	b.dirty = true


# ---- 受け渡し札（getpixeldata・putpixeldata、3e） ----
# 札は「今の中身の写し」を Godot 側に置き、Lua には番号だけを返す（Lua は中身を見られない）。1回の文の中だけ有効。
# 写しの画素は文の上限（_used）に数える。戻り値は札の番号（1〜8）に幅・高さを詰めた整数：札 | 幅 << 8 | 高さ << 24。0 は失敗。
# fmt：0＝rgba、1＝bgra（写しの並びはそのまま持ち、形式の違いは putpixeldata の入れ替えで扱う）。
static func pixel_data_get(idx: Variant, fmt: Variant) -> int:
	var b := _slot(idx)
	if b == null or int(idx) == SAVE_SLOT or _tokens.size() >= TOKEN_LIMIT:
		return 0
	var cost := b.w * b.h
	if _used + cost > PIXEL_LIMIT:
		_warn("data", "画素の関数で持てる量（%d 画素）を超えたので受け渡し札を作れません" % PIXEL_LIMIT)
		return 0
	_used += cost
	# Packed 配列は参照で渡るので複製する（このあと書かれても札は変わらない）。
	_tokens.append({"data": b.cur.duplicate(), "w": b.w, "h": b.h, "fmt": int(fmt)})
	return _tokens.size() | (b.w << 8) | (b.h << 24)


# 札の中身で、バッファを新しい中身にする（下地は札の写し、書いた所は全部）。
# w・h は札の大きさ以下に収める。frm（idx 1）は画面と同じ大きさのときだけ。札が無効・上限超え・大きさ違いは 0 を返し何も変えない。
# 戻り値：幅 | 高さ << 16（0 は失敗）。
static func pixel_data_put(idx: Variant, token: Variant, w: Variant, h: Variant, fmt: Variant) -> int:
	if not _active or not _touched:
		return 0
	# Lua の数は Godot へ float で届く。
	var i := _coord(idx)
	var n := _coord(token)
	if i < 0 or i >= SAVE_SLOT:
		return 0
	if n < 1 or n > _tokens.size():
		return 0
	var tok: Dictionary = _tokens[n - 1]
	var width := _coord(w)
	var height := _coord(h)
	if width < 1 or height < 1:
		return 0
	width = mini(width, int(tok.w))
	height = mini(height, int(tok.h))
	if i == 1 and (width != 1920 or height != 1080):
		return 0
	var cost := width * height * 2
	var old := _slots[i] as Buf
	if _used - (old.cost if old != null else 0) + cost > PIXEL_LIMIT:
		_warn("data", "画素の関数で持てる量（%d 画素）を超えたので札を入れられません" % PIXEL_LIMIT)
		return 0
	if _put_work + cost > PIXEL_LIMIT:
		_warn("data", "1文で札から入れられる量（%d 画素）を超えたので入れられません" % PIXEL_LIMIT)
		return 0
	_put_work += cost
	var bytes := _fit(Image.create_from_data(int(tok.w), int(tok.h), false, Image.FORMAT_RGBA8, tok.data), width, height)
	if int(fmt) != int(tok.fmt):
		bytes = _swap_red_blue(bytes)
	if old != null:
		pixel_drop(i)
	_make(i, width, height, bytes, cost)
	var b: Buf = _slots[i]
	b.diff = bytes.duplicate()
	b.mask.fill(255)
	b.dirty = true
	return width | (height << 16)


# RGBA8 の並びの赤と青を入れ替える（4 バイトを 1 つの整数として扱う）。
static func _swap_red_blue(bytes: PackedByteArray) -> PackedByteArray:
	var ints := bytes.to_int32_array()
	for k in ints.size():
		var v: int = ints[k]
		ints[k] = (v & -16711936) | ((v & 255) << 16) | ((v >> 16) & 255)
	return ints.to_byte_array()
