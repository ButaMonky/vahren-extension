# 作者がLuaの呼び出し場所と短い実行例を調べるための一覧。
extends AcceptDialog

const CONTEXTS := {
	"": "すべての場所",
	"condition": "章の条件",
	"world": "章の変更",
	"cast": "技の発動",
	"hit": "技の命中",
	"terrain": "地形の開始",
	"gimmick": "ギミックの開始",
	"period": "周期効果",
	"pick": "Luaで選ぶ",
	"rewind": "戻る直前",
	"timer": "時限の印",
	"hook": "合図",
	"list": "一覧の決まり",
}
# #1764 段階Q6：技の Lua の VM（命中・補助・戻る直前・時限の印・合図）と、ギミックの開始・一覧の決まりで共通の関数の場所。
const SHARED := "hit,rewind,timer,hook,gimmick,list"
# 利用場所（「,」区切りで複数可）、引数、値の意味、貼り付けて使う本文。
const EXAMPLES := [
	["", "どこで何が使えるか", "配列の小関数と find_persons・person_get は、技の Lua（命中・補助のかけたとき・戻る直前・時限の印・合図）、ギミックの開始、一覧の決まり（作品の list_rules）で使えます。person_units・unit_hp などのユニットを読む関数（unit_*）と battle_time_left、対象を選ぶ select_units は技の Lua とギミックの開始で使えます（ギミックの開始の select_units には決まりがあります）。いまの天気（battle_weather・weather_strength）はギミックの開始で使えます。乱数（random_int と pick_random で選ぶ呼び方）は技の Lua と一覧の決まりだけで、ギミックの開始では「ここでは乱数を使えません」になります（開始条件は何度も確かめるため）。技の発動条件・Luaで選ぶ・地形の開始・周期効果・章の条件と変更では使えません。",
		"-- 技の Lua　　　　：配列の小関数・find_persons・person_get・person_units・unit_*・battle_time_left・乱数\n-- ギミックの開始　：配列の小関数・find_persons・person_get・person_units・unit_*・select_units・battle_time_left・battle_weather・weather_strength（乱数なし）\n-- 一覧の決まり　　：配列の小関数・find_persons・person_get・list_candidates など・乱数"],
	["condition", "battle_result()", "結果を文字列 win / lose で返します。章の開始条件では、プレイヤーが関わった直近の戦闘の結果を読みます。戦闘前は空文字です。",
		'return battle_result() == "win"'],
	["condition", "battle_timed_out()", "戦闘が時間切れなら true を返します。章の開始条件では、プレイヤーが関わった直近の戦闘を読みます。",
		"return battle_timed_out()"],
	["condition", "battle_signal(id)", "指定した合図を持つギミック台本が戦闘で開始したときだけ true を返します。章の開始条件では、プレイヤーが関わった直近の戦闘を読みます。",
		'return battle_signal("橋の崩落")'],
	["condition", "battle_person_state(id)", "章の開始条件では、プレイヤーが関わった直近の戦闘に出た本人の状態を返します。生存は alive、戦闘不能は defeated、生きて撤退したなら withdrawn、出撃していない場合や戦闘前は absent です。",
		'return battle_person_state("captain") == "defeated"'],
	["condition", "base_fortification(id)", "拠点の城壁・門の耐久割合を返します。標準は100、存在しない拠点は nil です。",
		'return base_fortification("pass") >= 160'],
	["world", "set_base_fortification(id, percent)", "守備側の門と城カテゴリの耐久物の体力を、次の戦闘で25〜400%に設定します。",
		'set_base_fortification("pass", 160)'],
	["condition", "garrison_capacity(id)", "駐留できる部隊数を返します。無制限は0、存在しない拠点は nil です。",
		'return garrison_capacity("depot") == 2'],
	["condition", "garrison_count(id)", "拠点の所有勢力に属する駐留部隊数を返します。",
		'return garrison_count("depot") >= 2'],
	["world", "set_garrison_capacity(id, limit)", "拠点の駐留上限を0〜1000の整数で設定します。0は無制限。縮小しても今いる部隊は残ります。",
		'set_garrison_capacity("depot", 2)'],
	["condition", "base_income(id)", "拠点の月収を返します。負の値は維持費です。存在しないIDは nil です。",
		'return base_income("port") >= 120'],
	["world", "set_base_income(id, amount)", "拠点の月収を設定します。−10億から10億までの整数で指定し、現在の領有勢力の手番開始時に反映します。",
		'set_base_income("port", 120)'],
	["world", "add_base_income(id, amount)", "拠点の月収を増減します。結果は−10億から10億までです。",
		'add_base_income("port", -15)'],
	["condition", "base_owner(id)", "指定した拠点の勢力IDを返します。存在しないIDは nil です。例の拠点IDは作品に合わせてください。",
		'return base_owner("west_reed") == faction_id()'],
	["condition", "faction_relation(first, second)", "二勢力の現在の関係を allied（同盟）、truce（停戦）、hostile（敵対）で返します。同じ勢力なら same、存在しないIDは nil です。",
		'return faction_relation(faction_id(), "beacon_watch") == "allied"'],
	["condition", "faction_is_active(id)", "活動中は true、休眠中または消滅済みは false、存在しない勢力は nil です。",
		'return faction_is_active("coast") == false'],
	["world", "merge_factions(survivor, absorbed)", "その時点で併合側に属する全拠点・人材を存続側へ移します。存続側の本拠地、指揮、資金は維持します。",
		'merge_factions("ferrymen", "coast")'],
	["world", "set_person_combat_form(id, unit, skill)", "隊長本人の兵種と戦闘の技を変更します。技を省略すると維持し、空文字なら兵種の既定に戻します。",
		'set_person_combat_form("mio", "archer", "new_arrow")'],
	["condition", "person_battle_skill(id)", "人材本人の戦闘技IDを読みます。兵種の既定を使うときは空文字、未登録の人材は nil です。",
		'return person_battle_skill("mio") == "new_arrow"'],
	["world", "learn_person_skill(id, skill)", "人材に、1つ目の技の後に使うほかの攻撃の技を覚えさせます（7件まで）。戦闘では1つ目から順に、届いて使える最初の技を使います。",
		'learn_person_skill("mio", "fire_arrow")'],
	["world", "forget_person_skill(id, skill)", "人材のほかの攻撃の技を1つ忘れさせます。1つ目の技は set_person_combat_form で変えます。",
		'forget_person_skill("mio", "fire_arrow")'],
	["condition", "person_has_skill(id, skill)", "人材が技を持っているか（1つ目の技かほかの攻撃の技）を読みます。",
		'return person_has_skill("mio", "fire_arrow")'],
	["condition", "person_unit(id)", "隊長本人の現在の兵種IDを読みます。昇格や帰還後の覚醒を反映します。",
		'return person_unit("mio") == "archer"'],
	["condition", "person_faction(id)", "人材の所属勢力IDです。在野は空文字、存在しない人材は nil です。",
		'return person_faction("nagi") == "ferrymen"'],
	["condition", "mercenary_contract_months(id)", "人材の傭兵契約の残り月数です。契約がなければ 0、存在しない人材は nil です。",
		'return mercenary_contract_months("nagi") == 1'],
	["world", "set_mercenary_contract(person, employer, months)", "雇い主の領内にいる在野の人材を、1〜120か月だけ雇います。同じ雇い主は更新でき、0で契約を解除します。契約料を払う場面では資金を別に指定します。",
		'set_mercenary_contract("nagi", "ferrymen", 1)'],
	["condition", "person_level(id)", "人材の現在レベルを読みます。存在しない人材なら nil です。",
		"return person_level('mio') >= 4"],
	["world", "set_person_level(id, level)", "人材のレベルを1〜999の整数に設定します。経験値と、すでにいる兵はそのままです。",
		"set_person_level('mio', person_level('mio') + 1)"],
	["condition", "person_battle_bonus(id, stat)", "本人に付けた戦闘の能力補正を読みます。装備の補正は含みません。未設定なら0、不明な人材や能力はnilです。",
		"return person_battle_bonus('mio', 'hp') >= 15"],
	["world", "set_person_battle_bonus(id, stat, amount)", "本人の能力補正を設定します。0で解除。hpは体力、atkは攻撃、defは守り、speedは移動速度、rangeは通常攻撃の射程、cooldownは攻撃間隔です。",
		"set_person_battle_bonus('mio', 'hp', 15)"],
	["condition", "person_merits(id)", "人材本人の戦功を読みます。未設定なら 0、存在しない人材なら nil です。",
		"return person_merits('scout') >= 10"],
	["condition", "person_trust(id)", "人材本人の信用を読みます。未設定なら 0、存在しない人材なら nil です。",
		"return person_trust('scout') >= 5"],
	["world", "add_person_merits(id, amount)", "人材本人の戦功を整数で増減します。下限は 0、上限は 10 億です。",
		"add_person_merits('scout', 3)"],
	["world", "add_person_trust(id, amount)", "人材本人の信用を整数で増減します。下限は 0、上限は 10 億です。",
		"add_person_trust('scout', -1)"],
	["condition", "person_money(id)", "人材本人の所持金を読みます。未設定なら 0、存在しない人材なら nil です。",
		'return person_money("mio") >= 50'],
	["world", "set_person_money(id, amount)", "人材本人の所持金を 0〜10 億の整数に設定します。",
		'set_person_money("mio", 50)'],
	["world", "add_person_money(id, amount)", "人材本人の所持金を増減します。勢力の資金には影響しません。",
		'add_person_money("mio", 30)'],
	["condition", "faction_money(id)", "勢力の現在の資金を読みます。存在しない勢力は nil です。",
		'return faction_money("ferrymen") >= 150'],
	["condition", "faction_hire_rule(id, unit)", "指定した兵種の特別な雇用条件を allow・block・standard で返します。存在しない勢力は nil です。",
		'return faction_hire_rule("ferrymen", "harbor_watch") == "allow"'],
	["world", "set_faction_money(id, amount)", "勢力の資金を 0〜10 億の整数に設定します。",
		'set_faction_money("ferrymen", 120)'],
	["world", "add_faction_money(id, amount)", "勢力の資金を増減します。引いた後の資金は 0 以上です。",
		'add_faction_money("ferrymen", 30)'],
	["world", "set_faction_hire_rule(id, unit, mode)", "兵種を allow で許可、block で禁止し、standard で標準条件に戻します。特別な傭兵は追加できません。",
		'set_faction_hire_rule("ferrymen", "harbor_watch", "allow")'],
	["condition", "truce_months_remaining(from, to)", "from から to への期限つき停戦の残り月数です。期限つきの設定がなければ 0、存在しない勢力は nil です。",
		'return truce_months_remaining("boat_union", "beacon_watch") > 0'],
	["condition", "season_id()", "現在の季節IDを文字列で返します。",
		'return season_id() == "winter"'],
	["world", "set_faction_relation(first, second, relation)", "二勢力の関係を変更します。同盟では援軍を選べ、停戦では出撃を止めます。hostile を指定すると敵対に戻ります。",
		'set_faction_relation("boat_union", "beacon_watch", "allied")'],
	["world", "set_timed_truce(from, to, months, one_way)", "指定月数だけ出撃を止めます。片方向なら最後の引数を true にします。省略または false は双方。月数 0 は期限つき停戦だけを解除します。",
		'set_timed_truce("boat_union", "beacon_watch", 2, true)'],
	["world", "activate_faction(faction_id, capital_id)", "勢力編集で休眠にした勢力を章の途中で登場させ、本拠地を決めます。同じ自動処理内で transfer_base を呼び、本拠地の所有者を新勢力にします。人材も移す場合は transfer_person に元の所属と新しい所属を指定します。例のIDは作品に合わせてください。",
		'activate_faction("new_order", "tower")\ntransfer_base("tower", "old_order", "new_order")\ntransfer_person("captain", "old_order", "new_order")'],
	["condition", "battlefield_variant(id)", "拠点の戦場IDを返します。通常の地図なら空文字、拠点がなければ nil です。",
		'return battlefield_variant("town") == "rebuilt"'],
	["world", "set_battlefield(base, variant)", "拠点の「次の出撃で使う戦場」に登録した戦場IDを選びます。空文字で通常の季節別の地図に戻します。",
		'set_battlefield("town", "rebuilt")'],
	["condition", "road_is_open(from, to)", "拠点から隣の拠点へ通れるなら true、封鎖中なら false、道が作品にない場合は nil です。",
		'return road_is_open("port", "tower") == false'],
	["world", "add_road(from, to)", "拠点IDを2つ指定し、両方向の通常の道を登録します。登録済みの道はそのままです。封鎖を解くには set_road_open を使います。通常の非公開拠点も指定でき、両端が公開されると通れます。隠し城はどちらの端にも指定できません。攻め口は作品の設定で先に指定してください。",
		'add_road("tower", "depot")'],
	["world", "set_road_open(from, to, open)", "登録済みの道を false で封鎖、true で開通します。通常の道は両方向に効きます。",
		'set_road_open("port", "tower", false)'],
	["world", "open_road(from, to)", "拠点IDを2つ受け、道の開通を要求します。戻り値なし。拠点IDは『返し潮の灯台』の例です。",
		'open_road("west_reed", "west_slip")'],
	["world", "set_retreat_route(from, to, enabled)", "拠点IDを2つ指定し、守備側が敗れたときの片方向の撤退優先先を true で追加、false で解除します。通常の道とは別の接続です。公開されている自勢力の拠点で、駐留に空きがある先を追加した順に探します。通常の道でも条件を満たす隣の拠点へ撤退でき、接続先がなければ撤退できません。",
		'set_retreat_route("port", "depot", true)\n-- 解除: set_retreat_route("port", "depot", false)'],
	["condition", "retreat_route_exists(from, to)", "指定した向きの撤退優先先が設定されていれば true です。実際に撤退できるかは、撤退先の領有・公開・駐留の状況で決まります。",
		'return retreat_route_exists("port", "depot")'],
	["condition", "chapter_value(id)", "このプレイで章に記録した真偽値・整数・文字列を返します。まだ記録していなければ nil です。",
		'return chapter_value("約束") == "北岬"'],
	["world", "set_chapter_value(id, value)", "記録は章と戦略の保存をまたぎます。真偽値、±10億の範囲の整数、256バイトまでの文字列を指定。名前は64バイトまでで、128件まで持てます。",
		'set_chapter_value("約束", "北岬")'],
	["world", "clear_chapter_value(id)", "指定した記録を消し、以後の chapter_value で nil にします。",
		'clear_chapter_value("約束")'],
	["condition", "base_is_visible(id)", "公開中なら true、非公開なら false、存在しない拠点は nil です。",
		'return base_is_visible("depot") == false'],
	["world", "set_base_visible(id, visible)", "拠点を公開または非公開にします。領有と駐留は残ります。最後の公開拠点は隠せません。",
		'set_base_visible("depot", false)'],
	["world", "reveal_fortress(castle, approach)", "初期非公開の城と攻め口を拠点IDで指定します。戻り値なし。例は『返し潮の灯台』のIDです。",
		'reveal_fortress("tide_keep", "west_slip")'],
	["cast", "has_target()", "人材を狙うと true。区域を狙うと false で、target_hp() と target_max_hp() は nil です。",
		"return not has_target() or target_hp() * 2 <= target_max_hp()"],
	["cast", "caster_hp()", "発動するユニットの現在の体力を数値で返します。caster_max_hp() は最大値で、発動条件は真偽値を返します。",
		"return caster_hp() * 2 <= caster_max_hp()"],
	["cast", "battle_tick()", "戦闘の計算の刻み（1秒＝30）です。時間を巻き戻すと、この値も戻ります（命中時の Lua の battle_tick() は戻らない物語の時計です）。",
		"return battle_tick() >= 300"],
	["hit", "apply_status(effect_id)", "実際に命中した相手に継続効果を要求します。戻り値なし。hit_damage() は今回のダメージです。slow は登録した効果IDに置き換えられます。",
		'if hit_damage() >= 8 then\n    apply_status("slow")\nend'],
	["hit", "remove_status(effect_id)", "命中した相手に付いている状態を解除します。b04_guard は登録済みの効果IDに置き換えられます。",
		'remove_status("b04_guard")'],
	["hit", "hit_attacker()", "当てたユニットの番号を返します。hit_target() は当たった相手の番号です。下の経験値の関数に渡して使います。",
		"exp_add(hit_attacker(), 5)"],
	["hit", "exp_get(unit)", "今のレベルの中の経験値を返します。exp_total（総量）、exp_need（今のレベルの必要量）、exp_next（次まで残り）、exp_earned（この戦闘で得た量）、level_get・level_start（出撃時）・exp_start（出撃時の今のレベルの中）・level_max も同じ形です。成長の無い作品や建物は nil、召喚物は呼んだ本人の値です。",
		"if exp_next(hit_attacker()) <= 10 then\n    exp_add(hit_attacker(), 10)\nend"],
	["hit", "exp_earned_by(unit, kind)", "この戦闘で得た経験値の内訳です。kind は hit・kill・taken・heal・win・summon・script。",
		'return exp_earned_by(hit_attacker(), "kill")'],
	["hit", "exp_add(unit, amount)", "経験値を増やします（負の数で減らす）。0 未満にはならず、レベルは下がりません。Lua が終わったあと書いた順に適用されます。1回の命中で経験値の要求は16個まで。",
		"exp_add(hit_attacker(), 20)"],
	["hit", "exp_take(from, to, amount)", "from の経験値を to へ移します。from に残っている分しか移りません。",
		"exp_take(hit_target(), hit_attacker(), 20)"],
	["hit", "exp_scale(unit, rate)", "今のレベルの中の経験値を rate 倍にします（1 未満で減る）。",
		"exp_scale(hit_target(), 0.5)"],
	["hit", "exp_set(unit, amount)", "今のレベルの中の経験値を amount にします（0 以上）。必要量に届けばレベルが上がり、減らしてもレベルは下がりません。",
		"exp_set(hit_attacker(), 0)"],
	["hit", "level_up(unit, steps)", "レベルを steps 段（省略で1、1〜100）上げます。上限で止まり、得た経験値には数えません。",
		"level_up(hit_attacker(), 1)"],
	["hit", "can_change(unit)", "届いた転職先の兵種ID の配列を返します（無ければ空）。",
		"return #can_change(hit_attacker()) > 0"],
	["hit", "summon_parent(unit)", "召喚物を呼んだユニットの番号を返します（元からいるユニットは nil）。summon_children(unit) は呼んだ生きているユニットの番号の配列です。",
		"return #summon_children(hit_attacker()) < 3"],
	["hit", "exp_rate_set(unit, name, rate, seconds)", "名前つきの経験値の倍率を付けます。秒 0 は戦闘の終わりまで、同じ名前は上書き。複数あるときは掛け合わせます。exp_rate_clear(unit, name) で外し、exp_rate_get(unit) で今の倍率を読みます。",
		'exp_rate_set(hit_attacker(), "連撃", 1.5, 30)'],
	["hit", "same_side(unit1, unit2)", "同じ陣営なら true。is_alive(unit) は生きていれば true、summon_root(unit) は召喚物を呼んだ一番上のユニットの番号です。",
		"return is_alive(summon_root(hit_attacker()))"],
	["hit", "select_units{...}", "対象を選び、ユニット番号の配列を返します。欄は技の target と同じ（shape・radius・side・roles・persons・pick・count など）で、基準 self は hit_attacker() です。base_mark には地図の地点・区域のほか、名前の付いた物（城門など）も書けます（物の真ん中の点）。基準 impact（着弾した地点）は範囲の技の欄 target だけで、ここでは使えません。命中時と補助の技のかけたときの Lua で使えます。pick = \"lua\" は使えません。",
		'for _, u in ipairs(select_units{shape = "circle", radius = 4, side = "ally"}) do\n    status_apply(u, "morale_up")\nend'],
	["hit,gimmick", "unit_hp(unit)", "ユニットの今の体力です。unit_max_hp(unit) は最大値、unit_alive(unit) は生きていれば true。範囲外の番号や倒れた人は nil（unit_alive は false）です。",
		"return unit_hp(hit_target()) * 2 <= unit_max_hp(hit_target())"],
	["hit,gimmick", "unit_side(unit)", "陣営を 0（青）・1（赤）・2（中立。召喚の中立や地図の中立の物）で返します。unit_is_leader(unit) は隊長なら true、unit_is_building(unit) は建物なら true です。",
		"return unit_side(hit_target()) == unit_side(hit_attacker()) and unit_is_leader(hit_target())"],
	["hit", "unit_person(unit)", "出撃した人材の隊長なら人材ID、それ以外は空文字です。unit_type(unit) は兵種IDを返します。king・archer は作品のIDに置き換えます。",
		'return unit_person(hit_target()) == "king" or unit_type(hit_target()) == "archer"'],
	["hit", "unit_pos(unit)", "位置を x, y の2つの数で返します（マス単位）。unit_distance(a, b) は2人の距離です。",
		"local x, y = unit_pos(hit_target())\nreturn unit_distance(hit_attacker(), hit_target()) <= 3"],
	["hit", "unit_has_status(unit, effect_id)", "その状態がかかっていれば true です。morale_up は作品にある効果IDに置き換えます。",
		'if not unit_has_status(hit_target(), "morale_up") then\n    status_apply(hit_target(), "morale_up")\nend'],
	["hit", "unit_stat(unit, name[, key])", "能力を原作と同じ名前で読みます（読むだけ）。name は attack・defense・magic・magdef・dext・speed（行動の速さ）・move（移動の速さ）・hp（最大体力）・mp（魔力の最大）・hprec・mprec・brave・summon_max。耐性は unit_stat(unit, \"consti\", \"火\")（書いていなければ 5）、自作の能力は unit_stat(unit, \"custom\", \"名前\")。兵種の値にレベルの分を足した値で、効果・装備の一時的な倍率は入りません。知らない名前・倒れた人は nil です。合図の Lua でも使えます。",
		'return unit_stat(hit_attacker(), "magic") > unit_stat(hit_target(), "magdef")'],
	["hit", "status_apply(unit, effect_id, stacks)", "指定した人に状態をかけます。重ね数は1〜16で省略すると1。Lua が終わったあと書いた順にかけます。1回の実行で状態の要求は64件まで。倒れた人には何もしません。",
		'status_apply(hit_attacker(), "morale_up", 2)'],
	["hit", "status_remove(unit, effect_id)", "指定した人の状態を外します。書いた順に status_apply と混ぜて適用します。",
		'status_remove(hit_target(), "morale_up")'],
	["hit", "rewind_save([u])", "時を戻す技の保存です。技を使った人（hit_attacker）が「使い手」、u が「持ち主」です（u を省くと持ち主も使い手）。持ち主が倒れたら、その刻みの最後に1回だけ、保存した時の戦場全体へ戻ります。使い手が倒れても戻らず、保存は残ります。持ち主は使い手と同じ陣営の、生きている建物でない人だけ。1回戻った使い手は、この戦闘ではもう保存できません（だれを持ち主にしても false）。同じ使い手がもう一度呼ぶと新しい保存で上書きします。保存できたら true。経験値・レベルも戻り、会話・イベント・時間制限の残り・時限の印・技の封印は戻りません。命中時・補助の技のかけたとき・印の Lua で使えます（戻る直前の Lua では false）。",
		"if not rewind_saved() then\n    rewind_save(hit_target())\nend"],
	["hit", "rewind_saved()", "技を使った人（hit_attacker）が、時を戻す保存を持っていれば true です。地形の変化などの区切りの後は、同じ持ち主で自動で保存し直します。途中保存から再開すると保存は消えます。",
		"return rewind_saved()"],
	["hit", "timer_set(u, name, at_tick)", "u に名前つきの「時限の印」を付けます。戦闘の刻み（1秒＝30）が at_tick になったら、その技の「印の Lua」（技の欄 timer_lua）を1回動かします。刻みは timer_now() と同じ時計で、時を戻すとこの時計も戻ります。印そのものは巻き戻しでも消えないので、戻った後にもう一度その刻みが来たときに動きます。at_tick は今より後で1時間以内（戻る直前の Lua では戻り先の刻みより後）。同じ u と名前に付け直すと上書きです。名前は1〜64バイト、1戦闘で256件まで。命中時・かけたとき・戻る直前・印の Lua で使えます。",
		'timer_set(hit_target(), "fuse", timer_now() + 90)'],
	["hit", "timer_set_after(u, name, seconds)", "今から seconds 秒後に印を付けます（0より大きく3600以下。刻みへ切り上げます）。印の Lua が無い技でも、timer_left で時間を測るのに使えます。",
		'timer_set_after(hit_target(), "fuse", 3)'],
	["hit", "timer_clear(u, name)", "u の名前つきの印を外します。無ければ何もしません。",
		'timer_clear(hit_target(), "fuse")'],
	["hit", "timer_left(u, name)", "u の名前つきの印が動くまでの残りの刻み数（0以上）です。印が無ければ nil です。",
		'local left = timer_left(hit_target(), "fuse")\nreturn left ~= nil and left <= 30'],
	["hit", "timer_now()", "今の戦闘の刻みです（時を戻すと戻る時計。戻る直前の Lua ではまだ戻る前の値）。timer_set の時刻を決めるのに使います。",
		'timer_set(hit_attacker(), "again", timer_now() + 30)'],
	["hit", "summon_unit{...}", "技を使った人（hit_attacker）が兵種を呼びます。要求ではなくその場で出し、出た番号の配列を出た順に返します（同じ Lua の続きで使えます。後で Lua が誤りで止まっても出た召喚物は残ります）。欄は unit（兵種ID か兵種IDの配列。並べた順にそれぞれ count 体）・count（1〜12）・squad（new・join・new_player）・place（caster・point と x・y・near とユニット番号）・follow = {unit = 番号, radius = 1〜12}（そのユニットから離れない）・seconds（0は消えない）・vanish_with_caster（使い手が倒れたら消える。省略は true）・level = {percent = 20} か {fixed = 5}・side（ally・enemy・neutral）。1回の実行で4回・24体まで、使い手ごとに同時に24体まで。戻る直前の Lua では使えません。grant（技IDの配列、4件まで）を書くと、呼んだ全員に戦闘中だけその技を付けます（召喚物に付けられるのは常に効く技だけ）。",
		'local ids = summon_unit{unit = "soldier", count = 2, seconds = 10}\nfor _, u in ipairs(ids) do\n    status_apply(u, "morale_up")\nend'],
	["hit", "summon_person{...}", "技を使った人（hit_attacker）が人材の写しを呼びます。person は人材ID か人材IDの配列で、並べた全員を1人ずつ、並べた順に出し、出た番号の配列を返します（重なりは重なった数だけ。空の配列は何もしません）。写しは隊長1人だけの部隊で、その人材の兵種・技・補正・装備・レベル（戦闘に本人がいればその時のレベル）で出ます。欄は summon_unit の squad・place・x・y・near・follow・seconds・vanish_with_caster・side と同じで、unit・count・level はありません。誰を呼ぶかは find_persons・pick_random で選んで渡します。人材の一覧にいない ID は飛ばします。写しは勝ち条件の「その人材」や戦果には数えず、戦闘の後には残りません。grant（技IDの配列、4件まで）を書くと、呼んだ全員に戦闘中だけその技を付けます（召喚物に付けられるのは常に効く技だけ）。",
		'-- 援軍の幻：使い手の勢力の、この戦闘に出ていない人材から1人を60秒だけ呼ぶ\nlocal me = unit_person(hit_attacker())\nlocal ids = find_persons{faction = person_get(me, "faction"), in_battle = false}\nsummon_person{person = pick_random(except(ids, {me}), 1), place = "caster", seconds = 60}'],
	["hit", "unit_origin(u)・unit_is_copy(u)", "同じ人物を読みます。unit_origin は本人も写しも元の人材ID（人材でなければ \"\"）、unit_is_copy は写しなら true。unit_person は本人だけです（写しは \"\"）。select_units にも origins = {人材ID, ...}（本人と写しの両方）と same_origin = 番号（その人と同じ人物の、その人以外）があります。",
		'-- 並行世界の同一人物：写しが本人に触れたら写しは消え、本人に 300\nif unit_is_copy(hook_other()) and unit_origin(hook_other()) == unit_person(hook_unit()) then\n    unit_damage(hook_other(), 99999)\n    unit_damage(hook_unit(), 300)\nend'],
	["hit", "summon_count{what, by}", "召喚の数を読みます（読むだけ）。what は uses（1体以上出た召喚の回数）・spawned（出た体数）・alive（今生きている召喚物）、by は skill（この人がこの技で）・caster（この人が）・squad（この人の部隊が）・side（この人の陣営が）・field（戦場の全員が）。unit = 番号で誰から見るか、skill = 技ID でどの技かを変えられます。span = \"forever\" で戦闘をまたいだ数え（人材・勢力・作品全体ごと。alive とは組めず、人材でない人は 0）を読みます。書かなければこの戦闘の中だけです。発動条件の Lua でも使えます（技の欄 limits の限度数と同じ数）。",
		'return summon_count{what = "alive", by = "side"} < 5'],
	["hit", "summon_limit_add(u, n[, {what, skill}])", "u の召喚の限度数（技の欄 limits の上限）に n（-99〜99）を足します。what・skill で、足す行を絞れます（省略はどれでも）。Lua が終わったあとに入り、戦闘の終わりまで残り、巻き戻しでも戻りません。上限は0未満になりません。状態の「召喚の上限を足す」（summon_limit）でも足せます。",
		"summon_limit_add(hit_attacker(), 1, {what = \"alive\"})"],
	["cast", "summon_count{...}　陣営の召喚物が5体未満のときだけ使える", "技の発動条件の Lua に書くと、使い手の陣営が呼んだ召喚物で今生きているものが5体未満のときだけ技を使います。技の欄「限度数」（limits）で同じことを書くこともできます。",
		"return summon_count{what = \"alive\", by = \"side\"} < 5"],
	["hit", "summon_unit{...}　並べた兵種からランダムに1種を呼ぶ", "並べた兵種から pick_random で1種を選び、2体を30秒だけ呼びます。pick_random は配列を返すので、[1] で1つ目を取り出します。",
		"local unit = pick_random({\"soldier\", \"archer\", \"knight\"}, 1)[1]\nsummon_unit{unit = unit, count = 2, seconds = 30}"],
	["hit", "skill_copy(...)　敵の技を奪って味方に渡す", "当てた相手の攻撃の技を写して使い手（味方）に付け、相手からは外します。戦闘中だけで、戦闘が終わると元に戻ります。ずっと残すときは scope に \"permanent\" を渡します（人材の本人だけ）。",
		"local foe = hit_target()\nlocal stolen = unit_skills(foe).attack\nif stolen and skill_copy(foe, hit_attacker(), \"battle\", stolen) then\n    skill_remove(foe, stolen)\nend"],
	["hit", "unit_skills(u)", "u の今の技を読みます（読むだけ）。{attack = 攻撃の技ID（無ければ nil）, passives = 常に効く技IDの一覧} が返ります。戦闘につながっていないとき（エディターの下見）は attack が nil です。",
		'local s = unit_skills(hit_target())\nif s.attack == "fire_ball" then\n    skill_remove(hit_target(), s.attack)\nend'],
	["hit", "skill_grant(u, id[, scope])", "u に技 id を付けます。攻撃の技なら今の攻撃の技と置き換わり（その技で攻撃します）、常に効く技なら一覧に足されて合図と状態が効き始めます（1人8件まで）。scope は \"battle\"（省略。戦闘中だけ。巻き戻しで戻ります）。ずっと残る付与（\"permanent\"）・倒れた人・建物は false、召喚物には常に効く技だけ付けられます。受け付けると true で、Lua が終わったあと書いた順に入ります。1回の実行で技の要求は16件まで。",
		'skill_grant(hit_attacker(), "fire_ball")'],
	["hit", "skill_remove(u, id[, scope])", "u の技 id を外します。攻撃の技なら兵種の普通の攻撃に戻り、常に効く技なら合図が止まって状態も外れます。持っていない技なら false です。範囲と受け付けない場合は skill_grant と同じです。",
		'skill_remove(hit_target(), "fire_ball")'],
	["hit", "skill_copy(from, to[, scope[, id]])", "from の技 id（省略すると from の攻撃の技）を to に付けます。from が持っていない技なら false です。from からは外れません（奪うときは skill_remove と組み合わせます）。",
		'local foe = hit_target()\nlocal s = unit_skills(foe)\nif s.attack and skill_copy(foe, hit_attacker()) then\n    skill_remove(foe, s.attack)\nend'],
	["hit", "transform(u, {unit, skill, scope})", "u を兵種 unit・攻撃の技 skill の姿に変えます。unit を省くと今の兵種、skill を省くと今の攻撃の技のままです。体力の割合・部隊・人材はそのままです。scope は \"battle\"（省略。戦闘中だけ）か \"permanent\"（人材の本人だけ。戦闘のあとも残り、巻き戻しの区切りになります）。倒れた人・召喚物・同じ姿は false です。",
		'transform(hit_attacker(), {unit = "dragon_form", scope = "permanent"})'],
	["hit", "skill_seal(u)", "u の技を封じます。封じられた人は攻撃（技を持たない人の通常の近接攻撃・射撃も含む）・回復・補助の技を出さず、倒れたときの技も出しません。歩くことはできます。回数は数えず、時間でも切れません（外すのは skill_unseal。時間で外したいときは印と組み合わせます）。倒れた人にも付けられ、巻き戻しでも戻りません。Lua が終わったあと書いた順に適用します。",
		"skill_seal(hit_target())"],
	["hit", "skill_unseal(u)", "u の封印を外します。2回封じていても1回で外れます。封じていなければ何もしません。",
		"skill_unseal(hit_attacker())"],
	["hit", "skill_sealed(u)", "u の技が封じられていれば true です（範囲外の番号は false）。同じ Lua の中で書いた skill_seal はまだ入っていません。",
		"if not skill_sealed(hit_target()) then\n    skill_seal(hit_target())\nend"],
	["hit", "unit_damage(u, amount)", "u に固定の量のダメージを与えます（守り・耐性・高さを無視）。量は0〜99999。体力が0になると倒れ、当てた人（hit_attacker。印の Lua では印を付けた人）に普通の命中・撃破と同じ経験値が入ります。勝敗は次の刻みに決まります。倒れた人には何もしません。1回の実行で体力の要求は64件まで。",
		"unit_damage(hit_target(), 50)"],
	["hit", "shot{...}", "原作式の技の部品（弾1つぶんの設定）を作ります。欄の名前と値は技のエディターと同じです（func・str・speed・range・w・h など）。つなぎ（next など）は欄に書かず、部品:next{...} で書きます。作るだけでは何も起きず、fire で撃ちます。1回の実行で64個まで。",
		'local arrow = shot{ func = "missile", str = {type = "attack", pct = 100}, speed = 10, range = 320, w = 8, h = 8 }\nfire(arrow)'],
	["hit", "部品:next{...}", "部品が当たったとき（next_first・next_interval・next_last を書けば、そのとき）に出す部品を並べます。next2〜next4・pair_next・just_next も同じ書き方です。自分に戻る輪も書けます。",
		'local spark = shot{ speed = 0, time = 20, w = 48, h = 48, bom = true, str = {type = "magic", pct = 30} }\nlocal arrow = shot{ str = {type = "attack", pct = 100}, speed = 10, range = 320 }\narrow:next{ spark }\nfire(arrow)'],
	["hit", "skill_part(\"技ID#部品名\")", "作品に保存した原作式の技の部品を取り出します。そのまま fire で撃つか、shot で作った部品のつなぎ先にします。保存された部品にはつなぎを足せません。技のエディターの「Lua で書くと」もこの形で書かれます。",
		'fire(skill_part("bolt_sample#spark"), {at = hit_target()})'],
	["hit", "fire(部品, {at = u, target = u})", "部品を撃ちます。撃つ人は hit_attacker、狙う相手は hit_target（target で変えられます）、出す所は撃つ人の所（at で変えられます）。魔力や待ち時間は使いません。Lua が終わったあと書いた順に撃ち、作った部品は戦闘の部品の表に足されます（同じ組は1回だけ。途中保存にも残ります）。1回の実行で16件まで。戻る直前の Lua では使えません。",
		'local burst = shot{ speed = 0, time = 10, w = 64, h = 64, bom = true, str = {type = "magic", pct = 50} }\nfire(burst, {at = hit_target()})'],
	["hit", "unit_heal(u, amount)", "u の体力を回復します（最大体力まで。量は0〜99999）。倒れた人は生き返りません。",
		"unit_heal(hit_attacker(), 20)"],
	["hit,timer,hook", "set_object_state(name, key, value)", "地図に置いた物を、地図で付けたイベント用の名前 name で選んで変えます（#3120）。key は stopped（止める。煙突の煙・「動いている間」の子の物・止めると消える明かり）と hide_children（子の物を出さない）で、value は true か false。key が state なら value は状態の名前です：normal（イベントで変えた状態を戻す）・damaged と burning（体力をその割合のすぐ下まで減らす。burning は燃える物だけ）・broken（壊す）・物の足せる状態の id（イベントから変える状態など。体力の状態が通常の間だけ出ます）。名前が見つからない・重なっているときは警告を1回出して何もしません。Lua が終わったあと書いた順に適用します。1回の実行で物の要求は32件まで。AI の台本でも使えます。",
		'set_object_state("北の煙突", "stopped", true)\nset_object_state("城の門", "state", "open")'],
	["hit,timer,hook", "break_object(name)", "名前 name の物を壊します（体力を全部減らす）。壊れたときの合図（break_signal）・壊れる動き・占めるマスの変わり方・爆発は、普通に壊れたときと同じです。体力の無い物は壊せません。",
		'break_object("橋")'],
	["hit,timer,hook", "object_unit(name)", "名前 name の体力のある物（城門・家など）のユニット番号です。無ければ nil。watch で「倒れた」を見張ると、物が壊れたことを合図に Lua を動かせます（そこから battle_event でイベントも始められます）。",
		'local gate = object_unit("城の門")\nif gate ~= nil then\n    watch(gate, "fallen", "門が壊れた")\nend'],
	["hit,timer,hook", "object_state(name)", "名前 name の物の今の状態の名前です（normal・damaged・burning・broken・burnt・足せる状態の id）。無ければ nil。",
		'if object_state("倉庫") == "burning" then\n    set_object_state("倉庫", "hide_children", false)\nend'],
	["hit", "時戻しの爆弾　1 憑りつく（組み合わせの例）", "見本の作品の技 b04_rewind_bomb（補助の技）のかけたときの Lua です。選ばれた味方1人に保存を結び（持ち主＝味方、使い手＝自分）、保存できたら自分の技を封じます。続きは「戻る直前」と「時限の印」の同じ名前の例です。",
		'-- 選ばれた味方1人に憑りつく。憑りついている間、自分の技は封じる\nlocal me, ally = hit_attacker(), hit_target()\nif rewind_save(ally) then\n    skill_seal(me)\nend'],
	["rewind", "rewind_holder()", "時を戻す保存の持ち主（倒れた人）の番号です。命中時などでは、使い手（hit_attacker）の保存の持ち主で、保存が無ければ nil です。戻る直前の Lua（技の欄 rewind_lua）は、持ち主が倒れて実際に戻る刻みに、戻る前の戦場で1回動きます。ここで使われるのは巻き戻しで消えない要求（timer_set・timer_set_after・timer_clear・skill_seal・skill_unseal）だけで、戻った後に書いた順に適用します。status_apply・unit_damage・exp_add などの巻き戻しで消える要求は使われません（警告が1回出ます）。戻った後に何かしたいときは timer_set(u, 名前, rewind_to_tick() + 1) で印を使います。",
		"local fallen = rewind_holder()\nlocal x, y = unit_pos(fallen)"],
	["rewind", "rewind_caster()", "戻る直前の Lua で、時を戻す保存をした使い手の番号です（hit_attacker() と同じ）。ほかの場所では nil です。",
		"skill_unseal(rewind_caster())"],
	["rewind", "rewind_fallen_tick()", "戻る直前の Lua で、持ち主が倒れた刻みです。この刻みに印を付けると、戻った後に「前の時間で倒れた時刻」が来たときに動きます。ほかの場所では nil です。",
		'timer_set(rewind_caster(), "前の最期", rewind_fallen_tick())'],
	["rewind", "rewind_to_tick()", "戻る直前の Lua で、戻り先（保存した時）の刻みです。戻る直前の Lua の印は、この刻みより後に付けられます。ほかの場所では nil です。",
		'timer_set(rewind_caster(), "戻った直後", rewind_to_tick() + 1)'],
	["rewind", "select_units{base = \"unit\", ...}", "base = \"unit\" と base_unit = 番号で、その人を中心に選びます（倒れた人の場所も使えます）。味方・敵（side）と include_self は base_unit の人から見た向きです。ほかの base で base_unit を書くとエラーです。命中時・かけたとき・戻る直前・印の Lua で使えます。",
		'local foes = select_units{base = "unit", base_unit = rewind_holder(), shape = "circle", radius = 4, side = "enemy"}'],
	["rewind", "時戻しの爆弾　2 戻る直前（組み合わせの例）", "見本の技 b04_rewind_bomb の戻る直前の Lua です。倒れた味方のまわりの敵に、戻った直後に見せる印（show）と、前の時間で倒れた時刻の印（boom）を付け、使い手の封印を外します。巻き戻しは使い手ごとに1戦闘1回なので、この後は保存できず封印もされません。",
		'-- 憑りついた味方が倒れた：まわりの敵に爆弾を仕掛けてから時を戻す\nlocal fallen = rewind_holder()\nlocal foes = select_units{base = "unit", base_unit = fallen, shape = "circle", radius = 4, side = "enemy", count = 8}\nfor _, foe in ipairs(foes) do\n    timer_set(foe, "show", rewind_to_tick() + 1)\n    timer_set(foe, "boom", rewind_fallen_tick())\nend\nskill_unseal(rewind_caster())'],
	["timer", "timer_unit()", "印の Lua（技の欄 timer_lua）で、印の付いた人の番号です（hit_target() と同じ）。印の Lua は印の時刻が来た刻みに、印を外してから1回動きます。印の付いた人が倒れていれば動きません。ほかの場所では nil です。",
		"unit_damage(timer_unit(), 30)"],
	["timer", "timer_source()", "印の Lua で、印を付けた人の番号です（hit_attacker() と同じ）。付けた人が倒れていても印は動きます。ほかの場所では nil です。",
		"exp_add(timer_source(), 5)"],
	["timer", "timer_name()", "印の Lua で、動いた印の名前です。1つの技で名前を分けて、何種類も印を使えます。ほかの場所では nil です。",
		'if timer_name() == "fuse" then\n    unit_damage(timer_unit(), 60)\nend'],
	["timer", "時戻しの爆弾　3 印（組み合わせの例）", "見本の技 b04_rewind_bomb の印の Lua です。show の印で「爆弾の印」の状態を見せ、boom の印（前の時間で味方が倒れた時刻）で状態を外して120のダメージを与えます。",
		'-- 印の時刻が来た\nlocal foe = timer_unit()\nif timer_name() == "show" then\n    status_apply(foe, "b04_bomb_mark")\nelseif timer_name() == "boom" then\n    status_remove(foe, "b04_bomb_mark")\n    unit_damage(foe, 120)\nend'],
	# 合図（BATTLE-HOOKS §1・§2、#1608）。合図の Lua は技の欄「合図」に書き、技の Lua と同じ関数も使える。
	["hook", "合図の一覧", "技の欄「合図」と watch で使える合図です。日本語の名前と英字の ID のどちらでも書けます。倒れた fallen・敵を倒した kill・攻撃を受けた attacked・攻撃を当てた hit・召喚した summoned・レベルが上がった level_up・体力が○％を切った hp_below（percent）・状態が付いた status_added／状態が外れた status_removed（status）・区域に入った area_enter／区域を出た area_exit（area）・触れた touch（distance・side など）・技を使った cast（skill）・踏みとどまった endured・イベントが終わった event_done（event）。かっこの中は条件の欄です。",
		'return hook_on() == "attacked"'],
	["hook", "watch(units, on, name, options)", "units（番号か select_units の結果、64件まで）を合図 on で見張り、起きたらこの技の欄「合図」の name の行の Lua を動かします。options は times（既定 1）・seconds（既定 0＝終わりまで）と条件の欄です。受け付けた数を返し、次の刻みから効きます。命中時・かけたとき・印・合図の Lua で使えます。",
		'watch(select_units{shape = "circle", radius = 4, side = "ally"}, "攻撃を受けた", "盾の経験", {times = 3, seconds = 30})'],
	["hook", "unwatch(units, name)", "この技の name の見張りを外し、外した数を返します。",
		'unwatch(hit_target(), "盾の経験")'],
	["hook", "hook_unit()", "合図の Lua で、合図が起きた人（見張られる人）の番号です。合図の Lua の外では nil です。hit_target() も同じ人です。",
		"exp_add(hook_unit(), 5)"],
	["hook", "hook_other()", "合図の Lua で、誰から・相手の番号です（攻撃を受けたなら当てた人、触れたなら触れた相手）。無ければ nil です。",
		"if hook_other() ~= nil then status_apply(hook_other(), \"slow\") end"],
	["hook", "hook_amount()", "合図の Lua で、どれだけ（ダメージ・体力の％・新しいレベル・重ね数など）です。hit_damage() も同じ値です。",
		"exp_add(hook_unit(), hook_amount() * 0.5)"],
	["hook", "hook_on()", "合図の Lua で、起きた合図の ID（例 \"attacked\"）です。hook_detail() は状態ID・区域名・技ID・イベント名（無ければ nil）、hook_name() は動いている行の名前（無ければ \"\"）、hook_watcher() は見張る人（技の欄なら持ち主本人。hit_attacker() も同じ）です。",
		'if hook_on() == "status_added" and hook_detail() == "poison" then status_remove(hook_unit(), "poison") end'],
	["hook", "battle_event(name)", "合図の Lua の中だけで使えます。戦闘を止めて外のイベント name を呼び、終わったら戦闘を続けます（1回の実行で1件）。終わった後は合図「イベントが終わった」が動きます。",
		'battle_event("真の姿")'],
	["hook", "盾の心得（組み合わせの例）", "見本の技 b04_guard_lesson（常に効く技）の合図の Lua です。技の持ち主が攻撃を受けるたびに、受けたダメージの半分を経験値にします。",
		"exp_add(hook_unit(), hook_amount() * 0.5)"],
	["terrain", "battle_weather()", "戦闘開始時の天気IDを文字列で返します。add_terrain_effect(効果ID, 重数) で登録済みの地形効果を指定します。",
		'if battle_weather() == "rain" then\n    add_terrain_effect("slow", 1)\nend'],
	["terrain", "log(message)", "文字列または数値をログに出します。戻り値なし。terrain_id は現在の地形IDです。",
		"log(terrain_id)"],
	["gimmick", "units_in_area(team)", "設定した区域にいる人数を返します。0 は青、1 は赤、省略で両方です。判定の本文は真偽値を返します。",
		"return units_in_area(0) >= 4"],
	["gimmick", "units_on_object(team)", "指定した物の上の人数を返します。省略で両側を数えます。入れ替えは台本の「物・足場の差し替え」トラックに設定します。",
		"return units_on_object() >= 20"],
	["gimmick", "object_destroyed()", "「物」欄で選んだ耐久物や景観物が戦闘中に壊れたら true です。対象の指定がない場合や、体力がない物を選んだ場合は false です。",
		"return object_destroyed()"],
	["gimmick", "unit_count(team)", "区域を指定していれば区域内の人数を返し、それ以外では指定した物の上の人数を返します。勢力を省くと両側を数えます。",
		"return unit_count() >= 20"],
	["gimmick", "units_on_footing(team)", "「物・足場の差し替え」トラックで指定した足場の上の人数を数えます。勢力を省くと両側を数えます。",
		"return units_on_footing() >= 20"],
	["gimmick", "battle_seconds()", "戦闘の経過秒です。battle_tick() はシミュレーションの刻みを返します。発生条件は真偽値を返します。",
		"return battle_seconds() >= 10"],
	["gimmick", "chapter_value(id)", "戦略の章で記録した、出撃時点の値を読みます。未記録や戦略を経由しない試験戦闘では nil です。",
		'return chapter_value("橋の約束") == "守る"'],
	["gimmick", "battle_person_state(person_id)", "作品の人材IDを指定します。戦場で生存中なら alive、生きて撤退したら withdrawn、戦闘不能なら defeated、出撃していなければ absent です。本人が倒れた後で残った兵が撤退した場合も defeated が返ります。",
		"return battle_person_state('captain') == 'defeated'"],
	["gimmick", "battle_person_state(person_id)　撤退後の条件", "区域に着いた部隊を撤退させるには、開始条件に battle_person_in_area('captain', '出口') を return し、同じ台本に「人材の部隊を撤退させる」を追加します。時刻は0秒、人材IDは captain を指定します。IDと区域名は作品のものに置き換えてください。下の例は、本人が撤退したあと別の台本を始める条件です。",
		"return battle_person_state('captain') == 'withdrawn'"],
	["gimmick", "battle_person_in_area(person_id, area_id)", "生きている本人が指定した区域内にいれば true です。人材が欠場・戦闘不能・重複の場合や、区域が見つからない場合は false です。護衛の例では地図に「出口」という区域を作り、下の開始条件の captain を護衛する人材のIDに置き換えます。同じ台本に「戦闘の勝敗を決める」を追加し、時刻を0秒、勝つ側を「攻め側の勝ち」にします。",
		'return battle_person_in_area("captain", "出口")'],
	["gimmick", "battle_person_in_area(person_id, area_id)　護衛の追従を解除", "護衛の例では「人材の部隊を追従させる」の部隊に guard、追従先に captain を指定します。別の台本に下の開始条件を入れ、「部隊の追従を解除する」を0秒、部隊を guard にすると、captain が出口に着いたときに護衛が通常の行動に戻ります。人材IDと区域名は作品のものに置き換えてください。",
		'return battle_person_in_area("captain", "出口")'],
	["gimmick", "battle_person_level(person_id)", "その人材の隊長ユニットの今のレベルを返します。battle_person_exp_earned(person_id) はこの戦闘で得た経験値です。いない・成長の無い作品では 0 です。",
		'return battle_person_level("captain") >= 5'],
	[SHARED, "take(list, n)", "list の先頭から n 個（0以上の整数）を新しい配列で返します。配列の小関数はどれも渡した配列を書き換えず、いつも新しい配列を返します。配列は {...} で1番から隙間なく並べた表で、4096件までです。",
		"return take({\"a\", \"b\", \"c\"}, 2)"],
	[SHARED, "filter(list, fn)", "fn(要素) が真（nil・false 以外）を返した要素だけを、元の順で返します。",
		"return filter({1, 5, 9}, function(x) return x >= 5 end)"],
	[SHARED, "sort_by(list, fn, order)", "fn(要素) の値（数か文字）で並べた新しい配列を返します。order は \"asc\"（小さい順。省略）か \"desc\"（大きい順）。同じ値は元の順のままです（安定）。値が nil・数と文字の混ざり・NaN は誤りです。",
		"return sort_by({\"b\", \"a\", \"c\"}, function(x) return x end, \"desc\")"],
	[SHARED, "count(list, fn)", "要素の数を返します。fn を書くと、fn が真を返した要素の数です。",
		"return count({1, 5, 9}, function(x) return x > 3 end) == 2"],
	[SHARED, "contains(list, x)", "x と等しい要素があれば true です。",
		"return contains({\"a\", \"b\"}, \"b\")"],
	[SHARED, "union(a, b)・except(a, b)", "union は a の順に重なりを除いて並べ、続けて b のうちまだ無いものを b の順で足します。except は a の順で b に無いものだけを返します。要素は文字か整数です。",
		"return except(union({\"a\", \"b\"}, {\"c\"}), {\"b\"})"],
	[SHARED, "pick_random(list, n)・random_int(a, b)", "pick_random は list から重ならないように n 個（省略1）を選んだ新しい配列、random_int は a〜b の整数1つです。技の Lua では戦闘の乱数、一覧の決まりでは手番と呼び所から決まる乱数を使います。ギミックの開始では乱数を使えません（n が list の数以上の pick_random は乱数を使わないので使えます）。",
		"return pick_random({\"a\", \"b\", \"c\"}, 3)"],
	[SHARED, "find_persons{...}", "人材を探し、人材IDの配列を返します。欄は ids・faction・base・unit_type・troop・level_min・level_max・alive（既定は生きている人。false・\"any\"）・employed・in_battle（この戦闘に出ている）・has_skill・faction_leader・acted・where = function(id)・sort（\"level\"・\"-level\"・\"name\"・\"id\"・\"cost\"・\"-cost\" か function(id)）・limit（1〜4096）。読むだけです。戦闘では戦闘へ渡した人材の写しから探し、戦略を通らない戦闘では出撃した人材だけです。戦闘につながっていない下見では空の配列です。人材が多い作品では where より先に表の欄で絞ります。",
		"return find_persons{in_battle = true, sort = \"-level\", limit = 3}"],
	[SHARED, "person_get(id, key)", "人材の欄を読みます（読むだけ）。key は id・name・faction・base・leader・troop・level・battle_skill・skills・cost・alive・employed・faction_leader・acted・battle_bonuses・in_battle など。戦闘では state（alive・defeated・withdrawn・absent）も読めます。表や配列は写しが返ります。無い人材は nil、知らない欄は誤りです。",
		"return person_get(\"captain\", \"level\")"],
	["hit,gimmick", "person_units(id)", "その人材の本人の隊長の、生きているユニット番号の配列です（番号順。ふつう0か1件）。unit_person の逆です。倒れた人は入りません。",
		"local us = person_units(\"captain\")\nreturn #us > 0 and unit_hp(us[1]) * 2 < unit_max_hp(us[1])"],
	["hit,gimmick", "unit_distance_to(u, x, y)", "ユニットの中心と地点（マス）の距離です（unit_distance と同じ測り方）。unit_distance(a, b) は2人の距離です。倒れた人は nil です。",
		"local us = person_units(\"captain\")\nreturn #us > 0 and unit_distance_to(us[1], 10, 8) <= 2"],
	["hit,gimmick", "battle_time_left()", "戦闘の残り秒です。時間の制限が無ければ nil です。",
		"local left = battle_time_left()\nreturn left ~= nil and left <= 60"],
	["gimmick", "battle_weather()　戦闘中の天気", "ギミックの開始で、いまの天気の id を文字で返します（雨 rain・雪 snow・嵐 storm、天気が無ければ晴れ clear）。天気が移り変わる途中は、弱まっている間は元の天気、強まり始めたら次の天気です。地形の開始の battle_weather() は戦闘開始時の天気です。",
		'return battle_weather() == "rain" and battle_seconds() >= 30'],
	["gimmick", "weather_strength()", "ギミックの開始で、いまの天気の強さを 0〜1 の数で返します（1 がいちばん強い。晴れは 0）。降り始め・止み際は刻みごとに少しずつ変わります。",
		'return battle_weather() == "rain" and weather_strength() >= 0.5'],
	["hit", "find_persons{...}　使い手の勢力から2人を呼ぶ", "使い手と同じ勢力の、この戦闘に出ていない人材から2人を選んで写しを呼びます。召喚の写し（summon_person）と組み合わせた例です。",
		"local me = unit_person(hit_attacker())\nlocal ids = find_persons{faction = person_get(me, \"faction\"), in_battle = false}\nsummon_person{person = pick_random(except(ids, {me}), 2), place = \"caster\", seconds = 60}"],
	["gimmick", "select_units{...}　地点の周りに敵が3人以上なら", "ギミックの開始でも対象を選べます（#1792）。欄は技の select_units と同じですが、技を使う人がいないので、基準 base は unit（base_unit にユニット番号）・mark（地点・区域）・person（人材）だけです。mark・person で side を ally・enemy にするときは、どちらの陣営から見た味方・敵かを team = 0（青）か 1（赤）で書きます（side = \"both\" なら要りません）。unit では base_unit の人から見ます。形 circle・fan には radius が要り、fan・line は base = \"unit\" のときだけです。pick = \"random\" は「ここでは乱数を使えません」、skip_affected も使えません。地点の名前「橋」は作品のものに置き換えます。",
		'-- 地点「橋」の半径4マスに、青（0）から見た敵が3人以上いたら始める\nlocal foes = select_units{base = "mark", base_mark = "橋", radius = 4, side = "enemy", team = 0}\nreturn #foes >= 3'],
	["gimmick", "unit_pos(unit)・unit_is_leader(unit) など", "ギミックの開始でも技の Lua と同じユニットを読む関数が使えます：unit_is_leader・unit_is_building・unit_person・unit_origin・unit_is_copy・unit_type・unit_pos・unit_has_status・unit_stat（#1792）。範囲外の番号や倒れた人は nil（真偽の関数は false）、戦闘の外では空です。captain は作品の人材IDに置き換えます。",
		'-- 人材 captain の隊長が x 20 より東へ出たら始める\nlocal u = person_units("captain")[1]\nif u == nil then return false end\nlocal x, y = unit_pos(u)\nreturn x > 20 and unit_is_leader(u)'],
	["gimmick", "find_persons{...}　敵の残りが3人以下なら", "この戦闘に出た人材のうち、赤（1）の陣営で生きている隊長が3人以下になったら始めます。ギミックの開始では乱数は使えません。",
		"local left = count(find_persons{in_battle = true}, function(id)\n    local u = person_units(id)[1]\n    return u ~= nil and unit_side(u) == 1\nend)\nreturn left <= 3"],
	["list", "list_candidates()", "一覧の決まり（作品の list_rules の recruit・hire）で、今の候補の配列を返します。recruit は登用できる人材ID、hire は雇える兵種IDです。返した配列の順に、その中身だけが一覧に出ます（候補に無いものは足せません）。nil を返すと今のままです。CPU の登用・補充にも効きます。",
		"return list_candidates()"],
	["list", "list_base()・list_faction()・list_person()", "一覧の決まりの呼び所の値です。list_base は登用する拠点、list_faction は雇う側の勢力、list_person は兵を補充する人材です（hire のとき）。呼び所に無いものは nil です。",
		"return filter(list_candidates(), function(id) return person_get(id, \"faction\") ~= list_faction() end)"],
	["list", "list_candidates()　レベルの高い順に登用の一覧を並べる", "recruit の例です。登用の候補をレベルの高い順に並べます。",
		"return sort_by(list_candidates(), function(id) return person_get(id, \"level\") end, \"desc\")"],
	["list", "list_person()　Lv10 未満は騎士を雇えない", "hire の例です。補充する人材のレベルが10未満なら knight を候補から外します。knight は作品の兵種IDに置き換えます。",
		"if person_get(list_person(), \"level\") < 10 then\n    return filter(list_candidates(), function(t) return t ~= \"knight\" end)\nend"],
	["period", "heal(amount)", "継続効果の対象に回復を要求します。戻り値なし。量は正の数で、hp() と max_hp() で現在値と最大値を読めます。",
		"if hp() < max_hp() then\n    heal(4)\nend"],
	["period", "damage(amount)", "周期効果の対象にダメージを要求します。量は正の数です。heal と damage は合わせて1回だけ使えます。",
		"damage(2 * effect_stacks())"],
	["period", "apply_status(effect_id)", "周期効果の対象に、継続時間のある状態を1回だけ付けます。slow は作品にある効果IDに置き換えられます。",
		'apply_status("slow")'],
	["pick", "select_candidates()", "補助の技の「Luaで選ぶ」本文で、候補の表の配列を返します。1件は {u=番号, hp=, max_hp=, dist=基準からの距離, leader=隊長なら true, person=人材ID, type=兵種ID}、番号の小さい順で最大256件。選んだ番号の配列を return します（count 人まで）。戦場を読む unit_* や select_units はここでは使えません。",
		"local best\nfor _, c in ipairs(select_candidates()) do\n    if c.leader and (not best or c.hp < best.hp) then best = c end\nend\nreturn best and {best.u} or {}"],
	["pick", "select_caster()", "「Luaで選ぶ」本文で、技を使う人の番号を返します。",
		"local chosen = {}\nfor _, c in ipairs(select_candidates()) do\n    if c.u ~= select_caster() then chosen[#chosen + 1] = c.u end\n    if #chosen >= 2 then break end\nend\nreturn chosen"],
]

