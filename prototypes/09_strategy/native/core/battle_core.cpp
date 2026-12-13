// 戦闘の計算の中心（C++）。考え方は試作05の battle_sim.gd と同じ（説明はそちらと README も参照）。
#include "battle_core.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <limits>
#include <utility>

namespace vx {

static const int INF_I = 1 << 29;

float Vec2::length() const { return std::sqrt(x * x + y * y); }

Vec2 Vec2::normalized() const {
	float l = length();
	if (l <= 0.0f) {
		return Vec2(0, 0);
	}
	return Vec2(x / l, y / l);
}

// ---- 乱数（PCG32） ----
void Rng::seed(uint64_t s) {
	state = 0;
	inc = (s << 1u) | 1u;
	next_u32();
	state += 0x853c49e6748fea9bULL + s;
	next_u32();
}

uint32_t Rng::next_u32() {
	uint64_t old = state;
	state = old * 6364136223846793005ULL + inc;
	uint32_t xorshifted = (uint32_t)(((old >> 18u) ^ old) >> 27u);
	uint32_t rot = (uint32_t)(old >> 59u);
	return (xorshifted >> rot) | (xorshifted << ((-rot) & 31));
}

float Rng::randf() {
	return (float)(next_u32() >> 8) * (1.0f / 16777216.0f);
}

static double now_us() {
	return (double)std::chrono::duration_cast<std::chrono::microseconds>(
			std::chrono::steady_clock::now().time_since_epoch())
			.count();
}

// ---- 準備 ----
void Battle::set_map(int w, int h, const std::vector<int> &heights, const std::vector<uint8_t> &p_walk,
		const std::vector<int> &p_move_cost, const std::vector<uint32_t> &terrain_effects) {
	gate_team.clear();
	borders.clear();
	W = w;
	H = h;
	hts = heights;
	walk = p_walk;
	move_cost = p_move_cost;
	terrain_fx = terrain_effects;
	zones.clear();
}

// マスごとの地面を保ち、覆いが外れたときは現在の地面の性質を使う。
std::vector<int> Battle::set_terrain_layers(const std::vector<int> &ground, const std::vector<int> &cover, const std::vector<int> &cells) {
	if ((!cover.empty() && cover.size() != ground.size()) || (!cells.empty() && cells.size() != ground.size())) return {};
	for (int i : cells) {
		if (i < 0 || i >= (int)terrain_cells.size()) return {};
	}
	if (cells.empty()) terrain_cells.resize(ground.size());
	std::vector<int> selected(ground.size());
	for (size_t k = 0; k < ground.size(); ++k) {
		auto &cell = terrain_cells[cells.empty() ? k : cells[k]];
		cell.ground = ground[k];
		cell.cover = cover.empty() ? -1 : cover[k];
		selected[k] = cell.effective();
	}
	return selected;
}

int Battle::add_unit_type(const UnitType &t) {
	types.push_back(t);
	return (int)types.size() - 1;
}

// 技を登録するときだけ設定し、発動中の技の間隔は変えない。
bool Battle::set_area_burst_repeat(int type, int count, double interval) {
	if (!units.empty() || type < 0 || type >= (int)types.size() || count < 2 || count > 8 ||
			!(interval >= 0.10 && interval <= 3.0)) {
		return false;
	}
	AreaBurstDef &def = types[type].area_burst;
	if (def.windup <= 0 || def.arc_height > 0) {
		return false;
	}
	def.pulse_count = count;
	def.pulse_interval = interval;
	return true;
}

// 次の刻みの開始前に呼ぶ。残りが0以下なら次の刻みで通常の勝敗順を適用する。
void Battle::change_deadline(int seconds) {
	if (winner != -1 || seconds == 0 || seconds < -3600 || seconds > 3600) return;
	const int limit = std::max(rules.time_limit_ticks, 3600 * rules.tick_rate);
	deadline_override = std::max(tick + 1, std::min(limit, deadline_ticks() + seconds * rules.tick_rate));
}

void Battle::begin(uint64_t seed) {
	rng.seed(seed);
	dt = 1.0f / (float)rules.tick_rate;
	units.clear();
	has_fixed_strikes = false;
	has_ally_healers = false;
	has_projectile_volleys = false;
	shots.clear();
	piercings.clear();
	ricochets.clear();
	chains.clear();
	arcs.clear();
	classic.clear();
	has_classic_slides = false;
	has_classic_knocks = false;
	// 前の戦闘で Lua が作った部品は捨てる（登録した部品は残す）。
	classic_book.parts.resize(classic_fixed_parts());
	classic_lua_parts.clear();
	classic_lua_graphs.clear();
	fields.clear();
	projectile_grid_tick = -1;
	pending_area_bursts = 0;
	pending_summons = 0;
	impacts.clear();
	launches.clear();
	beams.clear();
	scripted_casts.clear();
	defeated_skills_enabled = false;
	squads.clear();
	events.clear();
	tick = 0;
	deadline_override = -1;
	winner = -1;
	for (double &p : prof) {
		p = 0;
	}
}

int Battle::add_unit(Squad &sq, int type, Vec2 p, int summon_source, bool fixed) {
	const UnitType &t = types[type];
	has_fixed_strikes |= t.fixed_strike.duration > 0 && !t.ranged;
	has_ally_healers |= t.ally_heal_amount > 0 || classic_heals(t);
	has_projectile_volleys |= t.projectile_volley.count > 0;
	Unit u;
	u.id = (int)units.size();
	u.team = sq.team;
	u.type = type;
	u.field_occurrences = {};
	u.terminal_child_occurrences = {};
	u.chain_occurrences.clear();
	u.squad = sq.id;
	u.summon_source = summon_source;
	u.pos = fixed ? p : landing(p,t.fly ? 1 : t.mt);
	u.home = u.pos;
	u.hp = t.hp;
	u.max_hp = t.hp;
	u.radius = t.radius;
	u.fly = t.fly;
	u.fixed = fixed;
	u.mt = t.fly ? 1 : (layer(t.mt) != nullptr ? t.mt : 0);
	// 召喚時の初期状態で既存の部隊が使う乱数列を進めない。
	u.cooldown = summon_source < 0 && !fixed ? rng.range(0.0f, t.cooldown) : t.cooldown;
	// 補助の技は乱数を引いた後で最初の待ちだけ置き換える（他の兵の乱数の列を変えない）。
	if (t.ally_buff.enabled) u.cooldown = t.ally_buff.first_delay;
	// 新方式：行動のゲージの初め（§2）。召喚・建物は既存の乱数の列を進めない。旧方式は乱数を引かない。
	if (rules.vt.enabled && summon_source < 0 && !fixed) {
		u.vt_action_gauge = rng.range(rules.vt.action_reset_min, rules.vt.action_reset_max);
		u.vt_skill_gauge = rng.range(0.0f, rules.vt.action_border);
	}
	// 新方式：戦闘開始時（召喚も）の魔力は最大（§4）。乱数は引かない。
	if (rules.vt.enabled) u.vt_mp = std::max(0.0f, t.vt.mp);
	// 新方式：状態異常の値は満タンから（§5、段階④）。乱数は引かない。
	if (rules.vt.enabled) u.vt_status.fill(rules.vt.status_hp);
	u.facing = sq.facing;
	u.next_search = u.id % std::max(1, rules.retarget_interval_ticks);
	sq.members.push_back(u.id);
	units.push_back(u);
	return u.id;
}

// 個別の能力の加算を置き換える（レベルの成長など）。加算 0 なら兵種の値そのまま。
// 最大体力が増えたら増えた分だけ体力も足す。減るときは体力を最大値で頭打ちにする。
bool Battle::set_unit_growth(int id, float hp, float atk, float def, float speed) {
	if (id < 0 || id >= (int)units.size() || !std::isfinite(hp) || !std::isfinite(atk)
			|| !std::isfinite(def) || !std::isfinite(speed)) {
		return false;
	}
	Unit &u = units[id];
	const float max_hp = types[u.type].hp + hp;
	if (!(max_hp >= 1.0f)) {
		return false;
	}
	const float before = u.max_hp;
	u.add_hp = hp;
	u.add_atk = atk;
	u.add_def = def;
	u.add_speed = speed;
	u.max_hp = max_hp;
	if (u.alive && max_hp > before) {
		u.hp += max_hp - before;
	}
	u.hp = std::min(u.hp, u.max_hp);
	return true;
}

// 本人の番号と部隊を維持し、能力と攻撃だけを次の姿へ切り替える。
bool Battle::transform_unit(int id, int type) {
	if (winner != -1 || id < 0 || id >= (int)units.size() || type < 0 || type >= (int)types.size()) {
		return false;
	}
	Unit &u = units[id];
	if (!u.alive || u.fixed || u.summon_source >= 0 || u.type == type) {
		return false;
	}
	const UnitType &t = types[type];
	const int mt = t.fly ? 1 : (layer(t.mt) != nullptr ? t.mt : 0);
	if (mt != u.mt && (!in_map(u.pos) || !walkable(cidx(u.pos), mt))) {
		return false;
	}
	const float health_fraction = u.hp / u.max_hp;
	u.type = type;
	u.field_occurrences = {};
	u.terminal_child_occurrences = {};
	u.chain_occurrences.clear();
	u.mt = mt;
	u.fly = t.fly;
	u.radius = t.radius;
	u.max_hp = std::max(1.0f, t.hp + u.add_hp);
	u.hp = u.max_hp * health_fraction;
	u.cooldown = 0.0f;
	u.target = -1;
	u.next_search = tick;
	// 新方式：変身の直後もすぐ狙いを決め、技を使える（旧方式の cooldown 0・すぐ探すと同じ扱い）。
	if (rules.vt.enabled) {
		u.vt_action_gauge = rules.vt.action_border;
		u.vt_skill_gauge = rules.vt.action_border;
		u.vt_mp = std::min(u.vt_mp, std::max(0.0f, t.vt.mp));   // 魔力は今のまま、次の姿の最大で頭打ち
	}
	u.strike = {};
	u.volley = {};
	if (u.area_burst.start_tick >= 0) {
		u.area_burst = {};
		pending_area_bursts--;
	}
	if (u.summon_start >= 0) {
		u.summon_start = u.summon_due = u.summon_profile = -1;
		pending_summons--;
	}
	// 弾や設置技の計算は発射元の型を参照する。以前の攻撃へ新しい能力値を混ぜない。
	auto remove_source = [id](auto &attacks) {
		attacks.erase(std::remove_if(attacks.begin(), attacks.end(),
				[id](const auto &attack) { return attack.source == id; }), attacks.end());
	};
	remove_source(shots);
	remove_source(piercings);
	remove_source(beams);
	remove_source(ricochets);
	remove_source(chains);
	remove_source(fields);
	projectile_grid_tick = -1;
	Squad &squad = squads[u.squad];
	if (squad.leader == id) {
		squad.path.clear();
		squad.path_i = 0;
		squad.path_tick = -1000;
	}
	has_fixed_strikes |= t.fixed_strike.duration > 0 && !t.ranged;
	has_ally_healers |= t.ally_heal_amount > 0 || classic_heals(t);
	has_projectile_volleys |= t.projectile_volley.count > 0;
	return true;
}

// 戦闘開始後の部隊には、現在の地図で足場と効果を設定する。
int Battle::deploy_reserve(int team, int leader, Vec2 pos, Vec2 facing,
		const std::vector<int> &troops, int form, bool hold) {
	if (winner != -1 || team < 0 || team > 1 || leader < 0 || leader >= (int)types.size()
			|| !std::isfinite(pos.x) || !std::isfinite(pos.y) || !in_map(pos)
			|| !std::isfinite(facing.x) || !std::isfinite(facing.y)) return -1;
	for (int type : troops) {
		if (type < 0 || type >= (int)types.size()) return -1;
	}
	const UnitType &def = types[leader];
	if (!walkable(cidx(pos), def.fly ? 1 : def.mt)) return -1;
	const int first = (int)units.size();
	const int squad = add_squad(team, leader, pos, facing);
	squads[squad].form = form;
	squads[squad].hold = hold;
	add_troops(squad, troops);
	for (int i = first; i < (int)units.size(); ++i) {
		Unit &unit = units[i];
		unit.h = hts[cidx(unit.pos)];
		unit.effects = effects_at(unit.pos, unit.fly);
	}
	next.resize(units.size(), -1);
	return squad;
}

int Battle::add_squad(int team, int leader_type, Vec2 pos, Vec2 facing) {
	Squad sq;
	sq.id = (int)squads.size();
	sq.team = team;
	sq.facing = facing.normalized();
	squads.push_back(sq);
	Squad &s = squads.back();
	s.leader = add_unit(s, leader_type, pos);
	return s.id;
}

// 切替先の建物は地図の位置に固定する。兵用の乱数を消費しない。
int Battle::add_fixed_structure(int team, int type, Vec2 pos, bool auto_target) {
	if (W <= 0 || H <= 0 || team < 0 || team > 2 || type < 0 || type >= (int)types.size()
			|| !std::isfinite(pos.x) || !std::isfinite(pos.y)) return -1;
	pos.x = std::clamp(pos.x, 0.0f, (float)W - 0.001f);
	pos.y = std::clamp(pos.y, 0.0f, (float)H - 0.001f);
	Squad sq;
	sq.id = (int)squads.size();
	sq.team = team;
	sq.hold = true;
	squads.push_back(sq);
	Squad &structure = squads.back();
	structure.leader = add_unit(structure, type, pos, -1, true);
	Unit &unit = units[structure.leader];
	unit.auto_target = auto_target;
	unit.h = hts[cidx(pos)];
	unit.effects = effects_at(pos, unit.fly);
	next.resize(units.size(), -1);
	return structure.id;
}

// 旧地図の建物を通知なしで退役させる。兵・部隊の番号は詰め直さない。
bool Battle::retire_fixed_structures(const std::vector<int> &unit_ids) {
	for (int id : unit_ids) {
		if (id < 0 || id >= (int)units.size()) return false;
		const Unit &u = units[id];
		if (!u.fixed || u.squad < 0 || u.squad >= (int)squads.size()) return false;
		const Squad &q = squads[u.squad];
		if (q.leader != id || q.members.size() != 1) return false;
	}
	for (int id : unit_ids) {
		Unit &u = units[id];
		u.alive = false;
		u.auto_target = false;
		u.hp = 0.0f;
		u.target = -1;
		u.active.clear();
		u.effects = 0;
		squads[u.squad].alive = false;
		release_squad(u.squad);
	}
	for (Squad &q : squads) {
		if (q.order == ORDER_ATTACK && q.target_squad >= 0 && q.target_squad < (int)squads.size()) {
			const Squad &target = squads[q.target_squad];
			if (!target.alive && units[target.leader].fixed) release_squad(q.id);
		}
	}
	// 死亡した現地の建物とは区別し、過去の番号で復元されないようにする。
	for (int id : unit_ids) units[id].fixed = false;
	return true;
}

void Battle::add_troops(int squad, const std::vector<int> &troop_types) {
	Squad &sq = squads[squad];
	Vec2 lp = units[sq.leader].pos;
	std::vector<Vec2> slots = formation((int)troop_types.size(), sq.form);
	for (size_t i = 0; i < troop_types.size(); i++) {
		int id = add_unit(sq, troop_types[i], lp);
		Unit &u = units[id];
		u.slot = slots[i];
		Vec2 p = slot_world(sq, lp, u.slot);
		u.pos = landing(in_map(p) ? p : lp,u.mt);
	}
}

void Battle::finish_setup() {
	head.assign(W * H, -1);
	next.assign(units.size(), -1);
	for (Unit &u : units) {
		u.effects = effects_at(u.pos, u.fly);
	}
	build_edges(0);
	build_edges(1);
	build_regions();
	a_g.assign(W * H, 0);
	a_next.assign(W * H, -1);
	a_seen.assign(W * H, 0);
}

// 兵 n 人の隊列（隊長の後ろに、横 cols 人 × 何列か）
std::vector<Vec2> Battle::formation(int n, int kind) const {
	std::vector<Vec2> out;
	if (n <= 0) {
		return out;
	}
	if (kind == 1) {
		// 横一列：隊長の右・左・右…と交互に並ぶ
		for (int i = 0; i < n; i++) {
			int k = i / 2 + 1;
			out.emplace_back(0.0f, (i % 2 == 0 ? 1.0f : -1.0f) * k * 1.05f);
		}
		return out;
	}
	int cols = std::clamp((int)std::ceil(std::sqrt(n * 1.6)), 1, 6);
	const float sp = 1.05f;
	for (int i = 0; i < n; i++) {
		int row = i / cols;
		int col = i % cols;
		int in_row = std::min(cols, n - row * cols);
		out.emplace_back(-1.1f - row * sp, (col - (in_row - 1) * 0.5f) * sp);
	}
	return out;
}

Vec2 Battle::slot_world(const Squad &sq, Vec2 leader_pos, Vec2 slot) const {
	Vec2 f = sq.facing;
	Vec2 side(-f.y, f.x);
	return leader_pos + f * slot.x + side * slot.y;
}

// ---- 命令 ----
void Battle::order_move(int squad, Vec2 p) {
	if (squad < 0 || squad >= (int)squads.size() || squads[squad].leader < 0) return;   // 範囲外の番号は無視する
	Squad &sq = squads[squad];
	sq.follow_person = sq.follow_target = -1;
	sq.manual = true;
	sq.order = ORDER_MOVE;
	sq.goal = landing(p,units[sq.leader].mt);
	sq.target_squad = -1;
	sq.path_tick = -1000;
	sq.has_arrive_facing = false;
}

void Battle::order_move_facing(int squad, Vec2 p, Vec2 facing) {
	order_move(squad, p);
	if (squad < 0 || squad >= (int)squads.size() || squads[squad].leader < 0) return;
	if (!std::isfinite(facing.x) || !std::isfinite(facing.y) || facing.length_sq() <= 0.0f) return;
	squads[squad].has_arrive_facing = true;
	squads[squad].arrive_facing = facing.normalized();
}

void Battle::order_attack(int squad, int target) {
	if (squad < 0 || squad >= (int)squads.size() || target < 0 || target >= (int)squads.size()) return;   // 範囲外の番号は無視する
	Squad &sq = squads[squad];
	sq.follow_person = sq.follow_target = -1;
	sq.manual = true;
	sq.order = ORDER_ATTACK;
	sq.has_arrive_facing = false;
	sq.target_squad = target;
	sq.path_tick = -1000;
}

// 指名した本人同士をつなぐ。後任部隊長への対象変更は行わない。
void Battle::order_follow(int person, int target) {
	if (winner != -1 || person < 0 || target < 0 || person >= (int)units.size() || target >= (int)units.size()) return;
	const Unit &actor = units[person];
	const Unit &guide = units[target];
	if (!actor.alive || !guide.alive || actor.fixed || guide.fixed || actor.squad == guide.squad) return;
	Squad &sq = squads[actor.squad];
	release_squad(sq.id);
	sq.manual = true;
	sq.follow_person = person;
	sq.follow_target = target;
}

void Battle::stop_follow(int person) {
	if (person < 0 || person >= (int)units.size()) return;
	const int squad = units[person].squad;
	if (squads[squad].follow_person == person) release_squad(squad);
}

void Battle::release_squad(int squad) {
	if (squad < 0 || squad >= (int)squads.size()) return;
	Squad &sq = squads[squad];
	sq.manual = false;
	sq.order = ORDER_NONE;
	sq.has_arrive_facing = false;
	sq.target_squad = -1;
	sq.follow_person = sq.follow_target = -1;
	sq.path.clear();
	sq.path_i = 0;
}

// ---- 地図の下調べ ----
int Battle::cidx(Vec2 p) const {
	int x = std::clamp((int)p.x, 0, W - 1);
	int y = std::clamp((int)p.y, 0, H - 1);
	return y * W + x;
}

void Battle::set_traversal(const std::vector<uint8_t> &flags, const std::vector<int> &up, const std::vector<int> &down) {
	borders = flags.size() == size_t(W * H) ? flags : std::vector<uint8_t>{};
	step_limit = up;
	drop_limit = down;
	if (!in_nb[0].empty()) {
		build_edges(0);
		build_edges(1);
		build_regions_mt(0);
	}
}

bool Battle::ok(int a, int b, int mt) const {
	const MoveLayer *L = layer(mt);
	int up = mt == 1 ? -1 : (L ? L->max_step : rules.max_step);
	if (mt >= 0 && mt < int(step_limit.size())) up = step_limit[mt];
	int down = mt >= 0 && mt < int(drop_limit.size()) ? drop_limit[mt] : up;
	if (mt != 1) {
		if (walk[a] == 2 || walk[b] == 2 || !walkable(b, mt)) return false;
		if (!borders.empty() && a != b) {
			const int dx = b % W - a % W, dy = b / W - a / W;
			if (dx && dy) {
				const int c = a + dx, d = a + dy * W;
				return ok(a,c,mt) && ok(c,b,mt) && ok(a,d,mt) && ok(d,b,mt);
			}
			const int value = (borders[std::min(a,b)] >> (dy ? 2 : 0)) & 3;
			if (value) return value == 1;
		}
	}
	const int diff = hts[b] - hts[a];
	return (up < 0 || diff <= up) && (down < 0 || -diff <= down);
}

// マス c にその動き方で入れるか
bool Battle::walkable(int c, int mt) const {
	if (mt == 1) {
		return true;
	}
	if (const MoveLayer *L = layer(mt)) {
		return L->walk[c] == 1;
	}
	return walk[c] == 1;
}

bool Battle::can_step(int ax, int ay, int bx, int by, int mt) const {
	if (bx < 0 || by < 0 || bx >= W || by >= H) {
		return false;
	}
	return ok(ay * W + ax, by * W + bx, mt);
}

static const int DIRS[8][2] = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } };

void Battle::build_edges(int mt) {
	MoveLayer *L = mt >= 2 && mt - 2 < (int)extra.size() ? &extra[mt - 2] : nullptr;
	std::vector<int> &nb = L ? L->in_nb : in_nb[mt];
	std::vector<int> &cost = L ? L->in_cost : in_cost[mt];
	bool fly = mt == 1;
	nb.assign(W * H * 8, -1);
	cost.assign(W * H * 8, 0);
	for (int i = 0; i < W * H; i++) {
		int cx = i % W, cy = i / W;
		for (int k = 0; k < 8; k++) {
			int dx = DIRS[k][0], dy = DIRS[k][1];
			int fx = cx - dx, fy = cy - dy;   // from から c へ進む
			if (fx < 0 || fy < 0 || fx >= W || fy >= H || !can_step(fx, fy, cx, cy, mt)) {
				continue;
			}
			bool diag = dx != 0 && dy != 0;
			if (diag && (!can_step(fx, fy, fx + dx, fy, mt) || !can_step(fx, fy, fx, fy + dy, mt))) {
				continue;
			}
			int base = fly ? 10 : (L ? L->cost[i] : move_cost[i]);
			int c = base * (diag ? 14 : 10) / 10;
			if (!fly) {
				int up = hts[i] - hts[fy * W + fx];
				if (up > 0) {
					c += rules.uphill_cost * up;
				}
			}
			nb[i * 8 + k] = fy * W + fx;
			cost[i * 8 + k] = c;
		}
	}
}

uint32_t Battle::effects_at(Vec2 p, bool fly) const {
	uint32_t out = 0;
	if (!fly && in_map(p)) {
		out |= terrain_fx[cidx(p)];
	}
	for (const Zone &z : zones) {
		bool in = false;
		if (z.shape == 0) {
			in = p.distance_to(Vec2(z.cx, z.cy)) <= z.r;
		} else {
			in = p.x >= z.x0 && p.y >= z.y0 && p.x < z.x1 + 1 && p.y < z.y1 + 1;
		}
		if (in) {
			out |= z.effect_bit;
		}
	}
	return out;
}

// ---- 1刻み ----
void Battle::step(const uint8_t *scripted_effects, size_t scripted_count, const EffectPulseHandler &evaluate,
		const SkillCastGate &casts, const TargetPickHandler &picks) {
	events.clear();
	impacts.clear();
	launches.clear();
	beams.clear();
	if (winner != -1) {
		return;
	}
	tick++;
	double t0 = now_us();
	build_grid();
	double t1 = now_us();
	for (Squad &sq : squads) {
		if (sq.alive) {
			update_squad(sq);
		}
	}
	double t2 = now_us();
	for (Unit &u : units) {
		if (u.alive) {
			const Vec2 before=u.pos;
			update_unit(u, casts);
			if (types[u.type].classic_charge >= 0) classic_charge_walked(u, before);
			if (u.fly && in_map(u.pos) && walk[cidx(u.pos)]==2 && (u.pos-before).length_sq()<1e-12f) u.pos=landing(u.pos,u.mt);
		} else if (u.defeat_anchor && (u.volley.active() || !scripted_casts.empty())) {
			update_defeated_skill(u, casts);
		}
	}
	double t3 = now_us();
	separate();
	apply_hazards();
	if (rules.vt.enabled) vt_update_status();   // 状態異常の値を戻し、掛かっている間の効果を保つ（§5、段階④）
	update_effects(scripted_effects, scripted_count, evaluate);
	if (has_fixed_strikes) {
		for (Unit &u : units) {
			if (u.alive && u.strike.start_tick >= 0) {
				resolve_fixed_strike(u);
			}
		}
	}
	if (!shots.empty()) {
		advance_homing_shots();
	}
	if (!piercings.empty()) {
		advance_piercing_shots();
	}
	if (!beams.empty()) {
		resolve_instant_beams();
	}
	if (!ricochets.empty()) {
		advance_ricochet_shots();
	}
	if (!chains.empty()) {
		advance_chain_shots();
	}
	if (!classic.shots.empty()) {
		advance_classic_shots();
	}
	if (has_classic_slides) {
		advance_classic_slides();
	}
	if (has_classic_knocks) {
		advance_classic_knocks();
	}
	if (pending_area_bursts > 0) {
		advance_area_bursts();
	}
	if (!arcs.empty()) {
		advance_arc_shots();
	}
	if (!fields.empty()) {
		advance_ground_fields();
	}
	if (has_ally_healers || !scripted_casts.empty()) {
		resolve_ally_heals(casts);
	}
	if (has_ally_buffers || !scripted_casts.empty()) {
		resolve_ally_buffs(casts, picks ? &picks : nullptr);
	}
	scripted_casts.clear();
	double t4 = now_us();
	prof[0] += t1 - t0;
	prof[1] += t2 - t1;
	prof[2] += t3 - t2;
	prof[3] += t4 - t3;
	if (tick % 10 == 0) {
		for (Unit &u : units) {
			if (u.alive) {
				u.effects = effects_at(u.pos, u.fly);
			}
		}
	}
	check_end();
	if (winner != -1) {
		clear_pending_actions();
	} else {
		if (pending_summons > 0) resolve_summon_waves();
		if (!classic_summon_orders.empty()) resolve_classic_summons();
	}
	classic_summon_orders.clear();
}

// 台本の結果も、全滅・時間切れと同じように未完了の攻撃を取り消す。
void Battle::resolve_battle(int team) {
	if (winner == -1 && (team == 0 || team == 1)) {
		winner = team;
		clear_pending_actions();
	}
}

void Battle::clear_pending_actions() {
	shots.clear();
	piercings.clear();
	ricochets.clear();
	chains.clear();
	arcs.clear();
	fields.clear();
	// 原作式の技の弾も、ほかの弾と同じく決着で消す（#1800。決着の後は進めないので、残すと画面に止まったまま残る）。
	classic.shots.clear();
	classic.pending.clear();
	if (has_projectile_volleys) {
		for (Unit &u : units) {
			u.volley = {};
		}
	}
	if (pending_area_bursts > 0) {
		for (Unit &u : units) {
			u.area_burst = {};
		}
		pending_area_bursts = 0;
	}
	if (pending_summons > 0) {
		for (Unit &u : units) {
			u.summon_start = u.summon_due = u.summon_profile = -1;
		}
		pending_summons = 0;
	}
}

// 歩行用の隣接表をたどり、つながったマスに走査順で同じ番号を付ける。
void Battle::build_regions() {
	build_regions_mt(0);
	for (int k = 0; k < (int)extra.size(); k++) {
		build_regions_mt(k + 2);
	}
}

// 動き方 mt の区域番号を作る（0 = 歩き、2 以降 = 追加した動き方。番号の付け方は歩きと同じ）
void Battle::build_regions_mt(int mt) {
	MoveLayer *L = mt >= 2 && mt - 2 < (int)extra.size() ? &extra[mt - 2] : nullptr;
	if (mt == 1 || (mt >= 2 && !L)) {
		return;
	}
	std::vector<int> &region = L ? L->region : this->region;
	const std::vector<uint8_t> &walk = L ? L->walk : this->walk;
	const std::vector<int> &in_nb0 = L ? L->in_nb : in_nb[0];
	region.assign(W * H, -1);
	std::vector<int> q;
	int next_id = 0;
	for (int i = 0; i < W * H; i++) {
		if (walk[i] != 1 || region[i] >= 0 || is_gate(i)) continue;
		region[i] = next_id;
		q.clear();
		q.push_back(i);
		for (size_t qi = 0; qi < q.size(); qi++) {
			int c = q[qi];
			for (int k = 0; k < 8; k++) {
				int f = in_nb0[c * 8 + k];
				// 下りだけ可能な道も区域には含める。実際の進行方向は経路表で判定する。
				if (f < 0 && mt < int(step_limit.size()) && step_limit[mt] != drop_limit[mt]) {
					int x = c%W + DIRS[k][0], y = c/W + DIRS[k][1];
					if (x >= 0 && x < W && y >= 0 && y < H && in_nb0[(y*W+x)*8+k] == c) f = y*W+x;
				}
				if (f >= 0 && walk[f] == 1 && region[f] < 0 && !is_gate(f)) { region[f] = next_id; q.push_back(f); }
			}
		}
		next_id++;
	}
}

// 区域を比較する。歩けないマスにいる場合は従来の狙い方を使う。
// 動き方 mt でのマス c の区域番号（飛行・分からないときは -1）
int Battle::region_in(int mt, int c) const {
	if (mt == 0) {
		return c < (int)region.size() ? region[c] : -1;
	}
	if (const MoveLayer *L = layer(mt)) {
		return c < (int)L->region.size() ? L->region[c] : -1;
	}
	return -1;
}

// a が自分の動き方で b のいるマスまで歩いて行けるか（分からないときは真）
bool Battle::same_region(const Unit &a, const Unit &b) const {
	int ra = region_in(a.mt, cidx(a.pos)), rb = region_in(a.mt, cidx(b.pos));
	return ra < 0 || rb < 0 || ra == rb;
}

// 徒歩で間合いまで近づく必要がある兵だけを区域判定の対象にする。
bool Battle::melee_walker(const Unit &u) const {
	return !u.fly && !types[u.type].ranged;
}

void Battle::build_grid() {
	std::fill(head.begin(), head.end(), -1);
	for (int i = (int)units.size() - 1; i >= 0; i--) {   // 逆順に入れると、区画の中は id の小さい順に並ぶ
		Unit &u = units[i];
		if (!u.alive) {
			continue;
		}
		int g = cidx(u.pos);
		next[i] = head[g];
		head[g] = i;
		u.h = hts[g];
	}
}

bool Battle::needs_live_target(const Unit &u) const {
	const UnitType &type = types[u.type];
	return type.homing.speed > 0 || type.piercing.speed > 0 || type.ricochet.speed > 0 ||
			type.chain.speed > 0 || type.instant_beam.width > 0 || type.area_burst.windup > 0 || type.ground_field.duration > 0 ||
			(type.summon_wave.unit_type >= 0 && u.summon_source < 0);
}

// 狙ってよい敵か（nearest_enemy と、動き方 classic の戦場全体の探し方 nearest_enemy_field で同じ決まりを使う）。
bool Battle::enemy_candidate(const Unit &u, const Unit &o, bool needs_live) const {
	return o.team != u.team && (!needs_live || o.alive) && (!o.fixed || o.auto_target || ordered_target(u, o))
			&& (o.fixed || o.fly || !melee_walker(u) || same_region(u, o))
			&& !untargetable(o) && leash_allows(u, o);
}

