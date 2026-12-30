// 物が弾を止める（blocks_shots、#3117）と、物の後ろの兵を守る（cover、#3118）。
// ・マスごとの値は GDScript（scripts/object_shots.gd）が物の定義から作り、set_shot_grid で丸ごと渡す。
//   物が壊れた・燃え尽きたときも、マスが変わるたびに作り直して渡す（壊れた物は止めない・守らない）。
// ・弾ごとに物を探さない。弾の線が通るマスだけを順に見て、マスの値を読むだけにする（軽く・速く）。
// ・地図にその物が無ければ配列は空で、どの関数もすぐ「止まらない・守らない」を返す（今までと同じ結果）。
//
// 決まり（高さの単位は 1 = 画面で 2px）
// ・まっすぐ飛ぶ弾の線の高さは、撃つ人の立つマスの高さ＋SHOT_EYE から、狙う相手の立つマスの高さ＋SHOT_EYE へ
//   長さに沿ってまっすぐ変わる。向きだけで撃つ弾（貫通・光線・跳ね返り）は、撃った所の高さ＋SHOT_EYE のまま。
// ・線がマスに入った所で「線の高さ ＜ そのマスの地面の高さ＋物の高さ」なら、そこで止まる。
//   撃つ人のマスと狙う相手のマスは調べない（自分の立つ城壁や、相手の立つ物には止められない）。
// ・山なりの弾は、物の高さが ARC_SHOT_CLEARANCE（20）以上のときだけ止まる（低い柵・城壁は越える）。
//
// 橋の上と下（#49、下を通れる橋）
// ・線の高さは、撃つ人・狙う相手の「立つ面」の高さ＋SHOT_EYE。橋の下（lv 2）の兵は地面（下の面）の高さ、
//   橋の上（lv 1）の兵は橋の上の面の高さ。向きだけで撃つ弾は、撃った人がまだ撃った所にいれば、その人の立つ面の高さ。
// ・撃つ人か狙う相手が橋の下（lv 2）のときは、下を通れる橋のマスを「板」として見る：線の高さが
//   板の下の面（橋の上の面−SHOT_DECK_THICK）から上の面（＋そのマスの物の高さ）の間を通ったら止まる。
//   板の下を通る線（橋の下どうし・橋の下から岸へ）は止まらない。撃つ人と狙う相手のマスの板も見る
//   （真上・真下の敵は、同じ橋の板が必ず間にある）。そのとき下を通れる橋のマスでは、ふつうの止め方（物の高さ）は使わない。
// ・橋の下が関わらない線（橋の上どうし・橋の上から岸へなど）は今までと同じ（板は見ない）。
// ・下を通れる橋も blocks_shots の物も無い地図では、どの関数もすぐ「止まらない」を返す（今までと同じ結果）。
//
// 貫通・跳ね返りの弾は、撃った時の線の高さと面（shot.eye・shot.layer）を弾に持たせ、撃った人が後で動いても
//   撃った時の高さで飛ぶ。橋の下から撃った弾は地面の高さで板の下を通り、橋の上の兵には当たらない。
//   橋の上から撃った弾・光線も橋の下の兵には当たらない（deck_between。どちらも橋の下が関わる地図だけ）。
//
// 原作式の弾（classic_core.cpp の ClassicRunner、#1493）も同じ決まりで止まる（classic_shot_stopped）：
//   弾が出たときに、撃った人の立つ面の高さ＋SHOT_EYE と面（lv）を弾に持たせる（貫通の弾と同じ。撃った人のマスで出た弾だけ。
//   ほかの所で出た次の部品などは、その所のマスの高さ・面 0）。弾が1コマに動いた線を見て、止まればそこで消える
//   （当たらない・次の部品も出さない。地図の外へ出た弾と同じ）。まっすぐ飛ぶ弾（missile・none の straight、速さのあるもの）は
//   物・橋の板すべて（橋の下から撃った弾は板の下を通る）、投げる弾（throw・arc）は高い物（ARC_SHOT_CLEARANCE 以上）だけ。
//   近接（sword）・回復・召喚・状態・突撃と、落とす（drop）・振る（swing）・回る（circle）弾、撃ち手にくっつく弾は見ない。
//   橋の上と下の間：まっすぐ飛ぶ弾は撃った時の面と相手の面の間に板があれば当たらない（deck_between、battle_classic.cpp の victims）。
//   原作の数値（速さ・当たり・ダメージ）は変えない。止める物も下を通れる橋も無い地図では呼ばない（今までと同じ道・同じ重さ）。
//
// 止められた弾（#3117 の続き）：止めたマスに体力のある物（耐久物のユニット、shot_owner）があれば、その弾のふつうの当たりを
//   その物に与える（ダメージの式・防御は今までの attack・原作式の当たりのまま）。当たるかの決まりも物に当てたときと同じ
//   （splash_hits：敵側の物にはいつも、味方の物には friendly_fire に従う。原作式の弾は attack_us）。体力の無い物・橋の板は何も受けない。
//   爆発する弾は止まった所（SHOT_STOP_BACK だけ手前）で爆発する：Ex の山なりの範囲の弾は着弾と同じ範囲の当たり（止めた物も必ず入る）、
//   追いかける弾は「当たった」ときの処理（impact_radius・当たりの地面の効果・子の弾）を止まった所で行う。
//   原作式の弾は止まった所で当たったものとして当たりの道を通る（当たりで出る次の部品・next_last の爆発など。classic_core.cpp の stop_hit）。
//   どれも弾が止められたときだけ動くので、止める物も下を通れる橋も無い地図では何も変わらない。
//
// 爆風は壁を越えない（#3117 の続き。blast_reaches）：範囲の当たり（Ex の範囲の技・山なりの弾の着弾 resolve_area_impact、
//   追いかける弾の巻き込み impact_radius と地面の効果の当たり area_victims、原作式の爆発・投げる弾などの当たり ClassicBridge::victims
//   （まっすぐ飛ぶ矢は除く。classic_blast）、
//   物の爆発 break_blast の当たり判定 hazard_hits）は、円・四角の中にいても、爆発の中心から相手への線が物・橋の板に
//   遮られたら当たらない。線の決め方はまっすぐ飛ぶ弾と同じ（shot_block_distance）：
//   ・線の高さは「中心のマスの立つ面の高さ＋SHOT_EYE」から「相手の立つ面の高さ＋SHOT_EYE」へ。中心のマスと相手のマスは調べない。
//   ・止めたマスがその相手（体力のある物）のマスなら届く（長い城壁の端で爆発しても、その城壁には当たる）。
//     弾を止めた物（struck）にも今までどおり必ず当たる。
//   ・爆発の面（blast_layer）：中心が下を通れる橋のマスでなければ 0。橋のマスなら、手がかり（撃った人・当たった相手の lv）が
//     橋の下（2）なら 2、ほかは橋の上（1）。山なりの弾の着弾は上から落ちるので 1。橋の上（1）と下（2）の間は届かない（deck_between）。
//   ・どれも、止める物も下を通れる橋も無い地図では呼ばない（今までと同じ道・同じ重さ・同じ結果）。
//   次の相手を探すだけのとき（連鎖の飛び移り・子の弾の相手探し SPLASH_SEARCH）は見ない。
//
// 瓦礫の体力（#3117 の続き、rubble_hp）：壊れた後も弾を止める瓦礫（定義の broken・states の broken／burnt に blocks_shots）に
//   rubble_hp を書くと、その瓦礫は止めた弾で削れる。止められた弾は、生きている物に当たるときと同じ式（attack・原作式の当たり）で、
//   守りだけを瓦礫の守り（broken の armor。書かなければ 0）にしてダメージを出し、瓦礫の体力から引く。0 になったら、
//   その物が持ち主のマス（shot_owner）の止める値を 0 にする（弾が通る。絵は表示側が変える：object_states.gd の view_state）。GDScript は rubble_left を見て
//   置いた物に rubble_cleared を付け、物の値を送り直す。当たるかの決まりは物に当てるときと同じ（味方の瓦礫は friendly_fire、
//   原作式は attack_us）。範囲の当たり（resolve_area_impact）も円の中・線の届く瓦礫を削る。rubble_hp の無い瓦礫は今までどおり何も受けない。
//
// CPU の狙い（Ex の動き方、battle_tactics_ex.cpp）：遠くへ撃つ兵は、狙いを決めるとき（敵を探し直す刻みだけ）に
//   相手までの線を1本見る。止まるなら、線の通る次に近い敵を狙う（近い順に AIM_LINE_TRIES 人まで線を見る）。
//   いなければ狙わずに部隊と一緒に進む。複数の技を持つ兵・原作式の技の兵も、線を見る技をまとめて見る（aim_lines）。
//   瓦礫を削って通す（瓦礫の体力の続き）：線を止めたのが、その兵の弾で削れる瓦礫（体力の残る瓦礫）だけなら「撃てる」とし、
//   線の通る敵より後に選ぶ（近い順の AIM_LINE_TRIES 人の中に線の通る敵がいなければ、その中で一番近い瓦礫越しの敵）。
//   撃った弾は瓦礫に止められて瓦礫を削り、0 になると線が通る。体力の無い壁・生きている物（攻める目標の城壁など）・橋の板で
//   止まる線は今までどおり撃たない。攻める目標の選び方（siege_ai.gd）は変えない。瓦礫の体力を入れていない戦闘は瓦礫を見ない。
//   瓦礫そのものを狙う（rubble_target）：CPU のほかの技を持たないふつうの弓・鉄砲（rubble_bow）は、選んだ瓦礫越しの敵が
//   届かない所にいるとき、または敵を選べないとき（部隊が攻める敵の隊長を見る）、その敵への線を届く所の削れる瓦礫だけがふさぐなら
//   （瓦礫の先は線が通る）、その瓦礫の物を狙いにする（倒れた物でも狙いのまま持つ：keeps_rubble_target）。技が使える刻みに、
//   瓦礫の真ん中への線で最初に止めるのがその瓦礫で届くなら、止められた矢と同じに削る（shoot_rubble）。立ち止まらず部隊と進む。
//   届く瓦礫越しの敵は今までどおりその敵を撃つ（弾が瓦礫を削る）。味方の瓦礫・人が動かす陣営・攻めていない部隊・
//   ほかの弾（追う弾・貫通・光線・山なりなど）や複数の技・原作式の技の兵は瓦礫そのものを狙わない。
//
// 景観物（木など）への物の爆発（break_blast）：GDScript の当たり判定（scenery.gd の add_hazard）も、walls の印があれば
//   中心から景観物の足元への線を blast_reaches_point で見て、壁の向こうの景観物を外す。
#include "battle_internal.h"

