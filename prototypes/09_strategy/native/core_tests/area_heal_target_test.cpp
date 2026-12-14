// #1792 ①：範囲の当たり（resolve_area_impact）と回復（resolve_ally_heals）が、技に対象の指定（target）が
// あるときだけ共通の対象選び（select_targets）を使うことの C++ 単体試験。基準 impact（着弾した地点）も確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/area_heal_target_test.cpp battle_*.cpp classic_core.cpp -o /tmp/aht && /tmp/aht
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <vector>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 40, H = 40;

static void map(Battle &b) {
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = b.auto_team[1] = false;
}

static UnitType idle_type(float hp = 1000) {
	UnitType t; t.hp = hp; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	return t;
}

// 範囲の技：遠くから撃ち、溜め 0.1 秒の後に半径 5 の円で当たる
static UnitType burst_type() {
	UnitType t; t.hp = 1000; t.atk = 50; t.def = 0; t.speed = 0; t.reach = 20; t.ranged = true; t.cooldown = 100;
	t.area_burst.windup = 0.1; t.area_burst.radius = 5;
	return t;
}

// 「今までの範囲の当たり」と同じ意味の対象の指定：着弾した地点 ＋ 円 ＋ 敵 ＋ 建物も ＋ 全員
static TargetSpec impact_all() {
	TargetSpec s; s.base = TB_IMPACT; s.shape = TS_CIRCLE; s.side = SIDE_ENEMY;
	s.roles = ROLE_LEADER | ROLE_TROOP | ROLE_BUILDING; s.pick = PICK_ALL;
	return s;
}

static int leader(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	return b.squads[s].leader;
}

struct Layout { int caster, target, near_enemy, far_enemy, enemy_wall, ally, ally_wall, outside; };

// 撃つ人（左）と、狙われる敵（右）の周りに敵・味方・建物を置く。spec が null なら target の欄なし。
static Layout setup(Battle &b, const TargetSpec *spec, int ff, bool with_mark = false) {
	map(b);
	UnitType burst = burst_type(); burst.friendly_fire = ff;
	const int tb = b.add_unit_type(burst), ti = b.add_unit_type(idle_type());
	if (spec) b.set_unit_type_target(tb, *spec);
	if (with_mark) b.add_target_mark({1, Vec2(), 30, 30, 32, 32});   // 目印 0：遠くの四角
	b.begin(3);
	Layout l{};
	l.caster = leader(b, 0, tb, Vec2(4, 20));
	l.target = leader(b, 1, ti, Vec2(18, 20));      // いちばん近い敵（ここに撃つ）
	l.near_enemy = leader(b, 1, ti, Vec2(19, 21));
	l.far_enemy = leader(b, 1, ti, Vec2(21, 17));
	b.add_fixed_structure(1, ti, Vec2(17, 22), false);
	l.enemy_wall = (int)b.units.size() - 1;
	l.ally = leader(b, 0, ti, Vec2(20, 19));
	b.add_fixed_structure(0, ti, Vec2(19, 18), false);
	l.ally_wall = (int)b.units.size() - 1;
	l.outside = leader(b, 1, ti, Vec2(31, 31));     // 円の外（目印の四角の中）
	b.finish_setup();
	b.units[l.caster].cooldown = 0;                 // 始めの待ち時間（ばらつき）を無くしてすぐ撃たせる
	return l;
}

static std::vector<float> run_hp(const TargetSpec *spec, int ff, int ticks = 20) {
	Battle b; const Layout l = setup(b, spec, ff);
	for (int i = 0; i < ticks; i++) b.step();
	std::vector<float> hp;
	for (const Unit &u : b.units) hp.push_back(u.hp);
	(void)l;
	return hp;
}

static int heal_events(const Battle &b, int caster) {
	int n = 0;
	for (const Event &e : b.events) if (e.type == EV_HEAL && e.a == caster) n++;
	return n;
}