int Battle::nearest_enemy(const Unit &u, float r) const {
	const bool needs_live = needs_live_target(u);
	int best = -1;
	float best_d = r;
	int g0x = std::clamp((int)(u.pos.x - r), 0, W - 1);
	int g1x = std::clamp((int)(u.pos.x + r), 0, W - 1);
	int g0y = std::clamp((int)(u.pos.y - r), 0, H - 1);
	int g1y = std::clamp((int)(u.pos.y + r), 0, H - 1);
	for (int gy = g0y; gy <= g1y; gy++) {
		for (int gx = g0x; gx <= g1x; gx++) {
			int i = head[gy * W + gx];
			while (i >= 0) {
				const Unit &o = units[i];
				if (enemy_candidate(u, o, needs_live)) {
					float d = u.pos.distance_to(o.pos) - o.radius - u.radius;
					if (d < best_d || (d == best_d && best >= 0 && o.id < best)) {
						best_d = d;
						best = o.id;
					}
				}
				i = next[i];
			}
		}
	}
	return best;
}

// 部隊が命令で狙っている建物（城壁など、ふだんは狙わない物も、命令されたら叩く）
bool Battle::ordered_target(const Unit &u, const Unit &o) const {
	if (!o.fixed || u.squad < 0 || o.squad < 0) {
		return false;
	}
	const Squad &sq = squads[u.squad];
	return sq.order == ORDER_ATTACK && sq.target_squad == o.squad;
}

// ---- 部隊 ----
void Battle::update_squad(Squad &sq) {
	if (!units[sq.leader].alive) {
		promote(sq);
		if (!sq.alive) {
			if (sq.follow_target >= 0) release_squad(sq.id);
			return;
		}
	}
	const Unit &leader = units[sq.leader];
	if (leader.fixed) {
		return;   // 建物の部隊は何もしない
	}
	sq.leash_returning = false;
	if (sq.leash_unit >= 0 && update_leash(sq, leader)) return;
	if (sq.follow_target >= 0 && update_follow(sq, leader)) return;
	// 動き方の型（#1813）で、CPU の部隊の命令の出し方を分ける。classic が命令を出したら、ここで終わる。
	switch (sq.mv.style) {
	case MOVE_STYLE_CLASSIC:
		if (update_squad_classic(sq, leader)) return;
		break;
	default:
		break;
	}
	// CPU の部隊は、ときどき一番近い敵の部隊を選び直す
	if (sq.mv.style == MOVE_STYLE_EX && cpu_drives(sq) && !sq.manual && !sq.hold && (tick + sq.id * 7) % 60 == 1) {
		int best = -1;
		float best_d = 1e30f;
		for (const Squad &o : squads) {
			if (!o.alive || o.team == sq.team) {
				continue;
			}
			const Unit &ol = units[o.leader];
			if (ol.fixed && !ol.auto_target) {
				continue;   // 狙わない建物
			}
			if (untargetable(ol) || (sq.leash_unit >= 0 && !leash_allows(leader, ol))) {
				continue;   // 狙われない隊長・つないだ範囲の外（召喚 SA）
			}
			if (melee_walker(leader) && !ol.fixed && !ol.fly && !same_region(leader, ol)) {
				continue;   // 歩いて行けない所にいる部隊は選ばない
			}
			float d = (leader.pos - units[o.leader].pos).length_sq();
			if (d < best_d) {
				best_d = d;
				best = o.id;
			}
		}
		if (best >= 0 && (sq.order != ORDER_ATTACK || sq.target_squad != best)) {
			sq.order = ORDER_ATTACK;
			sq.has_arrive_facing = false;
			sq.target_squad = best;
			sq.path_tick = -1000;
		}
	}
	if (sq.order == ORDER_ATTACK) {
		if (sq.target_squad < 0 || !squads[sq.target_squad].alive) {
			sq.order = ORDER_NONE;
			sq.has_arrive_facing = false;
			if (cpu_drives(sq)) {
				sq.manual = false;
			}
			sq.path.clear();
			sq.path_i = 0;
			return;
		}
		Vec2 tgt = units[squads[sq.target_squad].leader].pos;
		if (tick - sq.path_tick > 45 + (sq.id % 15) || sq.goal.distance_to(tgt) > 4.0f) {
			sq.goal = tgt;
			make_path(sq, leader);
		}
	} else if (sq.order == ORDER_MOVE) {
		if (sq.path_tick < 0) {
			make_path(sq, leader);
		}
	}
}

// 相手の近くでは待ち、十分に進んだときだけ既存の経路探索をやり直す。
bool Battle::update_follow(Squad &sq, const Unit &leader) {
	const Unit &guide = units[sq.follow_target];
	if (!units[sq.follow_person].alive || !guide.alive) {
		release_squad(sq.id);
		return false;
	}
	const Vec2 offset = guide.pos - leader.pos;
	const float distance = offset.length();
	if (distance <= 1.8f) {
		sq.order = ORDER_NONE;
		sq.has_arrive_facing = false;
		sq.path.clear();
		sq.path_i = 0;
		return true;
	}
	if (sq.order == ORDER_MOVE && sq.path_tick >= 0 && tick - sq.path_tick < 8) return true;
	const Vec2 goal = landing(guide.pos - offset * (1.4f / distance), leader.mt);
	if (sq.order != ORDER_MOVE || sq.path_tick < 0 || sq.goal.distance_to(goal) >= 0.8f) {
		sq.order = ORDER_MOVE;
		sq.has_arrive_facing = false;
		sq.goal = goal;
		make_path(sq, leader);
	}
	return true;
}

void Battle::promote(Squad &sq) {
	for (int id : sq.members) {
		if (!units[id].alive) {
			continue;
		}
		sq.leader = id;
		std::vector<int> rest;
		for (int j : sq.members) {
			if (j != id && units[j].alive) {
				rest.push_back(j);
			}
		}
		std::vector<Vec2> slots = formation((int)rest.size());
		for (size_t k = 0; k < rest.size(); k++) {
			units[rest[k]].slot = slots[k];
		}
		units[id].slot = Vec2(0, 0);
		Event e;
		e.type = EV_PROMOTE;
		e.a = sq.id;
		e.b = id;
		events.push_back(e);
		return;
	}
	sq.alive = false;
}

void Battle::make_path(Squad &sq, const Unit &leader) {
	sq.path_tick = tick;
	int s = cidx(leader.pos);
	int g = cidx(sq.goal);
	// 建物を狙うときは、建物のマス（入れない）ではなく、自分の行ける所で建物にいちばん近いマスへ向かう
	if (sq.order == ORDER_ATTACK && sq.target_squad >= 0 && units[squads[sq.target_squad].leader].fixed && !leader.fly) {
		int own = region_in(leader.mt, s);
		if (own >= 0) {
			int best = -1, best_d = 1 << 30;
			int gx = g % W, gy = g / W;
			for (int r = 1; r <= 4 && best < 0; r++) {
				for (int y = std::max(0, gy - r); y <= std::min(H - 1, gy + r); y++) {
					for (int x = std::max(0, gx - r); x <= std::min(W - 1, gx + r); x++) {
						int c = y * W + x;
						if (region_in(leader.mt, c) != own) continue;
						int d = (x - gx) * (x - gx) + (y - gy) * (y - gy);
						if (d < best_d) { best_d = d; best = c; }
					}
				}
			}
			if (best >= 0) g = best;
		}
	}
	sq.path = find_path_mt(s % W, s / W, g % W, g / W, leader.mt, leader.team);
	sq.path_i = 0;
}

Vec2 Battle::leader_goal(Squad &sq, const Unit &leader) {
	while (sq.path_i < (int)sq.path.size() && leader.pos.distance_to(sq.path[sq.path_i]) < 0.6f) {
		sq.path_i++;
	}
	if (sq.path_i < (int)sq.path.size()) {
		return sq.path[sq.path_i];
	}
	return sq.goal;
}

// 制作画面の秒数を、始まりから数えた刻みに切り上げる。
static int ground_field_ticks(double seconds, int rate) {
	return std::max(1, (int)std::ceil(seconds * rate - 1e-7));
}

// 弾種を選んだあと、単発も連射中の一発も同じ飛び道具を作る。
void Battle::launch_projectile(const Unit &source, int target, const UnitType &type, int profile, double angle) {
	Vec2 launch_facing = source.facing;
	ProjectileLaunchKind kind;
	if (type.homing.speed > 0) {
		shots.push_back({source.id, target, tick, source.pos, type.homing.distance, -1, -1, -1, 1, profile});
		kind = ProjectileLaunchKind::homing;
	} else if (type.piercing.speed > 0 || type.ricochet.speed > 0) {
		Vec2 direction = source.facing.normalized();
		if (direction.length_sq() == 0.0f) {
			direction = {1, 0};
		}
		if (angle != 0) {
			const double c = std::cos(angle), s = std::sin(angle);
			direction = {float(direction.x * c - direction.y * s), float(direction.x * s + direction.y * c)};
			launch_facing = direction;
		}
		if (type.piercing.speed > 0) {
			PiercingShot shot{source.id, tick, source.pos, direction, 0, 0, {}, profile, nullptr};
			if (type.piercing.rehit_distance > 0) {
				shot.cast_profile = profile < 0 ? source.type : profile;
				shot.hit_distances = std::make_unique<std::array<double, PIERCING_SHOT_MAX_HITS>>();
			}
			piercings.push_back(std::move(shot));
			kind = ProjectileLaunchKind::piercing;
		} else {
			ricochets.push_back({source.id, tick, type.ricochet.max_bounces, source.pos.x, source.pos.y,
					type.ricochet.distance, direction, profile});
			kind = ProjectileLaunchKind::ricochet;
		}
	} else {
		chains.push_back({source.id, target, tick, 0, source.pos, type.chain.distance, {}, profile});
		kind = ProjectileLaunchKind::chain;
	}
	if (type.projectile_muzzle || type.record_projectile_launch) {
		launches.push_back({source.id, kind, source.pos, launch_facing, profile});
	}
}

static int projectile_volley_ticks(double seconds, int rate) {
	return std::max(0, (int)std::ceil(seconds * rate - 1e-7));
}

// 最後の一発または中断の刻みから、硬直と元の攻撃間隔をそれぞれ数える。
void Battle::finish_projectile_volley(Unit &source, const UnitType &type) {
	spend_skill(source, type.cooldown * source.m_cooldown);
	const int recovery = projectile_volley_ticks(type.projectile_volley.recovery, rules.tick_rate);
	if (recovery > 0) {
		source.volley.next_shot = -1;
		source.volley.remaining = 0;
		source.volley.recovery_end = tick + recovery;
	} else {
		source.volley = {};
	}
}

void Battle::advance_projectile_volley(Unit &source, const UnitType &type) {
	ProjectileVolley &volley = source.volley;
	const ProjectileVolleyDef &def = type.projectile_volley;
	while (volley.remaining > 0 && tick >= volley.next_shot) {
		const Unit *target = volley.point_aim ? nullptr : &units[volley.target];
		const bool in_reach = target ? target->alive && target->team != source.team && can_attack(source, *target, 0, false, volley.cast_profile)
				: can_aim_at(source, volley.point, volley.cast_profile);
		if (source.fixed || !in_reach) {
			finish_projectile_volley(source, type);
			return;
		}
		const Vec2 direction = (target ? target->pos : volley.point) - source.pos;
		if (direction.length_sq() > 0.0f) {
			source.facing = direction.normalized();
		}
		// 弾の向きだけを照準の両側へ振る。使用者の向きと射程判定は照準を使う。
		const int shot = def.count - volley.remaining;
		double arc = 0;
		if (def.fan_random) {
			arc = double(rng.randf()) - 0.5;
		} else if (def.count > 1) {
			arc = double(shot) / (def.count - 1) - 0.5;
		}
		const double angle = arc * def.fan_degrees * (3.14159265358979323846 / 180.0);
		launch_projectile(source, volley.target, type, volley.cast_profile, angle);
		// 時間差では初弾の後、一斉射では全弾が同じ発射点から出た後に動かす。
		const bool step_after_shot = def.interval == 0 ? volley.remaining == 1 : shot == 0;
		if (step_after_shot && def.launch_step != 0 && source.alive && direction.length_sq() > 0) {
			const float clearance = target ? source.radius + target->radius : 0;
			const float travel = std::min(def.launch_step, std::max(0.0f, direction.length() - clearance));
			const Vec2 goal = source.pos + source.facing * travel;
			if (lunge_path_open(source, goal) && walk[cidx(goal)] != 2) {
				source.pos = goal;
			}
		}
		if (--volley.remaining == 0) {
			finish_projectile_volley(source, type);
			return;
		}
		// 総経過時間を毎回丸め、連射間隔の丸め誤差を持ち越さない。
		const int index = def.count - volley.remaining;
		volley.next_shot = volley.start_tick + projectile_volley_ticks(def.windup + index * def.interval, rules.tick_rate);
	}
}

// 予約は次の刻みだけに効く。同じ本人へ複数来たときは台本の先頭を使う。
void Battle::queue_person_skill(int caster, int target, int profile) {
	if (winner != -1 || caster < 0 || target < 0 ||
			caster >= (int)units.size() || target >= (int)units.size() || profile < -1 || profile >= (int)types.size() ||
			!units[caster].alive || units[caster].fixed || !units[target].alive) return;
	if (!scripted_cast(caster)) scripted_casts.push_back({caster, target, {}, profile});
}

void Battle::queue_person_skill_at(int caster, Vec2 point, int profile) {
	if (winner != -1 || caster < 0 || caster >= (int)units.size() || !in_map(point) || profile < -1 || profile >= (int)types.size() ||
			!units[caster].alive || units[caster].fixed || scripted_cast(caster)) return;
	scripted_casts.push_back({caster, -1, point, profile});
}

// その戦場で倒れた本人だけ。戦場切替で以前の地点を失効させる。
void Battle::queue_defeated_skill(int caster, int target, Vec2 point, int profile) {
	if (!defeated_skills_enabled || winner != -1 || caster < 0 || caster >= (int)units.size() ||
			target < -1 || target >= (int)units.size() || profile < -1 || profile >= (int)types.size() ||
			!units[caster].defeat_anchor || units[caster].alive || !in_map(units[caster].pos) ||
			(target < 0 && !in_map(point)) || scripted_cast(caster)) return;
	scripted_casts.push_back({caster, target, point, profile});
}

const Battle::ScriptedCast *Battle::scripted_cast(int caster) const {
	for (const ScriptedCast &order : scripted_casts) {
		if (order.caster == caster) return &order;
	}
	return nullptr;
}

// 通常の照準と台本の照準で、溜めから命中へ進む処理を共有する。
// 各弾や溜めに今回使う技を残す。術者の兵種は変更しない。
void Battle::start_attack(Unit &u, Unit *target, Vec2 point, float lunge, int profile) {
	const int cast_type = profile < 0 ? u.type : profile;
	const UnitType &t = types[cast_type];
	const int cast_target = target ? target->id : -1;
	if (t.classic_skill >= 0) {
		// 原作式の技（#1493）：距離が range_min より近ければ使わない（待ちも魔力も減らさない）。
		if (!cast_classic(u, target, point, t)) return;
		note_cast(u, cast_target, cast_type);
		spend_skill(u, t.cooldown * u.m_cooldown);
		vt_spend_mp(u, t);
		classic_gun_start(u, t);
		return;
	}
	// 技を使った（EV_CAST、合図 HA）は技を始める前に出す。召喚の数の上限で止まるときは出さない。
	const bool summon_only = !(t.fixed_strike.duration > 0 && !t.ranged) &&
			!(t.homing.speed > 0 || t.piercing.speed > 0 || t.ricochet.speed > 0 || t.chain.speed > 0) &&
			!(t.instant_beam.width > 0) && !(t.area_burst.windup > 0) && !(t.ground_field.duration > 0) &&
			t.summon_wave.unit_type >= 0 && u.summon_source < 0;
	if (!(summon_only && u.summon_alive >= t.summon_wave.alive_cap)) note_cast(u, cast_target, cast_type);
	if (t.fixed_strike.duration > 0 && !t.ranged) {
		u.strike = {};
		u.strike.start_tick = tick;
		u.strike.target = target->id;
		u.strike.point = point;
		u.strike.cast_profile = profile;
		has_fixed_strikes = true;
		if (lunge > 0) {
			u.strike.lunge = true;
			u.strike.lunge_origin = u.pos;
			const float gap = std::max(0.0f, (point - u.pos).length() - u.radius - target->radius);
			u.strike.lunge_offset = u.facing * std::min(lunge, gap);
		}
	} else if (t.homing.speed > 0 || t.piercing.speed > 0 || t.ricochet.speed > 0 || t.chain.speed > 0) {
		const ProjectileVolleyDef &volley = t.projectile_volley;
		if (volley.count > 0) {
			const int first = tick + projectile_volley_ticks(volley.windup, rules.tick_rate);
			has_projectile_volleys = true;
			u.volley = {target ? target->id : -1, tick, first, volley.count, -1, target ? Vec2{} : point, !target, profile};
			if (rules.vt.enabled) u.vt_skill_gauge = 0.0f;   // 新方式：使い始めでゲージ2を0へ（撃ち終わりでも0へ）
			vt_spend_mp(u, t);   // 新方式：連射の魔力は撃ち始めの1回だけ減らす
			advance_projectile_volley(u, t);
			return;
		}
		launch_projectile(u, target ? target->id : -1, t, profile);
	} else if (t.instant_beam.width > 0) {
		launch_instant_beam(u, t, profile);
	} else if (t.area_burst.windup > 0) {
		// 小数の丸めで、刻みちょうどの設定が次の刻みにずれないようにする。
		const int delay = std::max(1, (int)std::ceil(t.area_burst.windup * rules.tick_rate - 1e-7));
		if (t.area_burst.arc_height > 0) {
			// 垂直落下は発動時に確定した着弾点の真上に現れる。
			const Vec2 origin = t.area_burst.arc_drop ? point : u.pos;
			arcs.push_back({u.id, profile < 0 ? u.type : profile, tick, tick + delay, origin, point,
				hts[cidx(origin)], hts[cidx(point)]});
		} else {
			u.area_burst = {tick, tick + delay, point, t.area_burst.radius, 0, profile};
			pending_area_bursts++;
		}
	} else if (t.ground_field.duration > 0) {
		const int expiry = tick + ground_field_ticks(t.ground_field.duration, rules.tick_rate);
		const int cast_type = t.ground_field.is_orbiting() && profile < 0 ? u.type : profile;
		fields.push_back({u.id, tick, expiry, tick, 0, point, t.ground_field,
				GROUND_FIELD_SOURCE_EFFECT, false, false, -1, -1, 1, cast_type});
	} else if (t.summon_wave.unit_type >= 0 && u.summon_source < 0) {
		if (u.summon_alive >= t.summon_wave.alive_cap) {
			return;
		}
		const int delay = std::max(1, (int)std::ceil(t.summon_wave.windup * rules.tick_rate - 1e-7));
		u.summon_start = tick;
		u.summon_profile = profile;
		u.summon_due = tick + delay;
		pending_summons++;
	} else {
		attack(u, *target, false, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
	}
	spend_skill(u, t.cooldown * u.m_cooldown);
	vt_spend_mp(u, t);
}

// 戦闘不能の本人には、命令で新しく始めた技だけを進める。
void Battle::update_defeated_skill(Unit &source, const SkillCastGate &casts) {
	if (source.volley.active()) {
		if (source.volley.recovery_end < 0) {
			const int profile = source.volley.cast_profile;
			advance_projectile_volley(source, types[profile < 0 ? source.type : profile]);
			return;
		}
		if (tick < source.volley.recovery_end) return;
		source.volley = {};
	}
	const ScriptedCast *order = scripted_cast(source.id);
	if (!order || source.area_burst.start_tick >= 0 || source.summon_start >= 0) return;
	const UnitType &type = types[order->profile < 0 ? source.type : order->profile];
	const bool projectile = type.homing.speed > 0 || type.piercing.speed > 0 ||
			type.ricochet.speed > 0 || type.chain.speed > 0;
	const bool summon = type.summon_wave.unit_type >= 0;
	if (type.ally_heal_amount > 0 || type.ally_buff.enabled || type.ground_field.is_orbiting() || (!type.ranged && type.fixed_strike.duration > 0) ||
			(!projectile && !summon && type.instant_beam.width <= 0 &&
			 type.area_burst.windup <= 0 && type.ground_field.duration <= 0)) return;
	Unit *target = order->target < 0 ? nullptr : &units[order->target];
	const Vec2 point = target ? target->pos : order->point;
	const bool in_reach = target ? target->alive && target->team != source.team &&
			can_attack(source, *target, 0, false, order->profile)
			: can_aim_at(source, point, order->profile) || (summon && (point - source.pos).length_sq() == 0);
	if (!in_reach || !casts.permits(source, target, tick, order->profile)) return;
	const Vec2 delta = point - source.pos;
	if (delta.length_sq() > 0) source.facing = delta.normalized();
	start_attack(source, target, point, 0, order->profile);
}

// ---- 1体ぶんの行動 ----
void Battle::update_unit(Unit &u, const SkillCastGate &casts) {
	const UnitType &t = types[u.type];
	u.cooldown = std::max(0.0f, u.cooldown - dt);
	// 新方式：麻痺・石化の間は行動しない。ゲージも足さず、動かず、技も選ばない（§5、段階④）。
	if (vt_stunned(u)) return;
	if (rules.vt.enabled && !u.fixed) {
		// 新方式（§2）：行動のゲージ2本に speed×(100÷tick_rate) を足す。効果の cooldown_mul は足す量を割る。
		const float add = vt_action_speed(t) * (100.0f / (float)rules.tick_rate) / std::max(0.01f, u.m_cooldown);
		u.vt_action_gauge = std::min(rules.vt.action_border, u.vt_action_gauge + add);
		u.vt_skill_gauge = std::min(rules.vt.action_border, u.vt_skill_gauge + add);
	}
	// 原作式の技で吹き飛ばされている間は、ゲージだけ貯めて行動しない（#1892、原作 0x57ABB2：数えるのは止めず、行動を後回し）。
	if (u.classic_knock.active()) return;
	if (u.volley.active()) {
		const UnitType &cast_type = types[u.volley.cast_profile < 0 ? u.type : u.volley.cast_profile];
		if (u.volley.recovery_end < 0 || tick < u.volley.recovery_end) {
			const ProjectileVolleyDef &def = cast_type.projectile_volley;
			const bool winding_up = u.volley.remaining == def.count && tick < u.volley.next_shot;
			if (u.volley.recovery_end < 0) {
				advance_projectile_volley(u, cast_type);
			}
			// 最終弾または中断で硬直に入った刻みから、硬直中の移動率を使う。
			const float phase_percent = u.volley.recovery_end >= 0 ? def.recovery_move_percent
					: winding_up ? def.windup_move_percent : -1.0f;
			const float percent = phase_percent >= 0.0f ? phase_percent : def.move_percent;
			Squad &sq = squads[u.squad];
			if (percent > 0 && !u.fixed && sq.order == ORDER_MOVE) {
				const Vec2 aim = u.facing;
				move_in_formation(u, sq, percent / 100.0f);
				u.facing = aim;
			}
			return;
		}
		u.volley = {};
	}
	if (u.strike.start_tick >= 0 && u.strike.lunge) {
		advance_lunge(u, types[u.strike.cast_profile < 0 ? u.type : u.strike.cast_profile].fixed_strike);
	}
	if (u.fixed || u.strike.start_tick >= 0 || u.area_burst.start_tick >= 0 || u.summon_start >= 0) {
		return;
	}
	Squad &sq = squads[u.squad];
	const float lunge = u.fly || t.ranged ? 0.0f : t.fixed_strike.lunge_distance;
	const ScriptedCast *order = scripted_casts.empty() ? nullptr : scripted_cast(u.id);
	if (order) {
		const UnitType &chosen = types[order->profile < 0 ? u.type : order->profile];
		if (chosen.ally_heal_amount > 0 || chosen.ally_buff.enabled) return;  // 回復・補助の段階で指定した相手を扱う。
		Unit *target = order->target < 0 ? nullptr : &units[order->target];
		const Vec2 point = target ? target->pos : order->point;
		const float step = u.fly || chosen.ranged ? 0.0f : chosen.fixed_strike.lunge_distance;
		const bool in_reach = target ? target->alive && target->team != u.team && !untargetable(*target) &&
				can_attack(u, *target, step, false, order->profile) : can_aim_at(u, point, order->profile);
		if (skill_ready(u, order->profile) && in_reach && casts.permits(u, target, tick, order->profile)) {
			const Vec2 delta = point - u.pos;
			if (delta.length_sq() > 0) u.facing = delta.normalized();
			start_attack(u, target, point, step, order->profile);
		}
		return;
	}
	// 新方式（§2）：ゲージ1が境目に届いた刻みが「行動の回」。狙いと行き先を決め直し、ゲージ1を乱数へ戻す。
	bool action_round = false;
	if (rules.vt.enabled && vt_border_reached(u.vt_action_gauge)) {
		action_round = true;
		u.vt_action_gauge = rng.range(rules.vt.action_reset_min, rules.vt.action_reset_max);
		classic_gun_tick(u);   // gun_delay の残りを減らす（#1824、原作 §2 の +0x1E540）
		vt_regen(u);   // 自然回復（§3.2・§4）
	}
	// HP が減ると逃げる（#1992）。逃げている間は敵を探さず、攻撃しない（仮）。
	if (t.retreat_at > 0 && update_retreat(u, t)) return;
	// 複数の技（#1797）を持つ人は、回復の技があっても敵を探す（回復は回復の処理のほうで選ぶ）。
	const bool classic_healer = classic_heal_part(t) != nullptr && t.classic_alternates.empty();
	int tgt = t.ally_heal_amount > 0 || t.ally_buff.enabled || classic_healer ? -1 : u.target;
	if (tgt >= 0 && !units[tgt].alive) {
		tgt = -1;
		u.target = -1;
		u.next_search = tick;      // 相手が倒れたら、すぐ次を探す（新方式は次の行動の回で）
	}
	// 恐怖（#1894、原作 0x57AD8C の前で +0xD4 を見る）：敵を探さず、今の目標も外す。原作式の技の兵だけ。
	const bool afraid = (t.classic_skill >= 0 || !t.classic_alternates.empty()) && vt_has_status(u, VT_ST_FEAR);
	if (afraid) {
		tgt = -1;
		u.target = -1;
	}
	if (!afraid && t.ally_heal_amount <= 0 && !t.ally_buff.enabled && !classic_healer &&
			(rules.vt.enabled ? action_round : tick >= u.next_search)) {
		u.next_search = tick + rules.retarget_interval_ticks;
		if (sq.mv.style == MOVE_STYLE_CLASSIC) {
			// 動き方 classic（#1813、§22.3・§3.2）：戦場全体でいちばん近い敵（距離の上限なし）。追う・下がるも決め直す。
			if (move_params.classic.search_ticks > 0) u.next_search = tick + move_params.classic.search_ticks;
			tgt = nearest_enemy_field(u);
			u.target = tgt;
			classic_decide(u, sq, tgt);
		} else {
			float r = rules.engage_radius + (t.ranged ? t.reach : lunge);
			// 複数の技（#1797）：ほかの技のうち一番遠くまで届く技の距離で敵を探す。
			for (int alt : t.classic_alternates) {
				if (types[alt].ranged) r = std::max(r, rules.engage_radius + types[alt].reach);
			}
			if (t.instant_beam.width > 0) {
				const InstantBeamDef &beam = t.instant_beam;
				r += std::max(0.0f, beam.forward) + std::abs(beam.side) + beam.width * 0.5f;
			}
			tgt = nearest_enemy(u, r);
			u.target = tgt;
		}
	}
	// 突撃（#1929、原作 0x545A57）：溜めがあれば、ほかの技より先に突撃を試す。撃てたらこの刻みはそれで終わり。
	if (t.classic_charge >= 0 && tgt >= 0 && u.classic_charge > 0 && try_classic_charge(u, units[tgt])) return;
	// 新方式：移動の命令で歩いている間は行動しない（原作どおり。技を始めず、敵へ寄りもしない）。
	if (vt_walking(u)) {
		move_in_formation(u, sq, 1.0f);
		return;
	}
	if (tgt >= 0) {
		Unit &o = units[tgt];
		bool reachable = can_attack(u, o, lunge);
		for (size_t i = 0; !reachable && i < t.classic_alternates.size(); i++) {
			reachable = can_attack(u, o, lunge, false, t.classic_alternates[i]);
		}
		// 原作式の技（#1866）：届く技があっても、待ちが明けても使えない技ばかり（体力が半分を切るまでの必殺技、
		// 魔力が足りない技、range_min より近いなど）なら、届かないのと同じに歩く。原作は一覧の先頭から使える技を探し、
		// 無ければ技を使わずに動く（解析資料 §2・§5.1）。今までは、届くとみなして立ち止まり続けていた。
		if (reachable && t.classic_skill >= 0 && !classic_any_usable_later(u, o, lunge)) reachable = false;
		if (reachable) {
			// 旧方式は、技を使える（待ちが明けた）回ごとに gun_delay の残りを減らす（#1824、仮。新方式は行動の回で減らす）。
			if (!rules.vt.enabled && u.cooldown <= 0.0f && (t.classic_gun_key >= 0 || !t.classic_alternates.empty() || u.classic_wait > 0 || u.classic_slow_time > 0)) classic_gun_tick(u);
			if (skill_ready(u) && !casts.permits(u, &o, tick)) {
				return;
			}
			// 動き方 classic（#1813）：技を使わなかった刻みに歩くかを見るため、使う前の値を覚えておく。
			const float cooldown_before = u.cooldown, gauge_before = u.vt_skill_gauge;
			Vec2 d = o.pos - u.pos;
			if (d.length_sq() > 0.0f) {
				u.facing = d.normalized();
			}
			if (!t.classic_alternates.empty()) {
				// 1人に複数の技（#1797）：使える最初の技を使う。どれも使えなければ今は撃たない。
				const int chosen = pick_classic_profile(u, o, lunge);
				const UnitType &chosen_type = types[chosen < 0 ? u.type : chosen];
				if (chosen == -2) {
					// 使える技が無い。旧方式は、この回を使ったことにして待つ（gun_delay の残りが毎刻み減らないように。#1824）。
					if (!rules.vt.enabled && u.cooldown <= 0.0f) u.cooldown = t.cooldown * u.m_cooldown;
				} else if (const ClassicPart *heal = classic_heal_part(chosen_type)) {
					// 一覧で先にある回復の技が使える（傷ついた味方が届く所にいる）ので、回復する。
					std::vector<Unit *> wounded;
					for (Unit &ally : units) {
						if (ally.alive && !ally.fixed && ally.team == u.team && ally.hp < ally.max_hp) wounded.push_back(&ally);
					}
					resolve_classic_heal(u, chosen_type, *heal, wounded, casts);
				} else {
					start_attack(u, &o, o.pos, lunge, chosen);
				}
			} else if (skill_ready(u)) {
				start_attack(u, &o, o.pos, lunge);
			}
			// forward（#1690）：原作式の技の「前進型」は、技を使いながら目標へ近づく（触れるまで。仮）。
			bool forward_moved = false;
			if (classic_forward(t) && !sq.hold && !u.classic_slide.active() &&
					u.pos.distance_to(o.pos) - u.radius - o.radius > 0.05f) {
				move_to(u, o.pos, 1.0f);
				forward_moved = true;
			}
			// 動き方 classic（§22.3）：技を使わなかった刻みは、隣に敵がいなければ歩き続ける（隊列・追う・下がる）。
			// ex は今までどおり、届く敵がいる間は立ち止まる。
			if (sq.mv.style == MOVE_STYLE_CLASSIC && !forward_moved && u.cooldown == cooldown_before
					&& u.vt_skill_gauge == gauge_before && u.strike.start_tick < 0 && !u.volley.active()
					&& u.area_burst.start_tick < 0 && u.summon_start < 0 && !classic_latched(u, o)) {
				move_by_style(u, sq, tgt);
			}
			return;
		}
	}
	move_by_style(u, sq, tgt);
}

// 兵の動き（攻撃しなかった刻み）を、部隊の動き方の型で分ける1か所（#1813）。型を足すときはここに1つ足す。
void Battle::move_by_style(Unit &u, Squad &sq, int tgt) {
	switch (sq.mv.style) {
	case MOVE_STYLE_CLASSIC:
		move_classic(u, sq, tgt);
		return;
	default:
		break;
	}
	// ex（今の動き）：近接の兵は狙った敵へ寄る。届かなければ隊形の位置へ。
	if (tgt >= 0) {
		Unit &o = units[tgt];
		const UnitType &t = types[u.type];
		// 追従中は射程外の別の敵へ部隊を引っぱらない。
		if (!t.ranged && sq.follow_target < 0 && !sq.leash_returning) {
			if (u.fly || std::abs(u.h - o.h) <= rules.melee_max_height_diff) {
				move_to(u, o.pos, 1.0f);
				return;
			}
			// 高低差が大きいときは部隊の道探しに任せ、階段へ回り込む。
			if (cpu_drives(sq) && !sq.manual && !sq.hold && o.squad >= 0 && squads[o.squad].alive
					&& (sq.order != ORDER_ATTACK || sq.target_squad != o.squad)) {
				sq.order = ORDER_ATTACK;
				sq.has_arrive_facing = false;
				sq.target_squad = o.squad;
				sq.path_tick = -1000;
			}
		}
	}
	move_in_formation(u, sq, 1.0f);
}

// 連射中も、部隊の道順・隊形・地面の通行判定を通常の移動と共用する。
void Battle::move_in_formation(Unit &u, Squad &sq, float mult) {
	if (sq.leader == u.id) {
		if (sq.order == ORDER_NONE) {
			return;
		}
		Vec2 g = leader_goal(sq, u);
		if (u.pos.distance_to(g) > 0.3f) {
			Vec2 dir = (g - u.pos).normalized();
			sq.facing = (sq.facing * 0.9f + dir * 0.1f).normalized();
			move_to(u, g, 0.85f * mult);
		} else if (sq.order == ORDER_MOVE && sq.path_i >= (int)sq.path.size()) {
			sq.order = ORDER_NONE;
			if (sq.has_arrive_facing) {
				sq.facing = sq.arrive_facing;
				u.facing = sq.arrive_facing;
				sq.has_arrive_facing = false;
			}
		}
	} else {
		const Unit &leader = units[sq.leader];
		Vec2 slot_pos = slot_world(sq, leader.pos, u.slot);
		float d = u.pos.distance_to(slot_pos);
		if (d > 0.25f) {
			move_to(u, slot_pos, (d < 3.0f ? 1.0f : 1.25f) * mult);
		}
	}
}

// 踏み込みの線が通るセルを順に検査する。角では両方の隣を検査する。
bool Battle::lunge_path_open(const Unit &u, Vec2 goal) const {
	if (!in_map(goal)) {
		return false;
	}
	int x = int(u.pos.x), y = int(u.pos.y);
	const int end_x = int(goal.x), end_y = int(goal.y);
	const double dx = double(goal.x) - u.pos.x, dy = double(goal.y) - u.pos.y;
	const int sx = dx < 0 ? -1 : 1, sy = dy < 0 ? -1 : 1;
	while (x != end_x || y != end_y) {
		const double tx = x == end_x ? 2.0 : (x + (sx > 0 ? 1 : 0) - u.pos.x) / dx;
		const double ty = y == end_y ? 2.0 : (y + (sy > 0 ? 1 : 0) - u.pos.y) / dy;
		const int nx = x + (tx <= ty ? sx : 0);
		const int ny = y + (ty <= tx ? sy : 0);
		const int from = y * W + x, to = ny * W + nx;
		if (!step_ok(u, from, to)) {
			return false;
		}
		if (nx != x && ny != y) {
			const int across = y * W + nx, down = ny * W + x;
			if (!step_ok(u, from, across) || !step_ok(u, across, to) ||
					!step_ok(u, from, down) || !step_ok(u, down, to)) {
				return false;
			}
		}
		x = nx;
		y = ny;
	}
	return true;
}

void Battle::advance_lunge(Unit &u, const FixedStrike &def) {
	StrikeState &strike = u.strike;
	const Unit &target = units[strike.target];
	if (strike.interrupted || strike.hit) {
		return;
	}
	if (!target.alive || target.team == u.team) {
		strike.interrupted = true;
		return;
	}
	const double now = double(tick - strike.start_tick) / rules.tick_rate;
	const double before = double(tick - strike.start_tick - 1) / rules.tick_rate;
	if (now <= def.lunge_start || before >= def.lunge_end) {
		return;
	}
	const float phase = float(std::min(1.0, (now - def.lunge_start) / (def.lunge_end - def.lunge_start)));
	const Vec2 goal = strike.lunge_origin + strike.lunge_offset * phase;
	if (lunge_path_open(u, goal)) {
		u.pos = goal;
	} else {
		strike.interrupted = true;
	}
}

void Battle::resolve_fixed_strike(Unit &u) {
	StrikeState &strike = u.strike;
	const FixedStrike &def = types[strike.cast_profile < 0 ? u.type : strike.cast_profile].fixed_strike;
	const int elapsed = tick - strike.start_tick;
	// Even a hit window shorter than a simulation tick gets one tick to connect.
	const int first = strike.lunge ? (int)std::ceil(def.lunge_hit_start * rules.tick_rate - 1e-7)
		: (int)std::ceil(def.hit_start * rules.tick_rate);
	const int last = std::max(first, strike.lunge ? (int)std::floor(def.lunge_hit_end * rules.tick_rate + 1e-7)
		: (int)std::floor(def.hit_end * rules.tick_rate));
	if (strike.lunge && !units[strike.target].alive) {
		strike.interrupted = true;
	}
	if (!strike.interrupted && !strike.hit && elapsed >= first && elapsed <= last) {
		Unit &target = units[strike.target];
		const float radius = def.radius + target.radius;
		if (target.alive && target.team != u.team &&
				(target.pos - strike.point).length_sq() <= radius * radius && can_attack(u, target, 0.0f, strike.lunge, strike.cast_profile)) {
			strike.hit = true;
			attack(u, target, false, 1, 0, GROUND_FIELD_SOURCE_EFFECT, strike.cast_profile);
		}
	}
	if (elapsed >= std::max(last, (int)std::ceil(def.duration * rules.tick_rate))) {
		strike = {};
	}
}

enum class Flight { moving, hit, expired };

static Flight fly_toward(Vec2 &pos, float &left, const Unit &target, float requested) {
	const Vec2 direction = target.pos - pos;
	const float center = direction.length();
	const float gap = std::max(0.0f, center - target.radius);
	const float travel = std::min(left, requested);
	if (gap <= travel) {
		return Flight::hit;
	}
	pos = pos + direction * (travel / center);
	left -= travel;
	return left > 0.0f ? Flight::moving : Flight::expired;
}

// 発射からの秒数で丸める。端数を含む周期を整数刻みに固定しない。
static bool flight_interval_elapsed(int age, double period) {
	return std::floor((age + 1e-7) / period) > std::floor((age - 1 + 1e-7) / period);
}

// 発射順で動かし、相手の移動が済んだ位置まで追う。消えた相手を選び直さない。
// 指定技を初めて使った人材にだけ、その技専用の派生順を持たせる。
static CastProfileCursor &profile_cursor(Unit &source, int profile) {
	for (auto &entry : source.cast_cursors) {
		if (entry.profile == profile) return entry;
	}
	source.cast_cursors.push_back({profile, {}, {}, {}});
	return source.cast_cursors.back();
}

void Battle::advance_homing_shots() {
	size_t kept = 0;
	int child_count = -1;
	const auto count_children = [&]() {
		if (child_count < 0) {
			child_count = (int)std::count_if(shots.begin(), shots.end(), [](const HomingShot &entry) {
				return entry.child_type >= 0;
			});
		}
	};
	std::vector<HomingShot> children;
	std::vector<int> victims;
	for (HomingShot shot : shots) {
		Unit &source = units[shot.source];
		Unit &target = units[shot.target];
		if (!target.alive || target.team == source.team) {
			continue;
		}
		if (shot.launched != tick) {
			const bool child = shot.child_type >= 0;
			const int type_index = child ? shot.child_type : (shot.cast_profile < 0 ? source.type : shot.cast_profile);
			const UnitType &type = types[type_index];
			const HomingChildOption *option = child ? type.child_option(shot.child_slot) : nullptr;
			const HomingChainOption *chain = shot.chain_option >= 0 ? &type.chain_options[shot.chain_option] : nullptr;
			const HomingDef &def = chain ? chain->homing : (option ? option->homing : (child ? type.homing_child : type.homing));
			const Flight result = fly_toward(shot.pos, shot.left, target, def.speed * dt);
			const Vec2 landing = target.pos;
			if (child) {
				const float child_power = chain ? shot.chain_scale : type.child_power(shot.child_slot);
				const int effect = chain ? chain->effect : (option ? option->effect : type.homing_child_effect);
				if (result == Flight::hit) {
					const int flags = HIT_HOMING_CHILD | ((shot.child_slot + 1) << HOMING_CHILD_SLOT_SHIFT)
							| ((shot.chain_option + 1) << HOMING_CHAIN_SLOT_SHIFT);
					attack(source, target, true, child_power, flags, effect, shot.cast_profile);
					if (def.impact_radius > 0) {
						area_victims(source, landing, def.impact_radius, target.id, victims, shot.cast_profile);
						const float factor = child_power * def.impact_factor;
						const float power = std::max(1.0f, (type.atk + source.add_atk) * source.m_atk * factor);
						impacts.push_back({landing, def.impact_radius, power, -1, true});
						for (int id : victims) {
							attack(source, units[id], true, factor, HIT_SECONDARY | flags, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
						}
					}
				}
				const int profile = chain ? chain->next_profile :
						(option ? option->next_profile : type.homing_child_next_profile);
				if (profile >= 0) {
					count_children();
					const int channel = result == Flight::hit ? 0 : (result == Flight::expired ? 1 : 2);
					emit_homing_chain(shot.source, shot.child_type, shot.target, channel == 0 ? landing : shot.pos,
							profile, channel, tick - shot.launched, child_power, child_count, children, victims, shot.cast_profile);
				}
				if (result == Flight::moving) shots[kept++] = shot;
				continue;  // 子弾は親の派生を繰り返さない。
			}
			const int channel = result == Flight::hit ? 0 : (result == Flight::expired ? 1 : 2);
			const bool mixed = !type.mixed_homing[channel].order.empty();
			const int options = (int)type.homing_child_options.size();
			const double child_period = type.homing_child_interval * rules.tick_rate;
			const int age = tick - shot.launched;
			if (!mixed && result == Flight::moving && (options > 0 || type.homing_child.speed > 0)
					&& flight_interval_elapsed(age, child_period)) {
				count_children();
				if (child_count < HOMING_CHILD_LIMIT) {
					int first = -1;
					int last = -1;
					if (options > 0) {
						if (type.homing_child_mode == CHILD_TOGETHER) {
							first = 0;
							last = options - 1;
						} else {
							const int occurrence = (int)std::floor((age + 1e-7) / child_period) - 1;
							first = type.homing_child_mode == CHILD_RANDOM
									? (int)((uint64_t(rng.next_u32()) * options) >> 32) : occurrence % options;
							last = first;
						}
					}
					// 同時発射を一部だけ出さない。全候補を置ける枠がある場合だけ実行する。
					if (last - first + 1 <= HOMING_CHILD_LIMIT - child_count) {
						for (int slot = first; slot <= last; ++slot) {
							const HomingDef &next = slot < 0 ? type.homing_child : type.homing_child_options[slot].homing;
							children.push_back({shot.source, shot.target, tick, shot.pos, next.distance, type_index, slot, -1, 1, shot.cast_profile});
							++child_count;
						}
					}
				}
			}
			if (result == Flight::hit) {
				attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
			}
			const GroundFieldGroup &group = type.field_groups[channel];
			if (!mixed && !group.options.empty()) {
				const double period = std::max(1.0, group.time * rules.tick_rate);
				if (channel != 2 || flight_interval_elapsed(age, period)) {
					const int count = (int)group.options.size();
					const uint32_t occurrence = channel == 2 ? (uint32_t)std::floor((age + 1e-7) / period) - 1 :
							(shot.cast_profile < 0 ? source.field_occurrences : profile_cursor(source, shot.cast_profile).fields)[channel]++;
					const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
						return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
					});
					const int needed = group.mode == CHILD_TOGETHER ? count : 1;
					if (needed <= IMPACT_FIELD_LIMIT - reserved) {
						const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
								? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
						const int start = tick + (channel != 2 && group.time > 0
								? ground_field_ticks(group.time, rules.tick_rate) : 0);
						const Vec2 center = channel == 0 ? landing : shot.pos;
						for (int slot = first; slot < first + needed; ++slot) {
							const GroundFieldOption &option = group.options[slot];
							const int expiry = start + ground_field_ticks(option.def.duration, rules.tick_rate);
							fields.push_back({source.id, start, expiry, start, 0, center, option.def,
									option.effect, channel == 1, channel == 2, slot, -1, 1, shot.cast_profile});
						}
					}
				}
			} else if (!mixed) {
				const bool range_end = result == Flight::expired && type.range_end_field.radius > 0;
				const bool legacy_trigger = type.impact_field_on_range_end ? result == Flight::expired : result == Flight::hit;
				bool in_flight = false;
				if (result == Flight::moving && type.flight_field.radius > 0) {
					const double period = type.flight_field_interval * rules.tick_rate;
					const int age = tick - shot.launched;
					in_flight = flight_interval_elapsed(age, period);
				}
				const GroundFieldDef &field = in_flight ? type.flight_field :
						(range_end ? type.range_end_field : type.impact_field);
				if ((in_flight || range_end || legacy_trigger) && field.radius > 0) {
					const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
						return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
					});
					if (reserved < IMPACT_FIELD_LIMIT) {
						const double wait = in_flight ? 0 : (range_end ? type.range_end_field_delay : type.impact_field_delay);
						const int delay = wait > 0 ? ground_field_ticks(wait, rules.tick_rate) : 0;
						const int start = tick + delay;
						const int expiry = start + ground_field_ticks(field.duration, rules.tick_rate);
						const Vec2 center = result == Flight::hit ? landing : shot.pos;
						const int effect = in_flight ? type.flight_field_effect :
								(range_end ? type.range_end_field_effect : type.impact_field_effect);
						fields.push_back({source.id, start, expiry, start, 0, center, field, effect, range_end, in_flight, -1, -1, 1, shot.cast_profile});
					}
				}
			}
			if (result == Flight::hit && def.impact_radius > 0) {
				area_victims(source, landing, def.impact_radius, target.id, victims, shot.cast_profile);
				const float power = std::max(1.0f, (type.atk + source.add_atk) * source.m_atk * def.impact_factor);
				impacts.push_back({landing, def.impact_radius, power, -1, true});
				for (int id : victims) {
					attack(source, units[id], true, def.impact_factor, HIT_SECONDARY, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				}
			}
			if (mixed) {
				if (channel != 2 || flight_interval_elapsed(age, std::max(1.0, type.mixed_homing[channel].interval * rules.tick_rate))) {
					count_children();
					emit_mixed_homing(shot, channel == 0 ? landing : shot.pos, channel, age, child_count, children, victims);
				}
			} else if (channel < 2 && !type.terminal_children[channel].options.empty()) {
				const TerminalHomingChildren &group = type.terminal_children[channel];
				const int count = (int)group.options.size();
				const int needed = group.mode == CHILD_TOGETHER ? count : 1;
				const uint32_t occurrence = group.mode == CHILD_ORDERED ? (shot.cast_profile < 0 ? source.terminal_child_occurrences :
						profile_cursor(source, shot.cast_profile).terminals)[channel]++ : 0;
				count_children();
				if (needed <= HOMING_CHILD_LIMIT - child_count) {
					const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
							? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
					const Vec2 center = channel == 0 ? landing : shot.pos;
					const float target_gap = std::max(0.0f, center.distance_to(target.pos) - target.radius);
					float fallback_range = 0;
					for (int slot = first; slot < first + needed; ++slot) {
						const float distance = group.options[slot].homing.distance;
						if (!target.alive || target_gap > distance) fallback_range = std::max(fallback_range, distance);
					}
					std::pair<float, int> fallback{std::numeric_limits<float>::infinity(), -1};
					if (fallback_range > 0) {
						area_victims(source, center, fallback_range, target.id, victims);
						for (int id : victims) {
							const Unit &other = units[id];
							const float gap = std::max(0.0f, center.distance_to(other.pos) - other.radius);
							fallback = std::min(fallback, {gap, id});
						}
					}
					for (int slot = first; slot < first + needed; ++slot) {
						const HomingDef &next = group.options[slot].homing;
						int aim = target.alive && target_gap <= next.distance ? target.id : -1;
						if (aim < 0 && fallback.first <= next.distance) aim = fallback.second;
						if (aim < 0) continue;
						const int encoded = (channel + 1) * HOMING_CHILD_OPTIONS + slot;
						children.push_back({source.id, aim, tick, center, next.distance, type_index, encoded, -1, 1, shot.cast_profile});
						++child_count;
					}
				}
			}
			if (result != Flight::moving) {
				continue;
			}
		}
		shots[kept++] = shot;
	}
	shots.resize(kept);
	shots.insert(shots.end(), children.begin(), children.end());
}