namespace vx {

void Battle::set_shot_grid(const std::vector<uint8_t> &block, const std::vector<uint8_t> &cover) {
	const size_t cells = static_cast<size_t>(W) * H;
	// 長さが合わない・全部 0 なら「無し」にして、弾の処理が今までの速い道を通るようにする。
	const auto usable = [cells](const std::vector<uint8_t> &values) {
		return values.size() == cells && std::any_of(values.begin(), values.end(), [](uint8_t v) { return v != 0; });
	};
	shot_block = usable(block) ? block : std::vector<uint8_t>{};
	shot_cover = usable(cover) ? cover : std::vector<uint8_t>{};
	for (uint8_t &value : shot_cover) value = std::min<uint8_t>(value, 100);
}

// 止められた弾が当たる物のマス（−1 か耐久物の番号）。長さが合わない・誰もいないなら「無し」。
void Battle::set_shot_owners(const std::vector<int> &owners) {
	const size_t cells = static_cast<size_t>(W) * H;
	const int count = (int)units.size();
	const bool usable = owners.size() == cells && std::any_of(owners.begin(), owners.end(), [](int v) { return v >= 0; })
			&& std::all_of(owners.begin(), owners.end(), [count](int v) { return v >= -1 && v < count; });
	shot_owner = usable ? owners : std::vector<int>{};
}

// cell で止められた source の弾が当たる物。生きている耐久物で、その弾がふつうに当たる相手（splash_hits）だけ。いなければ −1。
int Battle::shot_struck(const Unit &source, int cell, int profile) const {
	if (cell < 0 || cell >= (int)shot_owner.size()) return -1;
	const int id = shot_owner[cell];
	if (id < 0 || id >= (int)units.size()) return -1;
	const Unit &o = units[id];
	return o.fixed && splash_hits(source, o, profile) ? id : -1;
}

// 止められた弾のふつうの当たりを、止めた物に与える（物がいなければ、止めた瓦礫を削る。どちらも無ければ何もしない）。
void Battle::hit_stopping_object(Unit &source, int cell, int profile, bool impact_only) {
	const int id = shot_struck(source, cell, profile);
	if (id >= 0) attack(source, units[id], impact_only, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
	else if (!rubble_hp.empty()) wear_stopping_rubble(source, cell, profile, impact_only);
}

// ---- 爆風は壁を越えない（決まりはファイルの頭） ----

int Battle::blast_layer(Vec2 center, int hint) const {
	if (!has_under()) return 0;
	const int c = cidx(center);
	return under_of[c] < 0 ? 0 : (hint == 2 ? 2 : 1);
}

bool Battle::blast_reaches(Vec2 center, int layer, const Unit &o) const {
	if (deck_between(layer, o)) return false;   // 橋の上と下の間には板がある
	const int from = cidx(center), to = cidx(o.pos);
	if (from == to) return true;
	const Vec2 delta = o.pos - center;
	const double length = delta.length();
	if (!(length > 0)) return true;
	const double eye = (layer == 2 ? under_h[under_of[from]] : hts[from]) + SHOT_EYE;
	const bool deck = has_under() && (layer == 2 || o.lv == 2);
	int cell = -1;
	const double stop = shot_block_distance(center, delta / (float)length, length, eye, floor_h(o, to) + SHOT_EYE, 1, to, deck, &cell);
	if (!(stop < length)) return true;
	// 止めたのが相手の物そのもの（その物が持ち主のマス）なら届く
	return o.fixed && cell >= 0 && cell < (int)shot_owner.size() && shot_owner[cell] == o.id;
}

// 中心から地面の点 point（景観物の足元など、ユニットでない物）に爆風が届くか。面 0 の相手として blast_reaches と同じ決まりで見る
//   （爆発の面は 0 か 1 なので橋の板は見ない）。止める物も下を通れる橋も無い地図ではいつも届く。
bool Battle::blast_reaches_point(Vec2 center, Vec2 point) const {
	if (!shot_lines_matter()) return true;
	const int from = cidx(center), to = cidx(point);
	if (from == to) return true;
	const Vec2 delta = point - center;
	const double length = delta.length();
	if (!(length > 0)) return true;
	return !(shot_block_distance(center, delta / (float)length, length, hts[from] + SHOT_EYE, hts[to] + SHOT_EYE, 1, to) < length);
}

void Battle::blast_filter(Vec2 center, int layer, std::vector<int> &victims) const {
	size_t kept = 0;
	for (int id : victims) {
		if (blast_reaches(center, layer, units[id])) victims[kept++] = id;
	}
	victims.resize(kept);
}

// 原作式の弾の当たりが爆風の決まりを使うか：飛び道具として動く弾（剣・突撃・回復・召喚の光は除く）のうち、
//   弾そのものが線で止まるまっすぐ飛ぶ弾（classic_shot_line が AIM_LINE_STRAIGHT、#3170）を除くもの。
//   その場の爆発（速さ 0）・投げる弾（throw・arc）・落とす（drop）・振る（swing）・回る（circle）弾。
//   まっすぐ飛ぶ矢の当たりは今までどおり（壁の角の近くで矢の四角が向こうの兵に触れても当たる）。
bool Battle::classic_blast(const ClassicShot &shot, const ClassicPart &part) const {
	return shot.summon_phase == 0 && part.func != CLASSIC_HEAL && (classic_moves_as_missile(part.func) || shot.plain)
			&& classic_shot_line(shot, part) != AIM_LINE_STRAIGHT;
}

// ---- 瓦礫の体力（決まりはファイルの頭） ----

void Battle::set_rubble(int unit, float hp, float armor) {
	if (unit < 0 || unit >= (int)units.size()) return;
	if (rubble_hp.size() < units.size()) {
		rubble_hp.resize(units.size(), -1.0f);
		rubble_armor.resize(units.size(), 0.0f);
	}
	rubble_hp[unit] = std::isfinite(hp) && hp > 0 ? hp : -1.0f;
	rubble_armor[unit] = std::isfinite(armor) ? std::max(0.0f, armor) : 0.0f;
}

int Battle::rubble_struck(const Unit &source, int cell, int profile) const {
	if (cell < 0 || cell >= (int)shot_owner.size() || cell >= (int)shot_block.size() || shot_block[cell] == 0) return -1;
	const int id = shot_owner[cell];
	if (id < 0 || id >= (int)rubble_hp.size() || !(rubble_hp[id] > 0) || units[id].alive || id == source.id) return -1;
	const Unit &o = units[id];
	if (o.team == source.team && types[profile < 0 ? source.type : profile].friendly_fire < 1) return -1;   // splash_hits と同じ
	return id;
}

// 倒れた物のユニットの守りを、そのときだけ瓦礫の守りにして damage() を呼ぶ（ダメージの式は Ex・原作式とも今までのもの）。
template <class F> float Battle::rubble_guarded(Unit &o, F damage) {
	const UnitType &ot = types[o.type];
	const float keep_def = o.stat_bonus[STAT_DEFENSE], keep_mag = o.stat_bonus[STAT_MAGDEF], keep_m = o.m_def;
	const float armor = rubble_armor[o.id];
	o.m_def = 0;
	o.stat_bonus[STAT_DEFENSE] = 0;
	o.stat_bonus[STAT_DEFENSE] = armor - unit_stat(o, ot, STAT_DEFENSE);
	o.stat_bonus[STAT_MAGDEF] = 0;
	o.stat_bonus[STAT_MAGDEF] = armor - unit_stat(o, ot, STAT_MAGDEF);
	const float dmg = damage();
	o.stat_bonus[STAT_DEFENSE] = keep_def;
	o.stat_bonus[STAT_MAGDEF] = keep_mag;
	o.m_def = keep_m;
	return dmg;
}

void Battle::wear_rubble(int id, float damage) {
	if (!(damage > 0) || !(rubble_hp[id] > 0)) return;
	rubble_hp[id] -= damage;
	if (rubble_hp[id] > 0) return;
	rubble_hp[id] = 0.0f;   // 削れきった：この物が持ち主のマスは弾を止めない
	for (size_t c = 0; c < shot_owner.size() && c < shot_block.size(); c++) {
		if (shot_owner[c] == id) shot_block[c] = 0;
	}
}

// 止めた瓦礫を、その物に当てたときと同じ式（attack と同じ高い所の補正・ダメージの式）で削る。
void Battle::wear_stopping_rubble(Unit &source, int cell, int profile, bool impact_only) {
	(void)impact_only;
	const int id = rubble_struck(source, cell, profile);
	if (id < 0) return;
	Unit &o = units[id];
	const UnitType &t = types[profile < 0 ? source.type : profile];
	const int dh = std::clamp(source.h - o.h, 0, rules.high_ground_damage_max_steps);
	const float high = 1.0f + rules.high_ground_damage_per_step * (float)dh;
	wear_rubble(id, rubble_guarded(o, [&] { return combat().hit_damage(*this, source, o, t, 1.0f, high); }));
}

// 範囲の当たりが、円に触れて線の届く瓦礫（体力の残るもの）を削る。forced（止めた瓦礫）は円の外でも削る。番号の順。
void Battle::blast_wears_rubble(Unit &source, int profile, Vec2 center, float radius, int layer, int forced) {
	const UnitType &t = types[profile < 0 ? source.type : profile];
	const bool walls = shot_lines_matter();
	for (int id = 0; id < (int)rubble_hp.size(); id++) {
		if (!(rubble_hp[id] > 0)) continue;
		Unit &o = units[id];
		if (o.alive || id == source.id || (o.team == source.team && t.friendly_fire < 1)) continue;
		if (id != forced) {
			const float extent = radius + o.radius;
			if ((o.pos - center).length_sq() > extent * extent || (walls && !blast_reaches(center, layer, o))) continue;
		}
		const int dh = std::clamp(source.h - o.h, 0, rules.high_ground_damage_max_steps);
		const float high = 1.0f + rules.high_ground_damage_per_step * (float)dh;
		wear_rubble(id, rubble_guarded(o, [&] { return combat().hit_damage(*this, source, o, t, 1.0f, high); }));
	}
}

// start から direction（長さ 1）の向きに length まで進む線が、物に止められる距離。止まらなければ無限大。
// 線の高さは from_height（start）から to_height（length の所）へまっすぐ変わる。
// min_height より低い物は見ない（山なりの弾用）。start のマスと end_cell のマスは調べない。
// stop_cell：止まるときだけ止めたマスを書く（止まらなければ書かない。呼ぶ側が −1 にしておく）。
// deck が真なら、下を通れる橋のマスを板として見る（撃つ人のマスと end_cell のマスの板も見る。決まりはファイルの頭）。
double Battle::shot_block_distance(Vec2 start, Vec2 direction, double length, double from_height, double to_height,
		int min_height, int end_cell, bool deck, int *stop_cell) const {
	const double infinity = std::numeric_limits<double>::infinity();
	const bool decks = deck && has_under();
	if ((shot_block.empty() && !decks) || !(length > 0)) return infinity;
	const double sx = start.x, sy = start.y, dx = direction.x, dy = direction.y;
	const int step_x = dx < 0 ? -1 : 1, step_y = dy < 0 ? -1 : 1;
	int x = std::clamp((int)std::floor(sx), 0, W - 1), y = std::clamp((int)std::floor(sy), 0, H - 1);
	const double stride_x = dx == 0 ? infinity : 1.0 / std::abs(dx);
	const double stride_y = dy == 0 ? infinity : 1.0 / std::abs(dy);
	double next_x = dx == 0 ? infinity : (x + (dx > 0) - sx) / dx;
	double next_y = dy == 0 ? infinity : (y + (dy > 0) - sy) / dy;
	const int floor_height = std::max(1, min_height);
	// 板：線の高さが enter〜leave の間で、板の下の面と上の面の間を通るか
	const auto hits_deck = [&](int cell, double enter, double leave) {
		const double top = hts[cell] + (shot_block.empty() ? 0 : shot_block[cell]);
		const double bottom = hts[cell] - SHOT_DECK_THICK;
		const double a = from_height + (to_height - from_height) * (enter / length);
		const double b = from_height + (to_height - from_height) * (leave / length);
		return std::max(a, b) > bottom && std::min(a, b) < top;
	};
	if (decks && under_of[y * W + x] >= 0 && hits_deck(y * W + x, 0.0, std::min(length, std::min(next_x, next_y)))) {
		if (stop_cell) *stop_cell = y * W + x;
		return 0.0;
	}
	while (true) {
		const double at = std::min(next_x, next_y);
		if (at > length) return infinity;
		// 角だけに触れた脇のマスは通らない（跳ね返りの弾と同じ）。
		if (next_x == at) {
			x += step_x;
			next_x += stride_x;
		}
		if (next_y == at) {
			y += step_y;
			next_y += stride_y;
		}
		if (x < 0 || x >= W || y < 0 || y >= H) return infinity;
		const int cell = y * W + x;
		if (decks && under_of[cell] >= 0) {
			if (hits_deck(cell, at, std::min(length, std::min(next_x, next_y)))) {
				if (stop_cell) *stop_cell = cell;
				return at;
			}
			continue;   // 下を通れる橋のマスは板だけで決める
		}
		if (shot_block.empty()) continue;
		const int height = shot_block[cell];
		if (cell == end_cell || height < floor_height) continue;
		const double line = from_height + (to_height - from_height) * (at / length);
		if (line < (double)(hts[cell] + height)) {
			if (stop_cell) *stop_cell = cell;
			return at;
		}
	}
}

// from の兵から to の兵へまっすぐ飛ぶ弾（狙う相手のいる弾・ふつうの弓）が、物・橋の板に止められる距離。止まらなければ無限大。
//   線の高さは2人の立つ面の高さ＋SHOT_EYE。どちらかが橋の下なら板も見る（真上・真下なら 0）。
double Battle::shot_block_units(const Unit &from, const Unit &to, int *stop_cell) const {
	const double infinity = std::numeric_limits<double>::infinity();
	const bool low = has_under() && (from.lv == 2 || to.lv == 2);
	if (shot_block.empty() && !low) return infinity;
	const int to_cell = cidx(to.pos), from_cell = cidx(from.pos);
	if (low && split_layers(from, to) && from_cell == to_cell) {   // 真上・真下：同じ橋の板が間にある
		if (stop_cell) *stop_cell = from_cell;
		return 0.0;
	}
	const Vec2 delta = to.pos - from.pos;
	const double length = delta.length();
	if (!(length > 0)) return infinity;
	const Vec2 direction = delta / (float)length;
	return shot_block_distance(from.pos, direction, length, floor_h(from, from_cell) + SHOT_EYE, floor_h(to, to_cell) + SHOT_EYE,
			1, to_cell, low, stop_cell);
}

// from の兵の弓（弾の無い遠くからの攻撃）が to に届く前に止められるか。
//   橋の下が関わる線は、板などに当たればどこでも止まる（相手の立つマスの板も相手の手前にある）。
//   stop_cell：止まるときに止めたマス（当たる物を探すのに使う。止まらなければ書かない）。
bool Battle::shot_line_stops(const Unit &from, const Unit &to, int *stop_cell) const {
	const double stop = shot_block_units(from, to, stop_cell);
	if (!(stop < std::numeric_limits<double>::infinity())) return false;
	if (has_under() && (from.lv == 2 || to.lv == 2)) return true;
	return stop < std::max(0.0f, from.pos.distance_to(to.pos) - to.radius);
}

// 向きだけで撃つ弾（貫通・光線）の線の高さ。撃った人が橋の下（lv 2）にいて、まだ撃った所のマスにいれば地面（下の面）の高さ。
//   ほかは撃った所のマスの高さ（今までと同じ）。弾に印を持たせないので、撃った人が動いた後は撃った所のマスの高さになる。
double Battle::shot_eye_at(Vec2 origin, const Unit &source) const {
	const int c = cidx(origin);
	return (source.lv == 2 && has_under() && cidx(source.pos) == c ? floor_h(source, c) : hts[c]) + SHOT_EYE;
}

// 1つの技の型が、狙いを決めるときに見る線（AIM_LINE_STRAIGHT・AIM_LINE_ARC。見ないなら 0）。start_attack と同じ順に技の種類を見る。
//   近接・範囲（山なりでない）・地面の効果・召喚・回復・補助は見ない。真上から落とす山なりの弾も見ない（止まらない）。
//   原作式の技（#1493）は、最初の部品の種類と動き方で決める：まっすぐ飛ぶ弾（straight）は物・橋の板すべて、
//   山なりの弾（throw・arc）は高い物だけ。近接（sword）・回復・召喚・状態・突撃と、真上から落とす（drop）・振る（swing）・
//   回る（circle）弾は見ない。原作式の弾そのものも同じ決まりで止まる（classic_shot_stopped）。
int Battle::profile_aim_line(const UnitType &t) const {
	if (!t.ranged || t.ally_heal_amount > 0 || t.ally_buff.enabled) return 0;
	if (t.classic_skill >= 0) {
		const ClassicPart &entry = classic_book.parts[classic_book.skills[t.classic_skill].entry];
		if (!classic_moves_as_missile(entry.func)) return 0;
		if (entry.movetype == CLASSIC_MOVE_STRAIGHT) return AIM_LINE_STRAIGHT;
		if (entry.movetype == CLASSIC_MOVE_THROW || entry.movetype == CLASSIC_MOVE_ARC) return AIM_LINE_ARC;
		return 0;
	}
	if (t.homing.speed > 0 || t.piercing.speed > 0 || t.ricochet.speed > 0 || t.chain.speed > 0) return AIM_LINE_STRAIGHT;
	if (t.instant_beam.width > 0) return AIM_LINE_STRAIGHT;
	if (t.area_burst.windup > 0) return t.area_burst.arc_height > 0 && !t.area_burst.arc_drop ? AIM_LINE_ARC : 0;
	if (t.ground_field.duration > 0 || t.summon_wave.unit_type >= 0) return 0;
	return AIM_LINE_STRAIGHT;   // ふつうの弓・鉄砲
}

// 兵の技すべて（自分の技と、複数の技 #1797・#1112 のほかの技）が見る線を合わせたもの。
//   どの技を使うかは撃つときに決まる（届いて使える最初の技）ので、狙いを決めるときは、線を見る技の
//   どれを使っても止まらない相手だけを選ぶ（まっすぐ飛ぶ技が1つでもあれば低い壁の向こうも選ばない）。
int Battle::aim_lines(const UnitType &t) const {
	int lines = profile_aim_line(t);
	for (int alt : t.classic_alternates) lines |= profile_aim_line(types[alt]);
	for (int alt : t.skill_alternates) lines |= profile_aim_line(types[alt]);
	return lines;
}

// u が o を撃ったとき、lines の線（aim_lines）がどれも物・橋の板に止められないか。
bool Battle::aim_line_clear(const Unit &u, int lines, const Unit &o) const {
	return aim_line_state(u, lines, o, false) == AIM_CLEAR;
}

// u の弾が cell で止まったとき、その瓦礫を削れるか（体力の残る瓦礫で、当たる決まりは止められた弾と同じ rubble_struck）。
//   橋の下が関わる線（deck）の、下を通れる橋のマスは板なので瓦礫ではない。
bool Battle::wearable_rubble_at(const Unit &u, int cell, bool deck) const {
	if (cell < 0 || (deck && has_under() && under_of[cell] >= 0)) return false;
	return rubble_struck(u, cell, -1) >= 0;
}

// 線が stop（start からの距離、止めたマス cell）で止められたとき、そこが u の弾で削れる瓦礫なら、そのマスの先から続きを見る。
//   削れない物・橋の板で止まればその距離（start から）、最後まで瓦礫にしか止められなければ無限大。
//   瓦礫のマスへ少しだけ入った所から見直す（shot_block_distance は start のマスを調べないので、その瓦礫は数えない）。
double Battle::line_past_rubble(const Unit &u, Vec2 start, Vec2 direction, double length, double from_height, double to_height,
		int min_height, int end_cell, bool deck, double stop, int cell) const {
	const double infinity = std::numeric_limits<double>::infinity();
	for (int guard = 0; guard < W + H && stop < infinity; guard++) {   // 1回ごとに1マスは進む
		if (!wearable_rubble_at(u, cell, deck)) return stop;
		const double offset = stop + 1e-4;
		if (!(offset < length)) return infinity;
		const double height = from_height + (to_height - from_height) * (offset / length);
		int next = -1;
		const double more = shot_block_distance(start + direction * (float)offset, direction, length - offset, height, to_height,
				min_height, end_cell, deck, &next);
		stop = more < infinity ? offset + more : infinity;
		cell = next;
	}
	return stop;
}

// u が o を撃ったときの線の様子（AIM_CLEAR・AIM_RUBBLE・AIM_BLOCKED）。決まりは aim_line_clear と同じで、
//   wear のときだけ、止めたのが u の弾で削れる瓦礫ならその先も見る（瓦礫の先がほかに止められなければ AIM_RUBBLE）。
//   止まらない線・瓦礫でない物で止まる線は、最初の1本の線だけで決まる（瓦礫が無ければ今までと同じ手間）。
int Battle::aim_line_state(const Unit &u, int lines, const Unit &o, bool wear) const {
	const double infinity = std::numeric_limits<double>::infinity();
	bool rubble = false;
	if (lines & AIM_LINE_STRAIGHT) {
		int cell = -1;
		const double stop = shot_block_units(u, o, &cell);
		if (stop < infinity) {
			// shot_line_stops と同じ：橋の下が関わる線はどこで止まっても、ほかは相手の体より手前で止まれば止まる
			const bool low = has_under() && (u.lv == 2 || o.lv == 2);
			const double body = std::max(0.0f, u.pos.distance_to(o.pos) - o.radius);
			if (low || stop < body) {
				if (!wear || !wearable_rubble_at(u, cell, low)) return AIM_BLOCKED;
				const int from_cell = cidx(u.pos), to_cell = cidx(o.pos);
				const Vec2 delta = o.pos - u.pos;
				const double length = delta.length();
				const double rest = line_past_rubble(u, u.pos, delta / (float)length, length, floor_h(u, from_cell) + SHOT_EYE,
						floor_h(o, to_cell) + SHOT_EYE, 1, to_cell, low, stop, cell);
				if (rest < infinity && (low || rest < body)) return AIM_BLOCKED;
				rubble = true;
			}
		}
	}
	if ((lines & AIM_LINE_ARC) && !shot_block.empty()) {
		const Vec2 delta = o.pos - u.pos;
		const double length = delta.length();
		if (length > 0) {
			const double below = -1e9;   // arc_shot_blocked と同じ：線の高さは見ない
			const Vec2 direction = delta / (float)length;
			const int to_cell = cidx(o.pos);
			int cell = -1;
			const double stop = shot_block_distance(u.pos, direction, length, below, below, ARC_SHOT_CLEARANCE, to_cell, false, &cell);
			if (stop < length) {
				if (!wear || !wearable_rubble_at(u, cell, false)) return AIM_BLOCKED;
				if (line_past_rubble(u, u.pos, direction, length, below, below, ARC_SHOT_CLEARANCE, to_cell, false, stop, cell) < length) {
					return AIM_BLOCKED;
				}
				rubble = true;
			}
		}
	}
	return rubble ? AIM_RUBBLE : AIM_CLEAR;
}

// 半径 r の中で、lines の線が止められない一番近い敵。いなければ、線が削れる瓦礫にだけ止められる一番近い敵（瓦礫を撃って削る）。
//   どちらもいなければ -1。近い順に AIM_LINE_TRIES 人まで（一番近い敵を含む）線を見て、線の通る敵が見つかった所で終わる。
//   一番近い敵の線が通れば nearest_enemy と同じ敵になる。瓦礫の体力を入れていない戦闘（rubble_hp が空）は瓦礫を見ない。
int Battle::nearest_clear_enemy(const Unit &u, float r, int lines) const {
	int near[AIM_LINE_TRIES];
	const int count = nearest_enemies(u, r, near, AIM_LINE_TRIES);
	const bool wear = !rubble_hp.empty();
	int worn = -1;
	for (int k = 0; k < count; k++) {
		const int state = aim_line_state(u, lines, units[near[k]], wear && worn < 0);
		if (state == AIM_CLEAR) return near[k];
		if (state == AIM_RUBBLE) worn = near[k];
	}
	return worn;
}

// ---- 瓦礫そのものを狙う（決まりはファイルの頭） ----

// ほかの技を持たないふつうの弓・鉄砲（弾の無い遠くからの攻撃。start_attack の最後の道）か。
bool Battle::rubble_bow(const UnitType &t) const {
	return t.ranged && t.ally_heal_amount <= 0 && !t.ally_buff.enabled && t.classic_skill < 0 && t.classic_charge < 0
			&& t.classic_alternates.empty() && t.skill_alternates.empty()
			&& t.homing.speed <= 0 && t.piercing.speed <= 0 && t.ricochet.speed <= 0 && t.chain.speed <= 0
			&& t.instant_beam.width <= 0 && t.area_burst.windup <= 0 && t.ground_field.duration <= 0 && t.summon_wave.unit_type < 0;
}

// u の弓が cell（start からの距離 stop で止まるマス）まで届くか。届く距離は can_attack と同じ（高い所からは少し遠くへ届く）。
bool Battle::rubble_in_reach(const Unit &u, const UnitType &t, int cell, double stop) const {
	const float reach = t.reach + u.m_range + rules.ranged_range_per_step * (float)std::max(0, u.h - hts[cell]);
	return stop - u.radius <= reach;
}

// u から敵 o への線が、削れる敵の瓦礫だけにふさがれ（瓦礫の先は通る）、最初にふさぐ瓦礫が届く所にあれば、その瓦礫の物の番号。ほかは −1。
int Battle::rubble_in_the_way(const Unit &u, const Unit &o, const UnitType &t) const {
	if (rubble_hp.empty() || !o.alive || o.team == u.team) return -1;
	if (aim_line_state(u, AIM_LINE_STRAIGHT, o, true) != AIM_RUBBLE) return -1;
	int cell = -1;
	const double stop = shot_block_units(u, o, &cell);
	if (!(stop < std::numeric_limits<double>::infinity()) || cell < 0 || cell >= (int)shot_owner.size()) return -1;
	const int id = shot_owner[cell];
	if (id < 0 || units[id].team == u.team || !rubble_in_reach(u, t, cell, stop)) return -1;
	return id;
}

// CPU の Ex のふつうの弓の狙いの続き（choose_target が線を見て選んだ後）：瓦礫そのものを狙うなら、その瓦礫の物の番号。
//   ・選んだ敵が届かない所にいて、その敵への線を削れる瓦礫だけがふさぐなら、届く所の瓦礫を撃つ（瓦礫越しの敵は届くまで撃てない）。
//   ・敵を選べなければ、部隊が攻める敵の隊長への線をふさぐ瓦礫を撃つ（敵は探す距離の外）。
//   どちらでもなければ tgt のまま。
int Battle::rubble_target(const Unit &u, const Squad &sq, const UnitType &t, int tgt) const {
	if (rubble_hp.empty() || !rubble_bow(t) || !cpu_drives(sq) || sq.manual) return tgt;
	if (tgt >= 0) {
		if (can_attack(u, units[tgt], 0.0f)) return tgt;
		const int id = rubble_in_the_way(u, units[tgt], t);
		return id >= 0 ? id : tgt;
	}
	if (sq.order != ORDER_ATTACK || sq.target_squad < 0 || sq.target_squad >= (int)squads.size() || !squads[sq.target_squad].alive) return tgt;
	const Unit &o = units[squads[sq.target_squad].leader];
	if (untargetable(o)) return tgt;
	const int id = rubble_in_the_way(u, o, t);
	return id >= 0 ? id : tgt;
}

// u から瓦礫の物 id の真ん中へ撃つ線で、最初に止めるのがその瓦礫（削れるもの）で、届く所なら、止めるマス。ほかは −1。
//   瓦礫の真ん中のマスも調べる（ふつうの弓の線は狙う相手のマスを調べないが、ここでは瓦礫そのものが相手）。
int Battle::rubble_aim_cell(const Unit &u, const UnitType &t, int id) const {
	if (id < 0 || id >= (int)rubble_hp.size() || !(rubble_hp[id] > 0) || units[id].alive || units[id].team == u.team) return -1;
	const Unit &o = units[id];
	const Vec2 delta = o.pos - u.pos;
	const double length = delta.length();
	if (!(length > 0)) return -1;
	const int from_cell = cidx(u.pos), to_cell = cidx(o.pos);
	const bool deck = has_under() && u.lv == 2;
	int cell = -1;
	const double stop = shot_block_distance(u.pos, delta / (float)length, length, floor_h(u, from_cell) + SHOT_EYE,
			hts[to_cell] + SHOT_EYE, 1, -1, deck, &cell);
	if (!(stop < std::numeric_limits<double>::infinity()) || cell < 0 || cell >= (int)shot_owner.size()) return -1;
	if (shot_owner[cell] != id || !wearable_rubble_at(u, cell, deck) || !rubble_in_reach(u, t, cell, stop)) return -1;
	return cell;
}

// 倒れた物を狙いのまま持ち続けてよいか（CPU の Ex のふつうの弓が、体力の残る敵の瓦礫を狙っているとき）。
bool Battle::keeps_rubble_target(const Unit &u, const Squad &sq, const UnitType &t, int id) const {
	if (rubble_hp.empty() || id < 0 || id >= (int)rubble_hp.size() || !(rubble_hp[id] > 0)) return false;
	return !units[id].alive && units[id].team != u.team && rubble_bow(t) && cpu_drives(sq) && !sq.manual && tactics(sq).aims_at_rubble();
}

// 瓦礫を狙う兵の1刻み：技が使えて、瓦礫へ撃つ線が最初にその瓦礫で止まり届くなら、止められた矢と同じに瓦礫を削る
//   （hit_stopping_object。ダメージの式・守りは瓦礫に当たる矢と同じ）。線が変わって届かなければ狙いを外す。
//   撃っても撃たなくても、立ち止まらずに部隊と一緒に進む（部隊の行き先は変えない）。
void Battle::shoot_rubble(Unit &u, Squad &sq, const UnitType &t, int id, const SkillCastGate &casts) {
	if (skill_ready(u) && casts.permits(u, nullptr, tick)) {
		const int cell = rubble_aim_cell(u, t, id);
		if (cell < 0) {
			u.target = -1;   // 次の狙いの回で選び直す
		} else {
			const Vec2 d = Vec2((float)(cell % W) + 0.5f, (float)(cell / W) + 0.5f) - u.pos;
			if (d.length_sq() > 0.0f) u.set_facing(d.normalized());
			note_cast(u, -1, u.type);
			shots_blocked++;
			hit_stopping_object(u, cell, -1, false);
			spend_skill(u, t.cooldown * u.m_cooldown);
			vt_spend_mp(u, t);
		}
	}
	move_by_style(u, sq, -1);
}

// nearest_enemy と同じ候補・同じ距離で、近い順（同じ距離なら番号の小さい順）に最大 n 人を out に入れる。入れた人数を返す。
//   1回の升目の走査で、小さな並びに入れながら選ぶ（候補を全部集めて並べ替えない）。
int Battle::nearest_enemies(const Unit &u, float r, int *out, int n) const {
	const bool needs_live = needs_live_target(u);
	float dist[AIM_LINE_TRIES];
	n = std::min(n, AIM_LINE_TRIES);
	int count = 0;
	const int g0x = std::clamp((int)(u.pos.x - r), 0, W - 1), g1x = std::clamp((int)(u.pos.x + r), 0, W - 1);
	const int g0y = std::clamp((int)(u.pos.y - r), 0, H - 1), g1y = std::clamp((int)(u.pos.y + r), 0, H - 1);
	for (int gy = g0y; gy <= g1y; gy++) {
		for (int gx = g0x; gx <= g1x; gx++) {
			for (int i = head[gy * W + gx]; i >= 0; i = next[i]) {
				const Unit &o = units[i];
				if (!enemy_candidate(u, o, needs_live)) continue;
				const float d = u.pos.distance_to(o.pos) - o.radius - u.radius;
				if (!(d < r)) continue;
				// (距離, 番号) の順で入る場所を後ろから探す。いっぱいで最後より遠ければ入れない
				int k = count;
				while (k > 0 && (d < dist[k - 1] || (d == dist[k - 1] && o.id < out[k - 1]))) k--;
				if (k >= n) continue;
				for (int m = std::min(count, n - 1); m > k; m--) {
					dist[m] = dist[m - 1];
					out[m] = out[m - 1];
				}
				dist[k] = d;
				out[k] = o.id;
				count = std::min(count + 1, n);
			}
		}
	}
	return count;
}

// 遠くからの攻撃のダメージに掛ける倍率（1 = 守られない）。
// 決まり：相手の立つマスの遮蔽と、相手のマスから攻めてくる人の向きへ1マス隣の遮蔽の、大きい方の割合だけ減らす。
//   向きは8方向に丸める（横と縦の差が2倍以上なら真横・真縦、それより近ければ斜め）。
//   攻めてくる人がそのマスにいるときは、そのマスは守らない（同じ茂みの中・同じ壁の上どうし）。
float Battle::shot_cover_factor(const Unit &attacker, const Unit &target) const {
	if (shot_cover.empty()) return 1.0f;
	const int here = cidx(target.pos);
	const int from = cidx(attacker.pos);
	int cover = here == from ? 0 : shot_cover[here];
	const float dx = attacker.pos.x - target.pos.x, dy = attacker.pos.y - target.pos.y;
	const int sx = std::abs(dx) * 2.0f >= std::abs(dy) ? (dx > 0) - (dx < 0) : 0;
	const int sy = std::abs(dy) * 2.0f >= std::abs(dx) ? (dy > 0) - (dy < 0) : 0;
	const int x = here % W + sx, y = here / W + sy;
	if ((sx != 0 || sy != 0) && x >= 0 && x < W && y >= 0 && y < H) {
		const int cell = y * W + x;
		if (cell != from) cover = std::max<int>(cover, shot_cover[cell]);
	}
	return 1.0f - (float)std::min(cover, 100) * 0.01f;
}

// 原作式の弾が見る線（AIM_LINE_STRAIGHT・AIM_LINE_ARC。見ないなら 0）。決まりはファイルの頭。
//   次の部品で出た弾（plain）は働きに関わらず飛び道具として動くので、動き方だけで決める（召喚の光は除く）。
int Battle::classic_shot_line(const ClassicShot &shot, const ClassicPart &part) const {
	if (shot.summon_phase != 0 || !(classic_moves_as_missile(part.func) || shot.plain)) return 0;
	if (part.movetype == CLASSIC_MOVE_STRAIGHT) return part.speed != 0.0f ? AIM_LINE_STRAIGHT : 0;   // 速さ 0 はその場の弾・くっつく弾
	if (part.movetype == CLASSIC_MOVE_THROW || part.movetype == CLASSIC_MOVE_ARC) return AIM_LINE_ARC;
	return 0;
}

// 出た原作式の弾の線の高さと面。撃った人のマスで出た弾は撃った人の立つ面（橋の下なら地面）、ほかは出た所のマスの高さ・面 0。
void Battle::classic_shot_launch(ClassicShot &shot) const {
	const int c = cidx(shot.start * (1.0f / CLASSIC_PX));
	const bool own = shot.owner >= 0 && shot.owner < (int)units.size() && units[shot.owner].alive && cidx(units[shot.owner].pos) == c;
	shot.layer = own ? units[shot.owner].lv : 0;
	shot.eye = (float)((own ? floor_h(units[shot.owner], c) : hts[c]) + SHOT_EYE);
}

// 原作式の弾が、このコマに from_px から今の位置（どちらも px）まで動いた線で、物・橋の板に止められたか。止められたら数える。
//   まっすぐ飛ぶ弾は撃った時の高さのまま（貫通の弾と同じ）で、狙う相手の立つマスは調べない。投げる弾は着く所のマスを調べない。
//   1コマ目の線の始まり（撃った人のマス）も調べない（shot_block_distance は始まりのマスを見ない）。
//   止められたら弾を止まった所（SHOT_STOP_BACK だけ手前）へ戻し、struck に当たる物（止めたマスの体力のある物。いなければ −1）を入れる。
//   当たるかは原作式の当たる相手（attack_us、ClassicBridge::victims）と同じ決まり。回復の部品は物に当たらない。
bool Battle::classic_shot_stopped(ClassicShot &shot, const ClassicPart &part, Vec2 from_px, int &struck) {
	struck = -1;
	const int line = classic_shot_line(shot, part);
	if (line == 0 || (line == AIM_LINE_ARC && shot_block.empty())) return false;
	if (shot.layer < 0) classic_shot_launch(shot);   // 止める物ができる前に出た弾
	const Vec2 from = from_px * (1.0f / CLASSIC_PX);
	const Vec2 delta = shot.pos * (1.0f / CLASSIC_PX) - from;
	const double length = delta.length();
	if (!(length > 0)) return false;
	const Vec2 direction = delta / (float)length;
	double stop;
	int cell = -1;
	if (line == AIM_LINE_STRAIGHT) {
		const bool aimed = shot.target >= 0 && shot.target < (int)units.size() && units[shot.target].alive;
		stop = shot_block_distance(from, direction, length, shot.eye, shot.eye, 1, aimed ? cidx(units[shot.target].pos) : -1,
				shot.layer == 2, &cell);
	} else {
		const double below = -1e9;   // arc_shot_stop と同じ：線の高さは見ない（物の高さだけ）
		stop = shot_block_distance(from, direction, length, below, below, ARC_SHOT_CLEARANCE, cidx(shot.goal * (1.0f / CLASSIC_PX)),
				false, &cell);
	}
	if (!(stop < std::numeric_limits<double>::infinity())) return false;
	shots_blocked++;
	shot.pos = (from + direction * (float)std::max(0.0, stop - SHOT_STOP_BACK)) * CLASSIC_PX;
	if (cell >= 0 && cell < (int)shot_owner.size() && part.func != CLASSIC_HEAL) {
		const int id = shot_owner[cell];
		const bool live = id >= 0 && id < (int)units.size() && units[id].alive && units[id].fixed;
		const bool rubble = !live && id >= 0 && id < (int)rubble_hp.size() && rubble_hp[id] > 0 && shot_block[cell] != 0;
		if ((live || rubble) && id != shot.owner) {
			const Unit &o = units[id];
			const int us = part.attack_us;   // ClassicBridge::victims と同じ（混乱の入れかえは乱数を引くので見ない）
			const bool take = us == 0 ? o.team != shot.team : (us != 7 && ((((us & 1) != 0) == (o.team == shot.team)) || (us & 2) != 0));
			if (take && live) struck = id;
			// 瓦礫（倒れた物）：当たりを調べて当てる部品（stop_hit が strike するもの）なら、原作式の当たりと同じ式で削る
			if (take && rubble && part.damage >= 0 && part.has_str && shot.owner >= 0 && shot.owner < (int)units.size()) {
				Unit &u = units[shot.owner];
				Unit &r = units[id];
				const int dh = std::clamp(u.h - r.h, 0, rules.high_ground_damage_max_steps);
				const float high = 1.0f + rules.high_ground_damage_per_step * (float)dh;
				wear_rubble(id, rubble_guarded(r, [&] { return vt_damage_of(u, r, part.vt, part.range / CLASSIC_PX, 1.0f, true) * high; }));
			}
		}
	}
	return true;
}

} // namespace vx
