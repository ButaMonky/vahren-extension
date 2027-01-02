#include <atomic>
#include <exception>
#include <thread>
#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#undef near
#include <process.h>
#elif defined(__unix__) || defined(__APPLE__)
#include <pthread.h>
#endif
// 軍の作戦（rules.vt.army_tactics）：陣営ごとに「CPU の部隊がどの敵の部隊を狙うか」を決める部品。
// 原作（迫真戦記 ver0.67）の軍の管理の作戦 0〜3 を写したもの。静的解析だけで、原作を動かしての照合はまだ。
//   研究：REF_BATTLE_AI_MORALE.md §Z（作戦 0 からの移り方）・§AD（作戦 1）・§AE（作戦 2）・§AF（作戦の切り替え）、
//         見直しの間隔は 0x44790A〜0x44792B（unit_keep_form が on なら 400 コマ、off なら 200 コマ。2026-12-18）。
//
// 考え方：
//   ・原作の CPU の部隊は、自分で狙いを決めない。軍（陣営）が army_review_frames ごとに作戦を見直し、部隊ごとに
//     「この敵の部隊の先頭の兵を狙え」と命令する（原作 0x5690C0）。部隊は命令の時の位置へ隊列ごと進み、着いた所で
//     兵が近くの敵を自分で追う（battle_move_style.cpp）。次の見直しまで、部隊は狙いを追いかけ直さない。
//   ・作戦 0：開戦直後。最初の見直しで、くじと好戦（kosen）で 1 か 2 を選ぶ（§Z。0.025 と「以上」）。
//     原作は「回復中の兵がいて、準備の時間（btl_prepare）が過ぎておらず、敵が近くにいない」間は 0 のまま待つが、
//     開戦の時点では回復中の兵がいないので、すぐに 1 か 2 になる。ここでは待つ部分を省いた（仮）。
//   ・作戦 1：くじで「強い方」か「弱い方」を選び、敵の部隊の兵の戦力の合計が最大（最小）の部隊に全部隊を向かわせる（§AD）。
//   ・作戦 2：自分の部隊をくじの順に並べ、それぞれ一番近い（まだ割り当てていない）敵の部隊を狙う。敵が尽きたら最初から（§AE）。
//   ・作戦 3：部隊の狙いを外す。兵は1人ずつ、それぞれ一番近い敵を追う（battle_move_style.cpp の classic_decide）。
//   ・作戦の切り替え（§AF）：R＝敵の戦力の合計 ÷ 自軍の戦力の合計。L・U1・U2 の境目で 1・2・3 を行き来する。
//   ・btl_raidback（§AD・§AE）：戦闘の始めにくじで印を付けた陣営は、近接の部隊が魔法・回復・召喚の兵の多い部隊を優先して狙う。
//
// 変えたいとき：作戦を足すなら army_mode_* を1つ増やし、update_army_tactics の切り替えに1行足す。
//   乱数は b.rng だけ（rng_index）、部隊・兵は番号の順に見る（照合値を安定させるため）。
// 全体の地図：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

// 戦闘の始めに、陣営ごとの作戦を 0 に戻し、btl_raidback の印をくじで決める（原作 0x447C6E〜0x447CA9：P() < raidback）。
//   戦闘の乱数（rng）を引くと、作戦を使わない戦場の結果まで変わるので、種と陣営の番号から作る（全軍の撤退と同じ方法）。
void Battle::setup_army_tactics(uint64_t seed) {
	army_mode.fill(0);
	army_raid.fill(false);
	army_cav_off.fill(true);   // cavalry_range の軍の印（battle_move_style.cpp）。最初の見直しで決める
	army_cav_base.fill(0.0f);
	for (int team = 0; team < 4; team++) {
		uint64_t z = seed + 0xD1B54A32D192ED03ULL * (uint64_t)(team + 1);
		z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
		z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
		z ^= z >> 31;
		const int p = (int)((z & 32767) * 100 / 32768);
		army_raid[team] = (float)p < rules.vt.army_raidback;
	}
}