bool UnitType::has_ground_expiry() const {
	if (ground_field.next_profile >= 0 || impact_field.next_profile >= 0 ||
			range_end_field.next_profile >= 0 || flight_field.next_profile >= 0) return true;
	for (const auto &group : field_groups) {
		for (const auto &option : group.options) if (option.def.next_profile >= 0) return true;
	}
	for (const auto &option : chain_options) if (option.field.next_profile >= 0) return true;
	return false;
}

bool UnitType::valid_homing_chain() const {
	if (chain_profiles.size() > HOMING_CHAIN_PROFILE_LIMIT || chain_options.size() > HOMING_CHAIN_OPTION_LIMIT) return false;
	const auto known = [&](int id) { return id == -1 || (id >= 0 && id < (int)chain_profiles.size()); };
	if (!known(homing_child_next_profile) || !known(ground_field.next_profile) ||
			!known(impact_field.next_profile) || !known(range_end_field.next_profile) || !known(flight_field.next_profile)) return false;
	for (const auto &group : field_groups) {
		for (const auto &option : group.options) if (!known(option.def.next_profile)) return false;
	}
	for (const auto &option : homing_child_options) if (!known(option.next_profile)) return false;
	for (const auto &group : terminal_children) {
		for (const auto &option : group.options) if (!known(option.next_profile)) return false;
	}
	std::array<int, HOMING_CHAIN_PROFILE_LIMIT> depth{};
	std::array<bool, HOMING_CHAIN_OPTION_LIMIT> seen{};
	for (int profile = 0; profile < (int)chain_profiles.size(); ++profile) {
		const auto &channels = chain_profiles[profile].groups;
		bool has_group = false;
		for (int channel = 0; channel < 3; ++channel) {
			if (channels[channel].size() > 2) return false;
			for (const auto &group : channels[channel]) {
				has_group = true;
				if (group.options.empty() || group.options.size() > HOMING_CHILD_OPTIONS ||
						group.mode < CHILD_ORDERED || group.mode > CHILD_TOGETHER ||
						!(channel == 2 ? group.interval >= 0.1 && group.interval <= 10 : group.interval == 0)) return false;
				for (int index : group.options) {
					if (index < 0 || index >= (int)chain_options.size() || seen[index]) return false;
					seen[index] = true;
					const auto &option = chain_options[index];
					const int next = option.homing.speed > 0 ? option.next_profile : option.field.next_profile;
					if (next < -1 || next >= profile ||
							!(option.delay >= 0 && option.delay <= 10 && (channel != 2 || option.delay == 0))) return false;
					if (option.homing.speed > 0) {
						if (!(option.power >= 0.05f && option.power <= 2 && option.homing.speed >= 0.1f && option.homing.speed <= 120
								&& option.homing.distance >= 0.1f && option.homing.distance <= 120 && option.field.radius == 0
								&& (option.homing.impact_radius == 0 || (option.homing.impact_radius >= 0.05f
								&& option.homing.impact_radius <= 8 && option.homing.impact_factor >= 0.01f
								&& option.homing.impact_factor <= 2)))) return false;
					} else if (!(option.field.radius >= 0.25f && option.field.radius <= 8 && option.field.duration >= 0.1
							&& option.field.duration <= 20 && option.field.interval >= 0.1 && option.field.interval <= 5
							&& option.field.interval <= option.field.duration && option.field.atk_factor >= 0.05f
							&& option.field.atk_factor <= 10 && option.next_profile == -1)) return false;
					depth[profile] = std::max(depth[profile], next < 0 ? 1 : 1 + depth[next]);
				}
			}
		}
		if (!has_group || depth[profile] > HOMING_CHAIN_DEPTH_LIMIT ||
				(depth[profile] == HOMING_CHAIN_DEPTH_LIMIT && profile != ground_field.next_profile)) return false;
	}
	return std::count(seen.begin(), seen.end(), true) == (int)chain_options.size();
}

void Battle::emit_homing_chain(int source_id, int type_index, int target_id, Vec2 center,
		int profile, int channel, int age, float power, int &child_count,
		std::vector<HomingShot> &children, std::vector<int> &victims, int cast_profile) {
	Unit &source = units[source_id];
	const Unit *target = target_id >= 0 ? &units[target_id] : nullptr;
	const bool has_target = target && target->alive && target->team != source.team;
	const UnitType &type = types[type_index];
	const auto &groups = type.chain_profiles[profile].groups[channel];
	for (int group_index = 0; group_index < (int)groups.size(); ++group_index) {
		const auto &group = groups[group_index];
		const double period = std::max(1.0, group.interval * rules.tick_rate);
		if (channel == 2 && !flight_interval_elapsed(age, period)) continue;
		uint32_t occurrence = 0;
		if (group.mode == CHILD_ORDERED) {
			if (channel == 2) occurrence = (uint32_t)std::floor((age + 1e-7) / period) - 1;
			else {
				auto &cursors = cast_profile < 0 ? source.chain_occurrences : profile_cursor(source, cast_profile).chains;
				if (cursors.size() <= (size_t)profile) cursors.resize(profile + 1);
				occurrence = cursors[profile][channel * 2 + group_index]++;
			}
		}
		const int count = (int)group.options.size();
		const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
				? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
		const int end = group.mode == CHILD_TOGETHER ? count : first + 1;
		int field_count = 0;
		float fallback_range = 0;
		const float gap = channel == 2 || !has_target ? 0 : std::max(0.0f, center.distance_to(target->pos) - target->radius);
		for (int index = first; index < end; ++index) {
			const auto &option = type.chain_options[group.options[index]];
			if (option.field.radius > 0) ++field_count;
			else if (!has_target || gap > option.homing.distance) {
				fallback_range = std::max(fallback_range, option.homing.distance);
			}
		}
		if (end - first - field_count > HOMING_CHILD_LIMIT - child_count) continue;
		if (field_count > 0) {
			const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
				return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
			});
			if (field_count > IMPACT_FIELD_LIMIT - reserved) continue;
		}
		std::pair<float, int> fallback{std::numeric_limits<float>::infinity(), -1};
		if (fallback_range > 0) {
			area_victims(source, center, fallback_range, target_id, victims);
			for (int id : victims) {
				const Unit &other = units[id];
				fallback = std::min(fallback, {std::max(0.0f, center.distance_to(other.pos) - other.radius), id});
			}
		}
		for (int index = first; index < end; ++index) {
			const int slot = group.options[index];
			const auto &option = type.chain_options[slot];
			if (option.field.radius > 0) {
				auto def = option.field;
				def.atk_factor *= power;
				const int start = tick + int(target_id < 0) + (option.delay > 0 ? ground_field_ticks(option.delay, rules.tick_rate) : 0);
				fields.push_back({source_id, start, start + ground_field_ticks(def.duration, rules.tick_rate),
						start, 0, center, def, option.effect, channel == 1, channel == 2, -1, slot, power, cast_profile});
			} else {
				int aim = has_target && gap <= option.homing.distance ? target_id : -1;
				if (aim < 0 && fallback.first <= option.homing.distance) aim = fallback.second;
				if (aim < 0) continue;
				children.push_back({source_id, aim, tick, center, option.homing.distance,
						type_index, -1, slot, power * option.power, cast_profile});
				++child_count;
			}
		}
	}
}

void Battle::emit_mixed_homing(const HomingShot &shot, Vec2 center, int channel, int age,
		int &child_count, std::vector<HomingShot> &children, std::vector<int> &victims) {
	Unit &source = units[shot.source];
	const Unit &target = units[shot.target];
	const int type_index = shot.cast_profile < 0 ? source.type : shot.cast_profile;
	const UnitType &type = types[type_index];
	const MixedHomingGroup &group = type.mixed_homing[channel];
	const int count = (int)group.order.size();
	const double period = std::max(1.0, group.interval * rules.tick_rate);
	const uint32_t occurrence = group.mode != CHILD_ORDERED ? 0 : (channel == 2
			? (uint32_t)std::floor((age + 1e-7) / period) - 1 : (shot.cast_profile < 0 ? source.field_occurrences : profile_cursor(source, shot.cast_profile).fields)[channel]++);
	const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
			? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
	const int end = group.mode == CHILD_TOGETHER ? count : first + 1;
	const int field_count = (int)std::count_if(group.order.begin() + first, group.order.begin() + end, [](int entry) {
		return entry > 0;
	});
	if (end - first - field_count > HOMING_CHILD_LIMIT - child_count) return;
	if (field_count > 0) {
		const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
			return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
		});
		if (field_count > IMPACT_FIELD_LIMIT - reserved) return;
	}

	const int route = channel == 2 ? 0 : channel + 1;
	const float gap = channel == 2 ? 0 : std::max(0.0f, center.distance_to(target.pos) - target.radius);
	float fallback_range = 0;
	if (channel != 2) {
		for (int index = first; index < end; ++index) {
			const int entry = group.order[index];
			if (entry > 0) continue;
			const int slot = route * HOMING_CHILD_OPTIONS - entry - 1;
			const float distance = type.child_option(slot)->homing.distance;
			if (!target.alive || gap > distance) fallback_range = std::max(fallback_range, distance);
		}
	}
	std::pair<float, int> fallback{std::numeric_limits<float>::infinity(), -1};
	if (fallback_range > 0) {
		area_victims(source, center, fallback_range, target.id, victims);
		for (int id : victims) {
			const Unit &other = units[id];
			fallback = std::min(fallback, {std::max(0.0f, center.distance_to(other.pos) - other.radius), id});
		}
	}
	for (int index = first; index < end; ++index) {
		const int entry = group.order[index];
		if (entry > 0) {
			const int slot = entry - 1;
			const GroundFieldOption &option = type.field_groups[channel].options[slot];
			fields.push_back({source.id, tick, tick + ground_field_ticks(option.def.duration, rules.tick_rate),
					tick, 0, center, option.def, option.effect, channel == 1, channel == 2, slot, -1, 1, shot.cast_profile});
		} else {
			const int slot = route * HOMING_CHILD_OPTIONS - entry - 1;
			const HomingDef &next = type.child_option(slot)->homing;
			int aim = target.alive && gap <= next.distance ? target.id : -1;
			if (aim < 0 && fallback.first <= next.distance) aim = fallback.second;
			if (aim < 0) continue;
			children.push_back({source.id, aim, tick, center, next.distance, type_index, slot, -1, 1, shot.cast_profile});
			++child_count;
		}
	}
}

// 歩く処理の区画と分け、ユニットの高さ・通常の索敵には触れない。
float Battle::prepare_projectile_grid() {
	if (projectile_grid_tick == tick) {
		return projectile_max_radius;
	}
	projectile_grid_tick = tick;
	if (projectile_head.size() != head.size()) {
		projectile_head.assign(head.size(), -1);
		projectile_cells.clear();
	}
	for (int cell : projectile_cells) {
		projectile_head[cell] = -1;
	}
	projectile_cells.clear();
	projectile_next.resize(units.size());
	projectile_max_radius = 0;
	for (const Unit &target : units) {
		if (!target.alive) {
			continue;
		}
		const int cell = cidx(target.pos);
		if (projectile_head[cell] == -1) {
			projectile_cells.push_back(cell);
		}
		projectile_next[target.id] = projectile_head[cell];
		projectile_head[cell] = target.id;
		projectile_max_radius = std::max(projectile_max_radius, target.radius);
	}
	return projectile_max_radius;
}

// 発射点から測った、線分と体の円が最初に触れる距離。縁と終点も含む。
double projectile_contact(Vec2 direction, double origin_x, double origin_y,
		double start, double end, Vec2 center, double radius) {
	const double dx = direction.x, dy = direction.y;
	const double x = (double)center.x - origin_x;
	const double y = (double)center.y - origin_y;
	const double scale = dx * dx + dy * dy;
	const double cross = x * dy - y * dx;
	const double discriminant = scale * radius * radius - cross * cross;
	if (discriminant < 0) {
		return end + 1;
	}
	const double along = x * dx + y * dy;
	const double half = std::sqrt(discriminant);
	if ((along + half) / scale < start) {
		return end + 1;
	}
	return std::max(start, (along - half) / scale);
}

// 直進する軸の終点を地図内に収める。
double Battle::straight_projectile_limit(Vec2 origin, Vec2 direction, double distance) const {
	const double dx = direction.x, dy = direction.y;
	if (dx != 0) {
		distance = std::min(distance, ((dx > 0 ? W : 0) - (double)origin.x) / dx);
	}
	if (dy != 0) {
		distance = std::min(distance, ((dy > 0 ? H : 0) - (double)origin.y) / dy);
	}
	return distance;
}

// 貫通弾と光線で候補の絞り込みと接触順を共用する。光線では幅の半分を体の円に足す。
void Battle::straight_projectile_contacts(const Unit &source, Vec2 origin, Vec2 direction, double start,
		double end, double half_width, float max_radius, const PiercingShot *shot,
		std::vector<std::pair<double, int>> &contacts, bool sorted, int profile) const {
	const double dx = direction.x, dy = direction.y;
	const double x0 = origin.x + dx * start, x1 = origin.x + dx * end;
	const double y0 = origin.y + dy * start, y1 = origin.y + dy * end;
	const double extent = max_radius + half_width;
	const int left = std::clamp((int)std::floor(std::min(x0, x1) - extent), 0, W - 1);
	const int right = std::clamp((int)std::floor(std::max(x0, x1) + extent), 0, W - 1);
	const int top = std::clamp((int)std::floor(std::min(y0, y1) - extent), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(std::max(y0, y1) + extent), 0, H - 1);
	contacts.clear();
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (!splash_hits(source, target, profile)) {
					continue;
				}
				if (shot) {
					const auto hit_end = shot->hit_ids.begin() + shot->hit_count;
					if (std::find(shot->hit_ids.begin(), hit_end, id) != hit_end) {
						continue;
					}
				}
				const double contact = projectile_contact(direction, origin.x, origin.y, start, end,
						target.pos, target.radius + half_width);
				if (contact <= end) {
					contacts.emplace_back(contact, id);
				}
			}
		}
	}
	if (sorted) std::sort(contacts.begin(), contacts.end());
}

// 発動の可否と命中に同じ地図端の補正を使う。
InstantBeam Battle::make_instant_beam(const Unit &source, const UnitType &type, Vec2 heading) const {
	Vec2 direction = heading.normalized();
	if (direction.length_sq() == 0) {
		direction = {1, 0};
	}
	const Vec2 side = {-direction.y, direction.x};
	const InstantBeamDef &def = type.instant_beam;
	Vec2 origin = source.pos + direction * def.forward + side * def.side;
	origin.x = std::clamp(origin.x, 0.0f, (float)W);
	origin.y = std::clamp(origin.y, 0.0f, (float)H);
	const double distance = straight_projectile_limit(origin, direction, type.reach);
	return {source.id, origin, direction, distance, def.width};
}

// 発動時の向きと発射点を固定し、移動後の同じ刻みで判定する。
void Battle::launch_instant_beam(const Unit &source, const UnitType &type, int profile) {
	InstantBeam beam = make_instant_beam(source, type, source.facing);
	beam.cast_profile = profile;
	if (beam.distance > 0) {
		beams.push_back(beam);
	}
}

// 一本ごとに、手前から順に一体一回だけ当てる。線分は描画が読むため次の刻みまで残す。
void Battle::resolve_instant_beams() {
	const float max_radius = prepare_projectile_grid();
	std::vector<std::pair<double, int>> contacts;
	for (const InstantBeam &beam : beams) {
		Unit &source = units[beam.source];
		straight_projectile_contacts(source, beam.origin, beam.direction, 0, beam.distance,
				beam.width * 0.5, max_radius, nullptr, contacts, true, beam.cast_profile);
		for (const auto &entry : contacts) {
			attack(source, units[entry.second], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, beam.cast_profile);
		}
	}
}

