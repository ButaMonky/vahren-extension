#include <iterator>
#include <utility>
// 原作式の技の弾（#1493 段階2）。仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.2、
// 解析資料 REF_SIMPLE_BATTLE_ENGINE §11（飛び道具の1反復）。
#include "battle_core.h"
#include "classic_visual.h"
#include "classic_support_arc.h"

#include <algorithm>
#include <cmath>

namespace vx {

namespace {

// Original 0x54E0B0 -> 0x551490 mutates the passed target while creating the falling visual.
bool drop_selected_stat(const ClassicPart &part) {
	return part.vt_drop_selected_stat && part.func == CLASSIC_HEAL && part.movetype == CLASSIC_MOVE_DROP &&
			part.speed > 0 && part.height > 0 && part.send_target && part.attack_us == 0 &&
			part.stat == (HEAL_STAT_LIST | (1 << STAT_DEFENSE) | (1 << STAT_DEXT)) &&
			part.has_str && part.vt.str_pct < 0 && part.damage == 0 && part.time == 0 &&
			part.wait_time == 0 && part.wait_time2 == 0 && part.rush <= 1 &&
			std::none_of(part.next.begin(), part.next.end(), [](const auto &refs) { return !refs.empty(); }) &&
			part.afterhit.empty() && part.afterdeath.empty();
}

constexpr float DEG = 3.14159265358979323846f / 180.0f;

Vec2 rotate(Vec2 v, float degree) {
	const float c = std::cos(degree * DEG), s = std::sin(degree * DEG);
	return Vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

float signed_angle(Vec2 a, Vec2 b) {
	return std::atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y) / DEG;
}

float spread(ClassicWorld &world, float r) {
	return r > 0.0f ? (world.rand01() * 2.0f - 1.0f) * r : 0.0f;
}

Vec2 unit_at(float degree) {
	return Vec2(std::cos(degree * DEG), std::sin(degree * DEG));
}

// 落ちる所へ飛んで落ちてから当たる型（throw・arc・下へ落ちる drop）。
bool lands(const ClassicPart &part) {
	return part.movetype == CLASSIC_MOVE_THROW || part.movetype == CLASSIC_MOVE_ARC ||
			(part.movetype == CLASSIC_MOVE_DROP && part.speed > 0.0f);
}

// 上がる drop（speed が 0 以下）。地面から高さ height まで上がる。
bool rises(const ClassicPart &part) {
	return part.movetype == CLASSIC_MOVE_DROP && part.speed <= 0.0f;
}

// 弾の続く時間（コマ）。−1 は決まりなし。原作は time を書かないと 0 で（0x4647D0 の既定）、
// 落ちる型・drop の弾は落ちた（上がりきった）後、経過が time を超えたら終わる（0x54C1D2・0x54C26C・0x54C53A、#2013）。
// よって time の無い落ちる型・drop は、落ちた次のコマで終わる。ほかの型の time の無い弾は今までどおり決まりなし。
int life_time(const ClassicPart &part) {
	if (part.time >= 0) return part.time;
	return lands(part) || rises(part) ? 0 : -1;
}

bool original_decorative_warning(const ClassicPart &p) {
	return p.vt_warning_post_range && p.func == CLASSIC_MISSILE && p.movetype == CLASSIC_MOVE_STRAIGHT &&
			p.damage == -3 && !p.has_str && p.time > 0 && p.range > 0.0f && p.speed > 0.0f &&
			!p.hard && !p.offset_mode && !p.follow && !p.wave_mode && !p.next_first && !p.next_last &&
			p.next_interval == 0 && p.wait_time == 1 && p.rush <= 1 &&
			std::all_of(p.next.begin(), p.next.end(), [](const auto &n) { return n.empty(); });
}

// 1つの値の変化（resize_*）。f はこのコマの前の経過。
void resize_value(float &value, const ClassicResize &r, const ClassicPart &part, int f, bool absolute = false) {
	if (r.step == 0.0f) return;
	const int start = r.start > 0 || (!absolute && r.start == 0) ? r.start : part.resize_start;
	const int interval = std::max(1, part.resize_interval);
	const int phase = absolute ? f + 1 : f - start;
	if ((absolute ? phase <= start : f < start) || phase % interval != 0) return;
	const bool back = part.resize_reverse > 0 && (phase / part.resize_reverse) % 2 == 1;
	value += back ? -r.step : r.step;
	if (r.min >= 0.0f) value = std::max(value, r.min);
	// 負の速度上限（例 -0.02）も有効。-1だけは未指定の番兵。
	if (r.max != -1.0f) value = std::min(value, r.max);
}

// 地図の外へこれより遠く（px、弾の大きさの半分を足す）出た弾は消す（#1800）。曲がって戻る追う弾のために余裕を取る。
constexpr float FIELD_MARGIN = 256.0f;

// 地図の外へ遠く出たか（#1800）。もう誰にも当たらないのに残ると、弾の数の上限（SHOTS_MAX）に届いて技が使えなくなる。
bool outside_field(const ClassicShot &shot, const ClassicWorld &world) {
	const Vec2 field = world.field_px();
	if (field.x <= 0.0f || field.y <= 0.0f) return false;
	const float m = FIELD_MARGIN + std::max(shot.w, shot.h) * 0.5f;
	return shot.pos.x < -m || shot.pos.y < -m || shot.pos.x > field.x + m || shot.pos.y > field.y + m;
}

// 原作 0x54BA00 のうち、時刻と位置を追試した停止型・定速直進型（#2237、#2293）。
// §39.4の縦長直進弾は time 省略でも、射程があれば移動前の位置で接触を調べる。
// 移動後だけを調べると、1コマで長さの分だけ進む鞭が根元の相手を飛び越す。
bool uses_chain_clock(const ClassicPart &p) {
	// §37.2・§41.2。加速する誘導弾も射程→接触→移動の順。初期位置で既に
	// 重なっている対象を取りこぼさない。接触無効の追尾時計・煙は従来どおり。
	if (p.vt_chain && classic_moves_as_missile(p.func) && p.movetype == CLASSIC_MOVE_STRAIGHT &&
			p.time < 0 && p.speed > 0 && p.range > 0 && p.homing > 0 && p.homing2 == 0 &&
			p.next_last && !p.next_first && !p.next_interval && !p.hard && !p.onehit &&
			p.damage >= -1 && p.w > 0 && p.h > 0 && !p.wave_mode && !p.follow && !p.offset_mode &&
			p.resize_s.step >= 0) return true;
	const bool long_shot = p.vt_chain && p.d360 && !p.rotate && p.speed > 0 && p.range > 0 &&
			std::fabs(p.h) >= 2.0f * std::max(32.0f, std::fabs(p.w));
	if ((p.time < 0 && !long_shot) || !classic_chain_clock_shape(p)) return false;
	return p.next_last || p.next_first || p.next_interval > 0 || !p.next[CLASSIC_NEXT].empty() ||
			!p.next[CLASSIC_NEXT2].empty() || !p.next[CLASSIC_NEXT3].empty() || !p.next[CLASSIC_NEXT4].empty();
}

// 終わる手立ての無くなった弾か（#1800）：time を書かず、もう動かず、もう当たりを調べず、間隔で次の部品も出さない。
// 投げた弾（throw・arc・drop）が落ちて外れた、止まった弾（speed 0）が1回の当たりを調べ終えた、など。
// 残すと画面に止まったまま消えず、増え続けて弾の数の上限に届くと、誰も原作式の技を使えなくなる（撃てずに立ち止まる）。
// 当たり直す弾（hard）・相殺する弾（offset）・先頭について行く弾は、まだ役目があるので残す。
bool spent(const ClassicPart &part, const ClassicShot &shot) {
	if (part.time >= 0 || part.next_interval > 0 || part.offset_mode != 0 || shot.lead >= 0) return false;
	if (part.hard != 0 && part.damage >= -1) return false;
	if (lands(part)) return shot.landed >= 0;   // 落ちたコマの1回の当たりは調べ終えた
	if (part.movetype != CLASSIC_MOVE_STRAIGHT || shot.speed != 0.0f || part.resize_s.step != 0.0f) return false;
	return part.damage < -1 || shot.frame >= part.damage + 1;   // 止まった弾の当たりは経過 == damage+1 の1回だけ
}

// 持ち主の中心（倒れていれば最後に見た所）。circle・swing の回る中心。
Vec2 owner_center(ClassicShot &shot, ClassicWorld &world) {
	if (shot.owner >= 0 && world.unit_alive(shot.owner)) shot.start = world.unit_center_px(shot.owner);
	return shot.start;
}

// 通常戦闘 §49.3。一定半径で術者を追う円は移動量の累計で消えない。
// 時間を明示した既存の効果はその指定を維持する。
bool attached_ring(const ClassicPart &p) {
	return p.movetype == CLASSIC_MOVE_CIRCLE && p.height == 0 && p.homing != 0 &&
			p.time < 0 && p.circle_radius > 0 && p.circle_radius < p.range;
}

// 静止した連射の中継点は各弾の方向が決まった後で一度だけずらす。
// §57.2、0x5808B5。位置を指定する静止弾・落下弾の damage=-3 は
// 目標が近くても各弾の角度で射程端まで延ばす。散布時の局所射程は別計算。
bool at_range_tip(const ClassicPart &p) {
	const bool point = (p.movetype == CLASSIC_MOVE_STRAIGHT && p.speed == 0) ||
			p.movetype == CLASSIC_MOVE_DROP;
	return point && (p.vt_chain || (p.next_last && !p.next[CLASSIC_NEXT].empty())) && classic_moves_as_missile(p.func) && p.damage == -3 &&
			p.range > 0 && !p.origin && !p.random_space && !p.homing;
}

// 通常戦闘 §49.3。射程のある拡縮円は半径が終了時計。
// 射程を省いた既存の周回演出は従来の時間指定を保つ。
bool radial_clock(const ClassicPart &part) {
	return part.movetype == CLASSIC_MOVE_CIRCLE && part.height != 0 && part.range > 0;
}

bool advance_radius(const ClassicPart &part, ClassicShot &shot, ClassicWorld &world) {
	const Vec2 center = part.homing != 0 ? owner_center(shot, world) : shot.start;
	const double delta = part.height * 0.01;
	const double radius = shot.radius + delta;
	if (radius <= 0.0) return true;  // 中心でのゼロ除算を避ける
	// 0x54CB3A–AC。原作は上を0度として反時計回り。折返し前の角度でもう一度半径を補正。
	const double phase = shot.turn - shot.spin * shot.speed / (radius * DEG);
	shot.radius = float(radius + delta * std::fabs(phase / 360.0));
	shot.turn = float(std::fmod(phase + 3600.0, 360.0));
	const Vec2 offset = unit_at(-90.0f - shot.turn) * shot.radius;
	shot.pos = center + Vec2(std::trunc(offset.x), std::trunc(offset.y));
	// 0x54C7CB。負のheightでは差を取ってから整数化する。
	return std::trunc(delta < 0 ? part.range - shot.radius : shot.radius) >= part.range;
}

}  // namespace

void ClassicRunner::clear() {
	shots.clear();
	pending.clear();
	cast_counts.clear();
	next_id = 1;
	next_cast = 1;
	first_cast = 1;
	frame_count = 0;
}

// 連鎖の循環を止める512件の保護を、長い非循環の周期演出と区別する。
// 下限を超えた技だけ一度調べる。循環・未解決・深すぎる構造では従来の制限を保つ。
static bool bounded_links(const ClassicBook &book, int part, std::vector<unsigned char> &seen, int depth) {
	if (part < 0 || part >= (int)seen.size() || depth > 128) return false;
	if (seen[part]) return seen[part] == 2;
	seen[part] = 1;
	const auto &p = book.parts[part];
	for (int list = 0; list < CLASSIC_PART_LISTS; ++list) {
		// cast() だけが出す同時発生リストは子から再実行しない。継承した自己参照も同じ。
		if (depth > 0 && (list == CLASSIC_PAIR_NEXT || list == CLASSIC_JUST_NEXT)) continue;
		for (int next : p.list(list)) if (!bounded_links(book, next, seen, depth + 1)) return false;
	}
	seen[part] = 2;
	return true;
}

bool ClassicRunner::cast_full(int cast_id, const ClassicBook &book, int skill) const {
	const int i = cast_id - first_cast;
	if (i < 0 || i >= (int)cast_counts.size() || cast_counts[i] < SHOTS_PER_CAST_MAX) return false;
	if (skill < 0 || skill >= (int)book.skills.size()) return true;
	const auto &def = book.skills[skill];
	if (!def.linked_limit) {
		std::vector<unsigned char> seen(book.parts.size());
		const bool finite = bounded_links(book, def.entry, seen, 0);
		// 入口が同時発生だけでも、その先で通常の連射を繰り返す技がある。
		// この発動から到達でき、循環しない場合だけ既存の拡張枠を使う。
		bool imported = false;
		if (finite) {
			for (size_t j = 0; j < seen.size(); ++j) {
				if (seen[j] == 2 && book.parts[j].vt_chain) { imported = true; break; }
			}
		}
		def.linked_limit = imported ? 16384 : SHOTS_PER_CAST_MAX;
	}
	return cast_counts[i] >= def.linked_limit;
}

void ClassicRunner::count_cast(int cast_id) {
	const int i = cast_id - first_cast;
	if (i >= 0 && i < (int)cast_counts.size()) cast_counts[i]++;
}

int ClassicRunner::cast(const ClassicBook &book, int skill, int owner, int team, Vec2 origin, Vec2 aim, int target,
		ClassicWorld &world) {
	if (skill < 0 || skill >= (int)book.skills.size()) return 0;
	const int entry = book.skills[skill].entry;
	const int made = cast_part(book, entry, skill, owner, team, origin, aim, target, world);
	// 通常射撃では just_next 一覧の後に pair_next を要求する（原作 0x57EFA9、#2319）。
	if (made > 0 && entry >= 0 && entry < (int)book.parts.size()) {
		const ClassicPart &part = book.parts[entry];
		const int cast_id = next_cast - 1;
		for (int list : {CLASSIC_JUST_NEXT, CLASSIC_PAIR_NEXT}) {
			for (int pick : part.next[list]) {
				if (pick < 0 || pick >= (int)book.parts.size()) continue;
				const auto &child = book.parts[pick];
				// 投擲の照準は指定した地点に残す。術者に追従する部品、移動する弾、
				// 射程のない足元の演出は従来通り。対象作の表示に基づく暫定条件。
				const bool marker = list == CLASSIC_PAIR_NEXT && part.movetype == CLASSIC_MOVE_THROW
						&& classic_moves_as_missile(child.func) && child.knock == 0 && child.add_kind.empty()
						&& child.attack_us == 0 && child.offset_mode == 0
						&& child.movetype == CLASSIC_MOVE_STRAIGHT && child.speed == 0.0f
						&& child.range > 0.0f && child.homing == 0.0f && !child.has_str;
				spawn_part(book, pick, skill, owner, team, cast_id, marker ? aim : origin, aim, target, 0.0f, 0, world);
			}
		}
	}
	return made;
}

int ClassicRunner::cast_part(const ClassicBook &book, int entry, int skill, int owner, int team, Vec2 origin, Vec2 aim,
		int target, ClassicWorld &world, bool death_line) {
	if (entry < 0 || entry >= (int)book.parts.size()) return 0;
	// 弾の無い発動の組は前から捨てる（番号を詰めずに first_cast を進める）。
	while (!cast_counts.empty() && first_cast < next_cast - 64) {
		cast_counts.erase(cast_counts.begin());
		first_cast++;
	}
	const int cast_id = next_cast++;
	cast_counts.push_back(0);
	return spawn_part(book, entry, skill, owner, team, cast_id, origin, aim, target, 0.0f, 0, world, false, false, death_line);
}

// 部品を rush 回出す。新しい弾は pending に積み、今のコマの更新が終わってから動く一覧に入れる
// （原作の「新しい飛び道具の一覧」と同じ。更新の途中で一覧を変えない）。
static bool sound_at_wait_end(const ClassicPart &part) {
	return part.vt_sound_at_wait_end && part.func == CLASSIC_MISSILE && part.sound >= 0 &&
			part.wait_time > 0 && part.wait_time2 == 0 && part.rush <= 1;
}

// #2534 原作 0x582006（生成）・0x54BA38（通常の更新）：生成時の音は wait_time==0 なら鳴り、
// 待ちのある弾は待ちが終わった更新でもう一度鳴る。wait_time=0 でも wait_time2 の抽選で待ちが出た弾は
// 「生成」と「待ち終わり」の2回になる（抽選で待ち0なら生成の1回だけ）。簡易の更新（0x5520B7）には
// 待ち終わりの音が無いので plain の弾は除く。連射・召喚の光への一般化は未確認なので含めない。
static bool sound_again_at_wait_end(const ClassicPart &part, bool plain) {
	return !plain && part.sound >= 0 && part.wait_time == 0 && part.wait_time2 != 0 && part.rush <= 1 &&
			part.func != CLASSIC_SUMMON;
}

int ClassicRunner::spawn_part(const ClassicBook &book, int part_index, int skill, int owner, int team, int cast_id,
		Vec2 origin, Vec2 aim, int target, float extra_degree, int extra_wait, ClassicWorld &world, bool plain, bool contact_heal,
		bool death_line) {
	if (part_index < 0 || part_index >= (int)book.parts.size()) return 0;
	const ClassicPart &part = book.parts[part_index];
	if (part.vt_blank) return 0;
	const Vec2 aim0 = aim;
	// collision・afterdeath で出す部品は rush を見ない（1発だけ。原作の決まり）。
	const int rush = plain ? 1 : std::max(1, part.rush);
	int made = 0;
	bool defer_sound = false;
	int lead = -1;
	for (int i = 0; i < rush; i++) {
		if (cast_full(cast_id, book, skill) || (int)(shots.size() + pending.size()) >= SHOTS_MAX) break;
		// 狙う点のばらつき（#1902、原作 0x5483A5）：1発ごと。狙う点が range より遠ければ range の所へ寄せてから
		// （range 0 は寄せない、仮）、半径 random_space_min〜random_space・向きは乱数の所へずらす。
		aim = aim0;
		Vec2 scatter(0, 0);   // このたびの散布の変位（射程へ寄せた分は含めない）
		// 投げる弾はばらつきがなくても着地点までの距離を range で制限する
		// （通常 0x548718〜7C8、0x54917A、0x549588）。発動距離 check とは別。
		// 近い目標と射程省略は従来通り。next_last もこの着地点を起点に使う。
		// 原作0x580412、0x5809B4。停止してすぐ後続を出す入口の基準点は射程内の目標。
		// 同時発生の pair_next は術者基準なので cast 自体の origin は移さない。
		const bool marker = skill >= 0 && skill < (int)book.skills.size() &&
				part_index == book.skills[skill].entry && part.func == CLASSIC_MISSILE &&
				part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed == 0 && part.range > 0 &&
				!part.origin && part.time == 0 && part.next_last && !part.has_str && !part.joint_skill &&
				!part.next[CLASSIC_PAIR_NEXT].empty() && part.homing == 0 && target >= 0;
		const bool thrown = part.movetype == CLASSIC_MOVE_THROW || part.movetype == CLASSIC_MOVE_ARC;
		if ((thrown || marker || part.random_space > 0.0f) && part.range > 0.0f) {
			const Vec2 d = aim - origin;
			const float dist = d.length();
			if (dist > part.range) aim = origin + d * (part.range / dist);
		}
		if (part.random_space > 0.0f) {
			const float turn = world.rand01() * 360.0f;
			const float lo = std::min(part.random_space_min, part.random_space);
			const float radius = std::floor(world.rand01() * (part.random_space - lo) + lo);
			scatter = unit_at(turn) * radius;
			aim = aim + scatter;
		}
		Vec2 base = aim - origin;
		base = base.length_sq() > 1e-6f ? base.normalized() : Vec2(1, 0);
		// 角度（#1902、原作 0x548A3C〜0x548C63）。原作の角度は画面の反時計回りが＋、Ex の rotate は時計回りが＋なので、
		// 原作の度は符号を変えて足す。start_degree_type で start_degree の使い方を変える。
		float start = part.start_degree;
		switch (part.start_degree_type) {
			case 0: if (start != 0.0f && world.rand01() >= 0.5f) start = -start; break;
			case 2: start = -start; break;
			case 3: if (i & 1) start = -start; break;
			case 5: start = (world.rand01() * 2.0f - 1.0f) * start; break;
			case 6: if (owner >= 0 && world.unit_facing(owner).x < 0.0f) start = -start; break;
			case 4:   // 画面の向き：目標と関係なく start_degree の方へ
				// 原作連鎖の絶対角は0が上、90が左（0x420900）。Exの既存作品の0は右。
				base = unit_at(-start - (part.vt_chain ? 90.0f : 0.0f));
				start = 0.0f;
				break;
			case 7: {   // 撃ち手の向き（8方向）。start_degree は使わない
				const Vec2 f = owner >= 0 ? world.unit_facing(owner) : Vec2(1, 0);
				const float a = std::round(std::atan2(f.y, f.x) / DEG / 45.0f) * 45.0f;
				base = unit_at(a);
				start = 0.0f;
				break;
			}
			default: break;
		}
		// start_random_degree：原作は ±半分（乱数 × R − R/2）。負なら逆向き（+180 度）にして ±|R|/2。
		const float sr = part.start_random_degree;
		float wobble = 0.0f;
		if (sr > 0.0f) wobble = world.rand01() * sr - sr * 0.5f;
		else if (sr < 0.0f) wobble = 180.0f + world.rand01() * -sr + sr * 0.5f;
		float degree = extra_degree - (start + wobble);
		// rush の何発目かで rush_degree ずつずらす（真ん中を 0 にそろえる。仮）。
		// 0x5808B5〜927。動かず攻撃もしない放射状の中継は単独nextでも
		// 各自の向きで射程端に置く。散布・術者基準・着弾点指定と区別する。
		const bool radial_relay = !plain && classic_moves_as_missile(part.func) &&
				part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed == 0 && part.range > 0 &&
				!part.origin && !part.random_space && !part.has_str && part.damage == -3 &&
				part.next_last && part.next[CLASSIC_NEXT].size() == 1 && rush > 1 && part.rush_degree != 0;
		if ((part.vt_chain || radial_relay || at_range_tip(part)) && part.rush_degree != 0) {
			// 0x550223–288。中央補正は整数、固定角を使うときは乱数角を足さない。
			degree += std::trunc(part.rush_degree * (rush - 1) / 2.0f) - i * part.rush_degree;
		} else if (part.rush_degree != 0.0f) {
			// #2232 原作 0x550223–288：固定角があれば乱数角は使わない。中央補正は整数。
			// 撃つ順（回る向き）は既存の Ex 作品のまま。すぐ上の互換の枝とは逆で、原作の実戦でどちらが正しいかは未確認。
			degree += i * part.rush_degree - std::trunc(part.rush_degree * (rush - 1) / 2.0f);
		} else if (part.rush_random_degree > 0.0f) {
			// #2232 原作 0x5502A8–2E4：乱数 × 幅 を整数にして、幅の半分（整数）を引く。幅120 なら −60〜+59 度。
			const int width = (int)part.rush_random_degree;
			degree -= std::trunc(world.rand01() * (float)width) - (float)(width / 2);
		}
		ClassicShot s;
		s.death_line = death_line;   // 倒れたときの技の系統は後続へ受け継ぐ（#2244）
		s.id = next_id++;
		s.part = part_index;
		s.skill = skill;
		s.owner = owner;
		s.team = team;
		s.target = target;
		s.cast = cast_id;
		// 生成時（0x581189〜1B4、0x54901E〜045）は連射番号を next2 の候補数で割った余り。
		// 選択時の範囲外リセットとは別。ここで折り返さないと、2周目以降はどの弾も先頭色になる。
		const int choices = (int)part.next[CLASSIC_NEXT2].size();
		s.order_cursor = part.vt_chain && part.next_order && choices > 0 ? i % choices : i;
		// 射程0の静止弾は発生元の周囲へ1発ごとに散らす。joint_skill は条件ではない。
		// 原作 0x580654〜7F1 は散布後の距離を再計算し、0x5809B4 で静止弾を置く。
		// 遠くの敵は発動条件にだけ使い、next_last の召喚と見た目には同じ位置を渡す。
		const bool scatter_here = classic_moves_as_missile(part.func) && part.movetype == CLASSIC_MOVE_STRAIGHT && part.range == 0;
		s.pos = (part.joint_skill || scatter_here) && part.speed == 0 && part.random_space > 0 ?
				origin + (aim - aim0) : origin;
		// origin を持つ静止弾は、射程があっても散布の変位を置く位置にも足す（原作 0x580280、#2717）。
		if (part.origin && !part.joint_skill && !scatter_here && classic_moves_as_missile(part.func) &&
				part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed == 0 && part.random_space > 0)
			s.pos = origin + scatter;
		// 0x58053A。対象を渡された静止中継は対象の中心で次を選ぶ。
		// 検出後の再照準に限定し、術者に付く部品や散布位置は動かさない。
		if (classic_moves_as_missile(part.func) && part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed == 0 &&
				part.send_target && part.vt_chain && part.range > 0 && !part.origin && !part.homing &&
				!part.random_space && target >= 0 && world.unit_alive(target))
			s.pos = world.unit_center_px(target);
		if (marker) s.pos = aim;
		s.dir = rotate(base, degree);
		if (radial_relay || at_range_tip(part)) s.pos = origin + s.dir * part.range;
		s.w = part.w;
		s.h = part.h;
		// #2232 原作 0x5501C4・0x5503D5：間隔0は同じコマに全部、負（−2 以下）は1コマに1発。
		const int rush_gap = part.rush_interval < 0 ? 1 : part.rush_interval;
		s.wait = extra_wait + std::max(0, part.wait_time) + rush_gap * i;
		// wait_time2（#1902、原作 0x548E90）：待ちを wait_time − 乱数 ×（wait_time − wait_time2）にする。
		if (part.wait_time2 != 0) {
			s.wait -= (int)(world.rand01() * (float)(part.wait_time - part.wait_time2));
			s.wait = std::max(0, s.wait);
		}
		s.speed = part.speed;
		s.alpha = !plain && original_decorative_warning(part) ? 0.0f : part.alpha;
		s.plain = plain;
		// くっつく弾のずれ（#1915、原作 0x5488B8）と、center=end の d360 の弾は絵の向きへ h の半分前から（原作 0x5490A8）。
		if (owner >= 0 && world.unit_alive(owner)) s.stick = s.pos - world.unit_center_px(owner);
		if (part.start_degree_turnunit && owner >= 0 && world.unit_alive(owner)) {
			if (part.vt_keep_sprite_mirror) world.turn_unit_preserving_sprite(owner, s.dir);
			else world.turn_unit(owner, s.dir);
		}
		if (part.center_end && part.d360) s.pos = s.pos + s.dir * (std::fabs(s.h) * 0.5f);
		// 落ちる向き（#1919、原作 0x549AF4）：drop_degree2 が 0 でなければ drop_degree〜drop_degree2 の乱数。
		s.drop_degree = part.drop_degree;
		if (part.drop_degree2 != 0.0f) s.drop_degree = part.drop_degree + world.rand01() * (part.drop_degree2 - part.drop_degree);
		// follow：2発目からは先頭の弾について行く（rush の何発目かで間をあける）。
		if (part.follow && rush > 1) {
			if (i == 0) lead = s.id;
			s.lead = i == 0 ? -1 : lead;
			s.rank = i;
		}
		s.start = origin;
		s.goal = aim;
		if (part.wave_mode != 0) {   // wave（#1588、原作 0x548F05）：始めの向き。mode 1 は片側の端（−向き × 90 度）から振り始める
			const int r = (int)(world.rand01() * 100.0f);
			if (part.wave_oneside > r) s.wave_sign = part.wave_rate < 0.0f ? -1 : 1;
			else s.wave_sign = world.rand01() < 0.5f ? 1 : -1;
			s.wave_angle = part.wave_mode == 1 ? -s.wave_sign * 90.0f : 0.0f;
			if (part.wave_fix > 0) s.wave_angle = 0.0f;
		}
		switch (part.movetype) {
			case CLASSIC_MOVE_DROP:   // 目標の所に出る。下へ落ちる型は高さ height から、上がる型は地面から
				if (!at_range_tip(part)) s.pos = aim;
				s.z = part.speed > 0.0f ? std::max(0.0f, part.height) : 0.0f;
				// 上がる型は上がりきったコマで landed を立てる（#2013、move の中）。
				if (part.speed > 0.0f && s.z <= 0.0f) s.landed = 0;
				break;
			case CLASSIC_MOVE_THROW:
			case CLASSIC_MOVE_ARC:
				if (origin.distance_to(aim) < 1.0f) {
					s.pos = aim;
					s.landed = 0;
				}
				break;
			case CLASSIC_MOVE_CIRCLE:   // 持ち主のまわりを回る。始めの角度は出す向き
				s.radius = std::max(0.0f, part.circle_radius);
				s.turn = std::atan2(s.dir.y, s.dir.x) / DEG;
				s.spin = part.circle_spin == 1 ? -1 : part.circle_spin == 2 ? 1 : (world.rand01() < 0.5f ? -1 : 1);
				if (radial_clock(part)) {
					s.turn = std::fmod(std::trunc(-90.0f - s.turn) + 3600.0f, 360.0f);
				} else {
					s.pos = origin + unit_at(s.turn) * s.radius;
				}
				break;
			case CLASSIC_MOVE_SWING:   // 持ち主を軸に、start_degree でずらした向きから目標の側へ振る
				s.spin = start > 0.0f ? 1 : -1;   // ずらした側から目標の側へ（原作の度は符号を変えて使う、#1902）
				s.pos = origin + s.dir * (s.h * 0.5f);
				break;
			default:
				break;
		}
		if (contact_heal || (!plain && support_arc(part) && skill >= 0 && book.skills[skill].entry == s.part))
			s.radius = support_amplitude(part.height, world.unit_facing(owner), world.rand01());
		s.image_angle = std::atan2(s.dir.y, s.dir.x) / DEG;   // 絵の角度は進む向きから始める（原作 0x548D1E、#1956）
		// 弾から出た召喚（原作 0x54DF0D → 0x54E7B0）も召喚の光として飛ぶ。range が正ならその距離だけ先、
		// 0 以下なら出た所が着く所（原作 0x54E8EA。range=−1 を 96 に置き換えない）。注文は最初の活動コマで出す。
		if (part.func == CLASSIC_SUMMON && !plain) {
			s.summon_phase = 3;
			s.goal = part.range > 0.0f ? s.pos + s.dir * part.range : s.pos;
			s.w = s.h = CLASSIC_SUMMON_FLASH_SIZE;
			s.alpha = 255.0f;
			s.speed = part.speed > 0.0f ? part.speed : CLASSIC_SUMMON_FLASH_SPEED;
		}
		if (!plain && drop_selected_stat(part) && world.unit_alive(target) && world.unit_kind(target) != CLASSIC_DEATH_OBJECT)
			world.hit(s, part, target);
		defer_sound = sound_at_wait_end(part) && s.wait > 0;
		if (world.shot_lines) world.launched(s);   // 物・橋の板に止められる線の高さ（#3117・#49）
		(in_frame ? pending : shots).push_back(std::move(s));
		// 常時演出の画像は子を生まない1枚の差し替え。長い戦闘でも512周期で消さない。
		// 同時存在数の上限 SHOTS_MAX は通常の弾と同じ。
		if (part.homing == 0 || !book.is_passive_light(skill)) count_cast(cast_id);
		made++;
	}
	// 効果音（#1776）：部品が出たら1回だけ鳴らす（連射でも1回。仮）。
	if (made > 0 && part.sound >= 0 && !defer_sound) world.sound(part.sound, owner);
	if (made > 0 && part.msg >= 0) world.message(part.msg, owner);   // 台詞（#1805）
	if (made > 0 && part.cutin >= 0) world.cutin(part.cutin, owner);   // カットイン（#1923）
	return made;
}

// Lua からの後続要求は従来の一覧展開を維持。通常弾は spawn_next で選択する。
// pair_next・just_next は cast で最初の部品と一緒に出す（#2101）。
int ClassicRunner::follow(const ClassicBook &book, int part, int skill, int owner, int team, Vec2 at, Vec2 dir,
		int target, ClassicWorld &world) {
	if (part < 0 || part >= (int)book.parts.size()) return 0;
	while (!cast_counts.empty() && first_cast < next_cast - 64) {
		cast_counts.erase(cast_counts.begin());
		first_cast++;
	}
	ClassicShot from;
	from.part = part;
	from.skill = skill;
	from.owner = owner;
	from.team = team;
	from.target = target;
	from.cast = next_cast++;
	cast_counts.push_back(0);
	from.pos = at;
	from.dir = dir.length_sq() > 1e-6f ? dir.normalized() : Vec2(1, 0);
	const size_t before = shots.size() + pending.size();
	spawn_next(book, from, at, world, target);   // Lua から渡した目標はそのまま使う
	return (int)(shots.size() + pending.size() - before);
}

void ClassicRunner::hit_now(const ClassicBook &book, int part, int skill, int owner, int team, int victim,
		ClassicWorld &world) {
	if (part < 0 || part >= (int)book.parts.size() || !world.unit_alive(victim)) return;
	const ClassicPart &p = book.parts[part];
	if (p.damage < 0 || !p.has_str) return;
	while (!cast_counts.empty() && first_cast < next_cast - 64) {
		cast_counts.erase(cast_counts.begin());
		first_cast++;
	}
	ClassicShot shot;
	shot.part = part;
	shot.skill = skill;
	shot.owner = owner;
	shot.team = team;
	shot.target = victim;
	shot.cast = next_cast++;
	cast_counts.push_back(0);
	shot.pos = world.unit_alive(owner) ? world.unit_center_px(owner) : world.unit_center_px(victim);
	// 向きは撃ち手→目標（吹き飛ばしの向きなどに使う）。出た所・落ちる所は弾が当たったときとそろえる。
	const Vec2 at = world.unit_center_px(victim);
	const Vec2 to = at - shot.pos;
	if (to.length_sq() > 1e-6f) shot.dir = to.normalized();
	shot.start = shot.pos;
	shot.goal = at;
	strike(book, shot, p, victim, world);
}

void ClassicRunner::spawn_next(const ClassicBook &book, ClassicShot &from, Vec2 at, ClassicWorld &world, int victim, bool range_terminal) {
	const ClassicPart &part = book.parts[from.part];
	// 目標を渡すか（#1905、原作 0x54DF96）：次の部品の homing が 0 でない、または今の部品の send_target・joint_skill が on なら
	// 今の目標を渡し、その目標の方へ向ける（いなければ今の進む向き）。そうでなければ目標は当たった相手（無ければ無し）で、向きは今の進む向き。
	const bool original = from.id > 0 && part.vt_chain && classic_moves_as_missile(part.func);
	const bool branch_on_target = original ||
			(from.id > 0 && !part.next[CLASSIC_NEXT4].empty() && (uses_chain_clock(part) || part.onehit));
	// 接触相手は各部品の send_target で変わる引継ぎ先とは別に保存する。
	const int contact = victim;
	auto launch = [&](int pick) {
		const ClassicPart &child = book.parts[pick];
		// 0x54DF61〜8C、0x54E29C〜317。連鎖先の回復は発生時に接触本人へ一度だけ
		// 適用。飛翔表示は術者から開始し、威力0でも省略しない。通常弾として敵を探さない。
		const bool flying_heal = child.func == CLASSIC_HEAL && child.movetype == CLASSIC_MOVE_STRAIGHT && child.speed >= 1;
		// 単独nextはnext2/3の移植印がない。接触した本人に掛ける移動補正も同じ経路。
		const bool single_move = from.id > 0 && classic_moves_as_missile(part.func) && child.stat == STAT_MOVE &&
				part.next[CLASSIC_NEXT].size() == 1 && part.next[CLASSIC_NEXT].front() == pick;
		if ((original || single_move) && contact >= 0 && child.func == CLASSIC_HEAL &&
				(flying_heal || child.speed == 0 || (child.movetype == CLASSIC_MOVE_DROP && child.height == 0))) {
			if (!world.unit_alive(contact) || world.unit_kind(contact) == CLASSIC_DEATH_OBJECT) return;
			if (child.has_str) {
				ClassicShot effect;
				effect.owner = from.owner;
				effect.team = from.team;
				effect.part = pick;
				effect.target = contact;
				world.hit(effect, child, contact);
			}
			if (flying_heal) {
				const Vec2 source = world.unit_alive(from.owner) ? world.unit_center_px(from.owner) : at;
				spawn_part(book, pick, from.skill, from.owner, from.team, from.cast, source,
						world.unit_center_px(contact), contact, 0.0f, 0, world, false, true, from.death_line);
			}
			return;
		}
		const bool pass = book.parts[pick].homing != 0.0f || part.send_target || part.joint_skill;
		const int target = pass ? from.target : victim;
		if (pass && branch_on_target) victim = target;
		// send_image_degree なら絵の角度の向き（回る絵なら回った向き）。回さない絵は進む向き（仮、#1956）。
		const Vec2 heading = part.send_image_degree && part.rotate != 0.0f ? unit_at(from.image_angle) : from.dir;
		Vec2 origin = at;
		// #2263: a nonrotating center=off impact child keeps the terminal carrier's bottom.
		// EX positions are rectangle centers. Apply the same origin to the image and
		// the hitbox, without taking over contact/cancel/periodic or direct launches.
		if (range_terminal && original && child.vt_child_foot_anchor && contact < 0 && target < 0 && !pass &&
				part.next_last && !part.next_first && part.rotate == 0 && child.rotate == 0 &&
				part.next_interval == 0 && part.damage < -1 && !part.has_str &&
				part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed > 0 && !part.d360 &&
				!part.wave_mode && !part.follow && !part.offset_mode && !part.slide_stamp && !child.joint_skill &&
				classic_moves_as_missile(child.func) && child.movetype == CLASSIC_MOVE_STRAIGHT &&
				child.speed == 0 && child.height == 0 && !child.d360 && !child.center_end &&
				!child.origin && !child.follow && !child.offset_mode && !child.wave_mode &&
				child.random_space == 0 && from.h > 0 && child.h > 0)
			origin.y += (from.h - child.h) * 0.5f;
		// 原作 0x580573～0x5805AA。角度だけを渡した静止演出は、進行方向へ
		// range 分ずらして置く。まず留まる移動と同距離の出口演出に限定し、
		// 同時に出る入口・接触・攻撃判定・Lua の後続は従来の座標を使う。
		if (from.id > 0 && !pass && target < 0 && classic_moves_as_missile(part.func) &&
				!child.origin && part.slide_stamp && part.slide > 0 && part.next_last && !part.next_first &&
				!part.next_interval && !part.has_str && part.damage < -1 &&
				classic_moves_as_missile(child.func) && child.movetype == CLASSIC_MOVE_STRAIGHT &&
				!child.has_str && child.damage < -1 && child.speed == 0 && child.range == part.slide && !at_range_tip(child))
			origin = at + heading * child.range;
		// 0x580573。目標のない静止連結は親の向きと子のrangeで中心を決める。
		// 多方向の連射は個々の親の向きで展開する。移動中の術者には追従しない。
		if (from.id > 0 && target < 0 && child.joint_skill && child.vt_chain && !at_range_tip(child) &&
				child.speed == 0 && child.range > 0 && child.movetype == CLASSIC_MOVE_STRAIGHT &&
				child.homing == 0 && !child.origin && victim < 0)
			origin = at + heading * child.range;
		// 方向用に仮置きした1pxを落下点に足さない。
		Vec2 aim = target < 0 && child.movetype == CLASSIC_MOVE_DROP && part.joint_skill ?
				origin : origin + heading;
		// 0x54DFB7–DFFB、0x580837。追尾子と連結子は目標と親角を同時に受け取る。
		// send_target だけの場合は親角を消して再照準する。散布・投下は目標座標が必要。
		const bool keep_angle = child.random_space == 0 &&
				(child.movetype == CLASSIC_MOVE_CIRCLE ||
				// 静止した放射状の連結画像も親角で配置する。目標に向け直すと全方向が重なる。
				(child.movetype == CLASSIC_MOVE_STRAIGHT && (child.speed != 0 ||
					(part.joint_skill && !part.send_target && child.center_end && child.d360 && child.damage < -1)))) &&
				(child.homing != 0 || (part.joint_skill && !part.send_target));
		if (pass && !keep_angle && target >= 0 && world.unit_alive(target)) {
			const Vec2 to = world.unit_center_px(target);
			if ((to - at).length_sq() > 1e-6f) aim = to;
		}
		spawn_part(book, pick, from.skill, from.owner, from.team, from.cast, origin, aim, target, 0.0f, 0, world, false, false,
				from.death_line);
	};
	// 通常直進連鎖の next4 は接触相手がないときの分岐。Lua の follow は実弾を経由しない。
	// 0x54DCF0 は next3 の各要素ごとに対象を再検査し、先に渡された目標を引き継ぐ。
	if (branch_on_target) {
		const auto &group = part.next[CLASSIC_NEXT3];
		const size_t count = std::max<size_t>(1, group.size());
		for (size_t i = 0; i < count; ++i) {
			if (victim < 0 && !part.next[CLASSIC_NEXT4].empty()) {
				const int pick = part.next[CLASSIC_NEXT4].front();
				if (book.parts[pick].vt_blank) break;
				launch(pick);
			} else if (!group.empty()) {
				// 0x54DF07：名前検索の失敗で残りも終了。後続の空き枠を飛ばさない。
				if (book.parts[group[i]].vt_blank) break;
				launch(group[i]);
			} else if (!part.next[CLASSIC_NEXT].empty()) launch(part.next[CLASSIC_NEXT].front());
			else if (!part.next[CLASSIC_NEXT2].empty()) {
				const auto &choices = part.next[CLASSIC_NEXT2];
				const int n = (int)choices.size();
				// 0x54DE7E～0x54DF07：順次位置は弾ごと。選択前に範囲外なら先頭へ戻し、
				// 空き枠でも位置を進める。重複した名前も別の抽選枠として数える。
				if (original && part.next_order && (from.order_cursor < 0 || from.order_cursor >= n))
					from.order_cursor = 0;
				const int index = part.next_order ? from.order_cursor++ % n : std::min(n - 1, (int)(world.rand01() * n));
				launch(choices[index]);
			} else break;
		}
		return;
	}
	for (int list = CLASSIC_NEXT; list <= CLASSIC_NEXT4; list++) {
		const std::vector<int> &names = part.next[list];
		if (names.empty()) continue;
		if (part.next_order) {
			launch(names[from.order_cursor % (int)names.size()]);
		} else {
			for (int pick : names) launch(pick);
		}
	}
	if (part.next_order) from.order_cursor++;
}

void ClassicRunner::finish(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world, bool range_terminal) {
	if (shot.done) return;
	shot.done = true;
	if (book.parts[shot.part].next_last) spawn_next(book, shot, shot.pos, world, -1, range_terminal);
}

// 接触で次の部品を出してから終わる、時間指定の通常直進連鎖（resolve_hits・stop_hit）。
static bool contact_before_finish(const ClassicPart &part) {
	return part.vt_contact_before_finish && part.vt_chain && classic_moves_as_missile(part.func) &&
			part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed > 0 && part.resize_s.step < 0 &&
			part.time > 0 && part.has_str && !part.onehit && part.hard == 0 &&
			part.next_last && !part.next_first && part.next_interval == 0 &&
			!part.next[CLASSIC_NEXT3].empty() && !part.next[CLASSIC_NEXT4].empty();
}

// 当たりで次の部品を出す部品か（当たった相手ごと。resolve_hits・stop_hit）。
static bool spawns_on_contact(const ClassicPart &part) {
	return part.next_interval == 0 && !part.next_first && (!part.next_last || uses_chain_clock(part) || contact_before_finish(part) ||
			(part.onehit && !part.next[CLASSIC_NEXT4].empty()));
}

// 当たり（§2.2 の「当たり」）。bom なら範囲の全員、でなければ最初の1体。
void ClassicRunner::resolve_hits(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world) {
	const ClassicPart &part = book.parts[shot.part];
	const bool contact_before_finish = ::vx::contact_before_finish(part);
	if (!shot.plain && drop_selected_stat(part)) return; // Its stat effect never repeats at landing.
	std::vector<int> victims;
	world.victims(shot, part, !part.bom, victims);
	bool struck = false;
	for (int victim : victims) {
		if (!world.unit_alive(victim)) continue;
		struck = true;
		// 1回の当たり（原作 0x54DAE0）。bom は範囲の全員にこれを行う。
		if (part.damage >= 0 && part.has_str) strike(book, shot, part, victim, world);
		if (spawns_on_contact(part)) {
			spawn_next(book, shot, world.unit_alive(victim) ? world.unit_center_px(victim) : shot.pos, world, victim);
		}
	}
	if (struck && (part.onehit || part.hard == 0)) {
		// 接触は射程判定より後。停止後の経過は次の更新から数え、接触時の後続を重ねて出さない。
		if (uses_chain_clock(part)) shot.landed = shot.frame;
		// §41.3。接触済みなら対象なしの終了処理で next4（外れ側）を重ねない。
		else if (contact_before_finish || (part.onehit && !part.next[CLASSIC_NEXT4].empty())) shot.done = true;
		else finish(book, shot, world);
	}
}

// 物・橋の板に止められた弾（#3117 の続き、戦闘の側の shot_stopped が true のとき）。弾は止まった所（shot.pos）で当たったものとして終わる：
//   当たりを調べる部品（damage が −1 以上）なら、struck（止めた体力のある物。いなければ −1）に1回当て、当たりで出る次の部品を
//   止まった所から出す（相手がいなければ当たった相手なし＝外れ側 next4 のある部品はそちら）。最後に終わりの next_last（爆発など）を出す。
//   接触の後に next_last を出さない部品（resolve_hits で終わりを出さないもの）は、ここでも出さない。
void ClassicRunner::stop_hit(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world, int struck) {
	const ClassicPart &part = book.parts[shot.part];
	const bool checks = part.damage >= -1 && (shot.plain || !drop_selected_stat(part));
	const int victim = checks && struck >= 0 && world.unit_alive(struck) ? struck : -1;
	if (victim >= 0 && part.damage >= 0 && part.has_str) strike(book, shot, part, victim, world);
	if (checks && spawns_on_contact(part)) spawn_next(book, shot, shot.pos, world, victim >= 0 && world.unit_alive(victim) ? victim : -1);
	if (checks && (uses_chain_clock(part) || contact_before_finish(part) || (part.onehit && !part.next[CLASSIC_NEXT4].empty()))) {
		shot.done = true;   // 接触で終わる部品（resolve_hits と同じく終わりの next_last は重ねない）
	} else {
		finish(book, shot, world);
	}
}

// 1回当てる。倒したら afterdeath の部品を、撃ち手（居なければ弾の所）から倒した所へ向けて出す（§2.5、仮）。
void ClassicRunner::strike(const ClassicBook &book, ClassicShot &shot, const ClassicPart &part, int victim,
		ClassicWorld &world) {
	const Vec2 at = world.unit_center_px(victim);
	const int kind = world.unit_kind(victim);
	const bool killed = world.hit(shot, part, victim);
	// 倒れなかったら afterhit（#1754）、倒れたら afterdeath（#1587）。原作はどちらも撃ち手から相手へ向けて出す。
	const std::vector<int> &picks = killed ? part.afterdeath : part.afterhit;
	if (picks.empty()) return;
	if (killed && kind != 0 && (part.afterdeath_kind & kind) == 0) return;
	const Vec2 origin = world.unit_alive(shot.owner) ? world.unit_center_px(shot.owner) : shot.pos;
	for (int pick : picks) {
		// 0x578370。生存側の afterhit は実際に当たった相手を後続に渡す。
		spawn_part(book, pick, shot.skill, shot.owner, shot.team, shot.cast, origin, at, killed ? -1 : victim,
				0.0f, 0, world, true, false, shot.death_line);
	}
}

// 1コマ動かす（§2.3）。swing で回りきったら true。f はこのコマの前の経過。
bool ClassicRunner::move(const ClassicPart &part, ClassicShot &shot, int f, ClassicWorld &world, bool owner_foot) {
	const float speed = shot.speed;
	// 撃ち手にくっつく（#1915、原作 0x54C57C〜0x54C712）：速さ 0 で homing が 0 でない弾は、毎コマ撃ち手の中心へ置く。
	// fix（1800 以上）は出たときのずれを保ち、hold（3600 以上）はずれの長さだけ撃ち手の向き（8方向）へ出して絵もその向き。
	// center=end なら絵の向きへ h の半分前へ。
	if (part.movetype == CLASSIC_MOVE_STRAIGHT && part.speed == 0.0f && part.homing != 0.0f &&
			shot.owner >= 0 && world.unit_alive(shot.owner)) {
		Vec2 at = world.unit_center_px(shot.owner);
		if (part.homing >= 3600.0f) {
			const Vec2 face = world.unit_facing(shot.owner);
			shot.dir = unit_at(std::round(std::atan2(face.y, face.x) / DEG / 45.0f) * 45.0f);
			at = at + shot.dir * shot.stick.length();
		} else if (part.homing >= 1800.0f) {
			at = at + shot.stick;
		}
		if (part.center_end) at = at + shot.dir * (std::fabs(shot.h) * 0.5f);
		// Original 0x54C5D3: this stationary homing part uses the owner's foot
		// on update, even when the pre-update launch point was separate.
		if (owner_foot) at.y -= std::fabs(shot.h) * 0.5f;
		shot.pos = at;
		return false;
	}
	switch (part.movetype) {
		case CLASSIC_MOVE_DROP:
			if (speed > 0.0f) {
				if (shot.landed < 0) {
					shot.z -= speed;
					if (shot.z <= 0.0f) {
						shot.z = 0.0f;
						shot.landed = f;
					}
				}
			} else {
				shot.z = std::min(std::max(0.0f, part.height), shot.z - speed);
				// 上がりきったコマを覚える（#2013）。time を書かない上がる drop はここから数えて終わる。
				if (shot.landed < 0 && shot.z >= std::max(0.0f, part.height)) shot.landed = f;
			}
			return false;
		case CLASSIC_MOVE_THROW:
		case CLASSIC_MOVE_ARC: {
			if (shot.landed >= 0) return false;
			const Vec2 line = shot.goal - shot.start;
			const float distance = line.length();
			const Vec2 dir = distance > 1e-3f ? line * (1.0f / distance) : Vec2(1, 0);
			shot.dir = dir;
			if (part.movetype == CLASSIC_MOVE_THROW) {
				const float rest = shot.pos.distance_to(shot.goal);
				if (std::fabs(speed) >= rest) {
					shot.pos = shot.goal;
					shot.z = 0.0f;
					shot.landed = f;
					return false;
				}
				shot.pos = shot.pos + dir * std::fabs(speed);
				shot.travel += std::fabs(speed);
				// 山の高さ：距離 × height%（0 は 50%）、throw_max で止める。放物線。
				const float peak = std::min(distance * (part.height != 0.0f ? part.height : 50.0f) / 100.0f, part.throw_max);
				const float p = std::clamp(shot.start.distance_to(shot.pos) / std::max(distance, 1e-3f), 0.0f, 1.0f);
				shot.z = std::max(0.0f, 4.0f * peak * p * (1.0f - p));
				return false;
			}
			// arc：出た所と落ちる所を直径にした半円を、1コマに |speed| 度ずつ進む（height% で山を高く・低く）。
			shot.turn += std::fabs(speed);
			if (shot.turn >= 180.0f) {
				shot.pos = shot.goal;
				shot.z = 0.0f;
				shot.landed = f;
				return false;
			}
			const float r = distance * 0.5f;
			shot.pos = shot.start + dir * (r * (1.0f - std::cos(shot.turn * DEG)));
			shot.z = std::max(0.0f, r * std::sin(shot.turn * DEG) * (1.0f + part.height / 100.0f));
			return false;
		}
		case CLASSIC_MOVE_CIRCLE: {
			if (radial_clock(part)) return advance_radius(part, shot, world);
			const Vec2 center = owner_center(shot, world);
			const float r = std::max(1.0f, shot.radius);
			const float step = std::fabs(speed) / r / DEG;   // 円の上を |speed| px 進む角度
			shot.turn += shot.spin * step;
			shot.radius = std::max(0.0f, shot.radius + part.height * step / 360.0f);
			shot.pos = center + unit_at(shot.turn) * shot.radius;
			shot.dir = unit_at(shot.turn + shot.spin * 90.0f);
			shot.travel += std::fabs(speed);
			return false;
		}
		case CLASSIC_MOVE_SWING: {
			const Vec2 center = owner_center(shot, world);
			shot.turn += std::fabs(speed);
			shot.dir = rotate(shot.dir, shot.spin * std::fabs(speed)).normalized();
			shot.pos = center + shot.dir * (shot.h * 0.5f);
			return part.range > 0.0f && shot.turn >= part.range;
		}
		default:
			break;
	}
	// まっすぐ：homing は1コマに向きを変えられる角度。homing2 は向きが合うまでだけ直す。
	// homing が負（origin）なら撃ち手の方へ向く（#1915、原作 0x54CE75）。180 以上は1コマで向き直る。
	const float homing = std::fabs(part.homing);
	float advance = speed;
	const int chase = part.homing < 0.0f ? shot.owner : shot.target;
	if (chase >= 0 && world.unit_alive(chase) && (homing > 0.0f || (part.homing2 > 0.0f && !shot.aligned && f >= part.start_degree_fix))) {
		const Vec2 to = world.unit_center_px(chase) - shot.pos;
		// 0x54CFD2〜54CFE7。追尾中は対象を追い越さない。射程時計は元の速さを加算する。
		if (homing > 0 && speed > 0 && part.wave_mode == 0) advance = std::min(speed, to.length());
		if (to.length_sq() > 1e-6f) {
			const float angle = signed_angle(shot.dir, to);
			const float limit = homing > 0.0f ? homing : part.homing2;
			if (homing <= 0.0f && std::fabs(angle) <= limit) shot.aligned = true;
			shot.dir = rotate(shot.dir, std::clamp(angle, -limit, limit)).normalized();
		}
	}
	if (part.wave_mode == 0) {
		shot.pos = shot.pos + shot.dir * advance;
	} else {
		// 原作は y を引く向きで角度を足すので、画面（y が下向き）では左回り＝ rotate の負。
		shot.pos = shot.pos + rotate(shot.dir, -shot.wave_angle) * speed;
		step_wave(part, shot, world);
	}
	shot.travel += std::fabs(speed);
	return false;
}

// wave（#1588、原作 0x54D1F7）：進んだ後に、次のコマのずれを決める。shot.frame はこのコマの前の経過。
void ClassicRunner::step_wave(const ClassicPart &part, ClassicShot &shot, ClassicWorld &world) {
	const auto noise = [&]() { return part.wave_min + world.rand01() * (part.wave_max - part.wave_min); };
	const auto keep = [&]() { return part.wave_hold > (int)(world.rand01() * 100.0f); };
	if (part.wave_mode == 2) {   // free：向きの側へ足し続け、間隔ごとに確率で向きを変える
		const float d = noise() + part.wave_rate;
		shot.wave_angle += shot.wave_sign == 1 ? d : -d;
		if ((part.wave_interval <= 0 || shot.frame % part.wave_interval == 0) && !keep()) shot.wave_sign = -shot.wave_sign;
	} else {   // 数・on：±90 度の端まで振り、端で確率で折り返す
		const float d = std::fabs(part.wave_rate) + noise();
		if (shot.wave_sign == 1) {
			shot.wave_angle += d;
			if (shot.wave_angle >= 90.0f && !keep()) {
				shot.wave_sign = -1;
				shot.wave_angle = 90.0f;
			}
		} else {
			shot.wave_angle -= d;
			if (shot.wave_angle <= -90.0f && !keep()) {
				shot.wave_sign = 1;
				shot.wave_angle = -90.0f;
			}
		}
	}
	if (shot.frame < part.wave_fix) shot.wave_angle = 0.0f;
}

// follow（§2.3）：先頭の弾が残っていれば、その後ろ（rank × 間）に並んで同じ向きへ進む。先頭が消えたら自分で動く。
bool ClassicRunner::follow_lead(const ClassicPart &part, ClassicShot &shot) {
	if (shot.lead < 0) return false;
	const ClassicShot *lead = nullptr;
	for (const ClassicShot &s : shots) {
		if (s.id == shot.lead) {
			lead = &s;
			break;
		}
	}
	if (lead == nullptr || lead->done) {
		shot.lead = -1;
		return false;
	}
	const float gap = part.follow_gap > 0.0f ? part.follow_gap : std::max(part.w, part.h);
	const Vec2 before = shot.pos;
	shot.dir = lead->dir;
	shot.pos = lead->pos - lead->dir * (gap * (float)shot.rank);
	shot.z = lead->z;
	shot.travel += shot.pos.distance_to(before);
	return true;
}

// 通常戦闘 §41.4・54。ユニットに触れる前に、最初に重なる相手を1発だけ調べる。
// 原作のポインタ順は再現せず、途中保存から戻しても同じ生成順で選ぶ。
void ClassicRunner::resolve_cancel(const ClassicBook &book, ClassicWorld &world, ClassicShot &a,
		const std::vector<ClassicShot *> &candidates) {
	const ClassicPart &pa = book.parts[a.part];
	for (ClassicShot *candidate : candidates) {
		ClassicShot &b = *candidate;
		if (b.done || a.team == b.team || !pa.cancels(book.parts[b.part])) continue;
		if (std::fabs(a.pos.x - b.pos.x) * 2.0f >= a.w + b.w ||
				std::fabs(a.pos.y - b.pos.y) * 2.0f >= a.h + b.h) continue;
		const ClassicPart &pb = book.parts[b.part];
		// 候補、探索元の順に停止。等しいときは双方から collision が出る。
		for (ClassicShot *lost : {pb.hard2 <= pa.hard2 ? &b : nullptr, pa.hard2 <= pb.hard2 ? &a : nullptr}) {
			if (!lost) continue;
			lost->done = true;
			cancels_this_run++;
			for (int pick : book.parts[lost->part].collision) {
				spawn_part(book, pick, lost->skill, lost->owner, lost->team, lost->cast, lost->pos,
						lost->pos + lost->dir, lost->target, 0.0f, 0, world, true, false, lost->death_line);
			}
		}
		return;
	}
}

// 時間指定のある通常直進連鎖（研究 PR130）。f は更新前、shot.frame は更新後の番号。
// 終了時の後続、接触禁止、弾の登録解除は別々。停止印が立っても周期と位置の更新は続く。
void ClassicRunner::step_chain(const ClassicBook &book, ClassicShot &shot, ClassicWorld &world) {
	const ClassicPart &part = book.parts[shot.part];
	const int f = shot.frame++;
	const bool moving = part.speed > 0.0f;
	shot.image_angle += part.rotate;

	if (!moving && f > part.time) {
		// 静止型は time=0 でも最初の更新で接触を調べる。既に接触停止したら再発火しない。
		if (shot.landed < 0) finish(book, shot, world);
		else shot.done = true;
		return;
	}
	if (moving && shot.landed < 0 && shot.travel >= part.range) {
		// 既に進んだ距離で射程を判定。到達した更新は停止後の1回目に数える。
		shot.landed = f;
		if (part.next_last) spawn_next(book, shot, shot.pos, world, -1, true);
	}
	// time 省略時は射程端で即終了、接触で停止した場合も次の更新で再発火せず終える。
	if (moving && shot.landed >= 0 && (part.time < 0 || shot.frame - shot.landed >= part.time)) {
		shot.done = true;
		return;
	}
	if ((part.next_interval > 0 || (!moving && part.vt_chain && part.next_interval < 0)) &&
			shot.frame % part.next_interval == 0)
		spawn_next(book, shot, shot.pos, world);
	if (shot.landed < 0 && part.damage >= -1) {
		const bool repeat = part.hard > 0 && f % part.hard == 0;
		const bool check = moving ? (f >= part.damage && (!part.hard || repeat)) : (f == part.damage || repeat);
		if (check) resolve_hits(book, shot, world);
	}
	// 周期と接触は移動前の位置を使う。到達後も絵は動き、再び接触することはない。
	const Vec2 before = shot.pos;
	if (moving) move(part, shot, f, world);
	// 物・橋の板に止められた弾は、止まった所で当たったものとして終わる（#3117・#49。止める物の無い地図では調べない）
	int struck = -1;
	if (outside_field(shot, world)) shot.done = true;
	else if (world.shot_lines && world.shot_stopped(shot, part, before, struck)) {
		if (shot.landed >= 0) shot.done = true;   // 接触・射程で止まった後の絵だけの弾は、もう当たらない
		else stop_hit(book, shot, world, struck);
	}
}

// #2306 移植時の常時演出。通常の必殺技・召喚の発動条件には手を加えない。
// 上限まで続く無償の自分専用弾と、当たりも後続もない追従画像1種の組だけを扱う。
bool ClassicBook::is_passive_light(int skill) const {
	if (skill < 0 || skill >= (int)skills.size()) return false;
	const int entry = skills[skill].entry;
	if (entry < 0 || entry >= (int)parts.size()) return false;
	const ClassicPart &p = parts[entry];
	if (p.time != 1000000 || p.special != 1 || p.attack_us != 7 || p.hard <= 0 || p.mp != 0 ||
			p.damage < -1 || p.next_first || p.next_last || p.next_interval != 0 || p.next[CLASSIC_NEXT].size() != 1) return false;
	const int child = p.next[CLASSIC_NEXT].front();
	if (child < 0 || child >= (int)parts.size()) return false;
	const ClassicPart &image = parts[child];
	if (image.damage >= -1 || image.time != p.hard) return false;
	for (const ClassicPart *part : {&p, &image}) {
		// 入口は missile だけ（none は直接使わない）。子は none も missile と同じ（#2288）。
		if ((part == &p ? part->func != CLASSIC_MISSILE : !classic_moves_as_missile(part->func)) || part->movetype != CLASSIC_MOVE_STRAIGHT ||
				part->speed != 0 || part->homing == 0 || part->has_str || !part->add_kind.empty() ||
				part->rush > 1 || part->offset_mode != 0 || part->knock != 0 || part->wait_time || part->wait_time2) return false;
		for (int list = part == &p ? 1 : 0; list < CLASSIC_PART_LISTS; list++)
			if (!part->list(list).empty()) return false;
	}
	return true;
}

// 召喚の光（原作 SummonFlash、研究 REF_UNIT_EXP_SUMMON §14.2、#2243）。
// 飛ぶ間（段階 1）は 20×20・不透明で from から to へ speed px/コマ（0 なら 8）。着いたら（段階 2）部品の w・h・a に変え、
// time のコマでユニットが出て（出すのは Battle の注文）、time + anime × anime_interval のコマで消える。
int classic_summon_flash_delay(const ClassicPart &part, Vec2 from, Vec2 to) {
	const float speed = part.speed > 0.0f ? part.speed : CLASSIC_SUMMON_FLASH_SPEED;
	const int flight = (int)std::ceil(from.distance_to(to) / speed);
	return flight + 1 + std::max(0, part.time);
}

void ClassicRunner::spawn_summon_flash(const ClassicBook &book, int part_index, int skill, int owner, int team, Vec2 from,
		Vec2 to, ClassicWorld &world) {
	if (part_index < 0 || part_index >= (int)book.parts.size() || (int)(shots.size() + pending.size()) >= SHOTS_MAX) return;
	const ClassicPart &part = book.parts[part_index];
	ClassicShot s;
	s.id = next_id++;
	s.part = part_index;
	s.skill = skill;
	s.owner = owner;
	s.team = team;
	s.cast = 0;
	s.pos = s.start = from;
	s.goal = to;
	const Vec2 d = to - from;
	s.dir = d.length_sq() > 1e-6f ? d.normalized() : Vec2(1, 0);
	s.image_angle = std::atan2(s.dir.y, s.dir.x) / DEG;
	s.w = s.h = CLASSIC_SUMMON_FLASH_SIZE;
	s.alpha = 255.0f;
	s.speed = part.speed > 0.0f ? part.speed : CLASSIC_SUMMON_FLASH_SPEED;
	s.summon_phase = 1;
	(in_frame ? pending : shots).push_back(std::move(s));
	// 効果音・台詞・カットインは光が出たときに1回（弾の部品と同じ、#1776）。
	if (part.sound >= 0) world.sound(part.sound, owner);
	if (part.msg >= 0) world.message(part.msg, owner);
	if (part.cutin >= 0) world.cutin(part.cutin, owner);
}

// 召喚の光を1コマ進める（原作 0x54F490）。当たり・後続は無い。
static void step_summon_flash(const ClassicPart &part, ClassicShot &shot, ClassicWorld &world) {
	if (shot.summon_phase == 3) {   // 弾から出た召喚：最初の活動コマに注文する（wait・連射の間隔の後）
		world.summon_child(shot, part);
		shot.summon_phase = 1;
	}
	if (shot.summon_phase == 1) {
		const Vec2 d = shot.goal - shot.pos;
		const float dist = d.length();
		if (dist <= shot.speed) {
			// 着いた（0x54F5DE）：部品の大きさ・不透明度へ切り替え、コマを数え直す（0x54F625）。
			shot.pos = shot.goal;
			shot.summon_phase = 2;
			shot.frame = 0;
			shot.w = part.w;
			shot.h = part.h;
			shot.alpha = part.alpha;
		} else {
			shot.pos = shot.pos + d * (shot.speed / dist);
			shot.travel += shot.speed;
		}
		return;
	}
	// time + anime × anime_interval 以上で終わる（0x54F68A）。
	if (shot.frame >= std::max(0, part.time) + std::max(0, part.summon_anime_frames)) {
		shot.done = true;
		return;
	}
	++shot.frame;
}

void ClassicRunner::step_frame(const ClassicBook &book, ClassicWorld &world) {
	frame_count++;
	in_frame = true;
	const bool lines = world.shot_lines;   // 物・橋の板が弾を止める地図か（コマの途中では変わらない）
	// コマ中の新規生成は pending に入るので、候補への参照はループ終了まで有効。
	std::vector<ClassicShot *> candidates;
	for (ClassicShot &s : shots) {
		if (!s.done && s.wait <= 0 && book.parts[s.part].offset_mode != 0) candidates.push_back(&s);
	}
	for (ClassicShot &shot : shots) {
		if (shot.done) continue;
		if (shot.wait > 0) {
			if (--shot.wait == 0) {
				const ClassicPart &waiting = book.parts[shot.part];
				if (sound_at_wait_end(waiting) || sound_again_at_wait_end(waiting, shot.plain))
					world.sound(waiting.sound, shot.owner);
			}
			continue;
		}
		const ClassicPart &part = book.parts[shot.part];
		if (shot.summon_phase != 0) {   // 召喚の光（#2243）
			step_summon_flash(part, shot, world);
			continue;
		}
		const int f = shot.frame;   // このコマの前の経過（原作 +0x180）
		// 直進healで弧の振幅を与えた弾は効果を発射時に適用済み。入口の単一能力強化と
		// 接触から飛ばした回復表示だけが該当する。到着時に数値を二重適用しない。
		if (!shot.plain && part.func == CLASSIC_HEAL && part.movetype == CLASSIC_MOVE_STRAIGHT && shot.radius != 0.0f) {
			if (!world.unit_alive(shot.target)) {
				shot.done = true;
			} else if (shot.turn >= 180) {
				if (part.stat >= STAT_ATTACK && part.stat < STAT_COUNT && part.vt.str_pct > 0)
					world.support_arrived(shot.target, part.stat);
				shot.done = true;
				spawn_next(book, shot, world.unit_center_px(shot.target), world);
			} else {
				advance_support_arc(shot, part, world.unit_center_px(shot.target));
			}
			continue;
		}
		// 常時演出は生成されたコマも表示時間の1コマ。次の画像と同時に描かない。
		// 撃ち手が消えたら、親子は終了連鎖なしで一緒に消す。
		if (attached_ring(part) && (shot.owner < 0 || !world.unit_alive(shot.owner))) {
			shot.done = true;
			continue;
		}
		if (part.homing != 0 && book.is_passive_light(shot.skill) &&
				(!world.unit_alive(shot.owner) || (shot.part != book.skills[shot.skill].entry && f >= part.time - 1))) {
			shot.done = true;
			continue;
		}
		// 近接（sword）：最初のコマに狙う相手へ1回当てて終わる（§2.1。隣にいるかは発動の側で確かめる）。
		if (part.func == CLASSIC_SWORD && !shot.plain) {
			if (shot.target >= 0 && world.unit_alive(shot.target)) {
				if (part.damage >= 0 && part.has_str) strike(book, shot, part, shot.target, world);
				spawn_next(book, shot, world.unit_alive(shot.target) ? world.unit_center_px(shot.target) : shot.pos, world, shot.target);
			}
			shot.done = true;
			continue;
		}
		// 入口の召喚は cast_classic で注文済み。連鎖の召喚は召喚の光（step_summon_flash）が注文する。
		// ここへ来るのは collision・afterdeath で出た召喚の部品（plain）だけ。最初の活動コマに1回。
		if (part.func == CLASSIC_SUMMON && f == 0) world.summon_child(shot, part);
		if (part.next_first && f == 0) spawn_next(book, shot, shot.pos, world);
		if (!shot.plain && original_decorative_warning(part)) {
			// Normal VT: resize by active age, then test the distance accumulated before this step.
			resize_value(shot.w, part.resize_w, part, f, true);
			resize_value(shot.h, part.resize_h, part, f, true);
			resize_value(shot.alpha, part.resize_a, part, f, true);
			resize_value(shot.speed, part.resize_s, part, f, true);
			shot.alpha = std::clamp(shot.alpha, 0.0f, 255.0f);
			const bool stopped = shot.landed >= 0;
			const bool arrived = !stopped && std::floor(shot.travel) >= part.range;
			if (!stopped) move(part, shot, f, world);
			if (arrived) shot.landed = f;
			shot.frame++;
			shot.done = outside_field(shot, world) || (shot.landed >= 0 && shot.frame - shot.landed >= part.time);
			continue;
		}
		if (part.resizes()) {
			resize_value(shot.w, part.resize_w, part, f);
			resize_value(shot.h, part.resize_h, part, f);
			const bool original_alpha = part.vt_alpha_absolute_age && part.vt_chain && !shot.plain &&
					part.func == CLASSIC_MISSILE && part.movetype == CLASSIC_MOVE_STRAIGHT &&
					part.resize_reverse > 0 && part.wait_time == 0;
			resize_value(shot.alpha, part.resize_a, part, f, original_alpha);
			resize_value(shot.speed, part.resize_s, part, f);
			shot.w = std::max(0.0f, shot.w);
			shot.h = std::max(0.0f, shot.h);
			shot.alpha = std::clamp(shot.alpha, 0.0f, 255.0f);
		}
		// 研究§49.2。待ち0の連射dropは高さ移動と停止を別のコマで処理する。
		// 0x54C3C5：負速は最初の停止でnext_last、上昇完了時は登録解除だけ。
		// 0x54C53A：正速は下降し終えた次が停止1回目、その次にnext_last。
		// 速度変化・周期連鎖ありや既存作品の上昇、離脱専用画像はこの経路に入れない。
		if (part.vt_chain && part.movetype == CLASSIC_MOVE_DROP && !shot.plain && part.time == 0 &&
				part.height > 0 && part.speed != 0 && part.resize_s.step == 0 && part.damage == -3 &&
				!part.has_str && part.next_order && part.next_last && !part.next_first &&
				part.next_interval == 0 && !part.next[CLASSIC_NEXT2].empty()) {
			if (part.speed < 0) {
				if (f == 0) spawn_next(book, shot, shot.pos, world);
				else if (shot.z >= part.height) shot.done = true;
				else shot.z = std::min(part.height, shot.z - part.speed);
			} else if (shot.z > 0) {
				shot.z = std::max(0.0f, shot.z - part.speed);
			} else if (shot.landed < 0) {
				shot.landed = f;
			} else {
				finish(book, shot, world);
			}
			++shot.frame;
			continue;
		}
		// 研究§49.2。負速度で減速しながら離脱するdropは元の速度の符号で決める。
		// 仮の既定timeを付けず、停止期間が過ぎてから現在の速さの絶対値だけ上げる。
		if (part.movetype == CLASSIC_MOVE_DROP && part.speed < 0 && part.resize_s.step > 0 &&
				part.resize_a.step < 0 && part.damage < -1 && !part.has_str &&
				!part.next_last && !part.next_first && part.next_interval == 0 && part.time == 0) {
			// 透明になった後に再表示も後続もない離脱専用画像を残さない。
			if (shot.alpha <= 0 && part.resize_a.step < 0 && !part.resize_reverse && !part.offset_mode) {
				shot.done = true;
				continue;
			}
			if (f > std::max(0, part.time)) {
				if (shot.z >= part.height) { shot.done = true; continue; }
				shot.z = std::min(part.height, shot.z + std::fabs(shot.speed));
			}
			shot.frame++;
			shot.image_angle += part.rotate;
			continue;
		}
		if (uses_chain_clock(part)) {
			step_chain(book, shot, world);
			continue;
		}
		const bool owner_foot = part.vt_direct_owner_foot_anchor && shot.target >= 0 &&
				shot.skill >= 0 && shot.skill < (int)book.skills.size() && book.skills[shot.skill].entry == shot.part &&
				!shot.death_line && part.func == CLASSIC_MISSILE && part.movetype == CLASSIC_MOVE_STRAIGHT &&
				part.speed == 0 && part.height == 0 && part.homing > 0 && part.homing < 1800 && part.homing2 == 0 &&
				part.range > 0 && part.w > 0 && part.h > 0 && part.forward && part.bom && part.has_str &&
				part.damage >= 0 && part.special > 0 && !part.d360 && part.rotate == 0 &&
				!part.origin && !part.center_end && !part.joint_skill && !part.wave_mode &&
				!part.follow && !part.offset_mode && part.random_space == 0 && part.rush <= 1 &&
				std::all_of(part.next.begin(), part.next.end(), [](const auto &links) { return links.empty(); });
		const Vec2 before = shot.pos;
		const bool swept = follow_lead(part, shot) ? false : move(part, shot, f, world, owner_foot);
		shot.frame++;
		shot.image_angle += part.rotate;   // 絵を回す（原作 0x54BAB8、#1956）
		// 地図の外へ遠く出た弾は消す（#1800）。地図の外で次の部品を出しても意味が無いので next_last は出さない。
		if (outside_field(shot, world)) {
			shot.done = true;
			continue;
		}
		// 物（blocks_shots）・橋の板に止められた弾は、止まった所で当たったものとして終わる（#3117・#49。stop_hit）。
		//   止める物も下を通れる橋も無い地図（shot_lines が false）では調べない。
		int struck = -1;
		if (lines && world.shot_stopped(shot, part, before, struck)) {
			stop_hit(book, shot, world, struck);
			continue;
		}
		const bool landing = lands(part);
		if (landing && shot.landed < 0) continue;   // まだ空中：終わらず、当たらない
		// 終わり：経過が time を超えた（落ちる型は落ちてからの経過）、または進んだ距離が range 以上
		// （swing は回った角度が range 以上。落ちる型と drop は距離で終わらない）。
		// time の無い上がる drop は、上がりきってからの経過で数える（#2013）。まだ上がっている間は終わらない。
		const bool rising_untimed = rises(part) && part.time < 0;
		const int elapsed = landing || rising_untimed ? (shot.landed >= 0 ? shot.frame - 1 - shot.landed : -1) : shot.frame;
		const int limit = life_time(part);
		const bool by_range = (part.movetype == CLASSIC_MOVE_SWING || radial_clock(part)) ? swept :
				(part.movetype == CLASSIC_MOVE_STRAIGHT || part.movetype == CLASSIC_MOVE_CIRCLE) &&
						!attached_ring(part) && part.range > 0.0f && std::floor(shot.travel) >= part.range;
		const bool by_time = limit >= 0 && elapsed > limit;
		// #2316 原作 0x54C728–768：止まっている弾の周期は、更新前の経過が time 以下なら、足した後の経過を周期で割って
		// 余り0のときに出す（初回は経過1。終わる更新でも出す）。追尾・onehit などで step_chain を通らない
		// 止まった弾も同じにする（step_chain は既に同じ数え方）。time の無い弾・動く弾・落ちる型は従来どおり。
		if (classic_visual_tail(part)) {
			if (by_time || by_range) shot.done = true;
			continue;
		}
		const bool still_period = part.next_interval > 0 && part.time >= 0 && part.speed == 0.0f &&
				part.movetype == CLASSIC_MOVE_STRAIGHT && !landing && !rising_untimed;
		if (still_period && f <= limit && shot.frame % part.next_interval == 0)
			spawn_next(book, shot, shot.pos, world);
		if (by_time || by_range) {
			finish(book, shot, world, by_range && !by_time);
			continue;
		}
		if (part.next_interval > 0 && !still_period && f % part.next_interval == 0) spawn_next(book, shot, shot.pos, world);
		if (part.offset_mode == 2 && shot.w > 0 && shot.h > 0) {
			resolve_cancel(book, world, shot, candidates);
			if (shot.done) continue;
		}
		// 当たりを調べるコマか（damage < −1 なら調べない）。
		if (part.damage >= -1) {
			bool check;
			if (landing) {
				// 落ちる型：落ちたコマに1回（hard≠0 なら落ちてから hard コマごと）。仮
				check = part.hard != 0 ? elapsed % part.hard == 0 : elapsed == 0;
			} else if (shot.speed != 0.0f) {
				check = f >= part.damage && (part.hard == 0 || f % part.hard == 0);
			} else {
				check = part.hard != 0 ? f % part.hard == 0 : shot.frame == part.damage + 1;
			}
			if (check) resolve_hits(book, shot, world);
		}
		// 終わる手立ての無くなった弾は、ここで終わる（next_last は「終わるとき」なので出す。#1800）。
		if (!shot.done && spent(part, shot)) finish(book, shot, world);
	}
	// 終わった弾を消し、新しい弾を入れる（どちらも作られた順のまま）。
	shots.erase(std::remove_if(shots.begin(), shots.end(), [](const ClassicShot &s) { return s.done; }), shots.end());
	shots.insert(shots.end(), std::make_move_iterator(pending.begin()), std::make_move_iterator(pending.end()));
	pending.clear();
	in_frame = false;
}

float classic_shot_render_height(const ClassicPart &part, const ClassicShot &shot) {
	if (!part.throw_half_ellipse_visual || part.movetype != CLASSIC_MOVE_THROW ||
			!(part.speed > 0.0f) || part.height < 0.0f || part.follow || shot.plain ||
			shot.summon_phase != 0 || shot.z <= 0.0f || shot.landed >= 0)
		return shot.z;
	// Original positive throw visual height uses the integer half-distance as
	// its radius. Use the current simulated progress only as a drawing sample.
	const float distance = shot.start.distance_to(shot.goal);
	if (!(distance >= 1.0f)) return shot.z;
	const float peak = std::clamp(std::floor(distance * 0.5f) *
			(part.height != 0.0f ? part.height * 0.01f : 0.5f), 0.0f, std::max(0.0f, part.throw_max));
	const float p = std::clamp(shot.start.distance_to(shot.pos) / distance, 0.0f, 1.0f);
	return peak * 2.0f * std::sqrt(p * (1.0f - p));
}

float classic_shot_climb(const ClassicPart &part, const ClassicShot &shot) {
	if (shot.landed >= 0) return 0.0f;
	const float distance = shot.start.distance_to(shot.goal);
	if (distance < 1.0f) return 0.0f;
	constexpr float LIMIT = 50.0f;   // 真上・真下に近いときの上限（絵の向きはほぼ縦になる）
	if (part.movetype == CLASSIC_MOVE_THROW) {
		// z ＝ 4 × peak × p × (1 − p)、p ＝ 進んだ距離 ÷ distance。
		const float peak = std::min(distance * (part.height != 0.0f ? part.height : 50.0f) / 100.0f, part.throw_max);
		const float p = std::clamp(shot.start.distance_to(shot.pos) / distance, 0.0f, 1.0f);
		return std::clamp(4.0f * peak * (1.0f - 2.0f * p) / distance, -LIMIT, LIMIT);
	}
	if (part.movetype == CLASSIC_MOVE_ARC) {
		// 地面 ＝ r(1 − cos θ)、z ＝ r sin θ × k なので、傾きは k cos θ ÷ sin θ。
		const float k = 1.0f + part.height / 100.0f;
		const float s = std::sin(shot.turn * DEG), c = std::cos(shot.turn * DEG);
		if (std::fabs(s) < 1e-3f) return c >= 0.0f ? LIMIT : -LIMIT;
		return std::clamp(k * c / s, -LIMIT, LIMIT);
	}
	return 0.0f;
}

}  // namespace vx
