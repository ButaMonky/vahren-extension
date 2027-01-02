// 戦闘の計算の中心（C++）：全体の流れ。
// 考え方は試作05の battle_sim.gd と同じ（説明はそちらと README も参照）。
// ここにあるもの：乱数（PCG32）・準備（地図・兵種・ユニット・部隊を入れる）・命令（移動・攻撃・付いて行く）・
//   1刻み（Battle::step：1刻みで何をどの順に動かすか）・勝ち負けの判定・照合値（checksum）。
// 1刻みの中身は、次のファイルに分けてある（中身は分ける前と同じ）：
//   battle_squad_ai.cpp（部隊の作戦＝CPU の判断）・battle_unit.cpp（1体の行動）・battle_movement.cpp（歩く・押し合い）・
//   battle_shots.cpp（飛び道具）・battle_damage.cpp（攻撃と被害の式）・battle_effects.cpp（効果＝状態の変化）・
//   battle_support.cpp（回復・補助の技と対象選び）・battle_summon.cpp（召喚）・battle_classic.cpp（原作式の技）・
//   battle_move_style.cpp（動き方の型）・battle_terrain.cpp（地図の下調べ・地形の変化）・battle_pathfind.cpp（道探し）。
// 途中の保存と復元は battle_checkpoint.cpp。型（Unit・Squad など）の定義は battle_core.h。
// 守ること：自前の乱数だけを使う・ユニットは番号の順に処理する（辞書の並びで結果を変えない）。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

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