// 発射順・接触した順・同時なら番号順。前の弾で倒れた相手は次の弾で叩かない。
void Battle::advance_piercing_shots() {
	size_t kept = 0;
	float max_radius = -1;
	std::vector<std::pair<double, int>> contacts;
	for (PiercingShot &entry : piercings) {
		PiercingShot shot = std::move(entry);
		if (shot.launched == tick) {
			piercings[kept++] = std::move(shot);
			continue;
		}
		if (max_radius < 0) {
			max_radius = prepare_projectile_grid();
		}
		Unit &source = units[shot.source];
		const PiercingDef &def = types[shot.cast_profile < 0 ? source.type : shot.cast_profile].piercing;
		const double limit = straight_projectile_limit(shot.origin, shot.direction, def.distance);
		const double end = std::min(limit, shot.traveled + (double)def.speed / rules.tick_rate);
		if (shot.hit_distances) {
			resolve_piercing_rehits(shot, source, def, end, max_radius, contacts);
		} else {
			straight_projectile_contacts(source, shot.origin, shot.direction, shot.traveled, end, 0,
					max_radius, &shot, contacts, true, shot.cast_profile);
			for (const auto &contact : contacts) {
				Unit &target = units[contact.second];
				attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				shot.hit_ids[shot.hit_count++] = target.id;
				if (shot.hit_count == def.max_hits) break;
			}
		}
		if (shot.hit_count < def.max_hits && end < limit) {
			shot.traveled = end;
			piercings[kept++] = std::move(shot);
		}
	}
	piercings.resize(kept);
}

// 各相手について次に当たる位置だけ保持し、手前から同時なら番号順に判定する。
void Battle::resolve_piercing_rehits(PiercingShot &shot, Unit &source, const PiercingDef &def, double end,
		float max_radius, std::vector<std::pair<double, int>> &contacts) {
	straight_projectile_contacts(source, shot.origin, shot.direction, shot.traveled, end, 0,
			max_radius, nullptr, contacts, false, shot.cast_profile);
	auto contact_from = [&](const Unit &target, double start) {
		return projectile_contact(shot.direction, shot.origin.x, shot.origin.y, start, end, target.pos, target.radius);
	};
	auto &hit_distances = *shot.hit_distances;
	for (auto &[contact, target] : contacts) {
		for (int i = shot.hit_count - 1; i >= 0; --i) {
			if (shot.hit_ids[i] != target) continue;
			const double eligible = hit_distances[i] + def.rehit_distance;
			if (eligible > contact) contact = contact_from(units[target], eligible);
			break;
		}
	}
	const std::greater<> nearest_first;
	std::make_heap(contacts.begin(), contacts.end(), nearest_first);
	while (shot.hit_count < def.max_hits && !contacts.empty() && contacts.front().first <= end) {
		std::pop_heap(contacts.begin(), contacts.end(), nearest_first);
		const auto [distance, id] = contacts.back();
		contacts.pop_back();
		Unit &target = units[id];
		if (!target.alive) continue;
		attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
		hit_distances[shot.hit_count] = distance;
		shot.hit_ids[shot.hit_count++] = id;
		if (!target.alive || shot.hit_count == def.max_hits) continue;
		const double next = contact_from(target, distance + def.rehit_distance);
		if (next <= end) {
			contacts.emplace_back(next, id);
			std::push_heap(contacts.begin(), contacts.end(), nearest_first);
		}
	}
}

// 線が入ったマスだけを順に調べる。穴や通れないマスは止め、外周の反射とは分ける。
double Battle::ricochet_obstacle(const RicochetShot &shot, double limit) const {
	const double infinity = std::numeric_limits<double>::infinity();
	const double dx = shot.direction.x, dy = shot.direction.y;
	const int step_x = dx < 0 ? -1 : 1, step_y = dy < 0 ? -1 : 1;
	auto entered_cell = [](double at, int step, int size) {
		const int cell = step < 0 ? (int)std::ceil(at) - 1 : (int)std::floor(at);
		return std::clamp(cell, 0, size - 1);
	};
	int x = entered_cell(shot.x, step_x, W), y = entered_cell(shot.y, step_y, H);
	const double stride_x = dx == 0 ? infinity : 1.0 / std::abs(dx);
	const double stride_y = dy == 0 ? infinity : 1.0 / std::abs(dy);
	double next_x = dx == 0 ? infinity : (x + (dx > 0) - shot.x) / dx;
	double next_y = dy == 0 ? infinity : (y + (dy > 0) - shot.y) / dy;
	double entered_at = 0;
	while (x >= 0 && x < W && y >= 0 && y < H) {
		if (walk[y * W + x] != 1) {
			return entered_at;
		}
		entered_at = std::min(next_x, next_y);
		if (entered_at > limit) {
			break;
		}
		// 角だけに触れた脇のマスは通らない。
		if (next_x == entered_at) {
			x += step_x;
			next_x += stride_x;
		}
		if (next_y == entered_at) {
			y += step_y;
			next_y += stride_y;
		}
	}
	return infinity;
}

int Battle::first_ricochet_target(const RicochetShot &shot, double travel, double obstacle, float max_radius) const {
	const Unit &source = units[shot.source];
	const double x1 = shot.x + shot.direction.x * travel, y1 = shot.y + shot.direction.y * travel;
	const int left = std::clamp((int)std::floor(std::min(shot.x, x1) - max_radius), 0, W - 1);
	const int right = std::clamp((int)std::floor(std::max(shot.x, x1) + max_radius), 0, W - 1);
	const int top = std::clamp((int)std::floor(std::min(shot.y, y1) - max_radius), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(std::max(shot.y, y1) + max_radius), 0, H - 1);
	std::pair<double, int> first{travel + 1, -1};
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (!splash_hits(source, target, -1)) {   // 敵側の建物にはすべて当たる（#1314）
					continue;
				}
				const double contact = projectile_contact(shot.direction, shot.x, shot.y, 0, travel, target.pos, target.radius);
				if (contact <= travel && contact < obstacle) {
					first = std::min(first, {contact, id});
				}
			}
		}
	}
	return first.second;
}

// 外周まで進み、余った距離を反射後の線に使う。命中や地面の障害物で弾は終わる。
void Battle::advance_ricochet_shots() {
	const double infinity = std::numeric_limits<double>::infinity();
	constexpr double corner_tolerance = 1e-9;
	size_t kept = 0;
	for (RicochetShot shot : ricochets) {
		if (shot.launched == tick) {
			ricochets[kept++] = shot;
			continue;
		}
		const float max_radius = prepare_projectile_grid();
		Unit &source = units[shot.source];
		double budget = std::min(shot.distance_left, (double)types[shot.cast_profile < 0 ? source.type : shot.cast_profile].ricochet.speed / rules.tick_rate);
		while (budget > 0) {
			const double dx = shot.direction.x, dy = shot.direction.y;
			const double edge_x = dx == 0 ? infinity : ((dx > 0 ? W : 0) - shot.x) / dx;
			const double edge_y = dy == 0 ? infinity : ((dy > 0 ? H : 0) - shot.y) / dy;
			const double edge = std::min(edge_x, edge_y);
			const double segment = std::min(budget, edge);
			const double obstacle = ricochet_obstacle(shot, segment);
			const int target = first_ricochet_target(shot, std::min(segment, obstacle), obstacle, max_radius);
			if (target >= 0) {
				attack(source, units[target], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				shot.distance_left = 0;
				break;
			}
			if (obstacle <= segment) {
				shot.distance_left = 0;
				break;
			}
			shot.x += dx * segment;
			shot.y += dy * segment;
			budget -= segment;
			shot.distance_left -= segment;
			if (edge <= segment) {
				if (shot.bounces_left == 0) {
					shot.distance_left = 0;
					break;
				}
				shot.bounces_left--;
				if (edge_x <= edge + corner_tolerance) {
					shot.x = dx > 0 ? W : 0;
					shot.direction.x = -shot.direction.x;
				}
				if (edge_y <= edge + corner_tolerance) {
					shot.y = dy > 0 ? H : 0;
					shot.direction.y = -shot.direction.y;
				}
			}
		}
		if (shot.distance_left > 0) {
			ricochets[kept++] = shot;
		}
	}
	ricochets.resize(kept);
}

// 命中した位置から、体の縁が近い敵を探す。同距離なら番号の小さい方を選ぶ。
int Battle::next_chain_target(const ChainShot &shot, Vec2 center, float range) {
	const Unit &source = units[shot.source];
	const float extent = range + prepare_projectile_grid();
	const int left = std::clamp((int)std::floor(center.x - extent), 0, W - 1);
	const int right = std::clamp((int)std::floor(center.x + extent), 0, W - 1);
	const int top = std::clamp((int)std::floor(center.y - extent), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(center.y + extent), 0, H - 1);
	const auto hit_end = shot.hit_ids.begin() + shot.hop_index + 1;
	std::pair<float, int> best{range, std::numeric_limits<int>::max()};
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (!target.alive || target.team == source.team ||
						(target.fixed && !target.auto_target && !ordered_target(source, target)) ||
						std::find(shot.hit_ids.begin(), hit_end, id) != hit_end) {
					continue;
				}
				const float gap = std::max(0.0f, center.distance_to(target.pos) - target.radius);
				best = std::min(best, {gap, id});
			}
		}
	}
	return best.second == std::numeric_limits<int>::max() ? -1 : best.second;
}

void Battle::advance_chain_shots() {
	size_t kept = 0;
	for (ChainShot shot : chains) {
		Unit &source = units[shot.source];
		Unit &target = units[shot.target];
		if (!target.alive || target.team == source.team) {
			continue;
		}
		if (shot.launched != tick) {
			const ChainDef &def = types[shot.cast_profile < 0 ? source.type : shot.cast_profile].chain;
			const Flight result = fly_toward(shot.pos, shot.left, target, def.speed * dt);
			if (result == Flight::expired) {
				continue;
			}
			if (result == Flight::hit) {
				const Vec2 landing = target.pos;
				attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				if (shot.hop_index >= def.max_hops) {
					continue;
				}
				shot.hit_ids[shot.hop_index] = target.id;
				const int next = next_chain_target(shot, landing, def.hop_range);
				if (next < 0) {
					continue;
				}
				// その敵の位置から次の刻みに飛び始める。着弾を同じ刻みに重ねない。
				shot.target = next;
				shot.launched = tick;
				shot.hop_index++;
				shot.pos = landing;
				shot.left = def.distance;
			}
		}
		chains[kept++] = shot;
	}
	chains.resize(kept);
}

// 溜めの終わりに、固定した円とその刻みの体の位置を比べる。発動者も命中者も番号の順。
void Battle::advance_area_bursts() {
	for (Unit &source : units) {
		const AreaBurstState cast = source.area_burst;
		if (cast.start_tick < 0 || tick < cast.impact_tick) {
			continue;
		}
		const UnitType &type = types[cast.cast_profile < 0 ? source.type : cast.cast_profile];
		const AreaBurstDef &def = type.area_burst;
		const int next_pulse = cast.pulse_index + 1;
		if (next_pulse < def.pulse_count) {
			// 毎回、開始からの時刻を丸める。間隔の丸め誤差を次の回へ持ち越さない。
			const double seconds = def.windup + next_pulse * def.pulse_interval;
			const int offset = (int)std::ceil(seconds * rules.tick_rate - 1e-7);
			source.area_burst.impact_tick = std::max(tick + 1, cast.start_tick + offset);
			source.area_burst.pulse_index = next_pulse;
		} else {
			source.area_burst = {};
			pending_area_bursts--;
		}
		resolve_area_impact(source, cast.cast_profile, cast.center, cast.radius);
	}
}

// 弾は発射時の地点へ飛び、途中では接触せず、穴への着弾は取り消す。
void Battle::advance_arc_shots() {
	size_t kept = 0;
	for (const ArcShot shot : arcs) {
		if (tick < shot.impact_tick) {
			arcs[kept++] = shot;
		} else if (walk[cidx(shot.landing)] != 2) {
			resolve_area_impact(units[shot.source], shot.type, shot.landing, types[shot.type].area_burst.radius);
		}
	}
	arcs.resize(kept);
}

// 技が当たる相手か。敵側（建物を含む全部）には必ず当たる。味方には friendly_fire（0=当たらない 1=味方の建物だけ 2=兵も建物も）に従う。
bool Battle::splash_hits(const Unit &source, const Unit &target, int profile) const {
	if (!target.alive || target.id == source.id) return false;
	if (target.team != source.team) return true;
	const int mode = types[profile < 0 ? source.type : profile].friendly_fire;
	return mode >= 2 || (mode == 1 && target.fixed);
}

// 景観物にはダメージの基準値を渡し、敵への判定は番号順に行う。
void Battle::resolve_area_impact(Unit &source, int profile, Vec2 center, float radius) {
	const UnitType &type = types[profile < 0 ? source.type : profile];
	const float damage = std::max(1.0f, (type.atk + source.add_atk) * source.m_atk);
	impacts.push_back({center, radius, damage, source.id, false, profile});
	if (type.target_enabled) {
		// #1792：技に対象の指定（target）があれば、当てる相手を共通の対象選びで決める。
		//   基準 impact ＝ この当たりの中心。半径を書いていなければ範囲の半径。扇・線の向きは使う人から中心へ。
		//   味方の巻き込みは select_targets の中で splash_hits（friendly_fire）に従う。target の無い技は下の今までの道。
		Vec2 base;
		if (!target_base_point(source, type.target, base, &center)) return;
		const Vec2 toward = center - source.pos;
		std::vector<int> chosen;
		select_targets(source, profile, type.target, base, toward.length_sq() > 0 ? toward : source.facing,
				chosen, nullptr, radius);
		for (int id : chosen) {
			if (units[id].alive) attack(source, units[id], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
		}
		return;
	}
	for (Unit &target : units) {
		if (!splash_hits(source, target, profile)) continue;
		const float extent = radius + target.radius;
		if ((target.pos - center).length_sq() <= extent * extent) {
			attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
		}
	}
}

// 動いた後の区画から円に触れる敵を集め、効果を与える順番をそろえる。
void Battle::area_victims(Unit &source, Vec2 center, float radius, int excluded, std::vector<int> &victims, int profile) {
	const float extent = radius + prepare_projectile_grid();
	const int left = std::clamp((int)std::floor(center.x - extent), 0, W - 1);
	const int right = std::clamp((int)std::floor(center.x + extent), 0, W - 1);
	const int top = std::clamp((int)std::floor(center.y - extent), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(center.y + extent), 0, H - 1);
	victims.clear();
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (id == excluded) continue;
				// profile が SPLASH_SEARCH のときは次の相手を探すだけなので、従来どおり敵だけ・狙わない建物は除く。
				if (profile == SPLASH_SEARCH ? (!target.alive || target.team == source.team ||
						(target.fixed && !target.auto_target && !ordered_target(source, target)))
						: !splash_hits(source, target, profile)) {
					continue;
				}
				const float edge = radius + target.radius;
				if ((target.pos - center).length_sq() <= edge * edge) {
					victims.push_back(id);
				}
			}
		}
	}
	std::sort(victims.begin(), victims.end());
}

// 設置技は中心を固定する。周回技は移動後の術者を基準に、発動からの時間で中心を決める。
void Battle::advance_ground_fields() {
	size_t kept = 0;
	std::vector<int> victims;
	std::vector<GroundField> expired;
	for (GroundField field : fields) {
		Unit &source = units[field.source];
		const bool orbiting = field.def.is_orbiting();
		if (orbiting) {
			if (!source.alive) continue;
			constexpr double TAU = 6.28318530717958647692;
			const double angle = TAU * (tick - field.start_tick) / (field.def.orbit_period * rules.tick_rate);
			const Vec2 offset(static_cast<float>(std::cos(angle)), static_cast<float>(std::sin(angle)));
			field.center = source.pos + offset * field.def.orbit_radius;
		}
		const bool in_bounds = !orbiting || in_map(field.center);
		if (tick >= field.expire_tick) {
			if (field.def.next_profile >= 0 && in_bounds) expired.push_back(field);
			continue;
		}
		const bool pulse = tick == field.next_tick;
		if (pulse) {
			const double elapsed = ++field.pulse_index * field.def.interval;
			field.next_tick = std::max(tick + 1, field.start_tick + ground_field_ticks(elapsed, rules.tick_rate));
		}
		if (pulse && in_bounds) {
			const float radius = field.def.radius;
			area_victims(source, field.center, radius, -1, victims, field.cast_profile);
			const float power = std::max(1.0f, (types[field.cast_profile < 0 ? source.type : field.cast_profile].atk + source.add_atk) * source.m_atk * field.def.atk_factor);
			impacts.push_back({field.center, radius, power});
			for (int id : victims) {
				const int flags = field.effect_override == GROUND_FIELD_SOURCE_EFFECT ? 0 :
						HIT_IMPACT_FIELD | (field.range_end ? HIT_RANGE_END_FIELD : 0)
						| (field.in_flight ? HIT_FLIGHT_FIELD : 0)
						| ((field.option_slot + 1) << HOMING_CHILD_SLOT_SHIFT)
						| ((field.chain_option + 1) << HOMING_CHAIN_SLOT_SHIFT);
				attack(source, units[id], true, field.def.atk_factor, flags, field.effect_override, field.cast_profile);
			}
		}
		fields[kept++] = field;
	}
	fields.resize(kept);
	if (!expired.empty()) {
		// 後から足した設置技は次の刻みから判定する。消える技と同じ配列を走査中には変更しない。
		int child_count = (int)std::count_if(shots.begin(), shots.end(), [](const HomingShot &entry) {
			return entry.child_type >= 0;
		});
		std::vector<HomingShot> children;
		for (const GroundField &field : expired) {
			const Unit &source = units[field.source];
			emit_homing_chain(field.source, field.cast_profile < 0 ? source.type : field.cast_profile,
					-1, field.center, field.def.next_profile, 1, 0, field.followup_power, child_count, children, victims, field.cast_profile);
		}
		shots.insert(shots.end(), children.begin(), children.end());
	}
}

// この刻みの攻撃で傷ついた兵も対象にする。治った相手は次の回復者が選び直す。
void Battle::resolve_ally_heals(const SkillCastGate &casts) {
	std::array<std::vector<Unit *>, 3> wounded;
	for (Unit &u : units) {
		if (u.alive && !u.fixed && u.team >= 0 && u.team < (int)wounded.size() && u.hp < u.max_hp) {
			wounded[u.team].push_back(&u);
		}
	}
	for (Unit &caster : units) {
		const ScriptedCast *order = scripted_casts.empty() ? nullptr : scripted_cast(caster.id);
		const int profile = order ? order->profile : -1;
		const UnitType &type = types[profile < 0 ? caster.type : profile];
		if (order && (caster.volley.active() || caster.strike.start_tick >= 0 ||
				caster.area_burst.start_tick >= 0 || caster.summon_start >= 0)) continue;
		// 原作式の回復（#1494）：命令で出す技ではないときだけ、別の決まりで選ぶ。
		if (!order && caster.alive && !caster.fixed && caster.team >= 0 && caster.team < (int)wounded.size()) {
			if (const ClassicPart *heal = classic_heal_part(type)) {
				if (skill_ready(caster) && !vt_walking(caster)) resolve_classic_heal(caster, type, *heal, wounded[caster.team], casts);
				continue;
			}
		}
		if (type.ally_heal_amount <= 0 || !caster.alive || caster.fixed || !skill_ready(caster, profile) ||
				caster.team < 0 || caster.team >= (int)wounded.size()) {
			continue;
		}
		if (!order && vt_walking(caster)) continue;   // 新方式：歩いている間は技を始めない
		if (type.target_enabled) {
			// #1792：target の欄を書いた回復は、書いたとおりに共通の対象選びで選ぶ（下の「傷の一番大きい1人」は使わない）。
			resolve_target_heal(caster, profile, type, order, casts);
			continue;
		}
		const float reach = std::max(0.0f, type.reach + caster.m_range);
		Unit *best = nullptr;
		float best_loss = 0, best_gap = 0;
		for (Unit *target : wounded[caster.team]) {
			if (order && target->id != order->target) continue;
			const float loss = target->max_hp - target->hp;
			if (loss <= 0 || loss < best_loss) {
				continue;
			}
			const float gap = std::max(0.0f, caster.pos.distance_to(target->pos) - caster.radius - target->radius);
			if (gap > reach || (loss == best_loss && gap >= best_gap)) {
				continue;
			}
			// 傷・距離が同じときは、先に出た番号の小さい兵をそのまま使う。
			best = target;
			best_loss = loss;
			best_gap = gap;
		}
		if (best == nullptr || !casts.permits(caster, best, tick, profile)) {
			continue;
		}
		const float before = best->hp;
		// 新方式で str を書いた回復の技は A × pct ÷ 100（守りは引かない）。それ以外は今の量。
		const float amount = rules.vt.enabled && type.vt.str_type != VT_STR_NONE ?
				vt_strength(caster, type) : type.ally_heal_amount;
		best->hp = std::min(best->max_hp, before + amount);
		const float recovered = best->hp - before;
		if (recovered <= 0) {
			continue;
		}
		const Vec2 direction = best->pos - caster.pos;
		if (direction.length_sq() > 0) {
			caster.facing = direction.normalized();
		}
		spend_skill(caster, type.cooldown * caster.m_cooldown);
		vt_spend_mp(caster, type);
		note_cast(caster, best->id, profile < 0 ? caster.type : profile);
		events.push_back({EV_HEAL, caster.id, best->id, 0, recovered, profile});
	}
}

// #1792：target の欄を書いた回復の技。選び方は書いたとおり（pick "hurt" でも傷の無い人は候補に残る）で、
//   選んだ人のうち傷のある人だけを回復する。1人も回復できなければ技を使わない（待ち時間・魔力を減らさない）。
//   射程（半径を書かないとき）は今までの回復と違い、使う人の体の半径を足さずに測る（共通の対象選びの決まり）。
bool Battle::resolve_target_heal(Unit &caster, int profile, const UnitType &type, const ScriptedCast *order,
		const SkillCastGate &casts) {
	Vec2 center;
	if (!target_base_point(caster, type.target, center)) return false;
	std::vector<int> chosen;
	select_targets(caster, profile, type.target, center, caster.facing, chosen, nullptr);
	if (order && order->target >= 0) {
		// 指定技で相手を指定したときは、選ばれた中にその人がいればその人だけ（補助の技と同じ）。
		const bool listed = std::find(chosen.begin(), chosen.end(), order->target) != chosen.end();
		chosen.assign(listed ? 1 : 0, order->target);
	}
	// 建物は回復しない（今までの回復と同じ）。傷の無い人は回復しても変わらないので除く。
	chosen.erase(std::remove_if(chosen.begin(), chosen.end(), [this](int id) {
		const Unit &u = units[id];
		return !u.alive || u.fixed || !(u.hp < u.max_hp);
	}), chosen.end());
	if (chosen.empty() || !casts.permits(caster, &units[chosen[0]], tick, profile)) return false;
	const float amount = rules.vt.enabled && type.vt.str_type != VT_STR_NONE ?
			vt_strength(caster, type) : type.ally_heal_amount;
	int first = -1;
	for (int id : chosen) {
		Unit &target = units[id];
		const float before = target.hp;
		target.hp = std::min(target.max_hp, before + amount);
		const float recovered = target.hp - before;
		if (recovered <= 0) continue;
		if (first < 0) {
			first = id;
			note_cast(caster, id, profile < 0 ? caster.type : profile);
		}
		events.push_back({EV_HEAL, caster.id, id, 0, recovered, profile});
	}
	if (first < 0) return false;
	if (first != caster.id) {
		const Vec2 direction = units[first].pos - caster.pos;
		if (direction.length_sq() > 0) caster.facing = direction.normalized();
	}
	spend_skill(caster, type.cooldown * caster.m_cooldown);
	vt_spend_mp(caster, type);
	return true;
}

// ---- 対象選び（#1383 成長⑤）：基準 × 形 × 絞り込み × 選び方 ----
// 名前が作品や地図に無いときは、番号の代わりに範囲外の値（-1 以外の負など）が来る。その場合は「当てはまる人がいない」。
bool TargetSpec::valid() const {
	if (!std::isfinite(radius) || !std::isfinite(angle) || !std::isfinite(length) || !std::isfinite(width) ||
			!std::isfinite(hp_below)) return false;
	if (base < TB_SELF || base > TB_MARK || shape < TS_CIRCLE || shape > TS_ALL || side < SIDE_ALLY || side > SIDE_BOTH) return false;
	if (roles <= 0 || roles > (ROLE_LEADER | ROLE_TROOP | ROLE_BUILDING)) return false;
	if (pick < PICK_ALL || pick > PICK_LUA || count < 1 || count > TARGET_COUNT_MAX) return false;
	if (radius != 0 && (radius < 0.05f || radius > 64)) return false;
	if (angle < 1 || angle > 360) return false;
	if (shape == TS_LINE && (length < 0.05f || length > 64 || width < 0.05f || width > 16)) return false;
	return hp_below <= 100;
}

int Battle::add_target_mark(const TargetMark &m) {
	if ((m.shape != 0 && m.shape != 1) || !std::isfinite(m.point.x) || !std::isfinite(m.point.y)) return -1;
	TargetMark mark = m;
	if (mark.shape == 1) {
		if (mark.x0 > mark.x1) std::swap(mark.x0, mark.x1);
		if (mark.y0 > mark.y1) std::swap(mark.y0, mark.y1);
	}
	target_marks.push_back(mark);
	return (int)target_marks.size() - 1;
}

bool Battle::set_unit_type_target(int type, const TargetSpec &spec) {
	if (type < 0 || type >= (int)types.size() || !spec.valid()) return false;
	TargetSpec copy = spec;
	for (std::vector<int> *list : {&copy.persons, &copy.types, &copy.origins}) {
		std::sort(list->begin(), list->end());
		list->erase(std::unique(list->begin(), list->end()), list->end());
	}
	types[type].target = std::move(copy);
	types[type].target_enabled = true;
	return true;
}

bool Battle::set_unit_type_ally_buff(int type, const AllyBuffDef &def) {
	if (type < 0 || type >= (int)types.size() || def.effect < -1 || def.effect >= (int)effect_defs.size() ||
			def.stacks < 1 || def.stacks > 16 || !std::isfinite(def.first_delay) || def.first_delay < 0 ||
			def.first_delay > 600) return false;
	types[type].ally_buff = def;
	has_ally_buffers = std::any_of(types.begin(), types.end(), [](const UnitType &t) { return t.ally_buff.enabled; });
	return true;
}

bool Battle::set_unit_person(int unit, int person) {
	if (unit < 0 || unit >= (int)units.size() || person < -1) return false;
	units[unit].person = person;
	return true;
}

static const ActiveEffect *find_active(const Unit &u, int def) {
	auto it = std::lower_bound(u.active.begin(), u.active.end(), def,
			[](const ActiveEffect &a, int d) { return a.def < d; });
	return it != u.active.end() && it->def == def ? &*it : nullptr;
}

bool Battle::buff_missing(const Unit &u, const AllyBuffDef &buff) const {
	if (buff.effect < 0 || buff.effect >= (int)effect_defs.size()) return true;
	const EffectDef &d = effect_defs[buff.effect];
	// 耐性で防がれる人にはかからないので、かかっている人と同じに扱う（毎回同じ人を選び続けない）。
	if (resist_of(u, d) >= 1.0f) return false;
	const ActiveEffect *a = find_active(u, buff.effect);
	if (a == nullptr) return true;
	if (d.stack == 2) return false;
	const int cap = d.stack == 0 ? d.max_stacks : std::min(d.max_stacks, buff.stacks);
	return a->stacks < cap;
}

bool Battle::target_role_ok(const Unit &u, int roles) const {
	if (u.fixed) return (roles & ROLE_BUILDING) != 0;
	const bool leader = u.squad >= 0 && u.squad < (int)squads.size() && squads[u.squad].leader == u.id;
	return (roles & (leader ? ROLE_LEADER : ROLE_TROOP)) != 0;
}

bool Battle::target_base_point(const Unit &caster, const TargetSpec &spec, Vec2 &point, const Vec2 *impact) const {
	switch (spec.base) {
	case TB_SELF:
		point = caster.pos;
		return true;
	case TB_TARGET:
		if (caster.target < 0 || caster.target >= (int)units.size() || !units[caster.target].alive) return false;
		point = units[caster.target].pos;
		return true;
	case TB_PERSON:
		if (spec.base_ref < 0) return false;
		for (const Unit &u : units) {
			if (u.alive && u.person == spec.base_ref) {
				point = u.pos;
				return true;
			}
		}
		return false;
	case TB_MARK: {
		if (spec.base_ref < 0 || spec.base_ref >= (int)target_marks.size()) return false;
		const TargetMark &m = target_marks[spec.base_ref];
		point = m.shape == 0 ? m.point : Vec2((float)(m.x0 + m.x1 + 1) * 0.5f, (float)(m.y0 + m.y1 + 1) * 0.5f);
		return true;
	}
	case TB_IMPACT:
		// 着弾した地点（範囲の当たりの中心、#1792）。当たりの外（補助の技・Lua）では無いので偽。
		if (impact == nullptr) return false;
		point = *impact;
		return true;
	default:
		return false;
	}
}

static bool in_mark_rect(const TargetMark &m, Vec2 p) {
	const int x = (int)std::floor(p.x), y = (int)std::floor(p.y);
	return x >= m.x0 && x <= m.x1 && y >= m.y0 && y <= m.y1;
}