// 兵の区分（原作 Unit +0x1A4、0x573A6F〜0x573ABE）：0＝近接（最初の技が近接か forward）、2＝回復・補助・召喚、1＝それ以外（射撃）。
//   原作は「魔力を使う射撃」も 2 に入れるが、ここではまだ見ていない（仮）。
int Battle::army_role(const Unit &u) const {
	const UnitType &t = types[u.type];
	if (!t.ranged || classic_forward(t)) return 0;
	if (t.ally_heal_amount > 0 || t.ally_buff.enabled || classic_heal_part(t) != nullptr || t.summon_wave.unit_type >= 0) return 2;
	return 1;
}

// ===== 軍全体の治療役の割り当て（原作 0x44A800、研究 REF_BATTLE_AI_MORALE §Q、#2425 ⑥）=====
// 原作は作戦 0〜3 の見直しの初めにこれを呼び、足りない治療の種類ごとに、その治療の技を持つ兵を割り当てる。
//   1. 需要を数える（除かれていない、部隊にいる自軍の兵）：
//        体力：体力の割合 < 0.5 の人数 × 2（ちょうど 0.5 は数えない）。状態：値 < 0 の人数（0 ちょうどは数えない。
//        1人を選ぶ回復の「≤ 0」とは違う）。
//   2. 種類の順は 石化・麻痺・混乱・恐怖・沈黙・毒・幻覚・体力（原作の文字列表 0x68C474 の順）。
//   3. 状態の種類は「all（全部治す）の技を持つ兵」を先に、次に「その状態の技を持つ兵」を、需要の数まで割り当てる。
//      体力は「体力の技を持つ兵」だけ（all の兵は使わない）。1回の割り当てで同じ兵は2度使わない（原作 M+0x178）。
// 未確認（今は動きに使わない）：割り当てた兵の動き（0x577A20 のモード3）、見直しをまたいだ割り当ての持ち越しと解除、
//   btl_healer（配布 10）の使い道。
static const int CURE_ORDER[8] = {
	HEAL_STAT_STATUS + VT_ST_STONE, HEAL_STAT_STATUS + VT_ST_PARALYSIS, HEAL_STAT_STATUS + VT_ST_CONFUSION,
	HEAL_STAT_STATUS + VT_ST_FEAR, HEAL_STAT_STATUS + VT_ST_SILENCE, HEAL_STAT_STATUS + VT_ST_POISON,
	HEAL_STAT_STATUS + VT_ST_ILLUSION, STAT_HP,
};

Battle::CurePlan Battle::army_cure_plan(int team) const {
	CurePlan plan;
	// 1. 需要（部隊にいる、生きていて固定でない自軍の兵）
	for (const Unit &u : units) {
		if (!u.alive || u.fixed || u.team != team || u.squad < 0) continue;
		if (u.max_hp > 0.0f && u.hp / u.max_hp < 0.5f) plan.need[7] += 2;
		for (int i = 0; i < 7; i++) {
			if (u.vt_status[CURE_ORDER[i] - HEAL_STAT_STATUS] < 0.0f) plan.need[i]++;
		}
	}
	// 治療の技の種類を持つか（自分の技と、ほかの技 #1797 の入口の部品の attr）。
	auto has = [&](const Unit &u, int stat) {
		auto match = [&](const UnitType &t) {
			const ClassicPart *p = classic_heal_part(t);
			if (!p) return false;
			// 体力は p->stat <= STAT_HP で見る。魔力回復（STAT_MP）や能力強化の技は体力の治療には数えない（意図どおり）。
			return stat == STAT_HP ? p->stat <= STAT_HP : p->stat == stat;
		};
		const UnitType &t = types[u.type];
		if (match(t)) return true;
		for (int alt : t.classic_alternates) {
			if (match(types[alt])) return true;
		}
		return false;
	};
	// 割り当てる兵：CPU が動かす部隊にいる、生きていて固定でない兵（原作は AI の作戦の中で呼ぶ）。
	auto usable = [&](const Unit &u) {
		if (!u.alive || u.fixed || u.team != team || u.squad < 0 || u.squad >= (int)squads.size()) return false;
		const Squad &sq = squads[u.squad];
		return cpu_drives(sq) && !sq.manual;
	};
	std::vector<char> used(units.size(), 0);
	for (int i = 0; i < 8; i++) {
		int left = plan.need[i];
		// 状態は all の兵を先に（pass 0）、体力は pass 1 だけ（0x44AA48〜56）。
		for (int pass = i == 7 ? 1 : 0; pass < 2 && left > 0; pass++) {
			const int stat = pass == 0 ? HEAL_STAT_ALL : CURE_ORDER[i];
			for (size_t k = 0; k < units.size() && left > 0; k++) {
				const Unit &u = units[k];
				if (used[k] || !usable(u) || !has(u, stat)) continue;
				used[k] = 1;
				plan.picks.push_back({u.id, stat});
				left--;
			}
		}
	}
	return plan;
}

