# 原作式の技（kind "classic"）の保存の形・欄の表・検査（docs/codex/tasks/CLASSIC-SKILL.md、#1492）。
# 技は「部品」（原作の弾1つぶん）の木。数値は原作の単位（px・コマ・%）のまま持つ。
# 欄の表 FIELDS はエディター・「Lua で書くと」・検査が同じものを使う。
extends RefCounted

const UnitStats := preload("res://scripts/unit_stats.gd")
const KIND := "classic"
const PARTS_MAX := 256
const NOTE_MAX := 200
const NAME_MAX := 48
const REF_MAX := 32
const CHAIN_REF_MAX := 128  # #2327 反復指定を展開した原作順の候補数。部品自体の上限は変更しない。
const NUMBER_LIMIT := 1000000.0

# 欄の型：
# num＝数、bool＝真偽、text＝文字、refs＝部品を指す名前の配列、str＝威力の元、
# func＝技の働き、mixed＝数・真偽・文字のどれか（原作で書き方が複数ある欄）。
const FUNCS := ["sword", "missile", "heal", "summon", "status", "charge"]
# 働きなし（#2288）：原作で func を書かない・読めない名前のときの 0。原作の dat を移すとき変換ツールが書く。
# FUNCS の並びは C++ の番号（1〜6）なので、別に持つ（C++ では 0）。
const FUNC_NONE := "none"
const STR_TYPES := ["attack", "magic", "attack_magic", "attack_dext", "magic_dext", "fix"]