// 決まった処理順：番号順に候補を集め → 形で絞り → 値で並べ（同じ値は番号順）→ 先頭から選ぶ。
void Battle::select_targets(const Unit &caster, int profile, const TargetSpec &spec,
		Vec2 center, Vec2 direction, std::vector<int> &out, const TargetPickHandler *lua, float default_radius) {
	out.clear();
	const UnitType &type = types[profile < 0 ? caster.type : profile];
	const float radius = spec.radius > 0 ? spec.radius
			: default_radius >= 0 ? default_radius : std::max(0.0f, type.reach + caster.m_range);
	const Vec2 dir = direction.length_sq() > 0 ? direction.normalized() : Vec2(1, 0);
	const auto rect_mark = [this](int index) -> const TargetMark * {
		return index >= 0 && index < (int)target_marks.size() && target_marks[index].shape == 1 ? &target_marks[index] : nullptr;
	};
	const TargetMark *area = spec.shape == TS_AREA ? rect_mark(spec.area) : nullptr;
	if (spec.shape == TS_AREA && area == nullptr) return;
	const TargetMark *filter = spec.in_area == -1 ? nullptr : rect_mark(spec.in_area);
	if (spec.in_area != -1 && filter == nullptr) return;
	int same_origin = -1;
	if (spec.same_origin_of != -1) {
		// 同じ人物の絞り込み：番号が無い・その人に元の人材が無いなら誰も選ばない。
		if (spec.same_origin_of < 0 || spec.same_origin_of >= (int)units.size()) return;
		same_origin = units[spec.same_origin_of].origin;
		if (same_origin < 0) return;
	}
	const bool fan_limited = spec.shape == TS_FAN && spec.angle < 360;
	const float cos_half = fan_limited ? std::cos(spec.angle * 0.5f * 3.14159265358979f / 180.0f) : -1.0f;
	for (const Unit &u : units) {
		if (!u.alive) continue;
		if (u.id == caster.id && !spec.include_self) continue;
		if (spec.side == SIDE_ALLY && u.team != caster.team) continue;
		// 敵を選ぶときの味方の巻き込みは技の friendly_fire（splash_hits と同じ規則）。
		if (spec.side == SIDE_ENEMY && u.team == caster.team && !splash_hits(caster, u, profile)) continue;
		if (u.team != caster.team && untargetable(u)) continue;   // 狙われない（召喚 SA）：相手の陣営からは選ばない
		if (!spec.origins.empty() && (u.origin < 0 || !std::binary_search(spec.origins.begin(), spec.origins.end(), u.origin))) continue;
		if (same_origin >= 0 && (u.origin != same_origin || u.id == spec.same_origin_of)) continue;
		if (!target_role_ok(u, spec.roles)) continue;
		if (!spec.persons.empty() && (u.person < 0 || !std::binary_search(spec.persons.begin(), spec.persons.end(), u.person))) continue;
		if (!spec.types.empty() && !std::binary_search(spec.types.begin(), spec.types.end(), u.type)) continue;
		if (filter != nullptr && !in_mark_rect(*filter, u.pos)) continue;
		if (spec.with_status != -1 && find_active(u, spec.with_status) == nullptr) continue;
		if (spec.without_status < -1) return; // 名前の無い状態（打ち間違い）は誰も選ばない（with_status と同じ扱い）
		if (spec.without_status != -1 && find_active(u, spec.without_status) != nullptr) continue;
		if (spec.skip_affected && !buff_missing(u, type.ally_buff)) continue;
		if (spec.hp_below >= 0 && !(u.hp * 100.0f <= spec.hp_below * u.max_hp)) continue;
		const Vec2 v = u.pos - center;
		if (spec.shape == TS_CIRCLE || spec.shape == TS_FAN) {
			const float extent = radius + u.radius;
			if (v.length_sq() > extent * extent) continue;
			if (fan_limited && v.length_sq() > 0) {
				// 角度ちょうどの人を入れるため、ごく小さい許しを持たせる。
				const float len = v.length();
				if (v.x * dir.x + v.y * dir.y + 1e-5f * len < cos_half * len) continue;
			}
		} else if (spec.shape == TS_LINE) {
			const float along = v.x * dir.x + v.y * dir.y;
			if (along < 0 || along > spec.length) continue;
			if (std::abs(v.x * dir.y - v.y * dir.x) > spec.width * 0.5f + u.radius) continue;
		} else if (spec.shape == TS_AREA) {
			if (!in_mark_rect(*area, u.pos)) continue;
		}
		out.push_back(u.id);
	}
	const int count = std::clamp(spec.count, 1, TARGET_COUNT_MAX);
	switch (spec.pick) {
	case PICK_NEAREST:
	case PICK_HP_LOW:
	case PICK_HURT: {
		struct Row { float a, b; int id; };
		std::vector<Row> rows;
		rows.reserve(out.size());
		const float own = spec.base == TB_SELF ? caster.radius : 0.0f;
		for (int id : out) {
			const Unit &u = units[id];
			const Vec2 v = u.pos - center;
			if (spec.pick == PICK_NEAREST) rows.push_back({v.length_sq(), 0, id});
			else if (spec.pick == PICK_HP_LOW) rows.push_back({u.hp / u.max_hp, 0, id});
			// 今の回復と同じ並び：減った量の多い順 → 体の縁どうしの隙間の小さい順。
			else rows.push_back({-(u.max_hp - u.hp), std::max(0.0f, v.length() - own - u.radius), id});
		}
		std::sort(rows.begin(), rows.end(), [](const Row &x, const Row &y) {
			if (x.a != y.a) return x.a < y.a;
			if (x.b != y.b) return x.b < y.b;
			return x.id < y.id;
		});
		out.clear();
		for (size_t i = 0; i < rows.size() && (int)i < count; i++) out.push_back(rows[i].id);
		break;
	}
	case PICK_RANDOM: {
		if ((int)out.size() <= count) break;   // 足りるときは乱数を使わない
		const uint32_t n = (uint32_t)out.size();
		for (uint32_t i = 0; i < (uint32_t)count; i++) {
			const uint32_t j = i + (uint32_t)((uint64_t(rng.next_u32()) * (n - i)) >> 32);
			std::swap(out[i], out[j]);
		}
		out.resize(count);
		break;
	}
	case PICK_LUA: {
		if (lua == nullptr || !*lua) {
			out.clear();
			break;
		}
		if ((int)out.size() > TARGET_LUA_CANDIDATES_MAX) {
			std::vector<std::pair<float, int>> near;
			near.reserve(out.size());
			for (int id : out) near.push_back({(units[id].pos - center).length_sq(), id});
			std::sort(near.begin(), near.end());
			near.resize(TARGET_LUA_CANDIDATES_MAX);
			out.clear();
			for (const auto &entry : near) out.push_back(entry.second);
			std::sort(out.begin(), out.end());
		}
		std::vector<TargetPickRow> rows;
		rows.reserve(out.size());
		for (int id : out) {
			const Unit &u = units[id];
			rows.push_back({id, u.hp, u.max_hp, (u.pos - center).length(), !u.fixed && target_role_ok(u, ROLE_LEADER), u.person, u.type});
		}
		const std::vector<int> returned = (*lua)(caster, profile < 0 ? caster.type : profile, rows);
		std::vector<int> kept;
		for (int id : returned) {
			if ((int)kept.size() >= count) break;
			if (!std::binary_search(out.begin(), out.end(), id) || std::find(kept.begin(), kept.end(), id) != kept.end()) continue;
			kept.push_back(id);
		}
		out = std::move(kept);
		break;
	}
	default:
		break;   // PICK_ALL：番号順の全員
	}
}

std::vector<int> Battle::select_for_script(int caster, const TargetSpec &spec) {
	std::vector<int> out;
	if (caster < 0 || caster >= (int)units.size() || spec.pick == PICK_LUA || !spec.valid()) return out;
	TargetSpec sorted = spec;
	std::sort(sorted.persons.begin(), sorted.persons.end());
	std::sort(sorted.types.begin(), sorted.types.end());
	std::sort(sorted.origins.begin(), sorted.origins.end());
	const Unit &u = units[caster];
	Vec2 center;
	if (!target_base_point(u, sorted, center)) return out;
	select_targets(u, -1, sorted, center, u.facing, out, nullptr);
	return out;
}

// 回復の後に、補助の技を番号順に使う。先にかけた結果は後の人の選びに見える。
void Battle::resolve_ally_buffs(const SkillCastGate &casts, const TargetPickHandler *picks) {
	std::vector<int> chosen;
	for (Unit &caster : units) {
		const ScriptedCast *order = scripted_casts.empty() ? nullptr : scripted_cast(caster.id);
		const int profile = order ? order->profile : -1;
		const UnitType &type = types[profile < 0 ? caster.type : profile];
		if (!type.ally_buff.enabled || !caster.alive || caster.fixed || !skill_ready(caster, profile)) continue;
		if (!order && vt_walking(caster)) continue;   // 新方式：歩いている間は技を始めない
		if (order ? (caster.volley.active() || caster.strike.start_tick >= 0 ||
				caster.area_burst.start_tick >= 0 || caster.summon_start >= 0) : tick < caster.next_search) continue;
		Vec2 center;
		if (!target_base_point(caster, type.target, center)) {
			caster.next_search = tick + rules.retarget_interval_ticks;
			continue;
		}
		select_targets(caster, profile, type.target, center, caster.facing, chosen, picks);
		if (order && order->target >= 0) {
			// 回復と同じく、指定技で相手を指定したときはその人だけにかける。
			const bool listed = std::find(chosen.begin(), chosen.end(), order->target) != chosen.end();
			chosen.assign(listed ? 1 : 0, order->target);
		}
		bool ready = !chosen.empty();
		if (ready && type.ally_buff.cast_when_missing) {
			ready = std::any_of(chosen.begin(), chosen.end(), [&](int id) { return buff_missing(units[id], type.ally_buff); });
		}
		if (!ready || !casts.permits(caster, &units[chosen[0]], tick, profile)) {
			// 毎刻みの全員なめを避ける。待ち時間は減らさない。
			caster.next_search = tick + rules.retarget_interval_ticks;
			continue;
		}
		note_cast(caster, chosen[0], profile < 0 ? caster.type : profile);
		for (int id : chosen) {
			add_stacks(units[id], type.ally_buff.effect, type.ally_buff.stacks, false);
			events.push_back({EV_BUFF, caster.id, id, 0, (float)type.ally_buff.stacks, profile});
		}
		spend_skill(caster, type.cooldown * caster.m_cooldown);
		vt_spend_mp(caster, type);
		if (chosen.size() == 1 && chosen[0] != caster.id) {
			const Vec2 direction = units[chosen[0]].pos - caster.pos;
			if (direction.length_sq() > 0) caster.facing = direction.normalized();
		}
	}
}

// 呼び出す場所は近い四角い輪から行・列の順に見て、地面のないマスと体が重なる場所を避ける。
std::vector<Vec2> Battle::summon_positions(const Unit &source, const UnitType &child, int count) const {
	return summon_positions_at(source.pos, source.team, child, count);
}

// center のまわり（1〜3マスの輪）の、空いていて歩ける所を count 個まで。team の敵の門の上には置かない（原作式の召喚 #1583）。
std::vector<Vec2> Battle::summon_positions_at(Vec2 center, int team, const UnitType &child, int count) const {
	std::vector<std::pair<Vec2, float>> found;
	summon_spots(center, team, child, count, found);
	std::vector<Vec2> spots;
	spots.reserve(found.size());
	for (const auto &spot : found) spots.push_back(spot.first);
	return spots;
}

// center のまわりで探す（召喚 SA で中心を使い手以外にできるように分けた。探し方は前と同じ）。
// 先に決めた場所とは、半径の和より近いと重なりとみなす（同じ型どうしなら前と同じ 2×半径）。
int Battle::summon_spots(Vec2 center, int team, const UnitType &child, int count,
		std::vector<std::pair<Vec2, float>> &spots) const {
	int added = 0;
	if (count <= 0) return 0;
	const int cx = (int)std::floor(center.x), cy = (int)std::floor(center.y);
	const int mt = child.fly ? 1 : (layer(child.mt) != nullptr ? child.mt : 0);
	for (int ring = 1; ring <= 3; ring++) {
		for (int y = std::max(0, cy - ring); y <= std::min(H - 1, cy + ring); y++) {
			for (int x = std::max(0, cx - ring); x <= std::min(W - 1, cx + ring); x++) {
				if (std::max(std::abs(x - cx), std::abs(y - cy)) != ring) {
					continue;
				}
				const int cell = y * W + x;
				if (walk[cell] == 2 || !walkable(cell, mt) ||
						(!child.fly && cell < (int)gate_team.size() && gate_team[cell] >= 0 && gate_team[cell] != team)) {
					continue;
				}
				const Vec2 p(x + 0.5f, y + 0.5f);
				const bool occupied = std::any_of(units.begin(), units.end(), [&](const Unit &u) {
					const float radius = u.radius + child.radius;
					return u.alive && (u.pos - p).length_sq() < radius * radius;
				});
				if (occupied || std::any_of(spots.begin(), spots.end(), [&](const std::pair<Vec2, float> &spot) {
						const float radius = spot.second + child.radius;
						return (spot.first - p).length_sq() < radius * radius;
					})) {
					continue;
				}
				spots.push_back({p, child.radius});
				if (++added == count) {
					return added;
				}
			}
		}
	}
	return added;
}

// 全員が動き終わってから番号順に部隊を加える。出た兵は次の刻みから行動する。
void Battle::resolve_summon_waves() {
	const size_t initial_count = units.size();
	for (size_t id = 0; id < initial_count; id++) {
		Unit &source = units[id];
		if (source.summon_start < 0 || tick < source.summon_due) {
			continue;
		}
		source.summon_start = source.summon_due = -1;
		pending_summons--;
		const int profile = source.summon_profile;
		const SummonWave &wave = types[profile < 0 ? source.type : profile].summon_wave;
		source.summon_profile = -1;
		if (wave.deferred) {
			// 召喚 SA：出すのは GDScript（summon_units）。数の計算もそちらで行う。
			Event due;
			due.type = EV_SUMMON_DUE;
			due.a = source.id;
			due.cast_profile = profile < 0 ? source.type : profile;
			events.push_back(due);
			continue;
		}
		const int count = std::min(wave.count, wave.alive_cap - source.summon_alive);
		if (count <= 0 || wave.unit_type >= (int)types.size()) {
			continue;
		}
		const std::vector<Vec2> spots = summon_positions(source, types[wave.unit_type], count);
		if (spots.empty()) {
			continue;
		}
		const std::vector<Vec2> slots = formation((int)spots.size() - 1);
		Squad summoned;
		summoned.id = (int)squads.size();
		summoned.team = source.team;
		summoned.facing = source.facing;
		source.summon_alive += (int)spots.size();
		squads.push_back(summoned);
		Squad &squad = squads.back();
		for (size_t i = 0; i < spots.size(); i++) {
			const int unit = add_unit(squad, wave.unit_type, spots[i], (int)id);
			Unit &child = units[unit];
			child.summon_source_profile = profile;
			child.h = hts[cidx(child.pos)];
			child.effects = effects_at(child.pos, child.fly);
			if (i == 0) {
				squad.leader = unit;
			} else {
				child.slot = slots[i - 1];
			}
		}
	}
	if (units.size() != initial_count) {
		next.resize(units.size(), -1);
	}
}

// 光線の発射点のずれを、人材・地点の両方の射程に含める。
bool Battle::beam_reaches(const Unit &source, const UnitType &type, Vec2 point, float radius) const {
	const Vec2 delta = point - source.pos;
	const Vec2 heading = delta.length_sq() > 0 ? delta.normalized() : source.facing;
	const InstantBeam beam = make_instant_beam(source, type, heading);
	const Vec2 shift = beam.origin - source.pos;
	const double end = shift.x * beam.direction.x + shift.y * beam.direction.y + beam.distance + beam.width * 0.5;
	return beam.distance > 0 && delta.length() - radius <= end;
}

bool Battle::can_aim_at(const Unit &source, Vec2 point, int profile) const {
	if (!in_map(point)) return false;
	const UnitType &type = types[profile < 0 ? source.type : profile];
	if (!type.ranged || type.homing.speed > 0 || type.chain.speed > 0) return false;
	const bool straight = type.piercing.speed > 0 || type.ricochet.speed > 0;
	if (!straight && type.instant_beam.width > 0) return beam_reaches(source, type, point, 0);
	if (!straight && type.area_burst.windup <= 0 && type.ground_field.duration <= 0) return false;
	const int height_difference = std::max(0, source.h - hts[cidx(point)]);
	const float reach = type.reach + source.m_range + rules.ranged_range_per_step * (float)height_difference;
	return source.pos.distance_to(point) - source.radius <= reach;
}

bool Battle::can_attack(const Unit &u, const Unit &o, float reach_bonus, bool current_height, int profile) const {
	const UnitType &t = types[profile < 0 ? u.type : profile];
	if (t.instant_beam.width > 0) return beam_reaches(u, t, o.pos, o.radius);
	float gap = u.pos.distance_to(o.pos) - u.radius - o.radius;
	const int dh = current_height ? hts[cidx(u.pos)] - hts[cidx(o.pos)] : u.h - o.h;
	float reach = t.reach + u.m_range + reach_bonus;
	if (t.ranged) {
		reach += rules.ranged_range_per_step * (float)std::max(0, dh);
	} else if (!o.fixed && std::abs(dh) > rules.melee_max_height_diff) {
		return false;   // 建物（城壁など）は根元を叩けるので、高さの差を見ない
	}
	return gap <= reach;
}

void Battle::attack(Unit &u, Unit &o, bool impact_only, float atk_factor, int extra_flags, int effect_override, int profile) {
	const UnitType &t = types[profile < 0 ? u.type : profile];
	const UnitType &ot = types[o.type];
	int dh = std::clamp(u.h - o.h, 0, rules.high_ground_damage_max_steps);
	float high = 1.0f + rules.high_ground_damage_per_step * (float)dh;
	float dmg;
	if (rules.vt.enabled) {
		// 新方式（BATTLE-VT-COMBAT.md §3・§3.2）：原作の式の後に、Ex の高い所の補正を掛ける。
		dmg = vt_damage(u, o, t, atk_factor) * high;
	} else {
		// 旧方式：式も乱数を引く回数も変えない。
		float base = std::max(1.0f, (t.atk + u.add_atk) * u.m_atk * atk_factor - (ot.def + o.add_def + o.m_def));
		float r = rules.damage_random;
		dmg = base * high * (1.0f + rng.range(-r, r));
	}
	o.hp -= dmg;
	Event e;
	e.type = EV_HIT;
	e.a = u.id;
	e.b = o.id;
	e.flags = (t.ranged ? 1 : 0) | (dh > 0 ? 2 : 0) | (impact_only ? HIT_IMPACT_ONLY : 0) | extra_flags;
	e.value = dmg;
	e.cast_profile = profile;
	events.push_back(e);
	const int effect = effect_override == GROUND_FIELD_SOURCE_EFFECT ? t.on_hit_effect : effect_override;
	if (o.hp <= 0.0f) {
		kill(o);
	} else if (effect >= 0 && (extra_flags & HIT_SECONDARY) == 0 && o.alive && !o.fixed && o.team != u.team) {
		// 確実に命中した直接攻撃なので、地面の効果の飛行免除や追加の乱数は使わない。
		add_stacks(o, effect, 1, false);
	}
	// 新方式：技の add（状態異常・吸血・魔吸・即死）を掛ける（§5、段階④）。旧方式は何もしない（乱数も引かない）。
	if (rules.vt.enabled && !t.vt.add_kind.empty() && (extra_flags & HIT_SECONDARY) == 0 && o.alive && !o.fixed
			&& o.team != u.team) {
		vt_apply_status(u, o, t);
	}
}

// 状態異常の掛かり方（§5、段階④。解析の要約が正、細部は §5 の式）。乱数の順：
//   発動確率（add_per が 100 未満のときだけ 1 回）→ 状態ごとに［耐性の α² の判定（α が 1 以上・即死以外）→
//   量の乱数 2 回（攻め側・受け側）→ 即死だけ 0〜10 の乱数］。
// 量 = 攻め側の dext × 修正値(α) × 乱数(status_min〜max) − 受け側の dext × 乱数(status_guard_min〜max)。0 以下は何もしない。
void Battle::vt_apply_status(Unit &u, Unit &o, const UnitType &t) {
	const Rules::Vt &v = rules.vt;
	const VtStats &s = t.vt;
	if (s.add_per < 100.0f && (float)vt_roll(100) >= s.add_per) return;
	const UnitType &ot = types[o.type];
	const float attacker_dext = types[u.type].vt.dext, target_dext = ot.vt.dext;
	for (size_t k = 0; k < s.add_kind.size(); k++) {
		const int kind = s.add_kind[k];
		const int alpha = std::clamp(ot.vt.consti_of(k < s.add_attr.size() ? s.add_attr[k] : -1), 0, VT_CONSTI_MAX);
		if (alpha >= VT_CONSTI_MAX) continue;   // α＝10 は掛からない
		if (kind != VT_ST_DEATH && alpha > 0 && vt_roll(100) < alpha * alpha) continue;
		const float c1 = rng.range(v.status_min, v.status_max);
		const float c2 = rng.range(v.status_guard_min, v.status_guard_max);
		const float amount = attacker_dext * v.status_rate[alpha] * c1 - target_dext * c2;
		if (!(amount > 0.0f)) continue;
		if (kind >= 0 && kind < VT_STATUS_COUNT) {
			float &value = o.vt_status[kind];
			value = std::max(v.status_floor, value - amount);
			if (value < 0.0f) vt_hold_effect(o, v.status_effect[kind]);
		} else if (kind == VT_ST_SUCK) {
			// 吸血：量だけ受け側の体力を奪い、攻め側の体力に足す（最大まで）。
			const float taken = std::min(amount, std::max(0.0f, o.hp));
			o.hp -= taken;
			events.push_back({EV_EFFECT, -1, o.id, 0, -taken, -1});
			if (u.alive && u.hp < u.max_hp) {
				const float gained = std::min(taken, u.max_hp - u.hp);
				u.hp += gained;
				events.push_back({EV_EFFECT, -1, u.id, 0, gained, -1});
			}
			if (o.hp <= 0.0f) {
				kill(o);
				return;
			}
		} else if (kind == VT_ST_MAGSUCK) {
			// 魔吸：量だけ受け側の魔力を奪い、攻め側の魔力に足す（最大まで）。
			const float taken = std::min(amount, std::max(0.0f, o.vt_mp));
			o.vt_mp -= taken;
			if (u.alive) u.vt_mp = std::min(std::max(0.0f, types[u.type].vt.mp), u.vt_mp + taken);
		} else if (kind == VT_ST_DEATH) {
			// 即死：量が境目を超え、0〜10 の乱数が耐性の段階以上なら倒す。
			if (amount > v.death_threshold && vt_roll(VT_CONSTI_MAX + 1) >= alpha) {
				events.push_back({EV_EFFECT, -1, o.id, 0, -o.hp, -1});
				o.hp = 0.0f;
				kill(o);
				return;
			}
		}
	}
}

// 原作式の技の当たりで状態を掛ける（#1894。原作 0x55119B〜0x55147A、本体 0x578B70）。乱数の順：
//   add_per（いつも1回）→［add2 から1つなら候補の乱数］→ 候補ごとに［耐性 r の r² の判定 → 量の乱数2回 →（即死なら 0〜9）］。
// 差 = round(攻め側 dext × 修正値(r) × 乱数) − round(受け側 dext × 乱数)。10 を超えたときだけ掛ける（原作の境目）。
void Battle::classic_apply_status(Unit &u, Unit &o, const ClassicPart &p, float dmg) {
	if (!rules.vt.enabled || p.add_kind.empty() || !o.alive || o.fixed) return;
	const Rules::Vt &v = rules.vt;
	if (vt_roll(100) >= std::clamp(p.add_per, 0, 100)) return;
	size_t first = 0, last = p.add_kind.size();
	if (p.add_pick == 1 && last > 1) {
		first = (size_t)vt_roll((int)last);
		last = first + 1;
	}
	const UnitType &ot = types[o.type];
	const float attacker_dext = types[u.type].vt.dext, target_dext = ot.vt.dext;
	for (size_t k = first; k < last; k++) {
		const int kind = p.add_kind[k];
		const int r = std::clamp(ot.vt.consti_of(k < p.add_attr.size() ? p.add_attr[k] : -1), 0, VT_CONSTI_MAX);
		if (vt_roll(100) < r * r) continue;   // r＝10 は必ず飛ばす
		const float att = std::floor(attacker_dext * v.status_rate[r] * rng.range(v.status_min, v.status_max) + 0.5f);
		const float def = std::floor(target_dext * rng.range(v.status_guard_min, v.status_guard_max) + 0.5f);
		const float score = att - def;
		if (!(score > 10.0f)) continue;
		if (kind >= 0 && kind < VT_STATUS_COUNT) {
			float &value = o.vt_status[kind];
			value = std::max(v.status_floor, value - score);
			if (value < 0.0f) vt_hold_effect(o, v.status_effect[kind]);
		} else if (kind == VT_ST_SUCK) {
			// 吸血（原作）：撃ち手の体力を max(10, ダメージ) 戻す。相手の体力は減らさない。
			// 戻せる残り（最大体力 × heal_max%、0 は最大体力、負は戻らない）が正の間だけ。戻した量の半分を残りから引く。
			const float hm = types[u.type].vt.heal_max;
			const float limit = hm == 0.0f ? u.max_hp : std::floor(u.max_hp * hm * 0.01f + 0.5f);
			if (u.alive && limit - u.classic_suck_used > 0.0f && u.hp < u.max_hp) {
				const float gained = std::min(std::max(10.0f, dmg), u.max_hp - u.hp);
				u.hp += gained;
				u.classic_suck_used += gained * 0.5f;
				events.push_back({EV_EFFECT, -1, u.id, 0, gained, -1});
			}
		} else if (kind == VT_ST_MAGSUCK) {
			// 魔力吸収（原作）：差の分だけ相手の魔力を減らし、撃ち手に足す。ここは 0 と最大で止める（仮）。
			const float taken = std::min(score, std::max(0.0f, o.vt_mp));
			o.vt_mp -= taken;
			if (u.alive) u.vt_mp = std::min(std::max(0.0f, types[u.type].vt.mp), u.vt_mp + taken);
		} else if (kind == VT_ST_DEATH) {
			// 即死（原作）：差が境目（unit_status_death）を超え、0〜9 の乱数が耐性 r 以上なら倒す。
			if (score > v.death_threshold && vt_roll(10) >= r) {
				events.push_back({EV_EFFECT, -1, o.id, 0, -o.hp, -1});
				o.hp = 0.0f;
				kill(o);
				return;
			}
		}
	}
}

// 掛かっている間は効果を保つ：無ければ1重かけ、消える刻みを「次の間隔の後」より前にしない。
void Battle::vt_hold_effect(Unit &u, int def) {
	if (def < 0 || def >= (int)effect_defs.size()) return;
	const int keep = tick + effect_defs[def].period_ticks + 1;
	auto it = std::find_if(u.active.begin(), u.active.end(), [def](const ActiveEffect &a) { return a.def == def; });
	if (it == u.active.end()) {
		add_stacks(u, def, 1, false);
		it = std::find_if(u.active.begin(), u.active.end(), [def](const ActiveEffect &a) { return a.def == def; });
		if (it != u.active.end()) it->expire_tick = keep;   // 掛け始めは効果の duration ではなく、状態の値で長さを決める
		return;
	}
	it->expire_tick = std::max(it->expire_tick, keep);
}

// 刻みごとに状態の値を 1秒あたり status_recover だけ満タンへ戻す（麻痺・石化の間も戻る）。乱数は引かない。
void Battle::vt_update_status() {
	const Rules::Vt &v = rules.vt;
	const float back = v.status_recover * dt;
	for (Unit &u : units) {
		if (!u.alive || u.fixed) continue;
		for (int k = 0; k < VT_STATUS_COUNT; k++) {
			float &value = u.vt_status[k];
			if (value >= v.status_hp) continue;
			value = std::min(v.status_hp, value + back);
			if (value < 0.0f) vt_hold_effect(u, v.status_effect[k]);
		}
	}
}

// 新方式の「強さ」＝威力の元 × str%（攻撃側の能力は使い手の兵種＋成長の加算）。固定は pct そのもの。
float Battle::vt_strength(const Unit &u, const UnitType &t) const { return vt_strength_of(u, t.vt); }

float Battle::vt_strength_of(const Unit &u, const VtStats &sv) const {
	const UnitType &ct = types[u.type];
	const float attack = ct.atk + u.add_atk, magic = ct.vt.magic, dext = ct.vt.dext;
	const float pct = sv.str_pct / 100.0f;
	switch (sv.str_type) {
		case VT_STR_MAGIC: return magic * pct;
		case VT_STR_ATTACK_MAGIC: {
			if (sv.str_ratio < 0) return (attack + magic) * pct;
			const float ratio = std::clamp(sv.str_ratio, 0.0f, 100.0f) / 100.0f;
			return (attack * ratio + magic * (1.0f - ratio)) * pct;
		}
		case VT_STR_ATTACK_DEXT: return (attack + dext) * pct;
		case VT_STR_MAGIC_DEXT: return (magic + dext) * pct;
		case VT_STR_FIXED: return sv.str_pct;
		default: return attack * pct;   // attack、または書いていない（attack×100%）
	}
}

// 新方式のダメージ（高い所の補正の前）。乱数は c1（攻撃側）→ c2（守り側）の順に2回だけ引く。
// 致死・無効・str 0・固定は乱数を引かない。
// 行動の速さ（§2）。書いていなければ、今の cooldown 秒ごとに技を使える値（境目 ÷ (cooldown × 100)）。
float Battle::vt_action_speed(const UnitType &t) const {
	if (t.vt.action_speed >= 0.0f) return t.vt.action_speed;
	return rules.vt.action_border / (std::max(t.cooldown, dt) * 100.0f);
}

// 行動の回の自然回復（§3.2・§4）：体力に hprec、魔力に mprec を足す（最大まで）。倒れた兵・建物は除く。
// 毒の間は hprec、沈黙の間は mprec を足さない（判定の入口だけ。状態異常は段階④）。乱数は引かない。
void Battle::vt_regen(Unit &u) {
	if (!rules.vt.enabled || !u.alive || u.fixed) return;
	const VtStats &v = types[u.type].vt;
	// 原作式の毒（#1894、原作 0x57BAD8）：行動の回ごとに 最大体力 × poison_per% を減らす（0 で止めて倒れる）。
	if (rules.vt.poison_per > 0.0f && vt_has_status(u, VT_ST_POISON)) {
		const float loss = std::min(u.hp, std::floor(u.max_hp * rules.vt.poison_per * 0.01f));
		if (loss > 0.0f) {
			u.hp -= loss;
			events.push_back({EV_EFFECT, -1, u.id, 0, -loss, -1});
			if (u.hp <= 0.0f) {
				u.hp = 0.0f;
				kill(u);
				return;
			}
		}
	}
	if (v.hprec > 0.0f && u.hp < u.max_hp && !vt_regen_hp_blocked(u)) u.hp = std::min(u.max_hp, u.hp + v.hprec);
	const float mp_max = std::max(0.0f, v.mp);
	if (v.mprec > 0.0f && u.vt_mp < mp_max && !vt_regen_mp_blocked(u)) u.vt_mp = std::min(mp_max, u.vt_mp + v.mprec);
	// 原作式：行動の回ごとに状態の値を戻す（#1894、原作 0x57DF90 の unit_status_rec。満タンで止める）。
	if (rules.vt.status_recover_action > 0.0f) {
		for (int k = 0; k < VT_STATUS_COUNT; k++) {
			float &value = u.vt_status[k];
			if (value < rules.vt.status_hp) value = std::min(rules.vt.status_hp, value + rules.vt.status_recover_action);
		}
	}
}

// 新方式で、移動の命令（ORDER_MOVE）を受けた部隊が歩いている間か。旧方式は常に偽。
bool Battle::vt_walking(const Unit &u) const {
	return rules.vt.enabled && !u.fixed && u.squad >= 0 && u.squad < (int)squads.size() &&
			squads[u.squad].order == ORDER_MOVE;
}

float Battle::vt_damage(const Unit &u, const Unit &o, const UnitType &t, float atk_factor) {
	return vt_damage_of(u, o, t.vt, t.reach, atk_factor);
}

// 技の欄（VtStats）と射程を直接渡す形。原作式の技の部品（#1493）もこれを使う。
float Battle::vt_damage_of(const Unit &u, const Unit &o, const VtStats &sv, float skill_reach, float atk_factor) {
	const Rules::Vt &v = rules.vt;
	const UnitType &ot = types[o.type];
	const int stage = std::clamp(ot.vt.consti_of(sv.attr), 0, VT_CONSTI_MAX);
	if (stage == 0) return v.lethal_damage;
	if (stage == VT_CONSTI_MAX || sv.str_pct == 0) return 0.0f;
	const float rate = v.consti_rate[stage];
	// 遠い相手ほど弱まる：f = clamp((射程 − 距離) ÷ (射程 − adjust), 0, 1)。
	float far = 1.0f;
	if (sv.range_adjust > 0) {
		const float reach = skill_reach + u.m_range;
		if (reach > sv.range_adjust) {
			const float gap = std::max(0.0f, u.pos.distance_to(o.pos) - u.radius - o.radius);
			far = std::clamp((reach - gap) / (reach - sv.range_adjust), 0.0f, 1.0f);
		}
	}
	if (sv.str_type == VT_STR_FIXED) {
		// 固定：round(倍率 × 100)。守りを引かず、最低値もない。
		return (float)std::round((double)(sv.str_pct / 100.0f * rate * atk_factor * 100.0f)) * far;
	}
	const float strength = vt_strength_of(u, sv) * u.m_atk * atk_factor;
	const float defense = ot.def + o.add_def, magdef = ot.vt.magdef;
	float guard;
	switch (sv.str_type) {
		case VT_STR_MAGIC: case VT_STR_MAGIC_DEXT: guard = magdef; break;
		case VT_STR_ATTACK_MAGIC: {
			if (sv.str_ratio < 0) { guard = (defense + magdef) / 2.0f; break; }
			const float ratio = std::clamp(sv.str_ratio, 0.0f, 100.0f) / 100.0f;
			guard = defense * ratio + magdef * (1.0f - ratio);
			break;
		}
		default: guard = defense; break;
	}
	guard += o.m_def;   // 効果・装備の守りの加算
	const float c1 = rng.range(v.damage_min, v.damage_max);
	const float c2 = rng.range(v.damage_min, v.damage_max);
	const double attack_value = std::round((double)(strength * rate * c1));
	float dmg = (float)(attack_value - std::round((double)(c2 * guard))) * far;
	// 潰走中の補正（unit_retreat_damage）は Ex に潰走が無いので使わない。
	return std::max(dmg, v.btl_min_damage);
}

// ---- 効果 ----
bool Battle::set_unit_type_on_hit_effect(int type, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) {
		return false;
	}
	types[type].on_hit_effect = def;
	return true;
}

bool Battle::set_unit_type_chain_effect(int type, int slot, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) return false;
	auto &options = types[type].chain_options;
	if (slot < 0 || slot >= (int)options.size()) return false;
	options[slot].effect = def;
	return true;
}

bool Battle::set_unit_type_homing_child_slot_effect(int type, int slot, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) return false;
	auto &info = types[type];
	if (slot < 0 || slot >= HOMING_CHILD_OPTIONS * 3) return false;
	const int route = slot / HOMING_CHILD_OPTIONS;
	auto &options = route == 0 ? info.homing_child_options : info.terminal_children[route - 1].options;
	slot %= HOMING_CHILD_OPTIONS;
	if (slot < 0 || slot >= (int)options.size()) return false;
	options[slot].effect = def;
	return true;
}

bool Battle::set_unit_type_homing_child_effect(int type, int def) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()
			|| types[type].homing_child.speed <= 0) return false;
	types[type].homing_child_effect = def;
	return true;
}

bool Battle::set_unit_type_field_option_effect(int type, int channel, int slot, int def) {
	if (type < 0 || type >= (int)types.size() || channel < 0 || channel >= 3
			|| def < 0 || def >= (int)effect_defs.size()) return false;
	auto &options = types[type].field_groups[channel].options;
	if (slot < 0 || slot >= (int)options.size()) return false;
	options[slot].effect = def;
	return true;
}