// 軍の作戦が動かす部隊か：原作の動きで、CPU が動かし、人の命令・その場を守る・付いて行く・つないだ範囲のどれでもない部隊。
bool Battle::army_tactics_drive(const Squad &sq) const {
	if (!rules.vt.army_tactics || !sq.alive || sq.mv.style != MOVE_STYLE_CLASSIC) return false;
	if (sq.team < 0 || sq.team >= 3) return false;   // auto_team は 3 つ（2 は建物など）
	if (!cpu_drives(sq) || sq.manual || sq.hold || sq.follow_target >= 0 || sq.leash_unit >= 0) return false;
	const Unit &leader = units[sq.leader];
	return leader.alive && !leader.fixed && leader.summon_source < 0;
}

// 部隊に「この兵を狙え」と命令する（原作 0x5690C0）。target < 0 なら狙いを外して止まる。
//   原作は毎回くじ R(0, 100) を引き、部隊の先頭に道が残っていればその分待ってから、命令の時の位置へ隊列の移動を出す。
void Battle::army_order(Squad &sq, int target, std::vector<int> *orders) {
	SquadMoveState &m = sq.mv;
	if (target < 0 || !units[target].alive) {
		m.target = -1;
		m.delay = -1;
		army_march_stop(sq);
		if (sq.order != ORDER_NONE) {
			sq.order = ORDER_NONE;
			sq.target_squad = -1;
			sq.has_arrive_facing = false;
			sq.path.clear();
			sq.path_i = 0;
		}
		return;
	}
	m.target = target;
	const int frames = std::max(0, rng_index(move_params.classic.order_delay_frames));
	// 先頭が自分の枠へ歩いている途中なら待つ（原作：代表の経路 +0x186B4 が 0 なら待たない）。
	const bool idle = sq.order == ORDER_NONE || !units[sq.leader].mv.marching;
	if (idle) {
		m.delay = -1;
		classic_issue(sq, units[sq.leader], true, orders);
	} else {
		m.delay = (int)((float)frames * (float)rules.tick_rate / rules.vt.frames_per_sec);
	}
}

// 隊列の枠の並べ方（#2425、原作 0x5699C0）。n 人を cols 列に並べ、1 人ずつの (前への距離, 横への距離) をマスで返す。
//   1 列目（いちばん前）が行き先の点で、2 列目からは後ろへ下がる。列の中は真ん中から右・左・右…の順に詰める。
//   残りの人数が列の数より少なく、空く数が奇数の列は、半分ずらして真ん中を空ける（原作 cram の 16px）。
//   step[i] は i 番目の兵の横の間（原作 cram は 32px＝1マス、そうでなければ半径の 2.1 倍）。列の奥行きはその列の最大。
std::vector<Vec2> Battle::army_form_offsets(const std::vector<float> &step, int cols) {
	const int n = (int)step.size();
	std::vector<Vec2> out(n);
	cols = std::max(1, cols);
	int placed = 0;
	float depth = 0.0f;
	while (placed < n) {
		const int remaining = n - placed;
		const bool half = remaining < cols && ((cols - remaining) & 1) != 0;
		float x = half ? step[placed] * 0.5f : 0.0f;
		bool flip = half;
		float row = 0.0f;
		for (int c = 0; c < cols && placed < n; c++, placed++) {
			out[placed] = Vec2(-depth, x);
			const float s = step[placed];
			x = flip ? -x : -x + s;
			flip = !flip;
			row = std::max(row, s);
		}
		depth += row;
	}
	return out;
}