# [欄, 日本語の名前, 型, 段階, 一行の説明]
const FIELDS := [
	# 段階2 基本
	["func", "働き", "func", 2, "sword＝隣の敵へ、missile＝弾、heal＝回復、summon＝召喚、status＝能力の変化、charge＝突撃（歩いて溜め、前の敵へ使う。#1929）。none＝働きなし（原作で func を書かない技。直接は使えず、連鎖で出ると弾として動く。#2288）。書かなければ missile"],
	["attr", "属性", "text", 2, "受け手の耐性を引く属性の名前（空なら属性なし）"],
	["str", "威力の元", "str", 2, "どの能力の何%で攻撃するか（例：攻撃の100%）"],
	["str_ratio", "混ぜる割合（%）", "num", 2, "混合威力の第1能力の係数。第2能力は200から引いた値。省略・100なら両方の和、0なら第2能力だけを2倍、200なら第1能力だけを2倍"],
	["damage", "当たり始め（コマ）", "mixed", 2, "このコマから当たる。−1＝当たるがダメージなし、−2以下＝当たらない（演出だけ）"],
	["range", "射程（px）", "num", 2, "弾が進める距離。これを超えると消える"],
	["range_min", "最短距離（px）", "num", 2, "目標がこれより近いと使わない"],
	["check", "使う距離（px）", "num", 2, "目標がこの距離以内なら技を使う"],
	["speed", "弾の速さ（px/コマ）", "num", 2, "0なら止まったまま"],
	["w", "幅（px）", "num", 2, "絵と当たりの四角の幅"],
	["h", "高さ（px）", "num", 2, "絵と当たりの四角の高さ"],
	["a", "不透明度", "num", 2, "0〜255。原作式の連鎖では初期値0以下は255"],
	["time", "続く時間（コマ）", "num", 2, "このコマ数で消える"],
	["homing", "追いかける", "mixed", 2, "目標へ向きを変えながら飛ぶ（1コマの度。on＝すぐ向き直る、origin＝撃ち手へ戻る。速さ 0 なら撃ち手にくっつく：fix＝ずれを保つ、hold＝撃ち手の向きへ）"],
	["bom", "範囲に当たる", "bool", 2, "当たりの四角の中の全員に当たる"],
	["mp", "使う魔力", "num", 2, "足りないと使えない"],
	["image", "絵", "text", 2, "弾の絵の名前"],
	["icon", "アイコン", "text", 2, "技の一覧に出す絵"],
	["sound", "音", "text", 2, "出すときに鳴らす効果音（音の設定の sounds の ID。連射でも1回）"],
	["msg", "せりふ", "text", 2, "使うときの言葉。「台詞@声の ID」で声も鳴らす（$ は改行）"],
	["center", "中心から出す", "mixed", 2, "撃ち手の中心から出す（end＝終わりの位置）"],
	["far", "近いと使わない", "bool", 2, "原作の far。range_min が 0 なら 1px にする（中心が重なるほど近いと使わない。原作 0x59D02F）"],
	["force_fire", "必ず撃つ", "bool", 2, "射線に味方がいても撃つ"],
	# 段階2 当たり方
	["hard", "貫通の間隔（コマ）", "mixed", 2, "0なら当たると消える。1以上ならこのコマごとに当たり直す"],
	["hard2", "魔法貫通の強さ", "mixed", 2, "相殺のとき、強さが相手より上なら一方的に打ち消して進む（on＝1）"],
	["onehit", "1回だけ当たる", "bool", 2, "当たったら消える"],
	["knock", "吹き飛ばし（px）", "num", 2, "当たって倒れなかった相手を、この px だけ動かす（負は引き寄せる）。動く間は行動しない"],
	["knock_power", "吹き飛ばしの強さ", "num", 2, "0〜この数の乱数が相手の no_knock（兵種の欄）以上なら吹き飛ぶ"],
	["knock_speed", "吹き飛ばす速さ", "num", 2, "1秒に動く px（100 なら 1コマに 1px）。0 は既定の 400。負の数は1コマに大きく（体の半径ずつ）動く"],
	["slow_per", "使った後の歩く速さ（%）", "mixed", 2, "撃ち手がしばらくこの割合で歩く（既定 75。off＝遅くしない、on＝止まる）"],
	["slow_time", "遅くなる回数（行動の回）", "mixed", 2, "技を使った後、この回数の行動のあいだ遅くなる（既定 1）"],
	["attack_us", "当たる相手", "num", 2, "1＝敵でなく味方、2＝反対の側にも、4＝自分にも（足して書く）。7 は自分だけ"],
	["send_target", "目標を次へ渡す", "bool", 2, "次の部品へ今の目標を渡し、その目標の方へ向けて出す（原作 0x54DFC8）"],
	["add", "付ける状態・呼ぶ兵種", "text", 2, "毒・麻痺などの名前（並べてもよい）。func summon では呼ぶ兵種の ID"],
	["add2", "付ける状態その2・呼ぶ兵種の候補", "text", 2, "func summon では呼ぶ兵種の候補（カンマ区切り。next_order なら順に、でなければ1体ごとにランダム）"],
	["add_per", "状態の確率（%）", "num", 2, ""],
	# 段階2 つなぎ
	["next", "次の部品", "refs", 2, "当たったとき（または下の時に）出す部品"],
	["next2", "次の部品その2", "refs", 2, ""],
	["next3", "次の部品その3", "refs", 2, ""],
	["next4", "次の部品その4", "refs", 2, ""],
	["next_first", "最初に出す", "bool", 2, "次の部品を当たったときでなく最初のコマに出す"],
	["next_last", "終わりに出す", "bool", 2, "次の部品を消えるときに出す"],
	["next_interval", "出す間隔（コマ）", "num", 2, "このコマごとに次の部品を出す"],
	["vt_chain", "通常弾の後続を原作順に選ぶ", "bool", 2, "未接触のnext4を優先し、次にnext3全件、next先頭、next2の1枠。next_orderはnext2に適用"],
	["vt_blank", "後続の空き枠", "bool", 2, "原作順で選択した時に発生せず、その回の残りを打ち切る移植用の部品"],
	["next_order", "順番に出す", "bool", 2, "次の部品を並べた順に1つずつ出す"],
	["pair_next", "一緒に出す部品", "refs", 2, ""],
	["joint_skill", "つなぎ専用", "bool", 2, "つなぎの部品。当たりを調べず（damage −3）、消えるときに次の部品を全部出し（next_last）、次の部品へ今の目標を渡す（原作 0x59F73B、#2051）。人材の技の一覧には出さず、ほかの部品から呼ばれるだけ"],
	["just_next", "すぐ次の部品", "refs", 2, ""],
	["gun_delay", "使い直しの待ち", "mixed", 2, "名前*回数。同じ名前の技は、技を使う回がこの回数たつまで使えない"],
	["delay", "使った後の待ち（コマ）", "num", 2, ""],
	# 段階2 弾の出し方
	["rush", "連射の数", "num", 2, "1回に出す弾の数"],
	["rush_interval", "連射の間隔（コマ）", "num", 2, "書かない・0 は 5（原作と同じ）。−1 で同じコマに全部出す"],
	["rush_degree", "連射の角度（度）", "num", 2, "1発ごとにずらす角度"],
	["rush_random_degree", "連射の角度のばらつき（度）", "num", 2, ""],
	["d360", "向きに合わせて回す", "bool", 2, "飛ぶ向きに合わせて絵を回す"],
	["d360_adj", "回す角度のずれ", "num", 2, "d360 で回すとき足す角度（度。＋は画面の反時計回り。原作 0x54D5C1）"],
	["start_degree", "撃つ角度（度）", "num", 2, ""],
	["start_random_degree", "撃つ角度のばらつき（度）", "num", 2, ""],
	["start_degree_type", "角度の基準", "num", 2, "0＝乱数で左右（既定）、1＝そのまま、2＝逆、3＝奇数発目は逆、4＝画面の向き、5＝±の乱数、6＝左向きなら逆、7＝撃ち手の向き"],
	["random_space", "狙う点のばらつき（px）", "num", 2, "狙う点を、半径 random_space_min〜この数の輪の中の乱数の所へずらす（1発ごと）"],
	["random_space_min", "ばらつきの最小（px）", "num", 2, ""],
	["wait_time", "出るまでの待ち（コマ）", "num", 2, ""],
	["wait_time2", "待ちの下限（コマ）", "num", 2, "0 でなければ、弾の待ちを wait_time2〜wait_time の乱数にする"],
	["offset", "相殺", "mixed", 2, "相殺できる相手の属性・武器の名前の一覧。on＝相殺されるだけ。書かなければ相殺しない・されない"],
	["offset_attr", "武器の名前（相殺用）", "text", 2, "相手の offset に書く名前。ふつうは技の名前"],
	["origin", "元の位置から出す", "mixed", 2, ""],
	# 段階3 回復
	["allfunc", "全員に効く", "bool", 3, "回復が届く範囲の傷ついた味方全員に効く（random_space_min より近い人は除く）"],
	# 段階4 動きの型
	["movetype", "動きの型", "text", 4, "省略＝まっすぐ、drop＝目標に落ちる（speed が負なら上がる）、throw＝放物線で投げる、arc＝半円で飛ぶ、circle＝撃ち手のまわりを回る、swing＝撃ち手を軸に振る"],
	["drop_degree", "落ちる角度（度）", "num", 4, "drop の落ちてくる向きを真上からずらす（見た目だけ）"],
	["drop_degree2", "落ちる向きの乱数の端", "num", 4, "0 でなければ drop_degree〜これの乱数を1発ごとに使う（原作 0x549AF4）"],
	["slide", "撃ち手が滑る距離（px）", "num", 4, "技を使ったとき撃ち手が滑る。正＝目標の側、負＝反対。slide_stamp が無ければ元の所へ戻る"],
	["slide_speed", "滑る速さ", "num", 4, "原作の数（100 なら 1コマに 1px、#2049）。sword・status は既定の速さ（4px/コマ）に掛ける %。省略・0 は既定の 4px/コマ"],
	["slide_delay", "滑り始めの遅れ（コマ）", "num", 4, ""],
	["slide_stamp", "滑った先に留まる", "mixed", 4, "on なら戻らない（行けない所に当たったら戻る）"],
	["follow", "先頭の弾について行く", "mixed", 4, "rush の2発目からが先頭の弾の後ろに並んで進む。数なら間（px）"],
	["forward", "近づきながら使う", "bool", 4, "技を使いながら目標へ近づく"],
	["height", "高さ", "num", 4, "drop＝落ち始めの高さ（px）、throw＝距離に対する山の高さ（%、省略は50）、arc＝山を高くする（%）、circle＝1周ごとに伸びる半径（px）"],
	["circle_radius", "回る半径（px）", "num", 4, "circle の始めの半径。省略は32"],
	["circle_spin", "回る向き", "num", 4, "circle：1＝左回り、2＝右回り、省略＝ランダム"],
	["throw_max", "山の高さの上限（px）", "num", 4, "throw の山の高さの上限。省略は160"],
	["yorozu", "補足の設定", "text", 4, "名前*数の並び。type＝回る向き、radius＝回る半径、thm＝山の高さの上限（その欄が無いときに使う）。ほかの名前は保存だけ"],
	["wave", "波のように進む", "text", 4, "数・on*数＝左右に90度まで振る、free*数＝自由に曲がる（数は1コマの角度×100）。interval・hold・oneside・fix・min・max・rotate も書ける"],
	["wave_rotate", "波の向きに絵を回す", "mixed", 4, "見た目だけ"],
	["ground", "地面に置く", "mixed", 4, "見た目（#1689）"],
	["collision", "相殺されたときの部品", "refs", 4, "この弾が相殺されて消えるときに、その所から出す部品"],
	["homing2", "向きを直す強さ（度）", "num", 4, "start_degree でずらした向きから、目標へ1コマにこの角度まで直す。向きが合ったらまっすぐ"],
	["start_degree_fix", "向きを直し始めるコマ", "num", 4, "homing2 で向きを直し始めるまでのコマ数（原作 0x54D03F）"],
	["start_degree_turnunit", "撃ち手を向ける", "bool", 4, "弾を出すとき撃ち手を弾の向きへ向ける（原作 0x548C65）"],
	["exp_per", "当てたときの経験値", "mixed", 4, "off＝入らない、on＝そのまま、数＝その %（原作 0x551E50）"],
	["send_image_degree", "絵の向きへ次を出す", "bool", 4, "次の部品を、rotate で回った絵の角度の向きへ出す（原作 0x54DFA2）"],
	# 段階4 見た目
	["resize_interval", "大きさを変える間隔（コマ）", "num", 4, ""],
	["resize_a", "不透明度の変化", "num", 4, ""],
	["resize_w", "幅の変化", "num", 4, ""],
	["resize_h", "高さの変化", "num", 4, ""],
	["resize_s", "速さの変化", "num", 4, "1回に足す速さ（px/コマ）"],
	["resize_x", "幅の変化（別名）", "num", 4, "resize_w と同じ（0 でなければこちらが勝つ。原作 0x59D7E1）"],
	["resize_y", "高さの変化（別名）", "num", 4, "resize_h と同じ（0 でなければこちらが勝つ）"],
	["resize_start", "変化の始まり（コマ）", "num", 4, ""],
	["resize_reverse", "変化を折り返す（コマ）", "mixed", 4, "このコマ数ごとに増やす・減らすを入れ替える"],
	["resize_w_start", "幅の変化の始まり（コマ）", "num", 4, ""],
	["resize_w_min", "幅の下限", "num", 4, ""],
	["resize_w_max", "幅の上限", "num", 4, ""],
	["resize_h_start", "高さの変化の始まり（コマ）", "num", 4, ""],
	["resize_h_min", "高さの下限", "num", 4, ""],
	["resize_h_max", "高さの上限", "num", 4, ""],
	["resize_x_start", "幅の変化の始まり（別名）", "num", 4, "resize_w_start と同じ（0 でなければこちらが勝つ。原作 0x59E007）"],
	["resize_x_min", "幅の下限（別名）", "num", 4, "resize_w_min と同じ（0 でなければこちらが勝つ。原作 0x59E571）"],
	["resize_x_max", "幅の上限（別名）", "num", 4, "resize_w_max と同じ（0 でなければこちらが勝つ。原作 0x59E2AD）"],
	["resize_y_start", "高さの変化の始まり（別名）", "num", 4, "resize_h_start と同じ"],
	["resize_y_min", "高さの下限（別名）", "num", 4, "resize_h_min と同じ"],
	["resize_y_max", "高さの上限（別名）", "num", 4, "resize_h_max と同じ"],
	["resize_a_start", "不透明度の変化の始まり（コマ）", "num", 4, ""],
	["resize_a_min", "不透明度の下限", "num", 4, ""],
	["resize_a_max", "不透明度の上限", "num", 4, ""],
	["resize_s_start", "速さの変化の始まり（コマ）", "num", 4, ""],
	["resize_s_min", "速さの下限", "num", 4, ""],
	["resize_s_max", "速さの上限", "num", 4, ""],
	["anime", "コマ送りの枚数", "mixed", 4, ""],
	["anime_interval", "コマ送りの間隔（コマ）", "num", 4, "書かなければ 4"],
	["bright", "光らせる", "mixed", 4, "加算で描く"],
	["vt_draw", "原作の描画分類", "bool", 4, "接地と描画順を区別し、brightは画像に色を足してから背景と合成する"],
	["opening_summon", "開幕に動員する", "bool", 4, "未召喚時に無消費の動員を優先。gun_delay を持ち next_last で next3 の召喚1件に続く入口に指定する"],
	["color", "色", "text", 4, "赤,緑,青"],
	["rotate", "回す速さ", "mixed", 4, ""],
	["alpha_butt", "根元の不透明度（%）", "num", 4, "回転前の下辺。現在の不透明度に掛ける。省略100%"],
	["alpha_tip", "先の不透明度（%）", "num", 4, "回転前の上辺。現在の不透明度に掛ける。省略100%"],
	["flash", "光る", "num", 4, ""],
	["flash_image", "光の絵", "text", 4, ""],
	["shake", "画面を揺らす", "mixed", 4, ""],
	["shake_power", "揺れの幅（Ex）", "num", 4, "Ex の欄（#2103）。画面の揺れの幅（ドット）。書かなければ原作と同じ 2。強い技ほど大きくすると激しく揺れる（上限 64）"],
	["ray", "射線の色", "text", 4, "α,R,G,B（それぞれ 0〜255）。人の操作する側が撃つと、出た所から弾まで線が出る（見た目だけ）"],
	["force_ray", "どちらの側でも射線", "mixed", 4, "on なら敵が撃っても射線を出す"],
	# 段階6 で戦闘で効くようになった欄（召喚 #1583・倒したとき #1587・必殺技 #1586）
	["summon_level", "召喚の強さ（%）", "num", 4, "呼んだユニットのレベル＝使い手のレベル × これ %（0 は 100%）。数は rush、上限は兵種の summon_max（既定 12）"],
	["afterdeath", "倒したときの部品", "refs", 4, "この部品で相手を倒したとき、撃ち手から倒した所へ向けて出す部品（1発だけ。飛び道具として動く）"],
	["afterdeath_kind", "倒したときの部品の相手", "num", 4, "0＝普通のユニットだけ、1＝召喚物でも出す、2＝物でも出す、3＝両方"],
	["afterhit", "当たったときの部品", "refs", 4, "この部品が当たって相手が倒れなかったとき、撃ち手から当たった相手へ向けて出す部品。倒れたときは「倒したときの部品」のほう"],
	["special", "必殺技", "mixed", 4, "on＝1回の戦闘で1回、数＝その回数（100 以上は何回でも）。テスト編成の攻撃AIが自動なら相手との距離や密集度、慎重ならHP半分未満で判断。直接召喚はHP制限なし"],
	["cutin", "カットイン", "mixed", 4, "使った人の一枚絵（cutin_picture）を画面に出す。type・y・zoom・stop（出ている間は戦闘を止める）・wake_time・slide・trans・alpha・inflate を「名前*数」で並べる（#1923）"],
	["cutin_picture", "カットインの一枚絵", "text", 4, "カットインに出す絵のファイル（原作の picture@人。書き出しが人ごとに入れる）"],
	# 段階6 大きな機能（保存だけ。動きは後の段階）
	["type", "変化の種類", "mixed", 6, ""],
	["value", "変化の量", "mixed", 6, ""],
	["add_all", "全員に付ける", "mixed", 6, ""],
	["picture", "一枚絵", "text", 6, ""],
]