bool Battle::set_unit_type_impact_field_effect(int type, int def, int channel) {
	if (type < 0 || type >= (int)types.size() || def < 0 || def >= (int)effect_defs.size()) {
		return false;
	}
	UnitType &unit_type = types[type];
	const GroundFieldDef &field = channel == 2 ? unit_type.flight_field :
			(channel == 1 ? unit_type.range_end_field : unit_type.impact_field);
	if (field.radius <= 0) return false;
	int &effect = channel == 2 ? unit_type.flight_field_effect :
			(channel == 1 ? unit_type.range_end_field_effect : unit_type.impact_field_effect);
	effect = def;
	return true;
}

void Battle::set_cell_kinds_at(const std::vector<int> &cells, const std::vector<int> &kinds) {
	for (size_t k = 0; k < cells.size() && k < kinds.size(); k++) {
		if (cells[k] >= 0 && cells[k] < (int)cell_kind.size()) {
			cell_kind[cells[k]] = kinds[k];
		}
	}
}

float Battle::resist_of(const Unit &u, const EffectDef &d) const {
	const UnitType &t = types[u.type];
	if (d.resist < 0 || d.resist >= (int)t.resist.size()) {
		return 0.0f;
	}
	return t.resist[d.resist];
}

// 効果を stacks 重かける。ground = 地形・効果範囲から（飛んでいて fly_immune ならかからない）
// permanent（合図 HA）：時間で切れない（expire_tick = EXPIRE_NEVER）。重ねがけでも max のままなので切れない。
void Battle::add_stacks(Unit &u, int def, int stacks, bool ground, bool permanent) {
	if (def < 0 || def >= (int)effect_defs.size() || stacks <= 0) {
		return;
	}
	const EffectDef &d = effect_defs[def];
	if (ground && u.fly && d.fly_immune) {
		return;
	}
	if (resist_of(u, d) >= 1.0f) {
		return;
	}
	int expire = d.duration_ticks > 0 ? tick + d.duration_ticks : tick + d.period_ticks + 1;
	if (permanent) expire = EXPIRE_NEVER;
	size_t k = 0;
	while (k < u.active.size() && u.active[k].def < def) {
		k++;
	}
	if (k < u.active.size() && u.active[k].def == def) {
		ActiveEffect &a = u.active[k];
		if (d.stack == 0) {
			a.stacks = std::min(d.max_stacks, a.stacks + stacks);
		} else if (d.stack == 1) {
			a.stacks = std::max(a.stacks, std::min(d.max_stacks, stacks));
		} else {
			a.stacks = 1;
		}
		a.expire_tick = std::max(a.expire_tick, expire);
		return;
	}
	ActiveEffect a;
	a.def = def;
	a.stacks = d.stack == 2 ? 1 : std::min(d.max_stacks, stacks);
	a.expire_tick = expire;
	a.modifier_applied = false;
	u.active.insert(u.active.begin() + (long)k, a);
}

void Battle::apply_effect(int unit, int def, int stacks, bool permanent) {
	if (unit >= 0 && unit < (int)units.size() && units[unit].alive) {
		add_stacks(units[unit], def, stacks, false, permanent);
	}
}

bool Battle::set_unit_type_notify_cast(int type, bool on) {
	if (type < 0 || type >= (int)types.size()) return false;
	types[type].notify_cast = on;
	return true;
}

bool Battle::set_effect_def_endure(int def, bool on) {
	if (def < 0 || def >= (int)effect_defs.size()) return false;
	effect_defs[def].endure = on;
	return true;
}

bool Battle::set_effect_def_untargetable(int def, bool on) {
	if (def < 0 || def >= (int)effect_defs.size()) return false;
	effect_defs[def].untargetable = on;
	has_untargetable_defs = std::any_of(effect_defs.begin(), effect_defs.end(), [](const EffectDef &d) { return d.untargetable; });
	return true;
}

// ---- 召喚 SA（BATTLE-SUMMON-SKILLS.md §7） ----
bool Battle::untargetable(const Unit &u) const {
	if (!has_untargetable_defs) return false;
	for (const ActiveEffect &a : u.active) {
		if (a.stacks > 0 && a.def >= 0 && a.def < (int)effect_defs.size() && effect_defs[a.def].untargetable) return true;
	}
	return false;
}

bool Battle::leash_allows(const Unit &u, const Unit &o) const {
	if (u.squad < 0 || u.squad >= (int)squads.size()) return true;
	const Squad &sq = squads[u.squad];
	if (sq.leash_unit < 0 || sq.leash_unit >= (int)units.size() || !units[sq.leash_unit].alive) return true;
	const UnitType &t = types[u.type];
	const float reach = std::max(0.0f, t.reach + u.m_range);
	const float limit = sq.leash_radius + reach + o.radius;
	return (o.pos - units[sq.leash_unit].pos).length_sq() <= limit * limit;
}

// 隊長がつないだ先から半径より遠ければ、update_follow と同じ動き方で戻る。つないだ先が倒れたら外す。
bool Battle::update_leash(Squad &sq, const Unit &leader) {
	if (sq.leash_unit < 0 || sq.leash_unit >= (int)units.size() || !units[sq.leash_unit].alive) {
		sq.leash_unit = -1;
		sq.leash_radius = 0;
		return false;
	}
	const Unit &anchor = units[sq.leash_unit];
	if (anchor.id == leader.id) return false;   // 隊長自身につないだときは何もしない
	const Vec2 offset = anchor.pos - leader.pos;
	const float distance = offset.length();
	if (distance <= sq.leash_radius) return false;
	sq.leash_returning = true;
	if (sq.order == ORDER_MOVE && sq.path_tick >= 0 && tick - sq.path_tick < 8) return true;
	const float stop = std::min(1.4f, std::max(0.0f, sq.leash_radius * 0.5f));
	const Vec2 goal = landing(distance > 0 ? anchor.pos - offset * (stop / distance) : anchor.pos, leader.mt);
	if (sq.order != ORDER_MOVE || sq.path_tick < 0 || sq.goal.distance_to(goal) >= 0.8f) {
		sq.order = ORDER_MOVE;
		sq.target_squad = -1;
		sq.has_arrive_facing = false;
		sq.goal = goal;
		make_path(sq, leader);
	}
	return true;
}

int Battle::summon_units(int source, const std::vector<int> &unit_types, Vec2 center, bool join, int team,
		std::vector<int> &out) {
	out.clear();
	if (winner != -1 || source < 0 || source >= (int)units.size() || team < 0 || team > 2
			|| unit_types.empty() || unit_types.size() > 64
			|| !std::isfinite(center.x) || !std::isfinite(center.y) || !in_map(center)) return -1;
	for (int type : unit_types) {
		if (type < 0 || type >= (int)types.size()) return -1;
	}
	Unit &caster = units[source];
	if (join && (team != caster.team || caster.squad < 0 || caster.squad >= (int)squads.size()
			|| !squads[caster.squad].alive || squads[caster.squad].withdrawn)) return -1;
	// 置き場所を先に全部決める（今の召喚と同じく、決める間はユニットを足さない）。
	std::vector<std::pair<Vec2, float>> spots;
	std::vector<int> placed;
	for (int type : unit_types) {
		if (summon_spots(center, team, types[type], 1, spots) == 1) placed.push_back(type);
	}
	if (placed.empty()) return -1;
	const Vec2 facing = caster.facing;
	int squad_id;
	if (join) {
		squad_id = caster.squad;
	} else {
		Squad summoned;
		summoned.id = (int)squads.size();
		summoned.team = team;
		summoned.facing = facing;
		if (caster.squad >= 0 && caster.squad < (int)squads.size()) {
			summoned.mv.style = squads[caster.squad].mv.style;   // 呼んだ人の部隊の動き方を受け継ぐ（#1813）
			summoned.mv.keep_form = squads[caster.squad].mv.keep_form;
		}
		squads.push_back(summoned);
		squad_id = summoned.id;
	}
	for (size_t i = 0; i < placed.size(); i++) {
		Squad &squad = squads[squad_id];
		const int unit = add_unit(squad, placed[i], spots[i].first, source);
		Unit &child = units[unit];
		child.h = hts[cidx(child.pos)];
		child.effects = effects_at(child.pos, child.fly);
		child.facing = facing;
		if (!join && i == 0) squad.leader = unit;
		out.push_back(unit);
	}
	units[source].summon_alive += (int)placed.size();
	// 隊列を並べ直す（新しい部隊は先頭以外、加わった部隊は隊長以外の生きている人を番号順に）。
	Squad &squad = squads[squad_id];
	std::vector<int> rest;
	for (int id : squad.members) {
		if (id != squad.leader && units[id].alive) rest.push_back(id);
	}
	const std::vector<Vec2> slots = formation((int)rest.size(), join ? squad.form : 0);
	for (size_t k = 0; k < rest.size(); k++) units[rest[k]].slot = slots[k];
	next.resize(units.size(), -1);
	return squad_id;
}

bool Battle::dismiss_unit(int id) {
	if (winner != -1 || id < 0 || id >= (int)units.size()) return false;
	Unit &u = units[id];
	if (!u.alive || u.fixed) return false;
	deactivate_unit(u);   // 呼び手の数を減らし、溜め中の技を取り消す。EV_DEATH は出さない
	u.strike = {};
	u.target = -1;
	if (u.squad >= 0 && u.squad < (int)squads.size()) {
		Squad &sq = squads[u.squad];
		if (sq.leader == id) promote(sq);
		if (!sq.alive && sq.follow_target >= 0) release_squad(sq.id);
	}
	return true;
}

bool Battle::set_unit_origin(int unit, int origin) {
	if (unit < 0 || unit >= (int)units.size() || origin < -1) return false;
	units[unit].origin = origin;
	return true;
}

bool Battle::set_squad_leash(int squad, int unit, float radius) {
	if (squad < 0 || squad >= (int)squads.size() || unit < -1 || unit >= (int)units.size()) return false;
	if (unit >= 0 && !(std::isfinite(radius) && radius > 0 && radius <= 256)) return false;
	squads[squad].leash_unit = unit;
	squads[squad].leash_radius = unit < 0 ? 0.0f : radius;
	return true;
}

bool Battle::set_squad_cpu_always(int squad, bool on) {
	if (squad < 0 || squad >= (int)squads.size()) return false;
	squads[squad].cpu_always = on;
	return true;
}

int Battle::rng_index(int count) {
	if (count <= 0) return -1;
	return (int)((uint64_t(rng.next_u32()) * (uint32_t)count) >> 32);
}

void Battle::note_cast(const Unit &u, int target, int cast_type) {
	if (cast_type < 0 || cast_type >= (int)types.size() || !types[cast_type].notify_cast) return;
	events.push_back({EV_CAST, u.id, target, 0, 0.0f, cast_type});
}

// 踏みとどまる（合図 HA、BATTLE-HOOKS.md §5）：建物でなく生きている人に endure の状態があれば
// （状態の番号の小さい順の最初の1つ）、1重減らして（0 なら外す）体力1で残し、EV_ENDURE を出す。
bool Battle::try_endure(Unit &o) {
	if (!o.alive || o.fixed) return false;
	for (ActiveEffect &a : o.active) {
		if (a.def < 0 || a.def >= (int)effect_defs.size() || !effect_defs[a.def].endure || a.stacks <= 0) continue;
		const int def = a.def;
		a.stacks--;
		if (a.stacks <= 0) remove_effect(o.id, def);   // 補正も外す
		o.hp = std::min(1.0f, o.max_hp);
		events.push_back({EV_ENDURE, o.id, def, 0, 0.0f, -1});
		return true;
	}
	return false;
}

// 残っている効果を番号順に合成する。解除時にも体力の周期処理を再実行せず補正だけを戻せる。
struct EffectModifiers {
	float speed = 1, attack = 1, cooldown = 1, defense = 0, range = 0;

	void add(const EffectDef &d, float f) {
		speed *= 1.0f + (d.speed_mul - 1.0f) * f;
		attack *= 1.0f + (d.atk_mul - 1.0f) * f;
		cooldown *= 1.0f + (d.cooldown_mul - 1.0f) * f;
		defense += d.def_add * f;
		range += d.range_add * f;
	}

	void store(Unit &u) const {
		u.m_speed = speed;
		u.m_atk = attack;
		u.m_cooldown = cooldown;
		u.m_def = defense;
		u.m_range = range;
	}
};

bool Battle::set_unit_skill_sealed(int unit, bool sealed) {
	if (unit < 0 || unit >= (int)units.size()) return false;
	units[unit].skill_sealed = sealed;
	return true;
}

// 隊長の交代・部隊の全滅・勝敗は、刻みの中で倒れたときと同じく次の刻みの計算で決まる。
// 召喚の数・倒れた地点・予約中の技の取り消しは kill（deactivate_unit）がその場で行う。
float Battle::adjust_hp(int unit, float delta) {
	if (winner != -1 || unit < 0 || unit >= (int)units.size() || !std::isfinite(delta)) return 0.0f;
	Unit &u = units[unit];
	if (!u.alive || delta == 0.0f) return 0.0f;
	const float before = u.hp;
	float after = before + delta;
	if (delta > 0.0f) after = std::max(before, std::min(after, u.max_hp));   // 回復は最大で止め、減らさない
	if (after <= 0.0f) {
		kill(u);
		return u.hp - before;   // 踏みとどまったときは体力1（合図 HA）
	}
	u.hp = after;
	return after - before;
}

bool Battle::remove_effect(int unit, int def) {
	if (unit < 0 || unit >= (int)units.size() || def < 0 || def >= (int)effect_defs.size()) {
		return false;
	}
	Unit &u = units[unit];
	if (!u.alive || u.fixed) {
		return false;
	}
	auto found = std::lower_bound(u.active.begin(), u.active.end(), def,
			[](const ActiveEffect &effect, int id) { return effect.def < id; });
	if (found == u.active.end() || found->def != def) {
		return false;
	}
	const bool applied = found->modifier_applied;
	u.active.erase(found);
	if (!applied) {
		return true;
	}
	EffectModifiers mods;
	for (const ActiveEffect &a : u.active) {
		if (!a.modifier_applied) {
			continue;
		}
		const EffectDef &d = effect_defs[a.def];
		mods.add(d, 1.0f - resist_of(u, d));
	}
	mods.store(u);
	return true;
}

// 毎刻み：古い効果を消す → 地形・印・効果範囲からかける → 体力の増減 → 数値の計算し直し（ユニットの番号の順）
void Battle::update_effects(const uint8_t *scripted_effects, size_t scripted_count, const EffectPulseHandler &evaluate) {
	if (effect_defs.empty()) {
		return;
	}
	for (Unit &u : units) {
		if (!u.alive) {
			continue;
		}
		// 1) 古い効果を消す
		for (size_t k = 0; k < u.active.size();) {
			if (tick >= u.active[k].expire_tick) {
				u.active.erase(u.active.begin() + (long)k);
			} else {
				k++;
			}
		}
		// 2) 地形・印・効果範囲からかける（それぞれの効果の間隔が来た刻みだけ）
		int c = cidx(u.pos);
		int kind = c < (int)cell_kind.size() ? cell_kind[c] : -1;
		if (kind >= 0 && kind < (int)terrain_kinds.size()) {
			const TerrainKind &tk = terrain_kinds[kind];
			for (const EffectApply &ap : tk.applies) {
				if (ap.def >= 0 && ap.def < (int)effect_defs.size() && tick % effect_defs[ap.def].period_ticks == 0) {
					add_stacks(u, ap.def, ap.stacks, true);
				}
			}
			for (const auto &ta : types[u.type].tag_applies) {
				if (ta.first >= 0 && ta.first < 32 && (tk.tags & (1u << ta.first)) != 0) {
					const EffectApply &ap = ta.second;
					if (ap.def >= 0 && ap.def < (int)effect_defs.size() && tick % effect_defs[ap.def].period_ticks == 0) {
						add_stacks(u, ap.def, ap.stacks, false);
					}
				}
			}
		}
		for (const Zone &z : zones) {
			if (z.effect_def < 0 || z.effect_def >= (int)effect_defs.size() || tick % effect_defs[z.effect_def].period_ticks != 0) {
				continue;
			}
			bool in;
			if (z.shape == 0) {
				in = (u.pos - Vec2(z.cx, z.cy)).length_sq() <= z.r * z.r;
			} else {
				int x = (int)std::floor(u.pos.x), y = (int)std::floor(u.pos.y);
				in = x >= z.x0 && x <= z.x1 && y >= z.y0 && y <= z.y1;
			}
			if (in) {
				add_stacks(u, z.effect_def, z.stacks, true);
			}
		}
		// 3) 体力の増減と、4) 数値の計算し直し
		EffectModifiers mods;
		float hp_change = 0;
		for (ActiveEffect &a : u.active) {
			const EffectDef &d = effect_defs[a.def];
			float f = 1.0f - resist_of(u, d);
			const bool scripted = scripted_effects && (size_t)a.def < scripted_count && scripted_effects[a.def];
			if (scripted && tick % d.period_ticks == 0) {
				hp_change += evaluate({a.def, u.id, tick, a.stacks, u.hp, u.max_hp}) * f;
			} else if (!scripted && d.hp_per_period != 0.0f && tick % d.period_ticks == 0) {
				hp_change += d.hp_per_period * (float)a.stacks * f;
			}
			mods.add(d, f);
			a.modifier_applied = true;
		}
		mods.store(u);
		if (hp_change != 0.0f) {
			u.hp = std::min(u.max_hp, u.hp + hp_change);
			Event e;
			e.type = EV_EFFECT;
			e.a = -1;
			e.b = u.id;
			e.value = hp_change;
			events.push_back(e);
			if (u.hp <= 0.0f) {
				kill(u);
			}
		}
	}
}

// ---- 追加した動き方 ----
void Battle::set_move_layer(int mt, int max_step, const std::vector<uint8_t> &p_walk, const std::vector<int> &p_cost, const std::vector<float> &p_speed) {
	if (mt < 2 || (int)p_walk.size() != W * H || (int)p_cost.size() != W * H || (int)p_speed.size() != W * H) {
		return;
	}
	if ((int)extra.size() < mt - 1) {
		extra.resize(mt - 1);
	}
	MoveLayer &L = extra[mt - 2];
	L.max_step = max_step;
	L.walk = p_walk;
	L.cost = p_cost;
	L.speed = p_speed;
	build_edges(mt);
	build_regions_mt(mt);
}

void Battle::set_layer_cells(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &p_walk, const std::vector<int> &p_cost, const std::vector<float> &p_speed) {
	if (mt < 2 || mt - 2 >= (int)extra.size()) {
		return;
	}
	MoveLayer &L = extra[mt - 2];
	for (size_t k = 0; k < cells.size() && k < p_walk.size() && k < p_cost.size() && k < p_speed.size(); k++) {
		int i = cells[k];
		if (i >= 0 && i < W * H) {
			L.walk[i] = p_walk[k];
			L.cost[i] = p_cost[k];
			L.speed[i] = p_speed[k];
		}
	}
	build_edges(mt);
	build_regions_mt(mt);
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) {
			sq.path_tick = -1000;
		}
	}
}

std::vector<int> Battle::regions_of(int mt) const {
	if (mt == 0) {
		return region;
	}
	if (const MoveLayer *L = layer(mt)) {
		return L->region;
	}
	return std::vector<int>(W * H, -1);
}

// 死亡と撤退で共通の、まだ発動していない攻撃の取り消し。
void Battle::deactivate_unit(Unit &o) {
	o.volley = {};
	if (o.alive && o.summon_source >= 0) {
		units[o.summon_source].summon_alive--;
	}
	if (o.summon_start >= 0) {
		o.summon_start = o.summon_due = o.summon_profile = -1;
		pending_summons--;
	}
	o.alive = false;
	if (o.area_burst.start_tick >= 0) {
		o.area_burst = {};
		pending_area_bursts--;
	}
}

void Battle::kill(Unit &o) {
	if (try_endure(o)) return;   // 踏みとどまる（合図 HA）：倒さず、倒れた地点も立てない
	if (defeated_skills_enabled && o.alive && !o.fixed) o.defeat_anchor = true;
	deactivate_unit(o);
	o.hp = 0.0f;
	Event d;
	d.type = EV_DEATH;
	d.a = o.id;
	events.push_back(d);
	// 原作式の召喚（#1583）：呼び手が倒れたら、その人が原作式の技で呼んだ生きているユニットも倒れる（原作 0x575A60）。
	if (o.classic_summons > 0) {
		for (Unit &child : units) {
			if (child.alive && child.summon_source == o.id && child.classic_summon_level >= 0.0f) kill(child);
		}
	}
}

// 配置番号と生存者の体力は維持し、死亡通知を発生させず戦場から外す。
bool Battle::withdraw_squad(int squad) {
	if (winner != -1 || squad < 0 || squad >= (int)squads.size()) return false;
	Squad &sq = squads[squad];
	if (!sq.alive || sq.withdrawn || sq.team > 1) return false;
	if (std::any_of(sq.members.begin(), sq.members.end(), [&](int id) { return units[id].fixed; })) return false;
	bool evacuated = false;
	for (int id : sq.members) {
		Unit &unit = units[id];
		if (!unit.alive) continue;
		deactivate_unit(unit);
		unit.strike = {};
		evacuated = true;
	}
	if (!evacuated) return false;
	release_squad(squad);
	sq.path_i = 0;
	sq.alive = false;
	sq.withdrawn = true;
	return true;
}

void Battle::switch_map(int w, int h, const std::vector<int> &heights, const std::vector<uint8_t> &p_walk,
		const std::vector<int> &p_cost, const std::vector<uint32_t> &p_fx, const std::vector<Vec2> &positions) {
	gate_team.clear();
	borders.clear();
	W = w;
	H = h;
	hts = heights;
	walk = p_walk;
	move_cost = p_cost;
	terrain_fx = p_fx;
	zones.clear();
	hazards.clear();
	shots.clear();
	piercings.clear();
	ricochets.clear();
	chains.clear();
	arcs.clear();
	classic.clear();
	fields.clear();
	projectile_grid_tick = -1;
	pending_area_bursts = 0;
	pending_summons = 0;
	impacts.clear();
	launches.clear();
	beams.clear();
	scripted_casts.clear();
	for (Unit &u : units) {
		u.defeat_anchor = false;
		if (u.id < (int)positions.size()) {
			u.pos = landing(positions[u.id],u.mt);
		}
		u.target = -1;
		u.volley = {};
		u.strike = {};
		u.area_burst = {};
		u.summon_start = u.summon_due = u.summon_profile = -1;
	}
	head.assign(W * H, -1);
	build_edges(0);
	build_edges(1);
	for (int k = 0; k < (int)extra.size(); k++) {   // 追加した動き方は、新しいデータが来るまで歩きと同じにしておく
		extra[k].walk = walk;
		extra[k].cost = move_cost;
		extra[k].speed.assign(W * H, 1.0f);
		build_edges(k + 2);
	}
	build_regions();
	a_g.assign(W * H, 0);
	a_next.assign(W * H, -1);
	a_seen.assign(W * H, 0);
	for (Squad &sq : squads) {
		sq.path.clear();
		sq.path_i = 0;
		sq.path_tick = -1000;
		if (sq.order == ORDER_MOVE) {
			sq.order = ORDER_NONE;   // 前の地図での行き先は意味がないので取り消す
			sq.has_arrive_facing = false;
		}
	}
	for (Unit &u : units) {
		if (u.alive) {
			u.effects = effects_at(u.pos, u.fly);
		}
	}
}

void Battle::set_cells(const std::vector<int> &cells, const std::vector<int> &heights, const std::vector<uint8_t> &p_walk,
		const std::vector<int> &p_cost, const std::vector<uint32_t> &p_fx) {
	if (cells.empty()) {
		return;
	}
	for (size_t k = 0; k < cells.size(); k++) {
		int i = cells[k];
		if (i < 0 || i >= W * H) {
			continue;
		}
		hts[i] = heights[k];
		walk[i] = p_walk[k];
		move_cost[i] = p_cost[k];
		terrain_fx[i] = p_fx[k];
	}
	build_edges(0);   // 飛ぶユニットの道は地形で変わらない
	for (int k = 0; k < (int)extra.size(); k++) {   // 追加した動き方も、高さが変わったので作り直す
		build_edges(k + 2);
	}
	build_regions();
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) {
			sq.path_tick = -1000;   // 次の刻みで道を引き直す
		}
	}
}

// 流れ（#817）：前線が通った所（道筋の長さの範囲）だけを見て、いちばん近い点までの距離で当たりを決める。
// 区間は道筋の順に調べ、同じ距離なら後の区間を使う（曲がり角の外側では、次の区間の向きへ流れる）。
// dir にはその区間の向きを入れる。
static bool flow_contains(const Hazard &hz, Vec2 p, int tick, int tick_rate, Vec2 *dir) {
	if (hz.path.size() < 2 || hz.width <= 0.0f) {
		return false;
	}
	constexpr float far_away = std::numeric_limits<float>::max();
	float lo = -far_away, hi = far_away;   // 当たっている道筋の長さの範囲（始点からのマス数）
	if (hz.front_speed > 0.0f) {
		hi = hz.front_speed * ((float)(tick - hz.t0) / (float)tick_rate);
		if (hz.tail > 0.0f) {
			lo = hi - hz.front_speed * hz.tail;
		}
	}
	const float reach = hz.width * 0.5f;
	float best = reach * reach;
	bool found = false;
	float s0 = 0.0f;
	for (size_t i = 0; i + 1 < hz.path.size() && s0 <= hi; i++) {
		const Vec2 a = hz.path[i], d = hz.path[i + 1] - a;
		const float len = d.length();
		if (len <= 1e-6f) {
			continue;
		}
		const float t_lo = std::max(0.0f, lo - s0), t_hi = std::min(len, hi - s0);
		s0 += len;
		if (t_lo > t_hi) {
			continue;
		}
		const Vec2 along = d / len;
		const Vec2 rel = p - a;
		const float t = std::clamp(rel.x * along.x + rel.y * along.y, t_lo, t_hi);
		const float dist = (p - (a + along * t)).length_sq();
		if (dist <= best) {
			best = dist;
			found = true;
			if (dir != nullptr) {
				*dir = along;
			}
		}
	}
	return found;
}

// 今の刻みで、当たり判定がユニットに当たっているか（時刻・飛んでいるか・形）。流れなら押す向きも返す。
bool Battle::hazard_hits(const Hazard &hz, const Unit &u, Vec2 *flow_dir) const {
	if (tick < hz.t0 || tick >= hz.t1 || !u.alive || (u.fly && !hz.hit_fly)) {
		return false;
	}
	if (hz.shape == HAZARD_FLOW) {
		return flow_contains(hz, u.pos, tick, rules.tick_rate, flow_dir);
	}
	if (hz.shape == 0) {
		return (u.pos - Vec2(hz.cx, hz.cy)).length_sq() <= hz.r * hz.r;
	}
	int x = (int)std::floor(u.pos.x), y = (int)std::floor(u.pos.y);
	return x >= hz.x0 && x <= hz.x1 && y >= hz.y0 && y <= hz.y1;
}

// 流されている間の歩きの倍率（#818）。重なっていれば一番弱い値を使う（並び順に左右されない）。
float Battle::swept_walk_scale(const Unit &u) const {
	float scale = 1.0f;
	for (const Hazard &hz : hazards) {
		if (hz.sweep == SWEEP_NONE || !hazard_hits(hz, u)) {
			continue;
		}
		if (hz.sweep == SWEEP_CARRY) {
			return 0.0f;
		}
		scale = std::min(scale, std::clamp(hz.walk_scale, 0.0f, 1.0f));
	}
	return scale;
}

// 時間つきの当たり判定。ユニットは番号の順、当たり判定は登録の順に処理する（同じ種なら同じ結果）
void Battle::apply_hazards() {
	for (const Hazard &hz : hazards) {
		if (tick < hz.t0 || tick >= hz.t1) {
			continue;
		}
		for (Unit &u : units) {
			Vec2 along;
			if (!hazard_hits(hz, u, &along)) {
				continue;
			}
			if (hz.shape == HAZARD_FLOW) {   // 流れ：その場所の道筋の向きに押す（#817）
				if (hz.strength != 0.0f) {
					try_move(u, u.pos + along * (hz.strength * dt));
				}
			} else if (hz.push.x != 0.0f || hz.push.y != 0.0f) {
				try_move(u, u.pos + hz.push * dt);
			}
			if (hz.dps > 0.0f) {
				float dmg = hz.dps * dt;
				u.hp -= dmg;
				if (tick % 6 == 0) {   // 光る演出用。毎刻みだと多すぎるので間引く
					Event e;
					e.type = EV_HAZARD;
					e.a = -1;
					e.b = u.id;
					e.value = dmg * 6.0f;
					events.push_back(e);
				}
				if (u.hp <= 0.0f) {
					kill(u);
				}
			}
		}
	}
}

void Battle::move_to(Unit &u, Vec2 goal, float mult) {
	const UnitType &t = types[u.type];
	Vec2 to = goal - u.pos;
	float dist = to.length();
	if (dist < 0.0001f) {
		return;
	}
	int c = cidx(u.pos);
	// 加算が無いときは兵種の値をそのまま使う（従来と同じ計算にする）。
	float spd = (u.add_speed != 0.0f ? std::max(0.0f, t.speed + u.add_speed) : t.speed) * mult * u.m_speed;
	if (u.classic_slow_time > 0) spd *= std::max(0.0f, u.classic_slow_per);   // 技中移動力（#1877、原作 0x579053）
	if (rules.vt.enabled) spd *= rules.vt.move_scale;   // 新方式：歩く速さ move の換算（§2。既定 1 = そのまま）
	if (!hazards.empty()) {   // 流されている間は自分で歩けない・歩きが弱まる（#818）
		const float swept = swept_walk_scale(u);
		if (swept <= 0.0f) {
			return;
		}
		if (swept < 1.0f) {
			spd *= swept;
		}
	}
	if (!u.fly) {
		if (const MoveLayer *L = layer(u.mt)) {
			spd *= 10.0f / (float)L->cost[c] * L->speed[c];
		} else {
			spd *= 10.0f / (float)move_cost[c];
		}
	}
	float step_len = std::min(dist, spd * dt);
	Vec2 dir = to / dist;
	u.facing = dir;
	Vec2 np = u.pos + dir * step_len;
	if (!in_map(np)) {
		return;
	}
	int nc = cidx(np);
	if (nc != c && !u.fly) {
		int up = hts[nc] - hts[c];
		if (up > 0) {
			np = u.pos + dir * (step_len * rules.uphill_speed);
		} else if (up < 0) {
			np = u.pos + dir * (step_len * rules.downhill_speed);
		}
		nc = cidx(np);
	}
	if (step_ok(u, c, nc)) {
		u.pos = np;
		return;
	}
	// 壁沿いに滑る
	if (std::fabs(dir.x) > 0.2f) {
		Vec2 ap = u.pos + Vec2(dir.x > 0 ? step_len : -step_len, 0.0f);
		int ac = cidx(ap);
		if (in_map(ap) && step_ok(u, c, ac)) {
			u.pos = ap;
			return;
		}
	}
	if (std::fabs(dir.y) > 0.2f) {
		Vec2 ap = u.pos + Vec2(0.0f, dir.y > 0 ? step_len : -step_len);
		int ac = cidx(ap);
		if (in_map(ap) && step_ok(u, c, ac)) {
			u.pos = ap;
		}
	}
}

// ---- 押し合い ----
void Battle::separate() {
	static const int FWD[4][2] = { { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } };
	for (Unit &a : units) {
		if (!a.alive) {
			continue;
		}
		for (int j = next[a.id]; j >= 0; j = next[j]) {
			push_pair(a, units[j]);
		}
		int gx = std::clamp((int)a.pos.x, 0, W - 1);
		int gy = std::clamp((int)a.pos.y, 0, H - 1);
		for (const auto &d : FWD) {
			int nx = gx + d[0], ny = gy + d[1];
			if (nx < 0 || ny >= H || nx >= W) {
				continue;
			}
			for (int k = head[ny * W + nx]; k >= 0; k = next[k]) {
				push_pair(a, units[k]);
			}
		}
	}
	// 大きいユニット（ボスなど）は隣の区画より遠くまで届くので、別に調べる
	for (Unit &a : units) {
		const float big = std::max(a.radius, press_radius_of(a));
		if (!a.alive || big <= 1.0f) {
			continue;
		}
		int reach = (int)std::ceil(big * 2.0f) + 1;
		int gx = std::clamp((int)a.pos.x, 0, W - 1);
		int gy = std::clamp((int)a.pos.y, 0, H - 1);
		for (int yy = std::max(0, gy - reach); yy <= std::min(H - 1, gy + reach); yy++) {
			for (int xx = std::max(0, gx - reach); xx <= std::min(W - 1, gx + reach); xx++) {
				if (std::abs(xx - gx) <= 1 && std::abs(yy - gy) <= 1) {
					continue;
				}
				for (int j = head[yy * W + xx]; j >= 0; j = next[j]) {
					if (j != a.id) {
						push_pair(a, units[j]);
					}
				}
			}
		}
	}
}