// 列の数（原作 0x5699C0）：隊列の種類（部隊 +0x30）が 1 なら min(人数, breast_width)、2 なら trunc(0.5 + 0.66 × ⌈√人数⌉)、
//   それ以外は ⌈√人数⌉。Ex には隊列の種類の欄がまだ無いので、いつも ⌈√人数⌉（仮）。
int Battle::army_form_columns(int n) const {
	return std::max(1, (int)std::ceil(std::sqrt((double)std::max(1, n)) - 1e-9));
}

// 進み方（#2425 ②、原作 0x569730 → 0x5699C0 → 0x5769B0）：行き先 centre に、facing の向きで隊列の枠を作り、
//   兵それぞれに自分の枠までの道を引く。兵は自分の速さで歩くので、速い兵が先に着き、列は伸びる。
//   枠の並べ方は原作の 0x5699C0（army_form_offsets）。並ぶ順は原作の troop_sort（+0x1BC）の昇順で、Ex には
//   その欄が無いので部隊の兵の順（隊長が先頭＝いちばん前の真ん中）。
void Battle::army_march(Squad &sq, Vec2 centre, Vec2 facing, std::vector<int> *orders) {
	if (facing.length_sq() < 1e-8f) facing = sq.facing;
	facing = facing.normalized();
	sq.facing = facing;
	const Vec2 side(-facing.y, facing.x);
	std::vector<int> order;
	if (sq.leader >= 0 && units[sq.leader].alive && !units[sq.leader].fixed) order.push_back(sq.leader);
	for (int id : sq.members) {
		if (id != sq.leader && units[id].alive && !units[id].fixed) order.push_back(id);
	}
	std::vector<float> step;
	for (int id : order) step.push_back(std::max(1.0f, 2.1f * units[id].radius));   // 1マス（原作 cram の 32px）か、半径の 2.1 倍
	const std::vector<Vec2> offsets = army_form_offsets(step, army_form_columns((int)order.size()));
	for (size_t k = 0; k < order.size(); k++) {
		const int id = order[k];
		Unit &u = units[id];
		const Vec2 slot = offsets[k];
		Vec2 goal = centre + facing * slot.x + side * slot.y;
		goal.x = std::clamp(goal.x, 0.01f, (float)W - 0.01f);
		goal.y = std::clamp(goal.y, 0.01f, (float)H - 0.01f);
		const int s = cidx(u.pos), g = cidx(goal);
		UnitMoveState &m = u.mv;
		if (orders && !u.fly) orders->push_back(id);
		else m.march_path = u.fly ? std::vector<Vec2>{} : find_path_mt(s % W, s / W, g % W, g / W, u.mt, u.team, u.lv == 2);
		m.march_i = 0;
		m.march_goal = goal;
		m.march_waiting = false;
		// 道が見つからない（枠が歩けないマス・行けない場所）なら、この兵は枠へ歩かず、今までどおり隊列に付いて行く。
		if (!orders || u.fly) m.marching = u.fly || s == g || !m.march_path.empty();
	}
}