int main() {
	// ---- 1. 今までの範囲の当たりと同じ意味の指定は、同じ結果になる（friendly_fire 0/1/2） ----
	for (int ff = 0; ff <= 2; ff++) {
		const TargetSpec spec = impact_all();
		const std::vector<float> plain = run_hp(nullptr, ff), selected = run_hp(&spec, ff);
		bool hit = false;
		for (float hp : plain) hit = hit || hp < 1000;
		char msg[128];
		std::snprintf(msg, sizeof msg, "ff%d：impact＋円＋敵＋全員は target の欄なしと同じ体力になる", ff);
		CHECK(hit && plain == selected, msg);
	}
	// ---- 2. 着弾した地点のいちばん近い1人だけ ----
	{
		TargetSpec spec = impact_all(); spec.pick = PICK_NEAREST; spec.count = 1;
		Battle b; const Layout l = setup(b, &spec, 0);
		for (int i = 0; i < 20; i++) b.step();
		CHECK(b.units[l.target].hp < 1000 && b.units[l.near_enemy].hp == 1000 && b.units[l.far_enemy].hp == 1000 &&
				b.units[l.enemy_wall].hp == 1000, "nearest 1：着弾した地点の真ん中の敵だけに当たる");
	}
	// ---- 3. 半径を書けば範囲の半径の代わりに使う ----
	{
		TargetSpec spec = impact_all(); spec.radius = 1.0f;
		Battle b; const Layout l = setup(b, &spec, 0);
		for (int i = 0; i < 20; i++) b.step();
		CHECK(b.units[l.target].hp < 1000 && b.units[l.near_enemy].hp < 1000 && b.units[l.far_enemy].hp == 1000,
				"radius 1：中心から 1（＋体の半径）の敵だけ");
	}
	// ---- 4. 役割の既定（隊長・兵）なら建物には当たらない ----
	{
		TargetSpec spec = impact_all(); spec.roles = ROLE_LEADER | ROLE_TROOP;
		Battle b; const Layout l = setup(b, &spec, 0);
		for (int i = 0; i < 20; i++) b.step();
		CHECK(b.units[l.target].hp < 1000 && b.units[l.enemy_wall].hp == 1000, "roles 隊長・兵：敵の建物は外れる");
	}
	// ---- 5. 目印の区域（基準 mark ＋ 形 area）：着弾した地点と関係なく区域の中の敵 ----
	{
		TargetSpec spec; spec.base = TB_MARK; spec.base_ref = 0; spec.shape = TS_AREA; spec.area = 0; spec.side = SIDE_ENEMY;
		Battle b; const Layout l = setup(b, &spec, 0, true);
		for (int i = 0; i < 20; i++) b.step();
		CHECK(b.units[l.outside].hp < 1000 && b.units[l.target].hp == 1000 && b.units[l.near_enemy].hp == 1000,
				"mark＋area：区域の中の敵だけに当たる");
	}
	// ---- 6. 基準 impact は当たりの外では偽（補助の技・Lua） ----
	{
		TargetSpec spec = impact_all();
		Battle b; const Layout l = setup(b, &spec, 0);
		Vec2 p;
		const Vec2 at(7, 8);
		CHECK(!b.target_base_point(b.units[l.caster], spec, p), "impact：着弾した地点が無ければ偽");
		CHECK(b.target_base_point(b.units[l.caster], spec, p, &at) && p.x == 7 && p.y == 8, "impact：着弾した地点を返す");
		CHECK(b.select_for_script(l.caster, spec).empty(), "select_for_script で impact は空");
	}
	// ---- 7. 途中保存（溜めの途中）から戻しても同じ人に当たる ----
	{
		TargetSpec spec = impact_all(); spec.pick = PICK_NEAREST; spec.count = 2;
		Battle b; const Layout l = setup(b, &spec, 0);
		int started = -1;
		for (int i = 0; i < 20 && started < 0; i++) { b.step(); if (b.units[l.caster].area_burst.start_tick >= 0) started = i; }
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
		Battle r; setup(r, &spec, 0);
		CHECK(started >= 0 && r.restore_checkpoint(bytes.data(), bytes.size()) && r.types[0].target_enabled,
				"溜めの途中で保存して読める（target_enabled は登録し直した値）");
		for (int i = 0; i < 20; i++) { b.step(); r.step(); }
		int hit = 0;
		for (const Unit &u : b.units) hit += u.hp < 1000;
		CHECK(hit == 2 && r.checksum() == b.checksum(), "復元後も同じ2人に当たり、照合値が同じ");
	}
	// ---- 8. 回復：target の欄なしは傷の一番大きい1人、ありは書いたとおり ----
	auto heal_setup = [](Battle &b, const TargetSpec *spec, float amount, int &healer, int &a, int &c, int &full) {
		map(b);
		UnitType h = idle_type(); h.ranged = true; h.reach = 5; h.cooldown = 1; h.ally_heal_amount = amount;
		const int th = b.add_unit_type(h), ti = b.add_unit_type(idle_type(100));
		if (spec) b.set_unit_type_target(th, *spec);
		b.begin(4);
		healer = leader(b, 0, th, Vec2(10, 10));
		full = leader(b, 0, ti, Vec2(11, 10));      // いちばん近いが傷が無い
		a = leader(b, 0, ti, Vec2(12, 10));
		c = leader(b, 0, ti, Vec2(10, 13));
		leader(b, 1, ti, Vec2(35, 35));
		b.finish_setup();
		b.units[a].hp = 50; b.units[c].hp = 40;
		b.units[healer].cooldown = 0;
	};
	{
		Battle b; int healer, a, c, full; heal_setup(b, nullptr, 5, healer, a, c, full);
		b.step();
		CHECK(heal_events(b, healer) == 1 && b.units[c].hp == 45 && b.units[a].hp == 50, "欄なし：傷の一番大きい1人だけ");
	}
	{
		TargetSpec spec; spec.include_self = false;   // 自分の周り・味方・全員
		Battle b; int healer, a, c, full; heal_setup(b, &spec, 5, healer, a, c, full);
		b.step();
		const float cd = b.units[healer].cooldown;
		CHECK(heal_events(b, healer) == 2 && b.units[a].hp == 55 && b.units[c].hp == 45 && b.units[full].hp == 100,
				"欄あり（全員）：傷のある2人を1回で回復し、傷の無い人には出さない");
		CHECK(cd > 0, "欄あり：待ち時間を1回分使う");
	}
	{
		TargetSpec spec; spec.include_self = false; spec.pick = PICK_NEAREST; spec.count = 1;
		Battle b; int healer, a, c, full; heal_setup(b, &spec, 5, healer, a, c, full);
		b.step();
		CHECK(heal_events(b, healer) == 0 && b.units[healer].cooldown == 0 && b.units[a].hp == 50,
				"欄あり（nearest 1）：選んだ人に傷が無ければ使わず、待ち時間も減らさない");
	}
	{
		TargetSpec spec; spec.include_self = false; spec.pick = PICK_HURT; spec.count = 1;
		Battle b; int healer, a, c, full; heal_setup(b, &spec, 5, healer, a, c, full);
		b.step();
		CHECK(heal_events(b, healer) == 1 && b.units[c].hp == 45 && b.units[a].hp == 50, "欄あり（hurt 1）：傷の一番大きい人");
	}
	{
		TargetSpec spec; spec.include_self = false; spec.radius = 2.2f;   // 半径を書けばその円（体の半径は相手だけ足す）
		Battle b; int healer, a, c, full; heal_setup(b, &spec, 5, healer, a, c, full);
		b.step();
		CHECK(heal_events(b, healer) == 1 && b.units[a].hp == 55 && b.units[c].hp == 40, "欄あり（radius 2.2）：円の中の傷のある人だけ");
	}
	std::printf(fails ? "FAIL\n" : "ok\n");
	return fails;
}