void Battle::push_pair(Unit &a, Unit &b) {
	if (a.fly != b.fly || !a.alive || !b.alive || a.fixed || b.fixed) {
		return;   // 建物は押し合わない（建物のマスはもともと通れない）
	}
	Vec2 d = b.pos - a.pos;
	// 押し合いは押し合いの半径（#1990。書いていなければ radius）で見る。
	const float pa = press_radius_of(a), pb = press_radius_of(b);
	float min_d = pa + pb;
	float ls = d.length_sq();
	if (ls >= min_d * min_d) {
		return;
	}
	float len = std::sqrt(ls);
	Vec2 nrm = len > 0.0001f ? d / len : (a.id < b.id ? Vec2(1, 0) : Vec2(-1, 0));
	float over = (min_d - len) * 0.5f;
	float ra = pa * pa;
	float rb = pb * pb;
	float wa = rb / (ra + rb);
	try_move(a, a.pos - nrm * (over * wa));
	try_move(b, b.pos + nrm * (over * (1.0f - wa)));
}

// HP が減ると逃げる（#1992、原作 0x57DBB0・0x578110・0x578300）。逃げている間は真を返す。
//   逃げていない人の HP の割合が retreat_at より小さければ逃げ始め、逃げている人の割合が retreat_at × 1.2 を超えれば止める。
//   逃げる先は同じ陣営の召喚でない人の出た位置の平均（原作は陣営の出撃の四角の真ん中）。道は探さず、まっすぐ歩く（仮）。
bool Battle::update_retreat(Unit &u, const UnitType &t) {
	const float ratio = u.max_hp > 0 ? u.hp / u.max_hp : 1.0f;
	if (!u.retreating) {
		if (ratio >= t.retreat_at) return false;
		u.retreating = true;
	} else if (ratio > t.retreat_at * 1.2f) {
		u.retreating = false;
		Event e;
		e.type = EV_RETREAT;
		e.a = u.id;
		e.b = -1;
		e.value = 0;
		events.push_back(e);
		return false;
	} else {
		u.target = -1;
		move_to(u, retreat_goal(u), t.retreat_speed);
		return true;
	}
	Event e;
	e.type = EV_RETREAT;
	e.a = u.id;
	e.b = -1;
	e.value = 1;
	events.push_back(e);
	u.target = -1;
	move_to(u, retreat_goal(u), t.retreat_speed);
	return true;
}

Vec2 Battle::retreat_goal(const Unit &u) const {
	Vec2 sum;
	int count = 0;
	for (const Unit &o : units) {
		if (o.team != u.team || o.summon_source >= 0 || o.fixed) continue;
		sum = sum + o.home;
		count++;
	}
	return count > 0 ? sum / (float)count : u.home;
}

// 押し合いの半径（#1990、原作 radius_press）。兵種に書いていなければ体の半径。
float Battle::press_radius_of(const Unit &u) const {
	const float p = u.type >= 0 && u.type < (int)types.size() ? types[u.type].press_radius : 0.0f;
	return p > 0.0f ? p : u.radius;
}

void Battle::try_move(Unit &u, Vec2 p) {
	if (!in_map(p)) {
		return;
	}
	int c = cidx(u.pos);
	int nc = cidx(p);
	if (step_ok(u, c, nc)) {
		u.pos = p;
	}
}

void Battle::check_end() {
	int alive[2] = { 0, 0 };
	for (const Unit &u : units) {
		if (u.alive && !u.fixed && u.team < 2) {
			alive[u.team]++;   // 建物は勝ち負けに数えない
		}
	}
	if (alive[0] == 0 && alive[1] == 0) {
		winner = 2;   // 相打ち：時間切れと同じ扱い（守り側の勝ち）。青赤どちらが攻めても同じ結果にする
	} else if (alive[0] == 0) {
		winner = 1;
	} else if (alive[1] == 0) {
		winner = 0;
	} else if (tick >= deadline_ticks()) {
		winner = 2;
	}
}

int Battle::alive_count(int team) const {
	int n = 0;
	for (const Unit &u : units) {
		if (u.alive && u.team == team && !u.fixed) {
			n++;
		}
	}
	return n;
}

std::string Battle::checksum() const {
	// 位置と体力を細かく丸めて、ひとつの数（FNV-1a）にまとめる
	uint64_t h = 1469598103934665603ULL;
	auto mix = [&](int64_t v) {
		for (int i = 0; i < 8; i++) {
			h ^= (uint64_t)((v >> (i * 8)) & 0xff);
			h *= 1099511628211ULL;
		}
	};
	mix(tick);
	mix(winner);
	for (const Squad &sq : squads) {
		if (sq.withdrawn) {
			mix(-1);
			mix(sq.id);
		}
		if (sq.follow_target >= 0) {
			mix(-2);
			mix(sq.follow_person);
			mix(sq.follow_target);
		}
	}
	for (const Unit &u : units) {
		mix((int64_t)std::llround(u.pos.x * 100000.0));
		mix((int64_t)std::llround(u.pos.y * 100000.0));
		mix((int64_t)std::llround(u.hp * 1000.0));
	}
	for (const HomingShot &shot : shots) {
		mix(shot.source);
		mix(shot.target);
		mix(shot.launched);
		mix((int64_t)std::llround(shot.pos.x * 100000.0));
		mix((int64_t)std::llround(shot.pos.y * 100000.0));
		mix((int64_t)std::llround(shot.left * 100000.0));
		if (shot.child_type >= 0) mix(shot.child_type);
		if (shot.child_slot >= 0) mix(shot.child_slot);
		if (shot.chain_option >= 0) mix(shot.chain_option);
	}
	for (const PiercingShot &shot : piercings) {
		mix(shot.source);
		mix(shot.launched);
		mix((int64_t)std::llround(shot.origin.x * 100000.0));
		mix((int64_t)std::llround(shot.origin.y * 100000.0));
		mix((int64_t)std::llround(shot.direction.x * 100000.0));
		mix((int64_t)std::llround(shot.direction.y * 100000.0));
		mix((int64_t)std::llround(shot.traveled * 100000.0));
		mix(shot.hit_count);
		for (int i = 0; i < shot.hit_count; i++) {
			mix(shot.hit_ids[i]);
			if (shot.hit_distances) mix((int64_t)std::llround((*shot.hit_distances)[i] * 100000.0));
		}
	}
	for (const RicochetShot &shot : ricochets) {
		mix(shot.source);
		mix(shot.launched);
		mix(shot.bounces_left);
		mix((int64_t)std::llround(shot.x * 100000.0));
		mix((int64_t)std::llround(shot.y * 100000.0));
		mix((int64_t)std::llround(shot.direction.x * 100000.0));
		mix((int64_t)std::llround(shot.direction.y * 100000.0));
		mix((int64_t)std::llround(shot.distance_left * 100000.0));
	}
	for (const ChainShot &shot : chains) {
		mix(shot.source);
		mix(shot.target);
		mix(shot.launched);
		mix(shot.hop_index);
		mix((int64_t)std::llround(shot.pos.x * 100000.0));
		mix((int64_t)std::llround(shot.pos.y * 100000.0));
		mix((int64_t)std::llround(shot.left * 100000.0));
		for (int i = 0; i < shot.hop_index; i++) {
			mix(shot.hit_ids[i]);
		}
	}
	if (has_projectile_volleys) {
		for (const Unit &u : units) {
			const ProjectileVolley &volley = u.volley;
			if (!volley.active()) {
				continue;
			}
			mix(u.id);
			mix(volley.target);
			mix(volley.start_tick);
			mix(volley.next_shot);
			mix(volley.remaining);
			mix(volley.recovery_end);
			if (volley.point_aim) {
				mix((int64_t)std::llround(volley.point.x * 100000.0));
				mix((int64_t)std::llround(volley.point.y * 100000.0));
			}
		}
	}
	for (const GroundField &field : fields) {
		mix(field.source);
		mix(field.start_tick);
		mix(field.expire_tick);
		mix(field.next_tick);
		mix(field.pulse_index);
		mix((int64_t)std::llround(field.center.x * 100000.0));
		mix((int64_t)std::llround(field.center.y * 100000.0));
		mix((int64_t)std::llround(field.def.radius * 100000.0));
		if (field.effect_override != GROUND_FIELD_SOURCE_EFFECT) mix(field.effect_override);
		if (field.range_end) mix(HIT_RANGE_END_FIELD);
		if (field.in_flight) mix(HIT_FLIGHT_FIELD);
	if (field.option_slot >= 0) mix(field.option_slot);
	if (field.chain_option >= 0) mix(field.chain_option);
	}
	if (pending_area_bursts > 0) {
		for (const Unit &u : units) {
			const AreaBurstState &cast = u.area_burst;
			if (cast.start_tick < 0) {
				continue;
			}
			mix(u.id);
			mix(cast.start_tick);
			mix(cast.impact_tick);
			mix((int64_t)std::llround(cast.center.x * 100000.0));
			mix((int64_t)std::llround(cast.center.y * 100000.0));
			mix((int64_t)std::llround(cast.radius * 100000.0));
		}
	}
	for (const Unit &u : units) {
		if (u.summon_start >= 0 || u.summon_source >= 0) {
			mix(u.id);
			mix(u.summon_source);
			mix(u.summon_start);
			mix(u.summon_due);
		}
	}
	// 従来の戦闘は従来の照合値。指定技が作った状態だけ識別子を足す。
	for (const Unit &u : units) {
		if (u.defeat_anchor) { mix(u.id); mix(0xdefea7); }
		if (u.volley.cast_profile >= 0) { mix(u.id); mix(u.volley.cast_profile); }
		if (u.strike.cast_profile >= 0) { mix(u.id); mix(u.strike.cast_profile); }
		if (u.area_burst.cast_profile >= 0) { mix(u.id); mix(u.area_burst.cast_profile); }
		if (u.summon_profile >= 0) { mix(u.id); mix(u.summon_profile); }
		if (u.summon_source_profile >= 0) { mix(u.id); mix(u.summon_source_profile); }
		for (const auto &cursor : u.cast_cursors) {
			mix(u.id);
			mix(cursor.profile);
			for (uint32_t value : cursor.fields) mix(value);
			for (uint32_t value : cursor.terminals) mix(value);
			for (const auto &row : cursor.chains) for (uint32_t value : row) mix(value);
		}
	}
	const auto mix_profiles = [&mix](const auto &entries) {
		for (const auto &entry : entries) if (entry.cast_profile >= 0) {
			mix(entry.source);
			mix(entry.cast_profile);
		}
	};
	mix_profiles(shots);
	mix_profiles(piercings);
	mix_profiles(ricochets);
	mix_profiles(chains);
	mix_profiles(fields);
	for (const ArcShot &shot : arcs) {
		mix(shot.source);
		mix(shot.type);
		mix(shot.start_tick);
		mix(shot.impact_tick);
		mix((int64_t)std::llround(shot.origin.x * 100000.0));
		mix((int64_t)std::llround(shot.origin.y * 100000.0));
		mix((int64_t)std::llround(shot.landing.x * 100000.0));
		mix((int64_t)std::llround(shot.landing.y * 100000.0));
		mix(shot.start_height);
		mix(shot.end_height);
	}
	char buf[64];
	std::snprintf(buf, sizeof(buf), "tick=%d winner=%d hash=%016llx", tick, winner, (unsigned long long)h);
	return std::string(buf);
}

// ---- 道探し（A*）。行き先から逆向きに探す ----
int Battle::octile(int a, int b) const {
	int dx = std::abs(a % W - b % W);
	int dy = std::abs(a / W - b / W);
	return 10 * std::max(dx, dy) + 4 * std::min(dx, dy);
}

// 旧版の通行データは 0/1 のみ。2 は版2の空白で、飛行の着地点には使わない。
int Battle::nearest_land(int c, int mt) const {
	if (walk[c] != 2) return c;
	int best=-1;
	int64_t score=INT64_MAX;
	for (int i=0;i<W*H;++i) {
		if (walk[i]==2 || !walkable(i,mt)) continue;
		const int64_t dx=i%W-c%W, dy=i/W-c/W;
		const int64_t d=dx*dx+dy*dy;
		if (d<score) {score=d;best=i;}
	}
	return best;
}
Vec2 Battle::landing(Vec2 p,int mt) const {
	if (!in_map(p) || walk[cidx(p)]!=2) return p;
	const int i=nearest_land(cidx(p),mt);
	return i<0 ? p : Vec2(i%W+0.5f,i/W+0.5f);
}
int Battle::nearest_open(int c, int mt) const {
	if (walk[c]==2) return nearest_land(c,mt);
	if (walkable(c, mt)) {
		return c;
	}
	int cx = c % W, cy = c / W;
	for (int r = 1; r < 6; r++) {
		for (int dy = -r; dy <= r; dy++) {
			for (int dx = -r; dx <= r; dx++) {
				int x = cx + dx, y = cy + dy;
				if (x >= 0 && y >= 0 && x < W && y < H && walkable(y * W + x, mt)) {
					return y * W + x;
				}
			}
		}
	}
	return c;
}

void Battle::heap_push(int64_t v) {
	heap.push_back(v);
	std::push_heap(heap.begin(), heap.end(), std::greater<int64_t>());
}

int64_t Battle::heap_pop() {
	std::pop_heap(heap.begin(), heap.end(), std::greater<int64_t>());
	int64_t v = heap.back();
	heap.pop_back();
	return v;
}

std::vector<Vec2> Battle::find_path(int sx, int sy, int gx, int gy, bool fly) {
	return find_path_mt(sx, sy, gx, gy, fly ? 1 : 0);
}

// 動き方 mt で道を探す（A*。行き先から逆向き）
std::vector<Vec2> Battle::find_path_mt(int sx, int sy, int gx, int gy, int mt, int team) {
	std::vector<Vec2> out;
	if (sx < 0 || sy < 0 || sx >= W || sy >= H || gx < 0 || gy < 0 || gx >= W || gy >= H) {
		return out;
	}
	const MoveLayer *L = layer(mt);
	const std::vector<int> &nb = L ? L->in_nb : in_nb[mt == 1 ? 1 : 0];
	const std::vector<int> &cost = L ? L->in_cost : in_cost[mt == 1 ? 1 : 0];
	int si = sy * W + sx;
	int gi = nearest_open(gy * W + gx, L ? mt : (mt == 1 ? 1 : 0));
	if (gi<0) return out;
	a_stamp++;
	heap.clear();
	a_seen[gi] = a_stamp;
	a_g[gi] = 0;
	a_next[gi] = -1;
	heap_push(((int64_t)octile(gi, si) << 20) | gi);
	int expanded = 0;
	bool found = false;
	while (!heap.empty() && expanded < 20000) {
		int64_t key = heap_pop();
		int i = (int)(key & 0xFFFFF);
		if (i == si) {
			found = true;
			break;
		}
		expanded++;
		int gcur = a_g[i];
		for (int k = 0; k < 8; k++) {
			int from = nb[i * 8 + k];
			if (from < 0) {
				continue;
			}
			// 味方だけ通れる門：別の陣営は通れない（team = -1 は門を見ない）
			if (team >= 0 && mt != 1 && is_gate(i) && gate_team[i] != team) {
				continue;
			}
			int ng = gcur + cost[i * 8 + k];
			if (a_seen[from] != a_stamp || ng < a_g[from]) {
				a_seen[from] = a_stamp;
				a_g[from] = ng;
				a_next[from] = i;
				heap_push(((int64_t)(ng + octile(from, si)) << 20) | from);
			}
		}
	}
	if (!found) {
		return out;
	}
	for (int i = a_next[si]; i >= 0; i = a_next[i]) {
		out.emplace_back((float)(i % W) + 0.5f, (float)(i / W) + 0.5f);
	}
	return out;
}

} // namespace vx

namespace vx {
void Battle::set_gate_cells(const std::vector<int> &cells, const std::vector<int> &teams) {
	gate_team.assign(W * H, -1);
	for (size_t k = 0; k < cells.size() && k < teams.size(); k++) {
		if (cells[k] >= 0 && cells[k] < W * H) gate_team[cells[k]] = teams[k];
	}
	build_regions();
	for (Squad &sq : squads) {
		if (sq.alive && sq.order != ORDER_NONE) sq.path_tick = -1000;
	}
}
} // namespace vx