# 部品の欄ではない、部品の側の決まった欄。
const PART_META := ["note", "vt_d360_hitbox", "vt_fixed_power", "vt_child_foot_anchor", "vt_direct_owner_foot_anchor", "vt_ray_gradient", "vt_alpha_absolute_age", "vt_native_anime_clock", "vt_contact_before_finish", "vt_drop_selected_stat", "vt_sound_at_wait_end", "vt_status_single_pick"]

static var _by_key := {}


static func field(key: String) -> Array:
	if _by_key.is_empty():
		for row: Array in FIELDS:
			_by_key[row[0]] = row
	return _by_key.get(key, [])


static func is_classic(skill: Variant) -> bool:
	return skill is Dictionary and skill.get("kind") == KIND


# 部品の名前：英数字と _、1〜48 文字。
static func valid_part_name(name: Variant) -> bool:
	if not name is String or name.is_empty() or name.length() > NAME_MAX:
		return false
	for c: String in name:
		if not (c == "_" or (c >= "0" and c <= "9") or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z")):
			return false
	return true


# 部品を指す名前：同じ技の部品名、または「技ID#部品名」。
static func split_ref(ref: String) -> PackedStringArray:
	var at := ref.find("#")
	if at < 0:
		return PackedStringArray(["", ref])
	return PackedStringArray([ref.substr(0, at), ref.substr(at + 1)])


# 技の形だけを確かめる（ほかの技を見ない）。問題が無ければ空の文字。
static func shape_problem(skill: Dictionary) -> String:
	var parts: Variant = skill.get("parts")
	if not parts is Dictionary or parts.is_empty():
		return "部品（parts）が1つもありません。"
	if parts.size() > PARTS_MAX:
		return "部品は %d 個までです。" % PARTS_MAX
	var entry: Variant = skill.get("entry")
	if not entry is String or not parts.has(entry):
		return "入口の部品（entry）が部品の中にありません。"
	for name: Variant in parts:
		if not valid_part_name(name):
			return "部品の名前「%s」は英数字と _ の %d 文字以内にしてください。" % [str(name), NAME_MAX]
		var part: Variant = parts[name]
		if not part is Dictionary:
			return "部品「%s」の形を確認してください。" % name
		var problem := part_problem(part)
		if not problem.is_empty():
			return "部品「%s」　%s" % [name, problem]
	return ""


# 部品1つの欄を確かめる。知らない欄は誤りにしない（unknown_fields で知らせ、保存では残す）。
static func part_problem(part: Dictionary) -> String:
	var note: Variant = part.get("note", "")
	if not note is String or note.length() > NOTE_MAX:
		return "説明（note）は %d 文字以内の文字にしてください。" % NOTE_MAX
	if part.has("vt_contact_before_finish") and not part["vt_contact_before_finish"] is bool:
		return "vt_contact_before_finish must be a boolean."
	if part.has("vt_drop_selected_stat") and not part["vt_drop_selected_stat"] is bool:
		return "vt_drop_selected_stat must be a boolean."
	for key: Variant in part:
		if not key is String or key in PART_META:
			continue
		var row := field(key)
		if row.is_empty():
			continue
		if not _value_ok(part[key], String(row[2]), reference_limit(part, key), key):
			return "欄「%s」（%s）の値を確認してください。" % [row[1], key]
	return ""


static func reference_limit(part: Dictionary, key: String) -> int:
	return CHAIN_REF_MAX if key in ["next2", "next3"] and is_same(part.get("vt_chain"), true) else REF_MAX


static func _value_ok(value: Variant, kind: String, limit := REF_MAX, key := "") -> bool:
	match kind:
		"num":
			return number_ok(value, key)
		"bool":
			return value is bool
		"text":
			return value is String
		"mixed":
			return value is bool or value is String or _number(value)
		"func":
			return value is String and (value in FUNCS or value == FUNC_NONE)
		"refs":
			if not value is Array or value.is_empty() or value.size() > limit:
				return false
			for ref: Variant in value:
				if not ref is String or ref.is_empty():
					return false
			return true
		"str":
			return str_problem(value).is_empty()
	return false


# 吹き飛ばしの強さは耐性との抽選値。共通上限で落とすと耐性100万に勝てなくなる。
# 戦闘側の上限に合わせる。他の数値欄や参照数の上限は変えない。
static func number_ok(value: Variant, key: String) -> bool:
	if key == "knock_power":
		return (value is int or value is float) and is_finite(float(value)) and float(value) >= -1 and float(value) <= 100000000
	return _number(value)


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= NUMBER_LIMIT


# 威力の元：{"type": "attack", "pct": 100}（BATTLE-VT-COMBAT.md と同じ形）。
static func str_problem(value: Variant) -> String:
	if not value is Dictionary:
		return "威力の元は {\"type\": …, \"pct\": …} の形にしてください。"
	if not value.get("type") is String or not value.type in STR_TYPES:
		return "威力の元の種類を確認してください。"
	if not _number(value.get("pct")):
		return "威力の元の%を確認してください。"
	return ""


# 部品を指す名前を、ほかの技も見て確かめる。skills は作品の battle_skills 全体。
# shape_problem が空のとき（形が正しいとき）だけ呼ぶこと。
static func reference_problem(skill: Dictionary, skills: Dictionary) -> String:
	var parts: Dictionary = skill.get("parts", {})
	for name: String in parts:
		var part: Dictionary = parts[name]
		for key: String in part:
			var row := field(key)
			if row.is_empty() or row[2] != "refs":
				continue
			for ref: String in part[key]:
				var pieces := split_ref(ref)
				if ref.begins_with("#"):
					return "部品「%s」の「%s」の「%s」は「技ID#部品名」の技IDが空です。" % [name, row[1], ref]
				if pieces[0].is_empty():
					if not parts.has(pieces[1]):
						return "部品「%s」の「%s」が指す部品「%s」がありません。" % [name, row[1], ref]
					continue
				var other: Variant = skills.get(pieces[0])
				if not is_classic(other) or not other.get("parts") is Dictionary or not other.parts.has(pieces[1]):
					return "部品「%s」の「%s」が指す「%s」（別の技の部品）がありません。" % [name, row[1], ref]
	return ""


# 表に無い欄の一覧（「部品名.欄」の形、名前の順）。読み込みで警告に使う。
static func unknown_fields(skill: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var parts: Variant = skill.get("parts")
	if not parts is Dictionary:
		return found
	for name: Variant in parts:
		if not parts[name] is Dictionary:
			continue
		for key: Variant in parts[name]:
			if key is String and not key in PART_META and field(key).is_empty():
				found.append("%s.%s" % [name, key])
	found.sort()
	return found


# ---------- カットイン（#1923） ----------
# 原作の cutin（"type*1,y*50,zoom*500,stop" の並び）を読む（原作 Vahren.exe 0x4210A0 と同じ既定値）。
#   type：0＝その場で大きくなりながら出る、1・2＝画面の横から滑り込む、3＝下の隅から出る。
#   y：画面の高さの %（絵の真ん中）。書かなければ下に付ける。zoom：絵の大きさの %。
#   stop：出ている間は戦闘を止める。wake_time：出てから留まるコマ（既定 20、1 以上）。
#   slide：滑る速さ（px／コマ、既定 50、type 2 は 40）。trans：濃くなる速さ（既定 8、type 1・2 は 10）。alpha：濃さ（既定 255）。
#   inflate（infrate も同じ）：大きくなる割合（%）。phantom（fantom）：残像の数（25 まで。表示は仮）。nopic：絵を出さない。
# 文字でなければ空の辞書。
static func cutin_options(value: Variant) -> Dictionary:
	if not value is String:
		return {}
	var text := String(value).strip_edges()
	if text.is_empty() or text == "@" or text == "off":
		return {}
	var raw := {}
	for item in text.split(",", false):
		var pair := item.strip_edges().split("*", false)
		if pair.is_empty():
			continue
		raw[pair[0].strip_edges()] = float(pair[1]) if pair.size() > 1 and pair[1].strip_edges().is_valid_float() else 1.0
	var type := clampi(int(raw.get("type", 0)), 0, 3)
	var out := {
		"type": type,
		"stop": raw.has("stop"),
		"nopic": raw.has("nopic"),
		"wake_time": maxi(1, int(raw.get("wake_time", 20))),
		"alpha": clampi(int(raw.get("alpha", 255)), 0, 255),
		"phantom": clampi(int(raw.get("phantom", raw.get("fantom", 5))), 0, 25),
		"zoom": float(raw.get("zoom", 100)) * 0.01,
		"slide": maxf(1.0, float(raw.get("slide", 40 if type == 2 else 50))),
		"trans": maxi(1, int(raw.get("trans", 10 if type == 1 or type == 2 else 8))),
		"inflate": float(raw.get("inflate", raw.get("infrate", 0))) * 0.01,
	}
	if type == 3:
		out["phantom"] = 0
	# 暗黙の既定値は表示に反映せず、既存作品の見た目を変えない。
	if int(out.phantom) >= 1 and int(out.phantom) <= 3 and (raw.has("phantom") or raw.has("fantom")):
		out["phantom_visible"] = int(out.phantom)
	if raw.has("y"):
		out["y"] = float(raw["y"]) * 0.01
	return out


# ---------- 戦闘へ渡す形（#1493 段階2） ----------
# 部品を指す欄と C++ の一覧の番号（ClassicNextList と同じ順）。
const NEXT_LISTS := ["next", "next2", "next3", "next4", "pair_next", "just_next", "collision", "afterdeath", "afterhit"]
# C++ の add_classic_part にそのまま渡す数・真偽の欄（段階2で効くもの）。
const NATIVE_NUMBERS := ["damage", "range", "range_min", "check", "speed", "w", "h", "time", "homing", "hard",
	"wait_time", "next_interval", "rush", "rush_interval", "rush_degree", "rush_random_degree", "start_degree",
	"start_random_degree", "mp", "delay", "gun_delay", "random_space_min", "random_space", "wait_time2", "start_degree_type", "start_degree_fix", "a", "height", "drop_degree", "drop_degree2", "homing2",
	"circle_radius", "circle_spin", "throw_max", "resize_interval", "resize_start", "resize_reverse",
	"resize_w", "resize_w_start", "resize_w_min", "resize_w_max", "resize_h", "resize_h_start", "resize_h_min",
	"resize_h_max", "resize_a", "resize_a_start", "resize_a_min", "resize_a_max", "resize_s", "resize_s_start",
	"resize_s_min", "resize_s_max", "slide", "slide_delay", "afterdeath_kind", "summon_level",
	"knock", "knock_power", "attack_us", "d360_adj"]
const MOVETYPES := ["", "drop", "swing", "throw", "arc", "circle"]
# 滑る速さの既定（px/コマ）。C++ の既定（battle_native_classic.cpp の slide_speed）と同じ。
const SLIDE_SPEED_DEFAULT := 4.0
# 原作の yorozu の名前 → 同じ意味の欄（#1585。公開の説明：movetype circle の type・radius、throw の thm）。
const YOROZU_FIELDS := {"type": "circle_spin", "radius": "circle_radius", "thm": "throw_max"}
# 原作の homing の言葉 → 度（#1915）
const HOMING_WORDS := {"on": 180, "fix": 1810, "hold": 3610, "origin": -180, "off": 0}
const NATIVE_BOOLS := ["origin", "bom", "onehit", "next_first", "next_last", "next_order", "vt_chain", "vt_blank", "vt_d360_hitbox", "allfunc", "forward", "send_target", "joint_skill", "d360", "start_degree_turnunit", "send_image_degree"]
# 武器の名前の印（相殺用）。属性の番号（0〜255）と重ならないよう 1000 から。
const WEAPON_TAG_BASE := 1000
const PX_PER_TILE := 32.0


# 技の入口から辿れる部品を、ほかの技の部品も含めて番号を振った一覧にする（輪は同じ番号を指す）。
# 戻り値：{"entry": 0, "parts": [部品の辞書…], "next": [[部品の番号, 一覧の番号, [行き先の番号…]]…],
#          "check": px, "range_min": px, "mp": 数, "names": ["技ID#部品名"…（番号の順）]}。形や参照が誤りなら空の辞書。
# skill_id は skill 自身の技ID（「技ID#部品名」で自分を指す参照のため）。
# start_part を渡すと、入口の代わりにその部品から辿る（Lua の skill_part、#1496）。無い部品なら空の辞書。
static func resolve(skill: Dictionary, skill_id: String, skills: Dictionary, start_part := "") -> Dictionary:
	if not shape_problem(skill).is_empty() or not reference_problem(skill, skills).is_empty():
		return {}
	if not start_part.is_empty() and not skill.parts.has(start_part):
		return {}
	var order: Array[String] = []      # "技ID#部品名" を見つけた順
	var index := {}
	var start := "%s#%s" % [skill_id, skill.entry if start_part.is_empty() else start_part]
	order.append(start)
	index[start] = 0
	var cursor := 0
	var links: Array = []
	while cursor < order.size():
		var key := order[cursor]
		var pieces := split_ref(key)
		var owner_skill: Dictionary = skill if pieces[0] == skill_id else skills.get(pieces[0], {})
		var part: Dictionary = owner_skill.parts[pieces[1]]
		for list: int in NEXT_LISTS.size():
			var refs: Variant = part.get(NEXT_LISTS[list])
			if not refs is Array or refs.is_empty():
				continue
			var targets: Array[int] = []
			for ref: String in refs:
				var at := split_ref(ref)
				var full := "%s#%s" % [pieces[0] if at[0].is_empty() else at[0], at[1]]
				if not index.has(full):
					if order.size() >= PARTS_MAX:
						return {}
					index[full] = order.size()
					order.append(full)
				targets.append(int(index[full]))
			links.append([cursor, list, targets])
		cursor += 1
	var parts: Array = []
	for key: String in order:
		var pieces := split_ref(key)
		var owner_skill: Dictionary = skill if pieces[0] == skill_id else skills.get(pieces[0], {})
		var fields := _imported_first_resize(key, owner_skill.parts[pieces[1]])
		parts.append(_imported_omochi_dimensions(key, _imported_decorative_dimensions(key, _imported_warning_clock(key, _imported_zero_size(key, _imported_ray_gradient(key, fields))))))
	var entry: Dictionary = parts[0]
	return {"entry": 0, "parts": parts, "next": links, "check": float(entry.get("check", entry.get("range", 0.0))),
		"range_min": _range_min(entry), "mp": float(entry.get("mp", 0.0)), "names": order}


static func _imported_ray_gradient(ref: String, fields: Dictionary) -> Dictionary:
	# #2230: only the confirmed imported ice-gun line; other EX lines keep their look.
	if ref not in ["hk_ice_gun#ice_gun_nt1", "hk_ice_gun__mute#ice_gun_nt1"] or fields.has("vt_ray_gradient"):
		return fields
	if not is_same(fields.get("vt_draw"), true) or not is_same(fields.get("force_ray"), true) or not is_same(fields.get("d360"), true):
		return fields
	if fields.get("func") != "missile" or fields.get("ray") != "129,99,169,249" or fields.get("speed") != 20:
		return fields
	var result := fields.duplicate()
	result["vt_ray_gradient"] = true
	return result


static func _imported_zero_size(ref: String, fields: Dictionary) -> Dictionary:
	if fields.has("vt_authored_zero_size") or fields.get("func") != "missile":
		return fields
	fields = _imported_four_zero_size(ref, fields)
	if fields.has("vt_authored_zero_size") or not is_same(fields.get("d360"), true):
		return fields
	var expected: Dictionary
	var asset: String
	match ref:
		"hk_tb_whip#b_whip_pr1":
			asset = "whip_5.png"
			expected = {"w": 64, "h": 0, "resize_h": 100, "resize_h_max": 400, "resize_interval": 2, "anime": 5, "anime_interval": 2, "time": 8, "a": 220, "center": "end"}
		"hk_uho_abesan#uho_abesan_nt3_2":
			asset = "ibara0_1.png"
			expected = {"w": 32, "h": 0, "resize_h": 8, "resize_y_max": 64, "time": 20, "a": 220, "center": true, "joint_skill": true}
		_:
			return fields
	var image: Variant = fields.get("image")
	if not image is String or String(image).get_file() != asset:
		return fields
	for key: String in expected:
		var value: Variant = fields.get(key)
		if expected[key] is bool:
			if not is_same(value, expected[key]):
				return fields
		elif expected[key] is int:
			if not (value is int or value is float) or value != expected[key]:
				return fields
		elif value != expected[key]:
			return fields
	for key: String in fields:
		if key.begins_with("resize") and not expected.has(key):
			return fields
	var part := fields.duplicate()
	part["vt_authored_zero_size"] = true
	return part



# #2252: 原作寸法とEXの実画面差を確認した4参照だけ。旧2参照のd360条件は変更しない。
static func _imported_four_zero_size(ref: String, fields: Dictionary) -> Dictionary:
	var expected: Dictionary
	var asset: String
	match ref:
		"hk_b_babylon__whiteknn23#b_babylon_nt3":
			asset = "gilgamenomi3_1.png"
			expected = {"w": 0, "h": 93, "resize_w": 16, "resize_w_max": 53, "resize_h": -16, "resize_h_min": 62, "resize_interval": 1, "time": 4}
		"hk_b_babylon__whiteknn23#b_babylon_nt3b":
			asset = "gilgamenomi3_1.png"
			expected = {"w": 79, "h": 0, "resize_w": -8, "resize_w_min": 53, "resize_h": 8, "resize_h_max": 62, "resize_interval": 1, "time": 4}
		"hk_b_babylon__whiteknn23#b_babylon_nt8":
			asset = "circle_1.png"
			expected = {"w": 0, "h": 0, "resize_x": 30, "resize_y": 15, "resize_a": -15, "resize_a_start": 1, "resize_interval": 2, "time": 32}
		"hk_b_medama_n2#b_medama_nt3b_r":
			asset = "medama2_1.png"
			expected = {"w": 48, "h": 0, "resize_w": -6, "resize_w_min": 24, "resize_h": 6, "resize_h_max": 24, "resize_interval": 1, "time": 4}
		_:
			return fields
	if ref.ends_with("#b_babylon_nt8"):
		if not is_same(fields.get("d360"), true):
			return fields
	elif fields.has("d360"):
		return fields
	var image: Variant = fields.get("image")
	if not image is String or String(image).get_file() != asset or not is_same(fields.get("center"), true):
		return fields
	for key: String in ["str", "ground", "vt_draw"]:
		if fields.has(key):
			return fields
	expected["damage"] = -3
	for key: String in expected:
		var value: Variant = fields.get(key)
		if not (value is int or value is float) or value != expected[key]:
			return fields
	for key: String in fields:
		if key.begins_with("resize") and not expected.has(key):
			return fields
	var part := fields.duplicate()
	part["vt_authored_zero_size"] = true
	return part


static func _imported_omochi_dimensions(ref: String, fields: Dictionary) -> Dictionary:
	var out := fields
	if is_same(fields.get("vt_omochi_draw_size"), true):
		out = fields.duplicate()
		out.erase("vt_omochi_draw_size")
	if ref != "hk_sp_omochi#sp_omochi" or not is_same(fields.get("vt_draw"), true):
		return out
	if out.has("vt_omochi_draw_size") or fields.get("func") != "missile":
		return out
	if String(fields.get("image", "")).get_file() != "buble_4.png" or fields.get("next") != ["sp_omochi_joi"]:
		return out
	var expected := {"w": 64, "h": 64, "resize_w": 64, "resize_h": 64, "resize_interval": 3, "time": 10, "damage": -2}
	for key: String in expected:
		if fields.get(key) != expected[key]:
			return out
	for key: String in ["resize_start", "resize_w_start", "resize_h_start", "resize_reverse", "wait_time"]:
		if fields.get(key, 0) != 0:
			return out
	out = out.duplicate()
	out["vt_omochi_draw_size"] = true
	return out


static func _imported_decorative_dimensions(ref: String, fields: Dictionary) -> Dictionary:
	if is_same(fields.get("vt_decorative_dimensions"), true):
		fields = fields.duplicate()
		fields.erase("vt_decorative_dimensions")
	if ref != "hk_dtswk3_expand#dtswk3_expand_prpr1" or not is_same(fields.get("vt_draw"), true):
		return fields
	if fields.has("vt_decorative_dimensions") and not is_same(fields.get("vt_decorative_dimensions"), true):
		return fields
	if String(fields.get("image", "")).get_file() != "senaka_1.png" or fields.get("func") != "missile":
		return fields
	var expected := {"w": 64, "h": 107, "damage": -3, "time": 40,
		"resize_w": 6, "resize_h": 10, "resize_interval": 3, "resize_start": 10}
	for key: String in expected:
		if fields.get(key) != expected[key]:
			return fields
	for key: String in ["str", "offset", "next", "next2", "next3", "next4", "next_interval", "movetype"]:
		if fields.has(key):
			return fields
	for key: String in ["hard", "hard2", "resize_reverse", "wait_time"]:
		if fields.get(key, 0) != 0:
			return fields
	var out := fields.duplicate()
	out["vt_decorative_dimensions"] = true
	return out


static func _imported_warning_clock(ref: String, fields: Dictionary) -> Dictionary:
	if fields.has("vt_warning_post_range"):
		return fields
	if ref != "hk_kenri_kidan#keikoku_yaku" or not is_same(fields.get("vt_draw"), true):
		return fields
	if String(fields.get("image", "")).get_file() != "warning_1.png" or fields.get("func") != "missile":
		return fields
	var expected := {"a": 255, "damage": -3, "time": 17, "wait_time": 1, "w": 0, "h": 0,
		"resize_a": 15, "resize_a_start": 10, "resize_reverse": 26,
		"resize_w": 3, "resize_w_min": 40, "resize_w_max": 40,
		"resize_h": 2, "resize_h_min": 35, "resize_h_max": 35,
		"speed": 1.15, "resize_s": 1.05, "resize_s_start": 26, "resize_s_min": 0.1,
		"start_degree": 0, "start_degree_type": 4}
	for key: String in expected:
		if fields.get(key) != expected[key]:
			return fields
	if not fields.get("range", 0) is float and not fields.get("range", 0) is int:
		return fields
	if float(fields.get("range", 0)) <= 0:
		return fields
	var out := fields.duplicate()
	out["vt_warning_post_range"] = true
	return out


static func _imported_first_resize(ref: String, fields: Dictionary) -> Dictionary:
	# #2248: this imported decorative ice starts shrinking at activity 3 in VT.
	# EX's resize reads activity minus one. Keep all other parts and axes as-is.
	if ref != "hk_sp_subier#sp_subier":
		return fields
	if not is_same(fields.get("vt_draw"), true) or fields.get("func") != "missile" or not is_same(fields.get("next_first"), true):
		return fields
	for key: String in ["speed","offset","offset_on","attack_us","range_adjust","follow","homing","homing2","vt_d360_hitbox","vt_chain"]:
		if fields.has(key):
			return fields
	var expected := {"w": 256, "h": 256, "resize_w": -32, "resize_h": -32, "resize_interval": 3, "damage": -2, "time": 17}
	for key: String in expected:
		if fields.get(key) != expected[key]:
			return fields
	for key: String in fields:
		if key.begins_with("resize") and key not in ["resize_w", "resize_h", "resize_interval"]:
			return fields
	var part := fields.duplicate()
	part["resize_w_start"] = 2
	part["resize_h_start"] = 2
	return part


# #2232 連射の間隔（原作 0x59C889〜89E・0x59C8AF〜917）。書いていない・0・「@」は 5 コマ、
# −1・off は 0（同じコマに全部出す）、−2 以下はそのまま（戦闘側で1コマに1発）。正の数はそのまま。
static func rush_interval_value(value: Variant) -> int:
	if value is bool:
		return 5 if value else 0
	if value is String:
		var text := String(value).strip_edges()
		if text == "off":
			return 0
		if not text.is_valid_float():
			return 5
		value = float(text)
	if not (value is int or value is float) or not is_finite(float(value)):
		return 5
	var number := int(value)
	if number == 0:
		return 5
	if number == -1:
		return 0
	return clampi(number, -1000000, 1000000)


# 部品1つを C++ の add_classic_part の辞書にする。attr は属性の名前 → 番号の表で直す（無い名前は属性なし）。
static func native_part(part: Dictionary, attr_index: Dictionary, unit_index := {}) -> Dictionary:
	# func の番号。書いていなければ missile。"none"（働きなし、#2288）は 0：直接は使えず、連鎖で出たときは弾として動く。
	var func_name := String(part.get("func", "missile"))
	var out := {"func": 0 if func_name == FUNC_NONE else FUNCS.find(func_name) + 1}
	if String(part.get("func", "")) == "summon":
		_native_summon(part, unit_index, out)
	# 段階6（#1588）：wave（波のように進む）。原作の文字列を読んで C++ の欄にする。
	out.merge(wave_values(part.get("wave")))
	if _on(part.get("wave_rotate")):
		out["wave_rotate"] = true
	# 段階6（#1589）：ray（射線の色）と force_ray。見た目だけ。
	var ray := ray_color(part.get("ray"))
	if ray != 0:
		out["ray_color"] = ray
	if _on(part.get("force_ray")):
		out["force_ray"] = true
	# 段階6（#1586）：special（必殺技）。on＝1回、数＝その回数（100 以上は何回でも）、off や読めない値＝0。
	var special: Variant = part.get("special", 0)
	var times := int(special) if (special is int or special is float) and is_finite(float(special)) else (1 if _on(special) else 0)
	# 回数とHP条件は戦闘側で別々に判断する。無制限の場合も原値を残す（#2328）。
	if times > 0:
		out["special"] = mini(times, 100000)
	for key: String in NATIVE_NUMBERS:
		if part.has(key):
			out[key] = part[key]
	out["rush_interval"] = rush_interval_value(part.get("rush_interval"))
	if is_same(part.get("vt_fixed_power"), true):
		out["vt_fixed_power"] = true
	# 0x599D41。初期の a だけに適用する。resize_a によって後で透明になる場合は別。
	if is_same(part.get("vt_chain"), true) and out.has("a") and (out.a <= 0 or out.a > 255):
		out.a = 255
	# 見た目だけの部品（#2017、仮）：str も効果（add・add2・knock）も当たる相手（attack_us）も相殺（offset）も無く、
	# 当たったときに次の部品を出すことも無い弾は、当たりを調べない（damage −2 と同じ）。原作のデータでは、
	# 効果のある部品のほとんどに str があり（当たって 0 ダメージにしたい部品は str を fix*0 と書く）、
	# str の無い部品は大きな光などの演出に使われる。当たって消えると、演出が出た直後に消えてしまう。
	if not part.has("damage") and visual_only(part):
		out["damage"] = -2
	# flash（#1983）：数が正、または on なら、当たった相手の所に光を出す（見た目だけ。原作 0x551177）。
	var flash: Variant = part.get("flash")
	if ((flash is int or flash is float) and float(flash) > 0.0) or ((flash is String or flash is bool) and _on(flash)):
		out["flash_hit"] = true
	# exp_per（#1985、原作 0x59BD57）：off＝0（当てても経験値が入らない）、on＝100、数＝その %。
	var exp_per: Variant = part.get("exp_per")
	if exp_per is int or exp_per is float:
		out["exp_per"] = clampi(int(exp_per), 0, 10000)
	elif exp_per is String and String(exp_per) in ["on", "off"]:
		out["exp_per"] = 100 if exp_per == "on" else 0
	elif exp_per is bool:
		out["exp_per"] = 100 if exp_per else 0
	# rotate（#1956）：数なら絵の角度に1コマごとに足す度（send_image_degree の向きに使う）。
	var rotate: Variant = part.get("rotate")
	if (rotate is int or rotate is float) and is_finite(float(rotate)) and float(rotate) != 0.0:
		out["rotate"] = rotate
	# homing（#1915、原作 0x59B2FB）：on＝180、fix＝1810、hold＝3610、origin＝−180（度）。
	#   真偽で書いたとき（on/off を読み込みで true/false にした部品、#2194）は on＝180・off＝0。
	#   今までは数でも言葉でもないので 0（追いかけない・撃ち手にくっつかない）になっていた。
	var homing_value: Variant = part.get("homing")
	var homing_word := str(homing_value) if not homing_value is bool else ("on" if homing_value else "off")
	if HOMING_WORDS.has(homing_word):
		out["homing"] = HOMING_WORDS[homing_word]
	if str(part.get("center", "")) == "end":
		out["center_end"] = true
	var center_value: Variant = part.get("center")
	if is_same(part.get("vt_sound_at_wait_end"), true):
		out["vt_sound_at_wait_end"] = true
	if is_same(part.get("vt_child_foot_anchor"), true) and (center_value is bool and not center_value or center_value is String and center_value == "off"):
		out["vt_child_foot_anchor"] = true
	var center: Variant = part.get("center")
	if is_same(part.get("vt_direct_owner_foot_anchor"), true) and (is_same(center, false) or is_same(center, "off")):
		out["vt_direct_owner_foot_anchor"] = true
	# resize_x・resize_y（#1915、原作 0x59D7E1）：resize_w・resize_h と同じ欄の別名。0 でなければこちらが勝つ。
	for pair: Array in [["x", "w"], ["y", "h"]]:
		for suffix: String in ["", "_start", "_min", "_max"]:
			var alias: Variant = part.get("resize_%s%s" % [pair[0], suffix])
			if (alias is int or alias is float) and float(alias) != 0.0:
				out["resize_%s%s" % [pair[1], suffix]] = alias
	# 技中移動力（#1877）。原作：slow_per の off＝遅くしない（100%）、on＝止まる。slow_time の off＝遅くしない。
	var slow_per: Variant = part.get("slow_per")
	if slow_per is int or slow_per is float:
		out["slow_per"] = slow_per
	elif str(slow_per) == "off":
		out["slow_per"] = 100
	elif str(slow_per) == "on":
		out["slow_per"] = -100
	var slow_time: Variant = part.get("slow_time")
	if slow_time is int or slow_time is float:
		out["slow_time"] = slow_time
	elif str(slow_time) == "off":
		out["slow_time"] = -1
	# 当たったときの状態（#1894）。召喚では add・add2 は兵種なので見ない。
	if String(part.get("func", "")) != "summon":
		_native_status(part, attr_index, out)
	# 吹き飛ばす速さ（#1892）：原作の数 × 0.01 が 1コマに進む px。
	var knock_speed: Variant = part.get("knock_speed")
	# 0 だけ既定（原作 0x5784F5–51A）。負の数も渡す（戦闘側で1区間を1コマで進む、#2315）。
	if (knock_speed is int or knock_speed is float) and is_finite(float(knock_speed)) and float(knock_speed) != 0.0:
		out["knock_speed"] = float(knock_speed) * 0.01
	# 滑る速さ（#2049、原作 0x59ABCE・0x545032）：原作は数 × 0.01 で持つ。sword・status は既定の速さに掛ける倍率、
	# それ以外は 1コマに進む px。0・書いていないは C++ の既定（4px/コマ）。
	var slide_speed: Variant = part.get("slide_speed")
	if (slide_speed is int or slide_speed is float) and is_finite(float(slide_speed)) and float(slide_speed) > 0.0:
		var per_frame := float(slide_speed) * 0.01
		if String(part.get("func", "")) in ["sword", "status"]:
			per_frame *= SLIDE_SPEED_DEFAULT
		out["slide_speed"] = per_frame
	# 段階6（#1585）：原作の yorozu の補足（type・radius・thm）は、同じ意味の欄が無いときだけ使う。
	var extra := yorozu_values(part.get("yorozu"))
	for key: String in YOROZU_FIELDS:
		if extra.has(key) and not out.has(YOROZU_FIELDS[key]):
			out[YOROZU_FIELDS[key]] = extra[key]
	for key: String in NATIVE_BOOLS:
		if _on(part.get(key, false)):   # true・on・0 でない数（#2051：文字の on で止まらないように）
			out[key] = true
	if d360_on(part):
		out["d360"] = true   # direct＝roll は d360＝on と同じ（原作 0x59D51A、#1976）
	_native_joint(part, out)
	_native_motion(part, attr_index, out)
	# 0x54C728–49 は古い停止経過が time を超えた時に消す。通常の演出は加算後に
	# 消すため、周期・接触・後続のない地面の残像だけ最後の減光コマを補う。
	if is_same(part.get("vt_draw"), true) and str(part.get("ground","")).get_slice("*",0) == "on" and \
			out.get("time",0) > 0 and out.get("time",0) < 1000000 and out.get("speed",0) == 0 and \
			out.get("resize_a",0) < 0 and not part.has("str") and not part.has("movetype") and \
			not part.has("next_interval") and not part.has("next") and not part.has("next2") and \
			not part.has("next3") and not part.has("next4") and not _on(part.get("joint_skill")):
		out.time += 1
	if part.has("movetype"):
		out["movetype"] = maxi(0, MOVETYPES.find(String(part.movetype)))
	var power: Variant = part.get("str")
	if power is Dictionary:
		out["str_type"] = STR_TYPES.find(String(power.get("type", "attack")))
		out["str_pct"] = power.get("pct", 100)
	if part.has("str_ratio"):
		out["str_ratio"] = part.str_ratio
	if part.has("attr"):
		out["attr"] = int(attr_index.get(String(part.attr), -1))
	# 回復の部品が何を足し引きするか（#2037・回復の属性の Issue、原作 0x551490）。
	if String(part.get("func", "")) == "heal":
		var stat := heal_stat_of(part)
		if stat != HEAL_STAT_HP:
			out["stat"] = stat
	if is_same(part.get("throw_half_ellipse_visual"), true):
		out["throw_half_ellipse_visual"] = true
	if is_same(part.get("vt_warning_post_range"), true):
		out["vt_warning_post_range"] = true
	if is_same(part.get("vt_alpha_absolute_age"), true):
		out["vt_alpha_absolute_age"] = true
	if is_same(part.get("vt_drop_selected_stat"), true):
		out["vt_drop_selected_stat"] = true
	if is_same(part.get("vt_contact_before_finish"), true):
		out["vt_contact_before_finish"] = true
	return out


# ---- 回復の部品が足し引きするもの（原作 0x551490、表 0x68D420） ----
# 名前の番号：0〜10 は能力（UnitStats.STAT_NAMES）、11〜17 は状態異常の値、18 の all は状態異常の全部。
const HEAL_NAMES := ["hp", "mp", "attack", "defense", "magic", "magdef", "speed", "dext", "move", "hprec", "mprec",
		"poi", "para", "sil", "conf", "ill", "stone", "fear", "all"]
const HEAL_STAT_HP := -1               # 何も書いていない：体力を戻す（今までの扱い）
const HEAL_STAT_NOTHING := 19          # 表に無い名前：何もしない（原作と同じ）
const HEAL_STAT_LIST := 1 << 24        # add2 の並び：下の 19 ビットが名前の番号の集まり
const HEAL_STAT_PICK_ONE := 1 << 25    # add_all でなければ、当たるたびに並びから1つを乱数で選ぶ


# add2 があればその並び（add_all なら全部、無ければ1つ）、無ければ attr を見る（原作 0x5514F0〜0x551574）。
static func heal_stat_of(part: Dictionary) -> int:
	var names := _names(part.get("add2", ""))
	names.erase("@")
	if names.is_empty():
		var attr := String(part.get("attr", "")).strip_edges()
		if attr.is_empty() or attr == "@":
			return HEAL_STAT_HP
		var index := HEAL_NAMES.find(attr)
		return index if index >= 0 else HEAL_STAT_NOTHING
	var mask := 0
	for name: String in names:
		var index := HEAL_NAMES.find(name)
		if index >= 0:
			mask |= 1 << index
	if mask == 0:
		return HEAL_STAT_NOTHING
	return HEAL_STAT_LIST | mask | (0 if _on(part.get("add_all", false)) else HEAL_STAT_PICK_ONE)


# 段階6（#1583）：召喚の兵種（add は1つ、add2 は候補）を型の番号にする。unit_index は兵種 ID → 型の番号。
# 無い兵種は飛ばす。special は召喚の上限を見ないかどうかにだけ使う（on・数）。
static func _native_summon(part: Dictionary, unit_index: Dictionary, out: Dictionary) -> void:
	var single := _names(part.get("add"))
	if not single.is_empty() and unit_index.has(single[0]):
		out["summon_type"] = int(unit_index[single[0]])
	var list := PackedInt32Array()
	for name: String in _names(part.get("add2")):
		if unit_index.has(name) and list.size() < 64:
			list.append(int(unit_index[name]))
	if not list.is_empty():
		out["summon_list"] = list
	# 召喚の光（#2243、原作 0x54F68A）：着いてから time + anime × anime_interval のコマで消える。
	# anime_interval を書かない・0 なら 4（原作 0x59EBB4）。anime が無い・0 以下なら1枚の絵で、足さない。
	var anime := int(part.get("anime", 0)) if (part.get("anime") is int or part.get("anime") is float) else 0
	var interval := int(part.get("anime_interval", 0)) if (part.get("anime_interval") is int or part.get("anime_interval") is float) else 0
	if anime > 0:
		out["summon_anime_frames"] = anime * (interval if interval > 0 else 4)


# 原作の yorozu（"名前*数, 名前*数" の文字列か、名前 → 数の辞書）を辞書にする。数でない項目は捨てる。
static func yorozu_values(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for key: Variant in value:
			var number: Variant = value[key]
			if (number is int or number is float) and is_finite(float(number)):
				out[String(key).strip_edges()] = float(number)
	elif value is String:
		for item: String in String(value).split(",", false):
			var pair := item.split("*")
			if pair.size() == 2 and pair[1].strip_edges().is_valid_float():
				out[pair[0].strip_edges()] = float(pair[1].strip_edges())
	return out


# 原作の wave（"名前*数, 数, rotate" の並び、または配列）を C++ の欄にする（原作 Vahren.exe 0x59D2A0 と同じ順に読む）。
#   数だけ＝左右に振る（1コマの角度×100）、on*数＝同じで始めの向きが数の符号、free*数＝自由。後に書いたものが勝つ。
#   hold・interval・oneside・fix は数のまま、min・max は角度×100、rotate は絵を回す。何も無ければ空の辞書。
static func wave_values(value: Variant) -> Dictionary:
	var items: Array = []
	if value is String:
		items = Array(String(value).split(",", false))
	elif value is Array:
		items = value
	elif (value is int or value is float) and is_finite(float(value)):
		items = [str(value)]
	var out := {}
	for item: Variant in items:
		var pair := String(item).strip_edges().split("*")
		var key := pair[0].strip_edges()
		var number := int(pair[1].strip_edges().to_float()) if pair.size() > 1 else 0
		match key:
			"on":
				out["wave_rate"] = number / 100.0
				out["wave_oneside"] = 100
				out["wave_mode"] = 1
			"free":
				out["wave_rate"] = number / 100.0
				out["wave_mode"] = 2
			"hold", "interval", "oneside", "fix":
				out["wave_" + key] = number
			"min", "max":
				out["wave_" + key] = number / 100.0
			"rotate":
				out["wave_rotate"] = true
			_:   # 原作は数として読む（読めない文字は 0）
				out["wave_rate"] = key.to_int() / 100.0
				out["wave_mode"] = 1
	return out


# 原作の ray（"α,R,G,B" か4つの数の配列）を1つの数にする（原作 0x59F2B0：前から順に上の8ビットへ）。読めなければ 0。
static func ray_color(value: Variant) -> int:
	var items: Array = Array(String(value).split(",", false)) if value is String else (value if value is Array else [])
	var color := 0
	for i in mini(items.size(), 4):
		var text := String(items[i]).strip_edges() if not (items[i] is int or items[i] is float) else str(int(items[i]))
		color |= (text.to_int() & 255) << (24 - 8 * i)
	return color


static func _names(value: Variant) -> Array[String]:
	var out: Array[String] = []
	var items: Array = value if value is Array else (Array(String(value).split(",", false)) if value is String else [])
	for item: Variant in items:
		var name := String(item).strip_edges()
		if not name.is_empty():
			out.append(name)
	return out


# 使う距離の下限（#1902、原作 0x59D02F）：range_min が 0 で far が on なら 1px（中心が重なるほど近いと使わない）。
static func _range_min(entry: Dictionary) -> float:
	var raw: Variant = entry.get("range_min", 0.0)
	var value := float(raw) if (raw is int or raw is float) else 0.0
	return 1.0 if value == 0.0 and _on(entry.get("far", false)) else value


# 当たったときの状態（#1894、原作 0x55119B〜）：add に何か書いてあれば add だけ。無ければ add2 の全部（add_all が on）か、
#   add2 から乱数で1つ（add_pick 1）。状態でない名前（強化の hp など）は捨てる。add_per の 0 と無しは 100。
static func _native_status(part: Dictionary, attr_index: Dictionary, out: Dictionary) -> void:
	var add := _names(part.get("add", ""))
	var no_direct := add.is_empty()
	add.erase("@")
	var names := add
	var raw_add2: Variant = part.get("add2", "")
	var one_source := false
	if add.is_empty():
		names = _names(raw_add2)
		if is_same(part.get("vt_status_single_pick"), true) and names.size() == 1:
			# Unlike _names(), the opt-in must count empty source slots.
			one_source = (raw_add2.size() == 1 if raw_add2 is Array
				else raw_add2 is String and not raw_add2.contains(","))
		names.erase("@")
	var kinds := PackedInt32Array()
	var attrs := PackedInt32Array()
	for name: String in names:
		var id: String = load("res://scripts/unit_stats.gd").status_id(name, attr_index)
		if id.is_empty():
			continue
		kinds.append(int(load("res://scripts/unit_stats.gd").STATUS_KINDS[id]))
		attrs.append(int(attr_index.get(id, -1)))
	if kinds.is_empty():
		return
	out["add_kind"] = kinds
	out["add_attr"] = attrs
	out["add_pick"] = 1 if add.is_empty() and not _on(part.get("add_all", false)) and kinds.size() > 1 else 0
	# Resolve the original candidate count before excluding empty or unknown entries.
	if (no_direct and one_source and kinds.size() == 1
		and not _on(part.get("add_all", false)) and str(part.get("func", "missile")) in [FUNC_NONE, "sword", "missile"]):
		out["vt_status_single_pick"] = true
	var per: Variant = part.get("add_per", 100)
	out["add_per"] = clampi(int(per), 0, 100) if (per is int or per is float) and int(per) > 0 else 100


# 段階4c（#1690）：on・off や「数または on」の欄を C++ の形にする。相殺の名前は印の番号にする。
static func _native_motion(part: Dictionary, attr_index: Dictionary, out: Dictionary) -> void:
	if _on(part.get("slide_stamp", false)):
		out["slide_stamp"] = true
	var follow: Variant = part.get("follow", false)
	if _on(follow):
		out["follow"] = true
		if follow is int or follow is float:
			out["follow_gap"] = follow
	var hard2: Variant = part.get("hard2", 0)
	if hard2 is int or hard2 is float:
		out["hard2"] = hard2
	elif _on(hard2):
		out["hard2"] = 1
	var offset: Variant = part.get("offset")
	var names: Array = []
	if offset is Array:
		names = offset
	elif offset is String and not String(offset) in ["on", "off", ""]:
		names = Array(String(offset).split(",", false))
	if not names.is_empty():
		var tags := PackedInt32Array()
		for name: Variant in names:
			tags.append(_tag(String(name).strip_edges(), attr_index))
		out["offset_mode"] = 2
		out["offset_tags"] = tags
	elif _on(offset) or _on(part.get("offset_on")):
		out["offset_mode"] = 1   # offset_on を書けば相殺される（原作 +0x1FD、#1976）
	if part.get("offset_attr") is String and not String(part.offset_attr).is_empty():
		out["weapon_tag"] = weapon_tag(String(part.offset_attr))


# 飛ぶ向きに絵を回すか：d360＝on、または direct＝roll（原作 0x59D51A〜0x59D5A4、#1976）。
static func d360_on(part: Dictionary) -> bool:
	return _on(part.get("d360")) or str(part.get("direct", "")) == "roll"


# joint_skill（#2051、原作の読み込み 0x59F73B〜0x59F767）：on なら原作は同じ所で
#   next_last を on、damage を −3（当たりを調べない）にする（center を書いていなければ on にもするが、Ex の弾はもともと中心から出す）。
# つまり「当たらず、消えるときに次の部品を全部出す」つなぎの部品になる。ほかの欄より後で決めるので、書いた damage より勝つ。
static func _native_joint(part: Dictionary, out: Dictionary) -> void:
	if not _on(part.get("joint_skill")):
		return
	out["joint_skill"] = true
	out["next_last"] = true
	out["damage"] = -3


# 見た目だけの部品か（#2017、仮）。native_part の説明を見る。
static func visual_only(part: Dictionary) -> bool:
	if not String(part.get("func", "missile")) in ["missile", FUNC_NONE]:   # none も連鎖では弾と同じ（#2288）
		return false
	for key: String in ["str", "add", "add2", "attack_us", "offset"]:
		if _filled(part.get(key)):
			return false
	var knock: Variant = part.get("knock")
	if (knock is int or knock is float) and float(knock) != 0.0:
		return false
	# 通常戦闘 §41.3（0x54DB09）。威力を後続に任せる誘導弾でも接触で連鎖する。
	# next_last は射程端でも起動する指定。移植済みの直進誘導弾に限って接触を残す。
	# 追尾だけの時計弾などが明記した damage=-3 は呼出側でそのまま通す。
	var tracking := is_same(part.get("vt_chain"), true) and str(part.get("movetype", "straight")) == "straight" and \
			_filled(part.get("homing")) and float(part.get("speed", 0)) > 0 and \
			float(part.get("w", 0)) > 0 and float(part.get("h", 0)) > 0
	var hits_next := not ((_on(part.get("next_last")) and not tracking) or _on(part.get("next_first")) or _on(part.get("joint_skill")) or
			float(part.get("next_interval", 0)) > 0.0)
	if hits_next:
		for key: String in ["next", "next2", "next3", "next4", "pair_next", "just_next"]:
			if _filled(part.get(key)):
				return false
	return true


# 欄に値があるか（空の文字・空の並び・空の辞書・null・false・0 は無い）。
static func _filled(value: Variant) -> bool:
	if value == null:
		return false
	if value is String:
		return not String(value).strip_edges().is_empty() and String(value) != "@"
	if value is Array or value is Dictionary:
		return not value.is_empty()
	if value is bool:
		return value
	if value is int or value is float:
		return float(value) != 0.0
	return true


static func _on(value: Variant) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return value != 0
	return value is String and String(value) == "on"


static func _tag(name: String, attr_index: Dictionary) -> int:
	return int(attr_index[name]) if attr_index.has(name) else weapon_tag(name)


# 武器の名前の印。名前の文字から決める（同じ名前はいつも同じ番号）。
static func weapon_tag(name: String) -> int:
	return WEAPON_TAG_BASE + (name.hash() & 0x3FFFFFFF)


# 近接型の技か（原作のユニット +0x1A4 = 0。解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22.2、#2124）：
#   入口の部品が func sword、または forward が on。
static func melee_entry(skill: Dictionary) -> bool:
	var parts: Variant = skill.get("parts")
	if not parts is Dictionary or not parts.get(skill.get("entry", "")) is Dictionary:
		return false
	var entry: Dictionary = parts[skill.entry]
	return String(entry.get("func", "")) == "sword" or _on(entry.get("forward", false))


# 近接の技（func sword）が届く隙間（px）。原作は「隣の敵」＝ 距離 < hand_range + 両方の半径（解析資料 §3.1）。
#   hand_range の既定は作品の context の unit_hand_range（このゲームは 16）。変えたいときはここ（#2124）。
const SWORD_HAND_PX := 16.0


# 兵種の射程（マス）。入口の部品の check（無ければ range）を 32px で割る。
#   check も range も無い func sword は、隣の敵に届く SWORD_HAND_PX（#2124。今までは 0 で、触れるまで寄っても届かなかった）。
static func reach_tiles(skill: Dictionary) -> float:
	var parts: Variant = skill.get("parts")
	if not parts is Dictionary or not parts.get(skill.get("entry", "")) is Dictionary:
		return 0.0
	var entry: Dictionary = parts[skill.entry]
	if not entry.has("check") and not entry.has("range") and String(entry.get("func", "")) == "sword":
		return SWORD_HAND_PX / PX_PER_TILE
	return float(entry.get("check", entry.get("range", 0.0))) / PX_PER_TILE


# ---------- エディターの欄のまとまりと「Lua で書くと」（#1497 段階7） ----------
# FIELDS を上から読み、この欄から次のまとまりが始まる。[始まりの欄, まとまりの名前]
const GROUP_STARTS := [["func", "基本"], ["hard", "当たり方"], ["next", "つなぎ"], ["rush", "弾の出し方"],
	["allfunc", "回復"], ["movetype", "動きの型"], ["resize_interval", "見た目"], ["summon_level", "召喚・倒したとき・必殺技"],
	["type", "大きな機能"]]
# 戦闘で効くようになった段階（これより後の段階の欄は保存だけ）。
const WORKING_STAGE := 4
# Lua の shot{...} ではまだつなげない一覧（「Lua で書くと」に断りの1行を出す）。
const LUA_MISSING_LISTS := {"collision": "相殺されたときの部品", "afterdeath": "倒したときの部品", "afterhit": "当たったときの部品"}
const LUA_KEYWORDS := ["and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if",
	"in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"]


# 欄のまとまり：[{"name": まとまりの名前, "stage": 段階, "fields": [FIELDS の行…]}…]（FIELDS の順）。
static func field_groups() -> Array:
	var starts := {}
	for row: Array in GROUP_STARTS:
		starts[row[0]] = row[1]
	var groups: Array = []
	for row: Array in FIELDS:
		if starts.has(row[0]) or groups.is_empty():
			groups.append({"name": starts.get(row[0], "基本"), "stage": int(row[3]), "fields": []})
		groups[-1].fields.append(row)
	return groups


# 入口から同じ技の部品を辿った順（入口が先頭）。辿れない部品は名前の順で後ろに足す。
static func part_order(skill: Dictionary, skill_id := "") -> Array[String]:
	var parts: Dictionary = skill.get("parts", {}) if skill.get("parts") is Dictionary else {}
	var order: Array[String] = []
	var entry := String(skill.get("entry", ""))
	if parts.has(entry):
		order.append(entry)
	var cursor := 0
	while cursor < order.size():
		var part: Variant = parts[order[cursor]]
		cursor += 1
		if not part is Dictionary:
			continue
		for list: String in NEXT_LISTS:
			var refs: Variant = part.get(list)
			if not refs is Array:
				continue
			for ref: Variant in refs:
				var name := own_part(String(ref), skill_id)
				if not name.is_empty() and parts.has(name) and not name in order:
					order.append(name)
	var rest: Array[String] = []
	for name: Variant in parts:
		if not String(name) in order:
			rest.append(String(name))
	rest.sort()
	order.append_array(rest)
	return order


# 参照が同じ技の部品なら部品名、別の技の部品なら空。
static func own_part(ref: String, skill_id: String) -> String:
	var pieces := split_ref(ref)
	if pieces[0].is_empty() or (not skill_id.is_empty() and pieces[0] == skill_id):
		return pieces[1]
	return ""


# 保存された技を §4 の Lua の書き方の文字にする（読み取り専用の表示用。Lua → データは作らない）。
# 部品は入口から辿った順に shot{...} で作り、つなぎは「部品:next{...}」、別の技の部品は skill_part("技ID#部品名")。
static func lua_text(skill: Dictionary, skill_id: String) -> String:
	var parts: Dictionary = skill.get("parts", {}) if skill.get("parts") is Dictionary else {}
	var lines: Array[String] = []
	lines.append("-- 原作式の技「%s」（%s）" % [String(skill.get("name", "")), skill_id])
	var order := part_order(skill, skill_id)
	for name: String in order:
		var part: Dictionary = parts[name] if parts[name] is Dictionary else {}
		if String(part.get("note", "")) != "":
			lines.append("-- %s" % String(part.note).replace("\n", " "))
		var items: Array[String] = []
		for row: Array in FIELDS:
			if part.has(row[0]) and row[2] != "refs":
				items.append("%s = %s" % [_lua_key(row[0]), _lua_value(part[row[0]])])
		# Keep importer metadata when reproducing this graph as Lua, not as an editor option.
		if is_same(part.get("vt_fixed_power"), true):
			items.append("vt_fixed_power = true")
		var unknown: Array[String] = []
		for key: Variant in part:
			if key is String and not key in PART_META and field(key).is_empty():
				unknown.append(key)
		unknown.sort()
		for key: String in unknown:
			items.append("%s = %s" % [_lua_key(key), _lua_value(part[key])])
		lines.append("local %s = shot{ %s }" % [_lua_var(name), ", ".join(items)])
	for name: String in order:
		var part: Dictionary = parts[name] if parts[name] is Dictionary else {}
		for list: String in NEXT_LISTS:
			var refs: Variant = part.get(list)
			if not refs is Array or refs.is_empty():
				continue
			if list in LUA_MISSING_LISTS:   # Lua の shot にはまだこのつなぎが無い（#1690・#1587）
				lines.append("-- %s の %s（%s）は Lua ではまだ書けません" % [_lua_var(name), list, LUA_MISSING_LISTS[list]])
				continue
			var targets: Array[String] = []
			for ref: Variant in refs:
				var own := own_part(String(ref), skill_id)
				targets.append(_lua_var(own) if not own.is_empty() and parts.has(own) else "skill_part(%s)" % _lua_value(String(ref)))
			lines.append("%s:%s{ %s }" % [_lua_var(name), list, ", ".join(targets)])
	if parts.has(String(skill.get("entry", ""))):
		lines.append("fire(%s)" % _lua_var(String(skill.entry)))
	return "\n".join(lines) + "\n"


static func _lua_var(part_name: String) -> String:
	return "p_" + part_name


static func _lua_key(key: String) -> String:
	if key.is_valid_ascii_identifier() and not key in LUA_KEYWORDS:
		return key
	return "[%s]" % _lua_value(key)


static func _lua_value(value: Variant) -> String:
	if value is bool:
		return "true" if value else "false"
	if value is int:
		return str(value)
	if value is float:
		return str(int(value)) if is_finite(value) and value == floorf(value) and absf(value) < 1e15 else str(value)
	if value is String:
		return "\"%s\"" % value.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
	if value is Array:
		var items: Array[String] = []
		for item: Variant in value:
			items.append(_lua_value(item))
		return "{%s}" % ", ".join(items)
	if value is Dictionary:
		var items: Array[String] = []
		var keys: Array = value.keys()
		if value.has("type") and value.has("pct"):
			keys = ["type", "pct"] + keys.filter(func(k): return not k in ["type", "pct"])
		for key: Variant in keys:
			items.append("%s = %s" % [_lua_key(str(key)), _lua_value(value[key])])
		return "{%s}" % ", ".join(items)
	return "nil"


# ---------- Lua の fire（#1496、仕様 §4） ----------
# Lua の fire の要求（skill_hit_lua.gd の fires の1行の2つ目）を、C++ の add_classic_lua_graph に渡す形にする。
#   what：{"parts": [欄の辞書…], "links": [[部品, 一覧の番号, 行き先…]…]}（行き先は番号か「技ID#部品名」）か「技ID#部品名」。
#   registered：「技ID#部品名」→ 戦闘に登録した部品の番号（登録した部品はそのまま指す）。
#   保存された技の部品で登録していないものは、その部品から辿った部品をこの組に足す。
# 戻り値：{"fixed": 番号}（登録した部品をそのまま撃つ）、
#   {"key": 文字, "parts": [C++ の部品の辞書…], "links": [[部品, 一覧, PackedInt32Array]…]}（入口は 0）、
#   または {"problem": 文字}。unknown は表に無い欄の名前の一覧（警告用。値は使わない）。
# unit_index：兵種 ID → 型の番号（召喚の部品の add・add2 を番号にする。無ければ召喚の兵種は渡らない、#2244）。
static func fire_graph(what: Variant, skills: Dictionary, registered: Dictionary, attr_index: Dictionary,
		unit_index: Dictionary = {}) -> Dictionary:
	var parts: Array = []
	var links: Array = []
	var pulled := {}
	var unknown: Array[String] = []
	if what is String:
		var problem := _ref_problem(what, skills)
		if not problem.is_empty():
			return {"problem": problem}
		if registered.has(what):
			return {"fixed": int(registered[what])}
		problem = _pull(what, skills, registered, parts, links, pulled)
		if not problem.is_empty():
			return {"problem": problem}
	elif what is Dictionary and what.get("parts") is Array:
		for fields: Variant in what.parts:
			if not fields is Dictionary:
				return {"problem": "部品の形を確認してください。"}
			var problem := part_problem(fields)
			if not problem.is_empty():
				return {"problem": "shot の%s" % problem}
			parts.append(fields)
		var own := parts.size()
		for link: Variant in what.get("links", []):
			if not link is Array or link.size() < 3:
				return {"problem": "つなぎの形を確認してください。"}
			var targets: Array = []
			for k in range(2, link.size()):
				var to: Variant = link[k]
				if to is int:
					if to < 0 or to >= own:
						return {"problem": "つなぎの行き先を確認してください。"}
					targets.append(to)
				else:
					var ref := String(to)
					var problem := _ref_problem(ref, skills)
					if not problem.is_empty():
						return {"problem": problem}
					if registered.has(ref):
						targets.append(-int(registered[ref]) - 1)
					else:
						if not pulled.has(ref):
							problem = _pull(ref, skills, registered, parts, links, pulled)
							if not problem.is_empty():
								return {"problem": problem}
						targets.append(int(pulled[ref]))
			links.append([int(link[0]), int(link[1]), targets])
	else:
		return {"problem": "fire の部品を確認してください。"}
	if parts.is_empty() or parts.size() > PARTS_MAX:
		return {"problem": "1回に撃てる部品は %d 個までです。" % PARTS_MAX}
	var native_parts: Array = []
	for fields: Dictionary in parts:
		for key: Variant in fields:
			if key is String and not key in PART_META and field(key).is_empty() and not key in unknown:
				unknown.append(key)
		native_parts.append(native_part(fields, attr_index, unit_index))
	unknown.sort()
	var native_links: Array = []
	for link: Array in links:
		native_links.append([link[0], link[1], PackedInt32Array(link[2])])
	var key := JSON.stringify({"parts": native_parts, "links": links}, "", true)
	# looks：部品の元の欄（絵・色など）。画面が部品の番号から見た目を引くのに使う（#1689 の残り）。
	return {"key": key, "parts": native_parts, "links": native_links, "unknown": unknown, "looks": parts}


# skill_part の「技ID#部品名」が、原作式の技の部品を指しているか。
static func _ref_problem(ref: String, skills: Dictionary) -> String:
	var pieces := split_ref(ref)
	if pieces[0].is_empty() or not valid_part_name(pieces[1]):
		return "skill_part(\"%s\") は「技ID#部品名」の形にしてください。" % ref.left(80)
	var skill: Variant = skills.get(pieces[0])
	if not is_classic(skill) or not skill.get("parts") is Dictionary or not skill.parts.has(pieces[1]):
		return "skill_part(\"%s\") の部品がありません。" % ref.left(80)
	return ""


# 保存された技の部品 ref から辿った部品を parts・links の後ろに足す（登録した部品はそのまま指す）。
#   pulled に「技ID#部品名」→ この組の中の番号を書く。
static func _pull(ref: String, skills: Dictionary, registered: Dictionary, parts: Array, links: Array,
		pulled: Dictionary) -> String:
	var pieces := split_ref(ref)
	var resolved := resolve(skills[pieces[0]], pieces[0], skills, pieces[1])
	if resolved.is_empty():
		return "skill_part(\"%s\") の技の形や参照に誤りがあります。" % ref.left(80)
	var offset := parts.size()
	var names: Array = resolved.names
	for i in names.size():
		parts.append(resolved.parts[i])
		if not pulled.has(names[i]):
			pulled[names[i]] = offset + i
	for link: Array in resolved.next:
		var targets: Array = []
		for to: int in link[2]:
			var name: String = names[to]
			targets.append(-int(registered[name]) - 1 if registered.has(name) else offset + to)
		links.append([offset + int(link[0]), int(link[1]), targets])
	return ""