// 進み方をやめる（狙いを外した・組み直す）。
// 作戦の見直しでは各部隊に一度だけ命令する。次の作戦に切り替わる前に、
// 経路だけを独立に求めて元の順で確定する。乱数や兵の状態は作業側で変更しない。
void Battle::resolve_marches(const std::vector<int> &orders) {
	if (orders.empty()) return;
	std::vector<std::vector<Vec2>> paths(orders.size());
	std::atomic<size_t> cursor{0};
	const auto search = [&](PathWork work) {
		for (;;) {
			const size_t i = cursor.fetch_add(1, std::memory_order_relaxed);
			if (i >= orders.size()) return;
			const Unit &u = units[orders[i]];
			const int s = cidx(u.pos), g = cidx(u.mv.march_goal);
			paths[i] = search_path(s % W, s / W, g % W, g / W, u.mt, u.team, u.lv == 2, -1, work);
		}
	};
#if defined(_WIN32) || defined(__unix__) || defined(__APPLE__)
	// 小規模な命令は直列。追加の探索表は合計64MiBまで。作業者を作れなくても呼出側で完走する。
	const size_t nodes = a_seen.size();
	const unsigned cpus = orders.size() >= 48 ? std::thread::hardware_concurrency() : 0;
	const size_t extra = cpus > 1 && nodes > 0 ? std::min<size_t>({7, cpus - 1, orders.size() / 32,
			(64u << 20) / (3 * sizeof(int)) / nodes}) : 0;
#if defined(_WIN32)
	std::array<HANDLE, 7> workers{};
#else
	std::array<pthread_t, 7> workers{};
#endif
	auto run = [&]() {
		std::vector<int> dist(nodes), successor(nodes), seen(nodes);
		std::vector<int64_t> queue;
		int stamp = 0;
		search({dist, successor, seen, stamp, queue});
	};
	size_t started = 0;
	for (; started < extra; ++started) {
#if defined(_WIN32)
		workers[started] = reinterpret_cast<HANDLE>(_beginthreadex(nullptr, 0, [](void *arg) -> unsigned {
			(*static_cast<decltype(run) *>(arg))();
			return 0;
		}, &run, 0, nullptr));
		if (!workers[started]) break;
#else
		if (pthread_create(&workers[started], nullptr, [](void *arg) -> void * {
			(*static_cast<decltype(run) *>(arg))();
			return nullptr;
		}, &run) != 0) break;
#endif
	}
#endif
	search({a_g, a_next, a_seen, a_stamp, heap});
#if defined(_WIN32)
	for (size_t i = 0; i < started; ++i) {
		if (WaitForSingleObject(workers[i], INFINITE) != WAIT_OBJECT_0) std::terminate();
		CloseHandle(workers[i]);
	}
#elif defined(__unix__) || defined(__APPLE__)
	for (size_t i = 0; i < started; ++i) {
		if (pthread_join(workers[i], nullptr) != 0) std::terminate();
	}
#endif
	for (size_t i = 0; i < orders.size(); ++i) {
		Unit &u = units[orders[i]];
		u.mv.march_path = std::move(paths[i]);
		u.mv.marching = cidx(u.pos) == cidx(u.mv.march_goal) || !u.mv.march_path.empty();
	}
}

void Battle::army_march_stop(Squad &sq) {
	for (int id : sq.members) {
		UnitMoveState &m = units[id].mv;
		m.marching = false;
		m.march_waiting = false;
		m.march_path.clear();
		m.march_i = 0;
	}
}

// 自分の枠へ1刻み歩く（原作 0x57C600 の経路をたどる所）。着いたら true（進み方を終える）。
bool Battle::army_march_step(Unit &u) {
	UnitMoveState &m = u.mv;
	while (m.march_i < (int)m.march_path.size() && u.pos.distance_to(m.march_path[m.march_i]) < 0.6f) m.march_i++;
	const bool last = m.march_i >= (int)m.march_path.size();
	if (last && u.pos.distance_to(m.march_goal) < 0.25f) {
		m.marching = false;
		m.march_waiting = true;
		return true;
	}
	move_to(u, last ? m.march_goal : m.march_path[m.march_i], 1.0f);
	return false;
}

// 自分の枠までの残りの道（マス）。
float Battle::army_march_left(const Unit &u) const {
	const UnitMoveState &m = u.mv;
	float left = 0.0f;
	Vec2 at = u.pos;
	for (size_t i = (size_t)std::max(0, m.march_i); i < m.march_path.size(); i++) {
		left += at.distance_to(m.march_path[i]);
		at = m.march_path[i];
	}
	return left + at.distance_to(m.march_goal);
}

namespace {
// 敵の部隊として数える部隊（倒れていない、建物・召喚でない隊長がいる）。
bool army_target_squad(const Battle &b, const Squad &sq, int team) {
	if (!sq.alive || sq.team == team || sq.team < 0 || sq.team >= 4) return false;
	const Unit &leader = b.units[sq.leader];
	return leader.alive && !leader.fixed && leader.summon_source < 0;
}
} // namespace