// ---- 原作式の技（#1493 段階2、CLASSIC-SKILL.md §2）----
// 位置は Ex のマス（1マス＝原作の 32px）。弾の係には px で渡す。
namespace vx {

namespace {
constexpr float CLASSIC_PX = 32.0f;
}

struct Battle::ClassicBridge : ClassicWorld {
	Battle &b;
	explicit ClassicBridge(Battle &p_b) : b(p_b) {}
	bool unit_alive(int unit) const override {
		return unit >= 0 && unit < (int)b.units.size() && b.units[unit].alive;
	}
	Vec2 unit_center_px(int unit) const override { return b.units[unit].pos * CLASSIC_PX; }
	void units_in_rect(int team, Vec2 c, float w, float h, bool first, std::vector<int> &out) const override {
		// 番号の順に見る（辞書の並びに頼らない）。当たりは「ユニットの円」と「弾の四角」の重なり。
		for (const Unit &o : b.units) {
			if (!o.alive || o.team == team) continue;
			const Vec2 p = o.pos * CLASSIC_PX;
			const float rad = o.radius * CLASSIC_PX;
			const float dx = std::max(0.0f, std::abs(p.x - c.x) - w * 0.5f);
			const float dy = std::max(0.0f, std::abs(p.y - c.y) - h * 0.5f);
			if (dx * dx + dy * dy <= rad * rad) {
				out.push_back(o.id);
				if (first) return;
			}
		}
	}
	// 当たる相手（#1892、原作 0x4E58A0〜0x4E5A72 の attack_us の分かれ道）。
	//   1＝敵ではなく味方の側、2＝もう片方の側にも、4＝自分にも。7 は自分だけ（原作は 7 のとき側の判定を飛ばして自分だけ見る）。
	void victims(const ClassicShot &shot, const ClassicPart &part, bool first, std::vector<int> &out) const override {
		const int us = part.attack_us;
		// 混乱（#1894、原作 0x4E58A0 の前段）：撃ち手の混乱の値が負なら、乱数 0〜99 が confusion_miss 未満のとき狙う側を入れかえる。
		bool flip = false;
		if (b.rules.vt.enabled && shot.owner >= 0 && shot.owner < (int)b.units.size() &&
				b.units[shot.owner].vt_status[VT_ST_CONFUSION] < 0.0f) {
			flip = b.vt_roll(100) < b.rules.vt.confusion_miss;
		}
		if (us == 0 && !flip) {
			units_in_rect(shot.team, shot.pos, shot.w, shot.h, first, out);
			return;
		}
		for (const Unit &o : b.units) {
			if (!o.alive) continue;
			bool take;
			if (o.id == shot.owner) {
				take = (us & 4) != 0;
			} else if (us == 7) {
				take = false;
			} else {
				const bool aimed = (((us & 1) != 0) != flip) == (o.team == shot.team);   // 狙う側（1 なら味方の側）
				take = aimed || (us & 2) != 0;
			}
			if (!take) continue;
			const Vec2 p = o.pos * CLASSIC_PX;
			const float rad = o.radius * CLASSIC_PX;
			const float dx = std::max(0.0f, std::abs(p.x - shot.pos.x) - shot.w * 0.5f);
			const float dy = std::max(0.0f, std::abs(p.y - shot.pos.y) - shot.h * 0.5f);
			if (dx * dx + dy * dy <= rad * rad) {
				out.push_back(o.id);
				if (first) return;
			}
		}
	}
	Vec2 unit_facing(int unit) const override {
		return unit >= 0 && unit < (int)b.units.size() ? b.units[unit].facing : Vec2(1, 0);
	}
	void turn_unit(int unit, Vec2 dir) override {
		if (unit >= 0 && unit < (int)b.units.size() && dir.length_sq() > 1e-6f) b.units[unit].facing = dir.normalized();
	}
	int unit_kind(int unit) const override {
		const Unit &o = b.units[unit];
		return o.fixed ? CLASSIC_DEATH_OBJECT : o.summon_source >= 0 ? CLASSIC_DEATH_SUMMON : 0;
	}
	bool hit(const ClassicShot &shot, const ClassicPart &part, int victim) override {
		if (shot.owner < 0 || shot.owner >= (int)b.units.size()) return false;
		Unit &u = b.units[shot.owner];
		Unit &o = b.units[victim];
		// 高い所の補正は今の攻撃と同じ（Ex で足した仕組み）。
		const int dh = std::clamp(u.h - o.h, 0, b.rules.high_ground_damage_max_steps);
		const float high = 1.0f + b.rules.high_ground_damage_per_step * (float)dh;
		const float dmg = b.vt_damage_of(u, o, part.vt, part.range / CLASSIC_PX, 1.0f) * high;
		o.hp -= dmg;
		Event e;
		e.type = EV_HIT;
		e.a = u.id;
		e.b = o.id;
		e.flags = (part.func == CLASSIC_MISSILE ? 1 : 0) | (dh > 0 ? 2 : 0);
		// exp_per（#1985）：倍率（%）＋1 を 256 倍して flags の上の桁に入れる（0 なら書いていない）。成長の数え方が読む。
		if (part.exp_per >= 0) e.flags |= (part.exp_per + 1) << 8;
		e.value = dmg;
		e.cast_profile = -1;
		b.events.push_back(e);
		if (part.flash_hit) {   // 当たった相手の所の光（#1983、原作 0x551177 → 0x576F10）
			Event f;
			f.type = EV_CLASSIC_FLASH;
			f.a = o.id;
			f.b = -1;
			f.value = (float)shot.part;
			b.events.push_back(f);
		}
		if (o.hp <= 0.0f && o.alive) {
			b.kill(o);
			return !o.alive;
		}
		// 状態異常（#1894）：倒れなかった相手だけ。原作はダメージの処理の後段で掛けてから吹き飛ばす。
		if (!part.add_kind.empty() && o.alive) {
			b.classic_apply_status(u, o, part, dmg);
			if (!o.alive) return true;
		}
		if (part.knock != 0) knock(shot, part, o);
		return false;
	}
	// 吹き飛ばし（#1892、原作 0x578431〜0x578543）。倒れなかった相手だけ。
	//   乱数 floor(rand × (knock_power + 1)) が相手の no_knock 以上なら吹き飛ぶ（乱数は knock のある部品だけ引く）。
	//   向き（原作 0x54D9A0）：速さのあるまっすぐの弾なら弾の進む向き、そうでなければ弾から相手へ。負の knock は逆向き。
	//   もう一度当たったら残りを上書きする（原作も +0x1E4E0 を書きかえる）。
	void knock(const ClassicShot &shot, const ClassicPart &part, Unit &o) {
		const int64_t sides = (int64_t)part.knock_power + 1;
		const int64_t roll = (int64_t)std::floor((double)b.rng.randf() * (double)sides);
		if (roll < (int64_t)b.types[o.type].vt.no_knock) return;
		Vec2 dir = shot.dir;
		if (part.speed == 0.0f || part.movetype != CLASSIC_MOVE_STRAIGHT) {
			const Vec2 d = o.pos * CLASSIC_PX - shot.pos;
			if (d.length_sq() > 1e-6f) dir = d.normalized();
		}
		if (dir.length_sq() < 1e-6f) dir = Vec2(1, 0);
		ClassicKnock &k = o.classic_knock;
		k.dir = part.knock < 0 ? dir * -1.0f : dir;
		k.left = (float)std::abs((int64_t)part.knock);
		k.speed = part.knock_speed > 0.0f ? part.knock_speed : CLASSIC_KNOCK_SPEED;
		b.has_classic_knocks = true;
	}
	float rand01() override { return b.rng.randf(); }
	void cutin(int number, int owner) override {
		Event e;
		e.type = EV_CLASSIC_CUTIN;
		e.a = owner;
		e.b = -1;
		e.value = (float)number;
		b.events.push_back(e);
	}
	void message(int number, int owner) override {
		Event e;
		e.type = EV_CLASSIC_MSG;
		e.a = owner;
		e.b = -1;
		e.value = (float)number;
		b.events.push_back(e);
	}
	Vec2 field_px() const override { return Vec2((float)b.W * CLASSIC_PX, (float)b.H * CLASSIC_PX); }
	void sound(int number, int owner) override {
		Event e;
		e.type = EV_CLASSIC_SOUND;
		e.a = owner;
		e.b = -1;
		e.value = (float)number;
		b.events.push_back(e);
	}
};

int Battle::add_classic_part(const ClassicPart &part) {
	// Lua の部品の後ろに登録の部品を足すと、途中保存の番号がずれるので断る。
	if (!classic_lua_parts.empty()) return -1;
	classic_book.parts.push_back(part);
	return (int)classic_book.parts.size() - 1;
}

// 部品の次の部品の一覧（next〜just_next）。輪や後で足す部品を指せるよう、部品を全部足した後に呼ぶ。
bool Battle::set_classic_part_next(int part, int list, const std::vector<int> &next) {
	if (part < 0 || part >= (int)classic_book.parts.size() || list < 0 || list >= CLASSIC_PART_LISTS) return false;
	for (int n : next) {
		if (n < 0 || n >= (int)classic_book.parts.size()) return false;
	}
	classic_book.parts[part].list(list) = next;
	return true;
}

int Battle::add_classic_skill(int entry_part) {
	if (entry_part < 0 || entry_part >= (int)classic_book.parts.size()) return -1;
	classic_book.skills.push_back({entry_part});
	return (int)classic_book.skills.size() - 1;
}

bool Battle::set_unit_type_classic_skill(int type, int skill, float range_min_px, float check_px) {
	if (type < 0 || type >= (int)types.size() || skill < -1 || skill >= (int)classic_book.skills.size()) return false;
	// 部品の next が範囲の外を指していたら登録しない（読み込む側の誤り）。
	for (const ClassicPart &p : classic_book.parts) {
		for (int i = 0; i < CLASSIC_PART_LISTS; i++) {
			for (int n : p.list(i)) {
				if (n < 0 || n >= (int)classic_book.parts.size()) return false;
			}
		}
	}
	UnitType &t = types[type];
	t.classic_skill = skill;
	t.classic_range_min = std::max(0.0f, range_min_px);
	t.classic_check = std::max(0.0f, check_px);
	return true;
}

bool Battle::set_unit_type_classic_gun_delay(int type, int key, int delay) {
	if (type < 0 || type >= (int)types.size() || key < -1 || key > CLASSIC_GUN_KEYS - 1 || (key >= 0 && (delay < 1 || delay > 10000))) return false;
	types[type].classic_gun_key = key;
	types[type].classic_gun_delay = key >= 0 ? delay : 0;
	return true;
}

bool Battle::set_unit_type_classic_alternates(int type, const std::vector<int> &profiles) {
	if (type < 0 || type >= (int)types.size() || profiles.size() > 8) return false;
	for (int p : profiles) {
		if (p < 0 || p >= (int)types.size() || p == type || types[p].classic_skill < 0) return false;
	}
	types[type].classic_alternates = profiles;
	return true;
}

// 突撃（#1929）：profile は突撃の技（func charge）を持つ技の型。consti は地形の番号ごとの地形の値（0〜100）。
bool Battle::set_unit_type_classic_charge(int type, int profile, const std::vector<int> &consti) {
	if (type < 0 || type >= (int)types.size() || profile < -1 || profile >= (int)types.size() || profile == type) return false;
	if (profile >= 0 && types[profile].classic_skill < 0) return false;
	for (int v : consti) {
		if (v < 0 || v > 100) return false;
	}
	types[type].classic_charge = profile;
	types[type].classic_consti = profile >= 0 ? consti : std::vector<int>();
	return true;
}

// 突撃の溜め（原作 0x57C600・0x544E10）：原作は 32px の1歩を踏み出すたびに溜めを 1 増やし、
// 今いる地形の値（移動の型の consti、無ければ 5）が 8 以上ならさらに 1 増やし、3 以下なら 0 に戻す。
// 原作は歩けなかった回に 1 減らすが、Ex には「1歩」の決まりが無いので減らさない（仮）。吹き飛ばし・slide の間は数えない。
void Battle::classic_charge_walked(Unit &u, Vec2 before) {
	const UnitType &t = types[u.type];
	if (t.classic_charge < 0 || u.classic_knock.active() || u.classic_slide.active()) return;
	u.classic_charge_walk += (u.pos - before).length() * CLASSIC_PX;
	while (u.classic_charge_walk >= 32.0f) {
		u.classic_charge_walk -= 32.0f;
		u.classic_charge++;
		int consti = 5;
		if (in_map(u.pos) && !terrain_cells.empty()) {
			const int kind = terrain_cells[cidx(u.pos)].ground;
			if (kind >= 0 && kind < (int)t.classic_consti.size()) consti = t.classic_consti[kind];
		}
		if (consti >= 8) {
			u.classic_charge++;
		} else if (consti <= 3) {
			u.classic_charge = 0;
		}
	}
}

// 突撃を撃つ（原作 0x546A30）：溜めが技の height 以上で、目標が前（8方向で左右 2 つ以内）にいれば、
// 突撃の技を rush 回（0 なら 1 回）使い、溜めを減らす（rush が 0 なら 0、そうでなければ min(溜め, rush×height)−height）。
// 届く距離は見ない（原作どおり）。撃てたら true。
bool Battle::try_classic_charge(Unit &u, Unit &target) {
	const UnitType &t = types[u.type];
	if (t.classic_charge < 0 || u.classic_charge <= 0) return false;
	const UnitType &charge = types[t.classic_charge];
	const ClassicPart &entry = classic_book.parts[classic_book.skills[charge.classic_skill].entry];
	if (u.classic_charge < entry.height) return false;
	const Vec2 d = target.pos - u.pos;
	if (d.length_sq() < 1e-8f) return false;
	const auto octant = [](Vec2 v) { return ((int)std::lround(std::atan2(v.y, v.x) / 0.78539816f) + 8) % 8; };
	const int diff = std::abs(octant(u.facing) - octant(d));
	if (4 - std::abs(diff - 4) > 2) return false;
	const int height = std::max(0, (int)entry.height);
	if (entry.rush < 1) {
		u.classic_charge = 0;
	} else {
		u.classic_charge = std::min(u.classic_charge, entry.rush * height) - height;
	}
	bool fired = false;
	for (int i = 0; i < std::max(1, entry.rush); i++) {
		fired = cast_classic(u, &target, target.pos, charge) || fired;
	}
	if (fired) u.facing = d.normalized();
	return fired;
}

bool Battle::classic_heals(const UnitType &t) const {
	if (classic_heal_part(t) != nullptr) return true;
	for (int alt : t.classic_alternates) {
		if (classic_heal_part(types[alt]) != nullptr) return true;
	}
	return false;
}

// 複数の技（#1797）：この技の型（profile、−1 なら自分の型）で、今 o へ使えるか。
// 原作は技の種類ごとに調べる（0x57C180 から 0x57EB40・0x57F190 など）。ここでは Ex にある決まり
// （魔力・届く距離・range_min・special・召喚の上限、回復なら届く所に傷ついた味方がいるか）で見る（仮）。
bool Battle::classic_choice_usable(const Unit &u, const Unit &o, int profile, float lunge, bool ready) const {
	const UnitType &t = types[profile < 0 ? u.type : profile];
	if (t.classic_skill < 0 || t.classic_skill >= (int)classic_book.skills.size()) return profile < 0 && (!ready || skill_ready(u));
	const ClassicPart &entry = classic_book.parts[classic_book.skills[t.classic_skill].entry];
	if (ready && !skill_ready(u, profile)) return false;
	// 魔力が足りない技は、待っても使えるとは限らない（原作は使えない技として飛ばして動く）。
	if (!ready && rules.vt.enabled && !vt_mp_enough(u, profile)) return false;
	if (ready && classic_gun_waiting(u, t)) return false;   // gun_delay・delay の待ち（#1824・#1862）
	if (entry.func == CLASSIC_HEAL) {
		// 回復：届く所（range、0 なら制限なし）に傷ついた味方がいれば使える。
		const Vec2 origin = u.pos * CLASSIC_PX;
		for (const Unit &ally : units) {
			if (!ally.alive || ally.fixed || ally.team != u.team || ally.hp >= ally.max_hp) continue;
			if (entry.range <= 0.0f || origin.distance_to(ally.pos * CLASSIC_PX) <= entry.range) return true;
		}
		return false;
	}
	// 自分の技（profile < 0）も届く距離を見る（#1815：ほかの技だけが届くときに、届かない自分の技を撃っていた）。
	if (!can_attack(u, o, lunge, false, profile)) return false;
	const float distance = (u.pos * CLASSIC_PX).distance_to(o.pos * CLASSIC_PX);
	if (t.classic_range_min > 0.0f && distance < t.classic_range_min) return false;
	if (entry.special > 0) {
		if (entry.special < 100 && u.classic_specials >= entry.special) return false;
		if (entry.func != CLASSIC_SUMMON && u.hp >= u.max_hp * 0.5f) return false;
	}
	if (entry.func == CLASSIC_SUMMON) {
		if (entry.special == 0 && u.classic_summons >= t.classic_summon_max) return false;
		if (t.classic_check > 0.0f && distance > t.classic_check) return false;
	}
	return true;
}

bool Battle::classic_any_usable_later(const Unit &u, const Unit &o, float lunge) const {
	if (classic_choice_usable(u, o, -1, lunge, false)) return true;
	for (int alt : types[u.type].classic_alternates) {
		if (classic_choice_usable(u, o, alt, lunge, false)) return true;
	}
	return false;
}

int Battle::pick_classic_profile(const Unit &u, const Unit &o, float lunge) const {
	if (classic_choice_usable(u, o, -1, lunge)) return -1;
	for (int alt : types[u.type].classic_alternates) {
		if (classic_choice_usable(u, o, alt, lunge)) return alt;
	}
	return -2;
}

const ClassicPart *Battle::classic_heal_part(const UnitType &t) const {
	if (t.classic_skill < 0 || t.classic_skill >= (int)classic_book.skills.size()) return nullptr;
	const int entry = classic_book.skills[t.classic_skill].entry;
	if (entry < 0 || entry >= (int)classic_book.parts.size()) return nullptr;
	const ClassicPart &p = classic_book.parts[entry];
	return p.func == CLASSIC_HEAL ? &p : nullptr;
}

// 原作式の回復（#1494 段階3、CLASSIC-SKILL.md §3、解析 §5.1・§16.2）。
// ・隣に敵がいて range_min ≠ 0 なら使わない。
// ・距離（中心どうし、px）が range 以内の傷ついた味方に効く。allfunc なら全員（random_space_min より遠い人だけ）、
//   そうでなければ一番多く体力を失った1人（同じなら近い人、さらに同じなら番号の小さい人。仮）。
// ・量は威力の元 × pct（守りは引かない。乱数は使わない。仮）。最大体力で止まる。
// ・効いた人ごとに、その人の所から次の部品を出す（光などの演出に使う）。
void Battle::resolve_classic_heal(Unit &caster, const UnitType &type, const ClassicPart &heal, std::vector<Unit *> &wounded,
		const SkillCastGate &casts) {
	if (classic_gun_waiting(caster, type)) return;   // gun_delay の待ち（#1824）
	if (heal.range_min > 0.0f && nearest_enemy(caster, rules.engage_radius) >= 0) {
		const Unit &near = units[nearest_enemy(caster, rules.engage_radius)];
		if (std::max(0.0f, caster.pos.distance_to(near.pos) - caster.radius - near.radius) <= 0.5f) return;
	}
	const Vec2 origin = caster.pos * CLASSIC_PX;
	std::vector<Unit *> chosen;
	Unit *best = nullptr;
	float best_loss = 0, best_distance = 0;
	for (Unit *target : wounded) {
		if (!target->alive || target->hp >= target->max_hp) continue;
		const float distance = origin.distance_to(target->pos * CLASSIC_PX);
		if (heal.range > 0.0f && distance > heal.range) continue;
		if (heal.allfunc) {
			if (distance > heal.random_space_min || target == &caster) chosen.push_back(target);
			continue;
		}
		const float loss = target->max_hp - target->hp;
		if (best && (loss < best_loss || (loss == best_loss && distance >= best_distance))) continue;
		best = target;
		best_loss = loss;
		best_distance = distance;
	}
	if (best) chosen.push_back(best);
	if (chosen.empty() || !casts.permits(caster, chosen.front(), tick)) return;
	const float amount = std::max(0.0f, vt_strength_of(caster, heal.vt));
	if (amount <= 0.0f) return;
	ClassicBridge bridge(*this);
	if (classic.shots.empty()) classic.frame_count = (int64_t)(tick - 1) * 100 / std::max(1, rules.tick_rate);
	const int part_index = (int)(&heal - classic_book.parts.data());
	bool any = false;
	for (Unit *target : chosen) {
		const float before = target->hp;
		target->hp = std::min(target->max_hp, before + amount);
		const float recovered = target->hp - before;
		if (recovered <= 0.0f) continue;
		any = true;
		events.push_back({EV_HEAL, caster.id, target->id, 0, recovered, -1});
		const Vec2 at = target->pos * CLASSIC_PX;
		classic.follow(classic_book, part_index, type.classic_skill, caster.id, caster.team, at, at - origin, target->id,
				bridge);
	}
	if (!any) return;
	const Vec2 direction = chosen.front()->pos - caster.pos;
	if (!heal.allfunc && direction.length_sq() > 0) caster.facing = direction.normalized();
	spend_skill(caster, type.cooldown * caster.m_cooldown);
	vt_spend_mp(caster, type);
	classic_gun_start(caster, type);
}

// 発動（§2.1）。目標との距離（中心どうし、px）が range_min 以上でなければ使わない。
// check（届く距離）は今の射程 reach（マス）で can_attack が確かめている。
bool Battle::cast_classic(Unit &u, Unit *target, Vec2 point, const UnitType &t) {
	const Vec2 aim = (target ? target->pos : point) * CLASSIC_PX;
	const Vec2 origin = u.pos * CLASSIC_PX;
	if (t.classic_range_min > 0.0f && origin.distance_to(aim) < t.classic_range_min) return false;
	if (classic_gun_waiting(u, t)) {
		// gun_delay の待ち（#1824）。原作は技を使えなくても行動の回を使うので、待ち（ゲージ）だけ使う。
		spend_skill(u, t.cooldown * u.m_cooldown);
		return false;
	}
	{
		const ClassicPart &entry = classic_book.parts[classic_book.skills[t.classic_skill].entry];
		// 必殺技（special、#1586。原作 0x57BC10）：100 未満なら使えるのはその回数まで。召喚でなければ体力が半分を切ってから（仮）。
		if (entry.special > 0) {
			if (entry.special < 100 && u.classic_specials >= entry.special) return false;
			if (entry.func != CLASSIC_SUMMON && u.hp >= u.max_hp * 0.5f) return false;
		}
		// 幻覚（#1894、原作 0x546D58・0x57E788）：幻覚の値が負なら、乱数 0〜99 が illusion_miss 未満のとき技の中身を出さない。
		// 待ちと魔力は使ったことにする（true を返す）。
		if (vt_has_status(u, VT_ST_ILLUSION) && vt_roll(100) < rules.vt.illusion_miss) return true;
		// 召喚（#1583）：弾を出さず、刻みの終わりにユニットを出す。
		if (entry.func == CLASSIC_SUMMON) {
			if (!order_classic_summon(u, target, t, entry)) return false;
			if (entry.special > 0) u.classic_specials++;
			return true;
		}
	}
	// 弾が無かったあいだのコマは数えない（前の刻みまでに追いついた所から動き始める）。
	if (classic.shots.empty()) classic.frame_count = (int64_t)(tick - 1) * 100 / std::max(1, rules.tick_rate);
	ClassicBridge bridge(*this);
	if (classic.cast(classic_book, t.classic_skill, u.id, u.team, origin, aim, target ? target->id : -1, bridge) <= 0) return false;
	if (classic_book.parts[classic_book.skills[t.classic_skill].entry].special > 0) u.classic_specials++;
	// slide（#1690）：入口の部品に slide があれば撃ち手を滑らせる（正＝目標の側）。
	const ClassicPart &entry = classic_book.parts[classic_book.skills[t.classic_skill].entry];
	if (entry.slide != 0.0f && entry.slide_speed > 0.0f) {
		Vec2 dir = (target ? target->pos : point) - u.pos;
		dir = dir.length_sq() > 1e-6f ? dir.normalized() : u.facing;
		ClassicSlide &s = u.classic_slide;
		s.dir = entry.slide > 0.0f ? dir : dir * -1.0f;
		s.out = std::fabs(entry.slide);
		s.back = 0;
		s.speed = entry.slide_speed;
		s.delay = (float)std::max(0, entry.slide_delay);
		s.stamp = entry.slide_stamp;
		has_classic_slides = true;
	}
	return true;
}

// 原作式の召喚の注文（CLASSIC-SKILL.md §2.6、解析 §16.1）。使えない条件に当たれば false。
// 出す所：向き d は目標への8方向（無ければ向いている方）。check があれば目標の中心 + 方向[d] × 32px、
// 無ければ自分の中心 + 方向[d] × range（0 なら 32px、仮）。方向[d] は斜めも成分 ±1（仮）。
bool Battle::order_classic_summon(Unit &u, Unit *target, const UnitType &t, const ClassicPart &part) {
	if (u.summon_source >= 0 && u.classic_summon_level < 0.0f) return false;   // 今の召喚物は原作式でも呼ばない（Ex の決まり）
	int alive_units = 0;
	for (const Unit &o : units) alive_units += o.alive ? 1 : 0;
	if (alive_units >= 500) return false;   // 原作 btl_unitmax の既定
	const int count = std::max(1, part.rush);
	if (part.special == 0 && u.classic_summons >= t.classic_summon_max) return false;
	const float check = t.classic_check;
	if (check > 0.0f && (target == nullptr || u.pos.distance_to(target->pos) * CLASSIC_PX > check)) return false;
	if (part.summon_type < 0 && part.summon_list.empty()) return false;
	Vec2 toward = target ? target->pos - u.pos : u.facing;
	if (toward.length_sq() < 1e-8f) toward = u.facing;
	const float angle = std::round(std::atan2(toward.y, toward.x) / 0.78539816f);
	const Vec2 step(std::round(std::cos(angle * 0.78539816f)), std::round(std::sin(angle * 0.78539816f)));
	const float reach = check > 0.0f ? 32.0f : (part.range > 0.0f ? part.range : 32.0f);
	const Vec2 base = check > 0.0f ? target->pos : u.pos;
	ClassicSummonOrder order;
	order.caster = u.id;
	order.part = (int)(&part - classic_book.parts.data());
	order.count = count;
	order.anchor = base + step * (reach / CLASSIC_PX);
	classic_summon_orders.push_back(order);
	u.classic_summons += count;
	return true;
}

// 刻みの終わりに注文どおり出す。1回の注文で1つの部隊になる（先頭が隊長）。
// 兵種は summon_type、無ければ summon_list から next_order なら順に、でなければ1体ごとに乱数で選ぶ。
void Battle::resolve_classic_summons() {
	const std::vector<ClassicSummonOrder> orders = std::move(classic_summon_orders);
	classic_summon_orders.clear();
	const size_t before = units.size();
	for (const ClassicSummonOrder &order : orders) {
		if (order.caster < 0 || order.caster >= (int)units.size() || !units[order.caster].alive) continue;
		const ClassicPart &part = classic_book.parts[order.part];
		std::vector<int> picks;
		for (int i = 0; i < order.count; i++) {
			int type = part.summon_type;
			if (type < 0) {
				const int n = (int)part.summon_list.size();
				type = part.summon_list[part.next_order ? i % n : std::min(n - 1, (int)(rng.randf() * (float)n))];
			}
			if (type >= 0 && type < (int)types.size()) picks.push_back(type);
		}
		if (picks.empty()) continue;
		const int caster = order.caster;
		const int team = units[caster].team;
		Squad summoned;
		summoned.id = (int)squads.size();
		summoned.team = team;
		summoned.facing = units[caster].facing;
		summoned.mv.style = squads[units[caster].squad].mv.style;   // 呼んだ人の部隊の動き方を受け継ぐ（#1813）
		summoned.mv.keep_form = squads[units[caster].squad].mv.keep_form;
		squads.push_back(summoned);
		const std::vector<Vec2> slots = formation((int)picks.size() - 1);
		int placed = 0;
		for (int type : picks) {
			Vec2 at = order.anchor;
			const std::vector<Vec2> spots = summon_positions_at(order.anchor, team, types[type], 1);
			const int cell = in_map(at) ? cidx(at) : -1;
			const bool free_here = cell >= 0 && walk[cell] != 2 &&
					walkable(cell, types[type].fly ? 1 : (layer(types[type].mt) != nullptr ? types[type].mt : 0)) &&
					!std::any_of(units.begin(), units.end(), [&](const Unit &o) {
						const float r = o.radius + types[type].radius;
						return o.alive && (o.pos - at).length_sq() < r * r;
					});
			if (!free_here) {
				if (spots.empty()) continue;
				at = spots[0];
			}
			Squad &squad = squads.back();
			const int unit = add_unit(squad, type, at, caster);
			Unit &child = units[unit];
			child.classic_summon_level = part.summon_level > 0.0f ? part.summon_level : 100.0f;
			child.h = hts[cidx(child.pos)];
			child.effects = effects_at(child.pos, child.fly);
			if (placed == 0) {
				squad.leader = unit;
			} else {
				child.slot = slots[placed - 1];
			}
			units[caster].summon_alive++;
			placed++;
		}
		if (placed == 0) squads.pop_back();
	}
	if (units.size() != before) next.resize(units.size(), -1);
}

bool Battle::classic_forward(const UnitType &t) const {
	if (t.classic_skill < 0 || t.classic_skill >= (int)classic_book.skills.size()) return false;
	const int entry = classic_book.skills[t.classic_skill].entry;
	return entry >= 0 && entry < (int)classic_book.parts.size() && classic_book.parts[entry].forward;
}

// slide を1刻み進める（原作は1コマずつ。1刻みは 100 ÷ 刻みの数 コマ）。行けない所に当たったら、
// 留まる型でも元の所へ戻る（原作の説明どおり。仮）。留まらない型は滑った分だけ戻る。
void Battle::advance_classic_slides() {
	const float frames = 100.0f / std::max(1, rules.tick_rate);
	bool any = false;
	for (Unit &u : units) {
		ClassicSlide &s = u.classic_slide;
		if (!s.active()) continue;
		if (!u.alive) {
			s = ClassicSlide{};
			continue;
		}
		any = true;
		float budget = frames;
		if (s.delay > 0.0f) {
			const float used = std::min(s.delay, budget);
			s.delay -= used;
			budget -= used;
			if (budget <= 0.0f) continue;
		}
		float step = s.speed * budget;
		const bool going = s.out > 0.0f;
		const float want = std::min(step, going ? s.out : s.back);
		const Vec2 goal = u.pos + (going ? s.dir : s.dir * -1.0f) * (want / CLASSIC_PX);
		if (lunge_path_open(u, goal)) {
			u.pos = goal;
			if (going) {
				s.out -= want;
				if (!s.stamp) s.back += want;
			} else {
				s.back -= want;
			}
		} else if (going) {
			// 行けない：ここまで滑った分を戻る（留まる型も、原作の説明では戻っていく）。
			const float gone = s.stamp ? 0.0f : s.back;
			s.out = 0;
			s.back = s.stamp ? 0.0f : gone;
		} else {
			s.back = 0;
		}
		if (s.out <= 1e-4f) s.out = 0;
		if (s.back <= 1e-4f) s.back = 0;
	}
	has_classic_slides = any;
}

// 吹き飛ばされている兵を動かす（#1892、原作 0x57ABB2〜0x57AD36）。1コマに speed px、進めない所では動かずに残りを減らす。
// 原作は一度に動く長さ（4 px 以上）を決めて道を調べ、塞がっていたらその長さを半分にして残りから引く。ここでは刻みの分を引く（仮）。
void Battle::advance_classic_knocks() {
	const float frames = 100.0f / std::max(1, rules.tick_rate);
	bool any = false;
	for (Unit &u : units) {
		ClassicKnock &k = u.classic_knock;
		if (!k.active()) continue;
		if (!u.alive) {
			k = ClassicKnock{};
			continue;
		}
		const float want = std::min(k.left, k.speed * frames);
		const Vec2 goal = u.pos + k.dir * (want / CLASSIC_PX);
		if (lunge_path_open(u, goal)) u.pos = goal;
		k.left -= want;
		if (k.left <= 1e-4f) k = ClassicKnock{};
		else any = true;
	}
	has_classic_knocks = any;
}

int Battle::add_classic_lua_graph(const std::vector<uint8_t> &key, std::vector<ClassicPart> parts) {
	for (const ClassicLuaGraph &g : classic_lua_graphs) {
		if (g.key == key) return g.first;
	}
	if (parts.empty() || key.empty() || key.size() > 65536 ||
			classic_lua_parts.size() + parts.size() > (size_t)CLASSIC_LUA_PARTS_MAX) {
		return -1;
	}
	const int fixed = classic_fixed_parts();
	const int first = (int)classic_book.parts.size();
	const int count = (int)parts.size();
	for (ClassicPart &p : parts) {
		std::array<std::vector<int> *, CLASSIC_PART_LISTS> lists{};
		for (int i = 0; i < CLASSIC_PART_LISTS; i++) lists[i] = &p.list(i);
		for (std::vector<int> *list_ptr : lists) {
			std::vector<int> &list = *list_ptr;
			for (int &n : list) {
				if (n >= 0) {
					if (n >= count) return -1;
					n += first;
				} else {
					n = -n - 1;
					if (n >= fixed) return -1;
				}
			}
		}
	}
	for (const ClassicPart &p : parts) {
		classic_book.parts.push_back(p);
		classic_lua_parts.push_back(p);
	}
	classic_lua_graphs.push_back({key, first, count});
	return first;
}

int Battle::fire_classic_part(int part, int owner, int target, int at_unit) {
	if (part < 0 || part >= (int)classic_book.parts.size()) return 0;
	if (owner < 0 || owner >= (int)units.size() || !units[owner].alive) return 0;
	const Unit &u = units[owner];
	Vec2 origin = u.pos;
	if (at_unit >= 0) {
		if (at_unit >= (int)units.size() || !units[at_unit].alive) return 0;
		origin = units[at_unit].pos;
	}
	int aim_unit = target;
	if (aim_unit < 0 || aim_unit >= (int)units.size() || !units[aim_unit].alive) aim_unit = -1;
	if (aim_unit < 0 && u.target >= 0 && u.target < (int)units.size() && units[u.target].alive) aim_unit = u.target;
	Vec2 aim = aim_unit >= 0 ? units[aim_unit].pos : origin + u.facing;
	// 自分の所から自分へ（相手の所から出して相手を狙うなど）は、持ち主から相手への向きにする。
	if ((aim - origin).length_sq() < 1e-6f) aim = origin + (aim_unit >= 0 ? units[aim_unit].pos - u.pos : u.facing);
	if ((aim - origin).length_sq() < 1e-6f) aim = origin + u.facing;
	if (classic.shots.empty()) classic.frame_count = (int64_t)tick * 100 / std::max(1, rules.tick_rate);
	ClassicBridge bridge(*this);
	return classic.cast_part(classic_book, part, -1, u.id, u.team, origin * CLASSIC_PX, aim * CLASSIC_PX, aim_unit, bridge);
}

// 原作の 1 秒 100 コマ。Ex の刻みの終わりまでに「刻み × 100 ÷ tick_rate」の切り捨てまでコマを進める。
void Battle::advance_classic_shots() {
	ClassicBridge bridge(*this);
	const int64_t goal = (int64_t)tick * 100 / std::max(1, rules.tick_rate);
	while (classic.frame_count < goal && !classic.shots.empty()) {
		classic.step_frame(classic_book, bridge);
	}
	// 弾が無いあいだはコマを数えずに追いつく（次の弾は今の刻みから数える）。
	if (classic.shots.empty()) classic.frame_count = goal;
}


// ---- 動き方の型（move_style、#1813） ----
// classic は原作の動き（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22。静的解析だけで実機の照合はまだ）を、この戦闘の考え方に写したもの。
//   原作の「部隊（Troop）」＝ここの部隊、原作の「部隊の中心（最初の生きているユニット）」＝ここの隊長（倒れたら次の人が隊長になる）。
//   原作の px はこの戦闘のマス×32（原作式の技と同じ換算 CLASSIC_PX）。原作のコマ（1秒＝100コマ）は刻みに直す（classic_ticks）。

bool Battle::set_squad_move_style(int squad, int style, bool keep_form) {
	if (squad < 0 || squad >= (int)squads.size() || style < 0 || style >= MOVE_STYLE_COUNT) return false;
	Squad &sq = squads[squad];
	if (sq.mv.style != style) {
		// 型を変えたら、前の型の状態を消す（兵の追う・下がるも）。
		sq.mv = SquadMoveState{};
		sq.mv.style = style;
		for (int id : sq.members) {
			units[id].mv.chase = false;
			units[id].mv.escape = false;
		}
	}
	sq.mv.keep_form = keep_form;
	if (!keep_form) sq.mv.regroup = false;
	return true;
}

// 戦場全体でいちばん近い敵（§22.6「敵を探す距離に上限は無い」）。決まりは nearest_enemy と同じ（同じ距離なら番号の小さい方）。
int Battle::nearest_enemy_field(const Unit &u) const {
	const bool needs_live = needs_live_target(u);
	int best = -1;
	float best_d = 0.0f;
	for (const Unit &o : units) {
		if (!o.alive || o.id == u.id || !enemy_candidate(u, o, needs_live)) continue;
		const float d = u.pos.distance_to(o.pos) - o.radius - u.radius;
		if (best < 0 || d < best_d) {
			best_d = d;
			best = o.id;
		}
	}
	return best;
}

// 兵が1人で追い始める距離（原作の attack_range、px）。兵種の欄 > 型の既定 > rules.engage_radius（今の「近くの敵」の広さ）。
float Battle::classic_attack_range_px(const UnitType &t) const {
	if (t.move_tuning.attack_range >= 0.0f) return t.move_tuning.attack_range;
	if (move_params.classic.attack_range_px >= 0.0f) return move_params.classic.attack_range_px;
	return rules.engage_radius * CLASSIC_PX;
}

// 隊列の移動の残りの道（原作 0x576BE0、px）。隊長は道の残り、兵はそれに自分の隊列の位置までの距離を足す。
float Battle::formation_left_px(const Unit &u, const Squad &sq) const {
	const Unit &leader = units[sq.leader];
	float left = 0.0f;
	if (sq.order != ORDER_NONE && !sq.mv.regroup) {
		Vec2 at = leader.pos;
		for (size_t i = (size_t)std::max(0, sq.path_i); i < sq.path.size(); i++) {
			left += at.distance_to(sq.path[i]);
			at = sq.path[i];
		}
		left += at.distance_to(sq.goal);
	}
	if (u.id != sq.leader) left += u.pos.distance_to(slot_world(sq, leader.pos, u.slot));
	return left * CLASSIC_PX;
}

// 隣に敵がいる（§22.3 の latch）：届いている近接の兵、または届いていて隙間が hand_px 以内の射撃の兵。行動するまで歩かない。
bool Battle::classic_latched(const Unit &u, const Unit &o) const {
	const UnitType &t = types[u.type];
	if (!t.ranged || classic_forward(t)) return true;
	const float gap = u.pos.distance_to(o.pos) - u.radius - o.radius;
	return gap * CLASSIC_PX <= move_params.classic.hand_px;
}

// 敵を探した刻みに、追う・下がるを決め直す（原作では行動の回ごと。§22.4 の 0x57D1D0・0x57D680）。
void Battle::classic_decide(Unit &u, Squad &sq, int tgt) {
	const MoveStyleParams::Classic &p = move_params.classic;
	UnitMoveState &m = u.mv;
	const bool was_chasing = m.chase;
	m.chase = false;
	m.escape = false;
	if (tgt < 0 || u.fixed || sq.mv.regroup || sq.follow_target >= 0 || sq.leash_returning) return;
	const Unit &o = units[tgt];
	const UnitType &t = types[u.type];
	const float distance = u.pos.distance_to(o.pos) * CLASSIC_PX;
	const bool ai = cpu_drives(sq);
	if (!t.ranged || classic_forward(t)) {
		// 近接：attack_range 以内で、隊列の残りの道が 64px（CPU）／32px（人）以下なら、隊列を離れて目標を追う。
		// 追い始めたら隊列の道は捨てたことになる（原作）ので、続けて追う間は残りの道を見ない。
		const float limit = ai ? p.chase_path_ai_px : p.chase_path_player_px;
		m.chase = distance <= classic_attack_range_px(t) && (was_chasing || formation_left_px(u, sq) <= limit);
		return;
	}
	// 射撃：追わない。escape_range 以内に近づかれたら、目標から離れる向きへ escape_run 下がる。
	const float range = t.move_tuning.escape_range >= 0.0f ? t.move_tuning.escape_range : p.escape_range_px;
	if (range <= 0.0f || distance > range) return;
	if (formation_left_px(u, sq) > (ai ? range : p.chase_path_player_px)) return;
	const float run = t.move_tuning.escape_run >= 0.0f ? t.move_tuning.escape_run : p.escape_run_px;
	Vec2 away = u.pos - o.pos;
	away = away.length_sq() > 1e-8f ? away.normalized() : u.facing * -1.0f;
	Vec2 to = u.pos + away * (run / CLASSIC_PX);
	to.x = std::clamp(to.x, 0.01f, (float)W - 0.01f);
	to.y = std::clamp(to.y, 0.01f, (float)H - 0.01f);
	m.escape = true;
	m.escape_to = to;
}

// 動き方 classic の兵の歩き方（§22.4 の IdleMove 0x57C600）：追う先 → 下がる先 → 隊列の位置。
void Battle::move_classic(Unit &u, Squad &sq, int tgt) {
	const MoveStyleParams::Classic &p = move_params.classic;
	UnitMoveState &m = u.mv;
	const UnitType &t = types[u.type];
	// wake_range：目標がこれより遠い間は動かない。一度近づいたら以後は使わない。
	if (!m.woke && t.move_tuning.wake_range > 0.0f) {
		if (tgt < 0 || u.pos.distance_to(units[tgt].pos) * CLASSIC_PX > t.move_tuning.wake_range) {
			m.chase = false;
			m.escape = false;
			return;
		}
		m.woke = true;
	}
	if (tgt < 0) m.chase = false;
	if (m.chase) {
		const Unit &o = units[tgt];
		// 高低差で届かない相手へは歩いて寄らない（今の決まりと同じ）。原作は追う先の 32px 手前で止まるが、ここでは
		// 兵の大きさと技の届く距離が原作と違うので、技が届いた所で止まる（届けば update_unit の攻撃の側に入る）。
		if (u.fly || std::abs(u.h - o.h) <= rules.melee_max_height_diff) {
			move_to(u, o.pos, 1.0f);
			return;
		}
		m.chase = false;
	}
	if (m.escape) {
		if (u.pos.distance_to(m.escape_to) * CLASSIC_PX >= p.escape_stop_px) move_to(u, m.escape_to, 1.0f);
		return;   // 下がる先に着いたら、次に決め直すまで待つ
	}
	if (sq.leader == u.id && sq.mv.regroup) return;   // 組み直しの間、中心は待つ（兵は隊列の位置へ戻る）
	move_in_formation(u, sq, 1.0f);
}

// 部隊のまとまり（§22.5 の 0x569360）：中心から「隊列の横幅＋中心の直径」以内にいる兵の割合が keep_form_ratio 以上。
bool Battle::classic_cohesive(const Squad &sq) const {
	const Unit &centre = units[sq.leader];
	int alive = 0;
	float diameter = 0.0f;
	for (int id : sq.members) {
		const Unit &x = units[id];
		if (!x.alive || x.fixed) continue;
		alive++;
		diameter += x.radius * 2.0f;
	}
	if (alive <= 1) return true;
	const float columns = std::max(1.0f, std::ceil(std::sqrt((float)alive)));
	const float reach = diameter / (float)alive * columns + centre.radius * 2.0f;
	int others = 0, near = 0;
	for (int id : sq.members) {
		const Unit &x = units[id];
		if (!x.alive || x.fixed || id == sq.leader) continue;
		others++;
		if (x.pos.distance_to(centre.pos) <= reach) near++;
	}
	return others == 0 || (float)near >= (float)others * move_params.classic.keep_form_ratio;
}

// CPU の部隊に、狙った敵の今の位置へ隊列の移動を出す（§22.5 の 0x5690C0 → 0x569730）。force でなければ、
// 狙いがあまり動いていないときは道を引き直さない。
void Battle::classic_issue(Squad &sq, const Unit &leader, bool force) {
	if (sq.mv.target < 0 || !units[sq.mv.target].alive) return;
	const Unit &o = units[sq.mv.target];
	if (!force && sq.order == ORDER_ATTACK && sq.goal.distance_to(o.pos) < 1.0f) return;
	sq.order = ORDER_ATTACK;
	sq.has_arrive_facing = false;
	sq.target_squad = o.squad;
	sq.goal = o.pos;
	make_path(sq, leader);
}

// 動き方 classic の部隊（§22.5）。keep_form の組み直しと、CPU の部隊の命令（中心の狙いの位置へ隊列ごと進む）。
// CPU が動かす部隊なら命令を出して true（update_squad の今の命令の処理を通らない）。人が動かす部隊は false。
bool Battle::update_squad_classic(Squad &sq, const Unit &leader) {
	const MoveStyleParams::Classic &p = move_params.classic;
	SquadMoveState &m = sq.mv;
	if (m.keep_form) {
		const int interval = classic_ticks(p.keep_form_frames);
		if (m.form_timer < 0) m.form_timer = sq.id % interval;   // 部隊ごとに調べる刻みをずらす（原作は R(0, 100)）
		if (m.form_timer-- <= 0) {
			m.form_timer = interval - 1;
			const bool together = classic_cohesive(sq);
			if (!together && !m.regroup) {
				m.regroup = true;
				for (int id : sq.members) {
					units[id].mv.chase = false;
					units[id].mv.escape = false;
				}
			} else if (together && m.regroup) {
				m.regroup = false;
				classic_issue(sq, leader, true);
			}
		}
	}
	if (!cpu_drives(sq) || sq.manual || sq.hold) {
		m.target = -1;
		m.delay = -1;
		return false;
	}
	// 予約した命令の待ちが終わったら出す。
	if (m.delay >= 0) {
		if (m.delay == 0) {
			m.delay = -1;
			classic_issue(sq, leader, true);
		} else {
			m.delay--;
		}
	}
	const int interval = classic_ticks(p.order_frames);
	if (m.target >= 0 && !units[m.target].alive) {
		m.target = -1;
		m.delay = -1;
		m.timer = 0;   // 狙いが倒れたら、この刻みに見直す
	}
	if (m.timer < 0) m.timer = sq.id % interval;   // 部隊ごとに見直す刻みをずらす
	if (m.timer-- > 0) return true;
	m.timer = interval - 1;
	// 中心（隊長）の狙い。中心が敵を探さない型（回復など）なら、中心からいちばん近い敵。
	int target = leader.target;
	if (target < 0 || !units[target].alive || units[target].team == sq.team) target = nearest_enemy_field(leader);
	if (target < 0) {
		// 狙う敵がいない命令：全員の行き先を消して止まる。
		m.target = -1;
		m.delay = -1;
		if (sq.order != ORDER_NONE) {
			sq.order = ORDER_NONE;
			sq.target_squad = -1;
			sq.has_arrive_facing = false;
			sq.path.clear();
			sq.path_i = 0;
		}
	} else if (target != m.target) {
		// 新しい狙い：R(0, 100) コマ待ってから出す。中心に道が無い（止まっている）ときは待たない。
		m.target = target;
		const bool idle = sq.order == ORDER_NONE || sq.path_i >= (int)sq.path.size();
		if (idle) {
			m.delay = -1;
			classic_issue(sq, leader, true);
		} else {
			const int frames = std::max(0, rng_index(p.order_delay_frames));
			m.delay = (int)((float)frames * (float)rules.tick_rate / 100.0f);
		}
	} else if (m.delay < 0 && !m.regroup) {
		classic_issue(sq, leader, false);   // 同じ狙い：動いていれば今の位置へ出し直す
	}
	return true;
}

} // namespace vx