var _contexts := OptionButton.new()
var _search := LineEdit.new()
var _entries := ItemList.new()
var _signature := Label.new()
var _detail := Label.new()
var _example := TextEdit.new()
var _copy := Button.new()
var _insert: Button
var _source: TextEdit
var _initial_context := ""


static func add_source_button(parent: Control, source: TextEdit, context: String) -> void:
	var button := Button.new()
	button.name = &"LuaSourceReference"
	button.text = "Lua関数一覧…"
	button.tooltip_text = "この欄で使える関数を探して、例を挿入できます。"
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.pressed.connect(func():
		var reference := new()
		reference._source = source
		reference._initial_context = context
		source.add_child(reference))
	parent.add_child(button)


func _ready() -> void:
	name = &"LuaAuthorReference"
	title = "Lua関数一覧"
	max_size = Vector2i(1280, 650)
	get_ok_button().text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size = Vector2(880, 480)
	add_child(layout)
	var filter := HBoxContainer.new()
	layout.add_child(filter)
	_contexts.name = &"LuaReferenceContext"
	for key: String in CONTEXTS:
		_contexts.add_item(CONTEXTS[key])
		_contexts.set_item_metadata(_contexts.item_count - 1, key)
		if key == _initial_context:
			_contexts.select(_contexts.item_count - 1)
	_contexts.item_selected.connect(func(_index: int): _filter())
	filter.add_child(_contexts)
	_search.name = &"LuaReferenceSearch"
	_search.placeholder_text = "関数名・用途を検索"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_query: String): _filter())
	filter.add_child(_search)
	var parts := HSplitContainer.new()
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(parts)
	_entries.name = &"LuaReferenceEntries"
	_entries.custom_minimum_size.x = 300
	_entries.item_selected.connect(_show_example)
	parts.add_child(_entries)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parts.add_child(details)
	_signature.add_theme_font_size_override("font_size", 23)
	details.add_child(_signature)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_detail)
	_example.name = &"LuaReferenceExample"
	_example.editable = false
	_example.add_theme_color_override("font_readonly_color", Color("#e7edf5"))
	_example.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(_example)
	_copy.name = &"LuaReferenceCopy"
	_copy.text = "例をコピー"
	_copy.size_flags_horizontal = Control.SIZE_SHRINK_END
	_copy.pressed.connect(func(): DisplayServer.clipboard_set(_example.text))
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	details.add_child(actions)
	actions.add_child(_copy)
	if is_instance_valid(_source):
		_insert = Button.new()
		_insert.name = &"LuaReferenceInsert"
		_insert.text = "例を挿入"
		_insert.pressed.connect(_insert_example)
		actions.add_child(_insert)
	_filter()
	popup_centered.call_deferred(Vector2i(940, 560))
	_search.grab_focus.call_deferred()