// 作戦 1（原作 0x44B240、§AD）：敵の部隊の兵の戦力の合計が最大（強い方）か最小（弱い方）の部隊へ、全部隊を向かわせる。
//   強い方を選ぶのは P > B1、B1＝btl_battlemode − trunc(0.5 + 0.02 × btl_mode_coe × kosen)、P は 0〜99 のくじ。
//   同じ値なら先に見た部隊。最大の初期値は 0 なので、戦力が全部 0 なら選べない（原作どおり）。
void Battle::army_mode_concentrate(int team, std::vector<int> *orders) {
	const auto &v = rules.vt;
	const int b1 = (int)v.army_battlemode - (int)(0.5f + 0.02f * v.army_mode_coe * v.army_kosen);
	const bool strong = rng_index(100) > b1;
	int pick = -1, raid = -1;
	float best = strong ? 0.0f : 1e30f, raid_best = strong ? 0.0f : 1e30f;
	for (const Squad &e : squads) {
		if (!army_target_squad(*this, e, team)) continue;
		float sum = 0.0f, magic = 0.0f;
		for (int id : e.members) {
			const Unit &x = units[id];
			if (!x.alive || x.fixed) continue;
			const float s = army_strength_of(x);
			sum += s;
			if (army_role(x) == 2) magic += s;
		}
		if (strong ? sum > best : sum < best) { best = sum; pick = e.id; }
		if (army_raid[team] && (strong ? magic > raid_best : magic < raid_best)) { raid_best = magic; raid = e.id; }
	}
	for (Squad &sq : squads) {
		if (sq.team != team || !army_tactics_drive(sq)) continue;
		// 近接の部隊（先頭が近接）は、印があれば魔法の兵の部隊を狙う。
		const int chosen = army_role(units[sq.leader]) == 0 && raid >= 0 ? raid : pick;
		army_order(sq, chosen >= 0 ? squads[chosen].leader : -1, orders);
	}
}

// 作戦 2（原作 0x44BBB0、§AE）：自分の部隊をくじの順に並べ、それぞれ一番近い、まだ割り当てていない敵の部隊を狙う。
//   敵の部隊が尽きたら全部を戻して続ける（敵が少なければ同じ敵を何部隊も狙う）。距離は部隊の先頭どうし。
//   印（btl_raidback）があれば先に、魔法の兵が先頭の敵の部隊へ、640 px 以内で一番近い近接の部隊を向かわせる。
void Battle::army_mode_spread(int team, std::vector<int> *orders) {
	std::vector<int> mine, foes;
	for (const Squad &sq : squads) {
		if (sq.team == team && army_tactics_drive(sq)) mine.push_back(sq.id);
		else if (army_target_squad(*this, sq, team)) foes.push_back(sq.id);
	}
	if (mine.empty()) return;
	if (foes.empty()) {
		for (int id : mine) army_order(squads[id], -1, orders);
		return;
	}
	// 原作のくじの並べ替え（0x501CA0）：j＝2..n で、j−1 番目とくじ（0〜j−1）の番目を入れかえる。
	auto shuffle = [this](std::vector<int> &v) {
		for (int j = 2; j <= (int)v.size(); j++) std::swap(v[j - 1], v[rng_index(j)]);
	};
	auto gap = [this](int a, int b) { return units[squads[a].leader].pos.distance_to(units[squads[b].leader].pos); };
	std::vector<char> done(squads.size(), 0);
	if (army_raid[team]) {
		std::vector<int> casters;
		for (int e : foes) if (army_role(units[squads[e].leader]) == 2) casters.push_back(e);
		shuffle(casters);
		for (int e : casters) {
			int near = -1;
			float near_d = 0.0f;
			for (int id : mine) {
				if (army_role(units[squads[id].leader]) != 0) continue;
				const float d = gap(id, e);
				if (near < 0 || d < near_d) { near = id; near_d = d; }
			}
			if (near < 0 || done[near] || near_d * CLASSIC_PX > 640.0f) continue;
			done[near] = 1;
			army_order(squads[near], squads[e].leader, orders);
		}
	}
	std::vector<int> order;
	for (int id : mine) if (!done[id]) order.push_back(id);
	shuffle(order);
	std::vector<char> open(squads.size(), 0);
	int open_count = 0;
	auto refill = [&]() { for (int e : foes) open[e] = 1; open_count = (int)foes.size(); };
	refill();
	for (int id : order) {
		int pick = -1;
		float pick_d = 0.0f;
		for (int e : foes) {
			if (!open[e]) continue;
			const float d = gap(id, e);
			if (pick < 0 || d < pick_d) { pick = e; pick_d = d; }
		}
		army_order(squads[id], pick >= 0 ? squads[pick].leader : -1, orders);
		if (pick >= 0) {
			open[pick] = 0;
			if (--open_count <= 0) refill();
		}
	}
}