// ---- 準備（地図・兵種・ユニット・部隊を入れる） ----
void Battle::set_map(int w, int h, const std::vector<int> &heights, const std::vector<uint8_t> &p_walk,
		const std::vector<int> &p_move_cost, const std::vector<uint32_t> &terrain_effects) {
	edges_current.clear();
	gate_team.clear();
	borders.clear();
	shot_block.clear();   // 物が弾を止める・守るマス（#3117・#3118）は地図ごとに送り直す
	shot_owner.clear();   // 止められた弾が当たる物（#3117 の続き）も地図ごとに送り直す
	rubble_hp.clear();    // 瓦礫の体力（#3117 の続き）も地図ごとに入れ直す
	rubble_armor.clear();
	shot_cover.clear();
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
	setup_army_retreat(seed);
	setup_army_tactics(seed);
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
	// 能力の計算の型ごとの最初の値（原作式なら行動のゲージ・魔力・状態異常。battle_combat_*.cpp）。召喚・建物は乱数を引かない。
	combat().on_unit_added(*this, u, t, summon_source < 0 && !fixed);
	u.set_facing(sq.facing);
	u.next_search = u.id % std::max(1, rules.retarget_interval_ticks);
	sq.members.push_back(u.id);
	units.push_back(u);
	if (!fixed && t.classic_skill >= 0) start_classic_light(units.back());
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
// 戦闘中の技付与用。同じ兵種から事前登録した技違いの型だけに切り替える。
// 変身時の再初期化を通すと、詠唱・超過MP・行動待ちが失われる。
bool Battle::switch_skill_profile(int unit, int type) {
	if (winner != -1 || unit < 0 || unit >= (int)units.size() ||
			type < 0 || type >= (int)types.size()) return false;
	auto &actor = units[unit];
	if (!actor.alive || actor.fixed || actor.type == type) return false;
	const auto &src = types[actor.type];
	const auto &dst = types[type];
	if (dst.classic_skill < 0 || src.hp != dst.hp || src.radius != dst.radius ||
			src.mt != dst.mt || src.fly != dst.fly || src.vt.mp != dst.vt.mp) return false;
	actor.type = type;
	return true;
}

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
	combat().on_unit_transformed(*this, u, t);   // 能力の計算の型ごとの変身直後の値（battle_combat_*.cpp）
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

// ---- 命令（プレイヤーや台本からの指示） ----
void Battle::order_move(int squad, Vec2 p) {
	if (squad < 0 || squad >= (int)squads.size() || squads[squad].leader < 0) return;   // 範囲外の番号は無視する
	Squad &sq = squads[squad];
	sq.follow_person = sq.follow_target = -1;
	sq.manual = true;
	// 軍の作戦の進み方（#2425 ②、battle_army_tactics.cpp）で自分の枠へ歩いている兵は、その道を捨てる。
	//   捨てないと、兵は前の枠へ歩き続けて、この命令の行き先へ付いて行かない（AI の台本の ai.move、#2438）。
	army_march_stop(sq);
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

// ---- 1刻み（ここが戦闘の1コマの順番。中身は各ファイルへ） ----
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
	// ⓪ 下を通れる橋（#49）が壊れたら、橋の上にいた兵を落とす（battle_under.cpp）
	if (under_fall_pending) resolve_under_falls();
	// ① 近くの敵を探すための升目を作り直す（battle_unit.cpp）
	build_grid();
	double t1 = now_us();
	// ②a 軍の作戦（rules.vt.army_tactics、battle_army_tactics.cpp）：陣営ごとに、CPU の部隊が狙う敵の部隊を決める
	if (rules.vt.army_tactics) update_army_tactics();
	// ②b 騎兵などの距離を保つ動きを、陣営ごとに今使うか決める（rules.vt.cavalry_range、battle_move_style.cpp）
	if (rules.vt.cavalry_range) update_army_cavalry();
	// ② 部隊の作戦＝CPU の判断（battle_squad_ai.cpp・battle_move_style.cpp）
	for (Squad &sq : squads) {
		if (sq.alive) {
			update_squad(sq);
		}
	}
	double t2 = now_us();
	// 全軍の撤退の見直し（rules.vt.army_retreat、battle_squad_ai.cpp）
	if (rules.vt.army_retreat) update_army_retreat();
	std::vector<int> locked_support;
	// 台本のコールバックがある場合は、従来通り個別に探す。
	const bool allow_cure_check = !casts.evaluate && !picks && !evaluate && rules.vt.enabled && rules.vt.status_hp > 0.0f;
	const auto index_cures = [&]() {
		checking_cures = allow_cure_check;
		if (!checking_cures) return;
		cure_possible.fill(0);
		for (const Unit &actor : units) {
			if (!actor.alive || actor.fixed) continue;
			for (int k = 0; k < VT_STATUS_COUNT; ++k) note_cure(actor, k);
		}
	};
	index_cures();
	// ③ 1体ずつの行動（番号の順。battle_unit.cpp）
	for (Unit &u : units) {
		if (u.alive) {
			u.classic_sprite_mirror_before_update = u.sprite_mirrored() ? -1 : 1;
			const Vec2 before=u.pos;
			// 撃たれてからの残り（cavalry_range、原作 +0x1E55C）：正の間、1 刻みの分のコマを減らす。
			if (u.mv.hit_frames > 0.0f) u.mv.hit_frames = std::max(0.0f, u.mv.hit_frames - classic_frames_per_tick());
			update_unit(u, casts, &locked_support);
			// 命令で歩き出した騎兵などの、立ち止まれるまでの残り（cavalry_range）。歩けないときも 2 秒で区切る。
			if (u.mv.cav_walk > 0.0f) {
				const float walked = std::max(u.pos.distance_to(before), 0.5f / (float)std::max(1, rules.tick_rate));
				u.mv.cav_walk = std::max(0.0f, u.mv.cav_walk - walked);
			}
			if (classic_counts_steps(types[u.type])) classic_charge_walked(u, before);
			if (u.fly && in_map(u.pos) && walk[cidx(u.pos)]==2 && (u.pos-before).length_sq()<1e-12f) u.pos=landing(u.pos,u.mt);
		} else if (u.defeat_anchor && (u.volley.active() || !scripted_casts.empty())) {
			update_defeated_skill(u, casts);
		}
	}
	checking_cures = false;
	double t3 = now_us();
	// ④ 押し合い（battle_movement.cpp）→ 危ない場所（battle_terrain.cpp）→ 状態異常・効果（battle_damage.cpp・battle_effects.cpp）
	separate();
	apply_hazards();
	combat().step_status(*this);   // 能力の計算の型ごとの1刻みの処理（原作式なら状態異常の値を戻す）
	update_effects(scripted_effects, scripted_count, evaluate);
	// ⑤ 飛び道具・技を進める（battle_shots.cpp・battle_classic.cpp・battle_support.cpp）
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
		// 攻撃・効果・飛び道具で状態が変わるため、支援直前に現在の候補を取り直す。
		index_cures();
		resolve_ally_heals(casts, locked_support);
		checking_cures = false;
	}
	if (has_ally_buffers || !scripted_casts.empty()) {
		resolve_ally_buffs(casts, picks ? &picks : nullptr, locked_support);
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
	// ⑥ 勝ち負けの判定 → まだなら召喚（battle_summon.cpp・battle_classic.cpp）
	check_end();
	if (winner != -1) {
		clear_pending_actions();
		classic_summon_orders.clear();
	} else {
		if (pending_summons > 0) resolve_summon_waves();
		// 召喚の光がまだ着いていない注文は次の刻みへ残す（#2243）。
		if (!classic_summon_orders.empty()) resolve_classic_summons();
	}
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

// ---- 勝ち負けの判定と照合値 ----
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
		if (rules.vt.has_retreat_destinations && !u.alive && u.retreating && u.hp > 0) {
			mix(-3);
			mix(u.id);
		}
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

} // namespace vx