# 利用場所と本文にある語を絞り、表示できる例だけを選ぶ。
func _filter() -> void:
	var key := String(_contexts.get_selected_metadata())
	var query := _search.text.strip_edges().to_lower()
	_entries.clear()
	for entry: Array in EXAMPLES:
		if not key.is_empty() and not entry_contexts(entry).has(key):
			continue
		var text_to_search := "%s %s %s %s" % [context_label(entry), entry[1], entry[2], entry[3]]
		if not query.is_empty() and query not in text_to_search.to_lower():
			continue
		_entries.add_item(entry[1])
		_entries.set_item_metadata(_entries.item_count - 1, entry)
	if _entries.item_count > 0:
		_entries.select(0)
		_show_example(0)
	else:
		_signature.text = "該当する例がありません"
		_detail.text = ""
		_example.clear()
		_copy.disabled = true
		if _insert != null:
			_insert.disabled = true


# 実行場所と引数の説明を、コピー対象のLua本文と並べて表示する。
func _show_example(index: int) -> void:
	var entry: Array = _entries.get_item_metadata(index)
	_signature.text = entry[1]
	_detail.text = "%s\n%s" % [context_label(entry), entry[2]]
	_example.text = entry[3]
	_copy.disabled = false
	if _insert != null:
		_insert.disabled = not (_source.editable and entry_contexts(entry).has(_initial_context))


# 1行の利用場所（「,」区切り）。
static func entry_contexts(entry: Array) -> PackedStringArray:
	return String(entry[0]).split(",")


# 利用場所の名前を「・」でつなぐ。
static func context_label(entry: Array) -> String:
	var names := PackedStringArray()
	for key in entry_contexts(entry):
		names.append(String(CONTEXTS.get(key, key)))
	return "・".join(names)


func _insert_example() -> void:
	if _insert.disabled or not _source.editable:
		return
	_source.insert_text_at_caret(_example.text)
	hide()
	_source.grab_focus.call_deferred()
	queue_free()