// 作戦 3（原作 0x44CD70）：部隊の狙いを外す。兵は1人ずつ近くの敵を追う（classic_decide が army_mode を見る）。
void Battle::army_mode_release(int team) {
	for (Squad &sq : squads) {
		if (sq.team == team && army_tactics_drive(sq)) army_order(sq, -1);
	}
}

// army_review_frames ごとに、陣営ごとに作戦を見直す（原作 0x449730・0x4498E0 の周期の処理）。最初の刻みで1回目を行う。
void Battle::update_army_tactics() {
	const int period = std::max(1, (int)std::lround(rules.vt.army_review_frames / std::max(0.001f, classic_frames_per_tick())));
	if ((tick - 1) % period != 0) return;
	const auto &v = rules.vt;
	std::array<float, 4> own{}, enemy{};
	std::array<bool, 4> drives{};
	for (const Unit &u : units) {
		if (!u.alive || u.fixed || u.team < 0 || u.team >= 4) continue;
		const float s = army_strength_of(u);
		own[u.team] += s;
		if (u.summon_source < 0) enemy[u.team] += s;
	}
	for (const Squad &sq : squads) {
		if (army_tactics_drive(sq)) drives[sq.team] = true;
	}
	const float bias = v.army_mode_coe * v.army_kosen / 10000.0f;
	const float low = v.army_chargemode / 100.0f + bias;          // L
	const float up1 = v.army_attackmode / 100.0f + bias;          // U1
	const float up2 = v.army_attackmode / 100.0f + 2.0f * bias;   // U2
	for (int team = 0; team < 4; team++) {
		if (!drives[team] || army_retreating[team]) continue;
		int &mode = army_mode[team];
		if (mode == 0) {
			// §Z：B＝btl_battlemode − trunc(0.5 + 0.025 × btl_mode_coe × kosen)、P ≥ B なら 2、それ以外は 1。
			const int b0 = (int)v.army_battlemode - (int)(0.5f + 0.025f * v.army_mode_coe * v.army_kosen);
			mode = rng_index(100) >= b0 ? 2 : 1;
		}
		std::vector<int> orders;
		if (mode == 1) army_mode_concentrate(team, &orders);
		else if (mode == 2) army_mode_spread(team, &orders);
		else army_mode_release(team);
		resolve_marches(orders);
		// §AF：作戦の切り替え。R＝敵の戦力 ÷ 自軍の戦力（自軍が 0 なら 1 で割る）。
		float foes = 0.0f;
		for (int other = 0; other < 4; other++) {
			if (other != team) foes += enemy[other];
		}
		const float r = foes / std::max(1.0f, own[team]);
		const int before = mode;
		if (mode == 1) {
			if (r < low) mode = 3;
			else if (r < up1) mode = 2;
		} else if (mode == 2) {
			if (r < low) mode = 3;
			else if (r > up2) mode = 1;
		} else if (mode == 3) {
			if (r > low) mode = 2;
		}
		if (mode == 3 && before != 3) army_mode_release(team);   // 3 に移るときは部隊の狙いを外す（0x44B74C・0x44C743）
	}
}

} // namespace vx
