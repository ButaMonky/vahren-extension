// #1493 段階2b：原作式の技を戦闘（Battle）につないだときの C++ 単体試験。自作の数値だけを使う。
// 組み立て：cd native/core && g++ -std=c++17 -I. ../core_tests/classic_battle_test.cpp classic_core.cpp battle_*.cpp -o /tmp/cbt && /tmp/cbt
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
// 弾が飛んで当たる・新方式の式でダメージ・range_min より近いと撃たない・1秒100コマの換算・弾の無い時は数えない。
#define private public
#include "battle_core.h"
#undef private
#include <cmath>
#include <cstdio>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 32, H = 32;

static void map(Battle &b) {
	std::vector<int> hts(W * H, 0); std::vector<uint8_t> walk(W * H, 1);
	std::vector<int> mc(W * H, 10); std::vector<uint32_t> te(W * H, 0);
	b.set_map(W, H, hts, walk, mc, te);
	b.rules.damage_random = 0.0f;
	b.auto_team[0] = b.auto_team[1] = false;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f;
	b.set_vt_rules(v);
}

static UnitType idle_type(float hp) {
	UnitType t; t.hp = hp; t.atk = 0; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f;
	t.vt.action_speed = 0;
	return t;
}

static int leader(Battle &b, int team, int type, Vec2 p) {
	const int s = b.add_squad(team, type, p, Vec2(1, 0));
	return b.squads[s].leader;
}

static int hits_by(const Battle &b, int a, float *sum) {
	int n = 0;
	for (const Event &e : b.events) if (e.type == EV_HIT && e.a == a) { n++; if (sum) *sum += e.value; }
	return n;
}

// 矢（10 px/コマ、range 320）。str attack 100%。
static ClassicPart arrow() {
	ClassicPart p; p.func = CLASSIC_MISSILE; p.has_str = true; p.vt.str_type = VT_STR_ATTACK; p.vt.str_pct = 100;
	p.speed = 10; p.range = 320; p.w = 8; p.h = 8;
	return p;
}

struct Setup { Battle b; int archer = -1, foe = -1; };

static void setup(Setup &s, float distance_tiles, float range_min_px) {
	Battle &b = s.b; map(b);
	UnitType a = idle_type(1000); a.atk = 30; a.reach = 10; a.ranged = true; a.vt.action_speed = 4000;   // 毎刻み技を使える
	const int ta = b.add_unit_type(a);
	UnitType f = idle_type(1000); f.def = 10;
	const int tf = b.add_unit_type(f);
	const int part = b.add_classic_part(arrow());
	const int skill = b.add_classic_skill(part);
	CHECK(b.set_unit_type_classic_skill(ta, skill, range_min_px, 320), "兵種に原作式の技を持たせる");
	b.begin(7);
	s.archer = leader(b, 0, ta, Vec2(5.5f, 5.5f));
	s.foe = leader(b, 1, tf, Vec2(5.5f + distance_tiles, 5.5f));
	b.finish_setup();
	b.units[s.archer].target = s.foe;
}

int main() {
	{   // 弾が飛んで当たる。ダメージは新方式の式（30 − 10 = 20、乱数は 1.0 に固定）。
		Setup s; setup(s, 4.0f, 0);
		float sum = 0; int hits = 0, first_hit_tick = -1;
		for (int i = 0; i < 30 && first_hit_tick < 0; i++) {
			s.b.step();
			if (hits_by(s.b, s.archer, &sum) > 0) { first_hit_tick = s.b.tick; hits++; }
		}
		CHECK(first_hit_tick > 0, "原作式の矢が当たる");
		CHECK(std::fabs(sum - 20.0f) < 0.01f, "ダメージは新方式の式（攻撃30 − 守り10）");
		// 4マス＝128px。当たりは 8px の四角と半径 16px の円：128−4−16=108px → 11コマ目。30刻み/秒で 11コマ ≒ 4刻み。
		CHECK(first_hit_tick >= 3 && first_hit_tick <= 6, "1秒100コマの換算で、4マス先へ数刻みで届く");
	}
	{   // range_min より近いと撃たない（待ちも減らさない）。
		Setup s; setup(s, 1.0f, 64);
		for (int i = 0; i < 20; i++) s.b.step();
		CHECK(s.b.classic.shots.empty() && hits_by(s.b, s.archer, nullptr) == 0, "range_min より近い相手には撃たない");
	}
	{   // 弾の無い時間はコマを数えない：届かない所で 90 刻み待った後に撃っても、一度に何百コマも進まない。
		Setup s; setup(s, 20.0f, 0);
		for (int i = 0; i < 90; i++) s.b.step();
		CHECK(s.b.tick == 90 && s.b.classic.shots.empty(), "届かない間は撃たない");
		s.b.units[s.foe].pos = Vec2(5.5f + 8.0f, 5.5f);
		for (int i = 0; i < 40 && s.b.classic.shots.empty(); i++) s.b.step();
		const bool moved_little = !s.b.classic.shots.empty() && s.b.classic.shots[0].travel <= 40.0f;
		CHECK(moved_little, "待った後の最初の弾は、その刻みの分（3〜4コマ）しか進まない");
	}
	{   // 途中保存（版33。版32の原作式の弾に、新方式の状態の値 #1579 を足した版）：飛んでいる弾と型の技の番号が、読み戻した後も同じ。
		Setup s; setup(s, 8.0f, 0);
		for (int i = 0; i < 40 && s.b.classic.shots.empty(); i++) s.b.step();
		CHECK(!s.b.classic.shots.empty(), "途中保存の前に弾が飛んでいる");
		const std::vector<uint8_t> saved = s.b.capture_checkpoint();
		CHECK(saved.size() > 8 && saved[4] == 35, "原作式の技のある新方式の戦闘は版35で保存する（#1495 以降の原作式の技の欄）");
		const float travel = s.b.classic.shots[0].travel;
		const int count = (int)s.b.classic.shots.size();
		for (int i = 0; i < 20; i++) s.b.step();
		CHECK(s.b.restore_checkpoint(saved.data(), saved.size()), "版33を読み戻せる");
		CHECK((int)s.b.classic.shots.size() == count && std::fabs(s.b.classic.shots[0].travel - travel) < 1e-4f, "飛んでいた弾が戻る");
		CHECK(s.b.types[s.b.units[s.archer].type].classic_skill == 0, "型の技の番号が残る");
		float sum = 0;
		for (int i = 0; i < 30; i++) s.b.step();
		CHECK(hits_by(s.b, s.archer, &sum) >= 0 && !s.b.classic_book.parts.empty(), "読み戻した後も部品の表がある");
		Battle other; map(other); other.add_unit_type(idle_type(1)); other.add_unit_type(idle_type(1));
		CHECK(!other.restore_checkpoint(saved.data(), saved.size()), "別の戦闘には読まない");
	}
	{   // #1496：Lua で作った部品。登録の後ろに足し、同じ組は2回足さない。撃てる。途中保存（版34）に残る。
		Setup s; setup(s, 4.0f, 0);
		Battle &b = s.b;
		const int fixed = (int)b.classic_book.parts.size();
		const std::vector<uint8_t> key{'a'}, key2{'b'};
		ClassicPart head = arrow(); head.next[CLASSIC_NEXT] = {1, -1};   // 1＝この組の2つ目、−1＝登録した部品0
		ClassicPart tail = arrow(); tail.speed = 0; tail.time = 5; tail.bom = true;
		const std::vector<uint8_t> v33 = b.capture_checkpoint();
		const int first = b.add_classic_lua_graph(key, {head, tail});
		CHECK(first == fixed && (int)b.classic_book.parts.size() == fixed + 2, "Lua の部品は登録の後ろに並ぶ");
		CHECK(b.classic_book.parts[first].next[CLASSIC_NEXT] == std::vector<int>({first + 1, 0}), "つなぎの番号を表の番号に直す");
		CHECK(b.add_classic_lua_graph(key, {head, tail}) == first && (int)b.classic_book.parts.size() == fixed + 2,
				"同じ組は2回足さない");
		ClassicPart bad = arrow(); bad.next[CLASSIC_NEXT] = {5};
		CHECK(b.add_classic_lua_graph(key2, {bad}) == -1, "組の外を指す部品は足さない");
		ClassicPart bad_fixed = arrow(); bad_fixed.next[CLASSIC_NEXT] = {-1 - fixed};
		CHECK(b.add_classic_lua_graph(key2, {bad_fixed}) == -1, "Lua の部品を登録の部品として指せない");
		CHECK(b.add_classic_part(arrow()) == -1, "Lua の部品の後には登録の部品を足さない");
		CHECK(b.fire_classic_part(first, s.archer, s.foe, -1) == 1, "Lua の部品を撃てる");
		CHECK(b.fire_classic_part(first, s.foe + 100, -1, -1) == 0, "持ち主がいなければ撃たない");
		{
			// #2034 dead_ok：倒れた持ち主からは、dead_ok のときだけ撃つ（確かめた後に、出た弾と生死を戻す）。
			const size_t before = b.classic.shots.size();
			b.units[s.archer].alive = false;
			CHECK(b.fire_classic_part(first, s.archer, s.foe, -1) == 0, "倒れた持ち主からは撃たない");
			CHECK(b.fire_classic_part(first, s.archer, s.foe, -1, true) == 1, "dead_ok なら倒れた持ち主から撃つ");
			b.units[s.archer].alive = true;
			b.classic.shots.resize(before);
		}
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		CHECK(saved.size() > 8 && saved[4] == 35, "Lua の部品のある戦闘は版35で保存する（#1495 以降の原作式の技の欄）");
		const int shots = (int)b.classic.shots.size();
		b.add_classic_lua_graph(key2, {arrow()});
		for (int i = 0; i < 5; i++) b.step();
		CHECK(b.restore_checkpoint(saved.data(), saved.size()), "版34を読み戻せる");
		CHECK((int)b.classic_book.parts.size() == fixed + 2 && b.classic_lua_graphs.size() == 1,
				"読み戻すと Lua の部品は保存した時の数に戻る");
		CHECK((int)b.classic.shots.size() == shots && b.classic.shots[0].part == first, "Lua の部品の弾も戻る");
		CHECK(b.add_classic_lua_graph(key, {head, tail}) == first, "読み戻した後も同じ組は足さない");
		float sum = 0;
		for (int i = 0; i < 20; i++) b.step();
		CHECK(hits_by(b, s.archer, &sum) > 0, "読み戻した後、Lua の弾が当たる");
		CHECK(b.restore_checkpoint(v33.data(), v33.size()) && (int)b.classic_book.parts.size() == fixed &&
				b.classic_lua_graphs.empty(), "Lua の部品の前の保存（版33）に戻すと、Lua の部品は消える");
		b.add_classic_lua_graph(key, {head, tail});
		b.begin(8);
		CHECK((int)b.classic_book.parts.size() == fixed && b.classic_lua_parts.empty(), "次の戦闘では Lua の部品を捨てる");
		std::vector<uint8_t> broken = saved;
		Battle other; map(other); other.add_unit_type(idle_type(1)); other.add_unit_type(idle_type(1));
		CHECK(!other.restore_checkpoint(broken.data(), broken.size()), "登録の部品が無い戦闘には読まない");
	}
	{   // #2037 戦闘中の能力の足し分：上限＝始めの値×attack_max%、下限＝始めの値×2−上限。回復の弾は能力を足し引きする。
		Battle b; map(b);
		UnitType t = idle_type(1000); t.atk = 100; t.vt.dext = 20; t.vt.stat_max_pct[STAT_ATTACK] = 130;
		t.vt.stat_max_pct[STAT_DEXT] = 150;
		const int tt = b.add_unit_type(t);
		const int tn = b.add_unit_type(idle_type(1000));
		b.begin(3);
		const int me = leader(b, 0, tt, Vec2(5.5f, 5.5f));
		const int foe = leader(b, 1, tn, Vec2(9.5f, 5.5f));
		b.finish_setup();
		Unit &u = b.units[me];
		CHECK(b.unit_stat(u, b.types[tt], STAT_ATTACK) == 100.0f, "足し分が無ければ兵種の値");
		CHECK(b.add_stat_bonus(u, STAT_ATTACK, 100) == 30.0f && b.unit_stat(u, b.types[tt], STAT_ATTACK) == 130.0f,
				"上がるのは上限（100×130% = 130）まで");
		CHECK(b.add_stat_bonus(u, STAT_ATTACK, -100) == -60.0f && b.unit_stat(u, b.types[tt], STAT_ATTACK) == 70.0f,
				"下がるのは下限（100×2 − 130 = 70）まで");
		u.add_atk = 50;
		CHECK(b.unit_stat(u, b.types[tt], STAT_ATTACK) == 120.0f, "成長の加算と足し分を足す");
		CHECK(b.add_stat_bonus(b.units[foe], STAT_ATTACK, -50) == 0.0f, "幅（attack_max）が無い兵種は変わらない");
		CHECK(b.add_stat_bonus(u, STAT_HP, 10) == 0.0f, "体力は足し分にしない（回復で戻す）");
		// 回復の部品の弾（attr = dext）が当たると、ダメージではなく技術を足し引きする。
		ClassicPart down; down.func = CLASSIC_HEAL; down.has_str = true; down.vt.str_type = VT_STR_FIXED; down.vt.str_pct = -5;
		down.stat = STAT_DEXT; down.attack_us = 0; down.speed = 0; down.w = 64; down.h = 64; down.time = 3; down.onehit = true;
		const int dp = b.add_classic_part(down);
		const float hp_before = u.hp;
		CHECK(b.fire_classic_part(dp, foe, -1, me) == 1, "回復の弾を撃てる");
		for (int i = 0; i < 3; i++) b.step();
		CHECK(b.unit_stat(u, b.types[tt], STAT_DEXT) == 0.0f + 15.0f && u.hp == hp_before,
				"回復の弾は技術を 5 下げ、体力は減らさない");
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		const float bonus = u.stat_bonus[STAT_DEXT];
		u.stat_bonus[STAT_DEXT] = 0;
		CHECK(b.restore_checkpoint(saved.data(), saved.size()) && b.units[me].stat_bonus[STAT_DEXT] == bonus,
				"足し分は途中保存に入る");
	}
	{   // 全軍の撤退（rules.vt.army_retreat、原作 0x447DFE・0x44CF80）：敵の戦力 ÷ 自軍の戦力 > T で、その陣営が全員逃げる。
		Battle b; map(b);
		b.rules.vt.enabled = true;
		b.rules.vt.army_retreat = true;
		b.rules.vt.army_kosen = 100.0f;
		b.rules.vt.army_review_frames = 1.0f;
		UnitType weak = idle_type(1000); weak.army_strength = 10;
		UnitType strong = idle_type(1000); strong.army_strength = 100;
		const int tw = b.add_unit_type(weak);
		const int ts = b.add_unit_type(strong);
		b.begin(5);
		CHECK(b.army_retreat_at[0] >= 4.0f && b.army_retreat_at[0] < 6.0f, "kosen 100・既定の coe なら T は 4〜6");
		const int me = leader(b, 0, tw, Vec2(5.5f, 5.5f));
		leader(b, 1, ts, Vec2(20.5f, 5.5f));
		b.finish_setup();
		b.step();
		CHECK(b.army_retreating[0] && !b.army_retreating[1], "敵 100 ÷ 自軍 10 > T の陣営だけが撤退を始める");
		CHECK(b.units[me].retreating, "撤退中の陣営の兵は体力に関係なく逃げる");
		Battle off; map(off);
		off.rules.vt.enabled = true;
		const int ow = off.add_unit_type(weak);
		const int os = off.add_unit_type(strong);
		off.begin(5);
		leader(off, 0, ow, Vec2(5.5f, 5.5f));
		leader(off, 1, os, Vec2(20.5f, 5.5f));
		off.finish_setup();
		off.step();
		CHECK(!off.army_retreating[0], "決まりを切っていれば撤退しない");
	}
	{   // 回復の部品が足し引きするもの（原作 0x551490）：状態異常・all・add2 の並び・魔力の上限・吸血の残り。
		Battle b; map(b);
		b.rules.vt.enabled = true;
		UnitType t = idle_type(1000); t.vt.mp = 100; t.vt.heal_max = 0;
		const int tt = b.add_unit_type(t);
		b.begin(3);
		const int me = leader(b, 0, tt, Vec2(5.5f, 5.5f));
		b.finish_setup();
		Unit &u = b.units[me];
		u.vt_status.fill(-100.0f);
		b.classic_heal_apply(u, HEAL_STAT_STATUS + VT_ST_PARALYSIS, 150.0f);
		CHECK(u.vt_status[VT_ST_PARALYSIS] == 50.0f && u.vt_status[VT_ST_POISON] == -100.0f, "para は麻痺の値だけを足す");
		b.classic_heal_apply(u, HEAL_STAT_ALL, 1000.0f);
		CHECK(u.vt_status[VT_ST_POISON] == b.rules.vt.status_hp && u.vt_status[VT_ST_FEAR] == b.rules.vt.status_hp,
				"all は状態異常の値を全部足し、満タンで止める");
		u.hp = 500.0f;
		u.vt_status.fill(-100.0f);
		const float back = b.classic_heal_apply(u, HEAL_STAT_LIST | (1 << STAT_HP) | (1 << HEAL_STAT_ALL), 150.0f);
		CHECK(back == 150.0f && u.hp == 650.0f && u.vt_status[VT_ST_STONE] == 50.0f, "add_all の並び（hp,all）は全部に足す");
		CHECK(u.classic_suck_used == 150.0f, "戻した体力は吸血の残りから引く");
		b.classic_heal_apply(u, HEAL_STAT_NOTHING, 300.0f);
		CHECK(u.hp == 650.0f, "表に無い名前は何もしない");
		u.vt_mp = 250.0f;
		b.classic_heal_apply(u, STAT_MP, 10.0f);
		CHECK(u.vt_mp == 100.0f, "魔力の回復は最大で止める（最大を超えていた分も最大に戻る）");
		int both = 0;
		for (int i = 0; i < 20; i++) {
			u.hp = 100.0f;
			u.vt_mp = 0.0f;
			b.classic_heal_apply(u, HEAL_STAT_LIST | HEAL_STAT_PICK_ONE | (1 << STAT_HP) | (1 << STAT_MP), 10.0f);
			both += (u.hp > 100.0f) + (u.vt_mp > 0.0f) * 2;
			CHECK((u.hp > 100.0f) != (u.vt_mp > 0.0f), "add_all でない並びは1つだけに足す");
		}
	}
	{   // 回復（#1494 段階3）：一番体力を失った味方1人を、威力の元 × pct だけ回復し、次の部品を出す。
		Battle b; map(b);
		UnitType h = idle_type(1000); h.atk = 10; h.vt.magic = 40; h.reach = 6; h.vt.action_speed = 4000;
		const int th = b.add_unit_type(h);
		const int ta = b.add_unit_type(idle_type(1000));
		ClassicPart heal; heal.func = CLASSIC_HEAL; heal.has_str = true; heal.vt.str_type = VT_STR_MAGIC; heal.vt.str_pct = 50;
		heal.range = 160;
		ClassicPart glow; glow.func = CLASSIC_MISSILE; glow.speed = 0; glow.time = 5; glow.damage = -2;
		const int hp = b.add_classic_part(heal);
		const int gp = b.add_classic_part(glow);
		CHECK(b.set_classic_part_next(hp, CLASSIC_NEXT, {gp}), "回復の次の部品をつなぐ");
		CHECK(b.set_unit_type_classic_skill(th, b.add_classic_skill(hp), 0, 160), "回復の技を兵種に持たせる");
		b.begin(3);
		const int healer = leader(b, 0, th, Vec2(5.5f, 5.5f));
		const int light = leader(b, 0, ta, Vec2(7.5f, 5.5f));
		const int heavy = leader(b, 0, ta, Vec2(5.5f, 8.5f));
		const int far = leader(b, 0, ta, Vec2(15.5f, 5.5f));
		leader(b, 1, ta, Vec2(25.5f, 25.5f));
		b.finish_setup();
		b.units[light].hp = 900; b.units[heavy].hp = 500; b.units[far].hp = 100;
		b.step();
		CHECK(std::fabs(b.units[heavy].hp - 520.0f) < 0.01f && b.units[light].hp == 900 && b.units[far].hp == 100,
				"一番体力を失った届く味方1人だけ、magic 40 × 50% = 20 回復（届かない人は除く）");
		int heals = 0;
		for (const Event &e : b.events) if (e.type == EV_HEAL && e.a == healer && e.b == heavy) heals++;
		CHECK(heals == 1, "回復の出来事が出る");
		CHECK(!b.classic.shots.empty() && b.classic.shots[0].part == gp, "回復した人の所から次の部品が出る");
		b.units[heavy].hp = 999.5f; b.units[light].hp = 1000; b.units[far].hp = 1000;
		for (int i = 0; i < 10; i++) b.step();
		CHECK(b.units[heavy].hp == 1000.0f, "最大体力で止まる");
	}
	{   // allfunc：届く傷ついた味方全員（random_space_min より近い人は除く）。
		Battle b; map(b);
		UnitType h = idle_type(1000); h.vt.magic = 40; h.reach = 6; h.vt.action_speed = 4000;
		const int th = b.add_unit_type(h);
		const int ta = b.add_unit_type(idle_type(1000));
		ClassicPart heal; heal.func = CLASSIC_HEAL; heal.has_str = true; heal.vt.str_type = VT_STR_MAGIC; heal.vt.str_pct = 25;
		heal.range = 160; heal.allfunc = true; heal.random_space_min = 40;
		CHECK(b.set_unit_type_classic_skill(th, b.add_classic_skill(b.add_classic_part(heal)), 0, 160), "全体回復を持たせる");
		b.begin(3);
		leader(b, 0, th, Vec2(5.5f, 5.5f));
		const int a1 = leader(b, 0, ta, Vec2(8.5f, 5.5f));
		const int a2 = leader(b, 0, ta, Vec2(5.5f, 8.5f));
		const int nearby = leader(b, 0, ta, Vec2(6.5f, 5.5f));
		leader(b, 1, ta, Vec2(25.5f, 25.5f));
		b.finish_setup();
		b.units[a1].hp = 500; b.units[a2].hp = 500; b.units[nearby].hp = 500;
		b.step();
		CHECK(b.units[a1].hp == 510 && b.units[a2].hp == 510, "届く傷ついた味方全員に 10 ずつ");
		CHECK(b.units[nearby].hp == 500, "random_space_min（40px）より近い味方には効かない");
	}
	{   // 速さのある回復（原作は回復の弾が味方へ飛ぶ）：撃った時ではなく、弾が選んだ味方に当たった時に回復する。
		Battle b; map(b);
		UnitType h = idle_type(1000); h.vt.magic = 40; h.reach = 6; h.vt.action_speed = 4000;
		const int th = b.add_unit_type(h);
		const int ta = b.add_unit_type(idle_type(1000));
		ClassicPart heal; heal.func = CLASSIC_HEAL; heal.has_str = true; heal.vt.str_type = VT_STR_MAGIC; heal.vt.str_pct = 50;
		heal.range = 300; heal.speed = 5; heal.w = 16; heal.h = 16;
		CHECK(b.set_unit_type_classic_skill(th, b.add_classic_skill(b.add_classic_part(heal)), 0, 300), "飛ぶ回復を持たせる");
		b.begin(3);
		leader(b, 0, th, Vec2(5.5f, 5.5f));
		const int hurt = leader(b, 0, ta, Vec2(10.5f, 5.5f));
		const int foe = leader(b, 1, ta, Vec2(25.5f, 25.5f));
		b.finish_setup();
		b.units[hurt].hp = 500; b.units[foe].hp = 500;
		b.step();
		CHECK(b.units[hurt].hp == 500, "撃った刻みではまだ回復しない");
		for (int i = 0; i < 40 && b.units[hurt].hp == 500; i++) b.step();
		CHECK(b.units[hurt].hp == 520, "弾が当たると回復する（魔力 40 × 50%）");
		CHECK(b.units[foe].hp == 500, "敵は回復しない");
	}
	{   // range_min があると、隣に敵がいる間は回復しない。
		Battle b; map(b);
		UnitType h = idle_type(1000); h.vt.magic = 40; h.reach = 6; h.vt.action_speed = 4000;
		const int th = b.add_unit_type(h);
		const int ta = b.add_unit_type(idle_type(1000));
		ClassicPart heal; heal.func = CLASSIC_HEAL; heal.has_str = true; heal.vt.str_type = VT_STR_MAGIC; heal.range = 160;
		heal.range_min = 1;
		CHECK(b.set_unit_type_classic_skill(th, b.add_classic_skill(b.add_classic_part(heal)), 1, 160), "range_min つきの回復");
		b.begin(3);
		leader(b, 0, th, Vec2(5.5f, 5.5f));
		const int hurt = leader(b, 0, ta, Vec2(5.5f, 8.5f));
		leader(b, 1, ta, Vec2(6.4f, 5.5f));
		b.finish_setup();
		b.units[hurt].hp = 500;
		for (int i = 0; i < 5; i++) b.step();
		CHECK(b.units[hurt].hp == 500, "隣に敵がいて range_min ≠ 0 なら回復しない");
	}
	{   // slide（#1690）：技を使うと撃ち手が目標の側へ滑り、slide_stamp が無ければ元の所へ戻る。
		for (int stamp = 0; stamp < 2; stamp++) {
			Battle b; map(b);
			UnitType a = idle_type(1000); a.atk = 10; a.reach = 8; a.ranged = true; a.vt.action_speed = 4000;
			const int ta = b.add_unit_type(a);
			const int tf = b.add_unit_type(idle_type(100000));
			ClassicPart p = arrow(); p.slide = 32; p.slide_speed = 4; p.slide_stamp = stamp == 1;
			CHECK(b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 256), "slide の技を持たせる");
			b.begin(5);
			const int shooter = leader(b, 0, ta, Vec2(5.5f, 5.5f));
			const int foe = leader(b, 1, tf, Vec2(12.5f, 5.5f));
			b.finish_setup();
			b.units[shooter].target = foe;
			float far_x = 0;
			bool moved_away = false;
			for (int i = 0; i < 15; i++) {
				b.step();
				// 1回撃ったら的を射程の外へ動かし、2回目を撃たせない（滑りを1回分だけ見る）。
				if (!moved_away && b.units[shooter].classic_slide.active()) {
					b.units[foe].pos = Vec2(28.5f, 5.5f);
					moved_away = true;
				}
				far_x = std::max(far_x, b.units[shooter].pos.x);
				if (i == 3 && stamp == 0) {
					auto saved = b.capture_checkpoint();
					CHECK(saved.size() > 8 && saved[4] == 35, "原作式の技のある戦闘は版35で保存する（#1495 以降の原作式の技の欄）");
					const bool sliding = b.units[shooter].classic_slide.active();
					const Vec2 at = b.units[shooter].pos;
					for (int k = 0; k < 3; k++) b.step();
					CHECK(sliding && b.restore_checkpoint(saved.data(), saved.size()) && b.units[shooter].classic_slide.active() &&
							b.units[shooter].pos.distance_to(at) < 1e-4f, "滑っている途中を保存して読み戻せる");
				}
			}
			CHECK(far_x > 6.4f, stamp ? "slide_stamp：1マス（32px）滑る" : "slide：1マス（32px）滑る");
			const float x = b.units[shooter].pos.x;
			if (stamp) CHECK(std::fabs(x - 6.5f) < 0.05f, "slide_stamp：滑った先に留まる");
			else CHECK(std::fabs(x - 5.5f) < 0.05f, "slide：元の所へ戻る");
		}
	}
	{   // forward（#1690）：技を使いながら目標へ近づく。forward が無ければ止まって撃つ。
		float moved[2] = {0, 0};
		for (int fw = 0; fw < 2; fw++) {
			Battle b; map(b);
			UnitType a = idle_type(1000); a.atk = 10; a.reach = 8; a.ranged = true; a.speed = 2; a.vt.action_speed = 4000;
			const int ta = b.add_unit_type(a);
			const int tf = b.add_unit_type(idle_type(100000));
			ClassicPart p = arrow(); p.forward = fw == 1;
			CHECK(b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 256), "forward の技を持たせる");
			b.begin(5);
			const int shooter = leader(b, 0, ta, Vec2(5.5f, 5.5f));
			const int foe = leader(b, 1, tf, Vec2(12.5f, 5.5f));
			b.finish_setup();
			b.units[shooter].target = foe;
			for (int i = 0; i < 30; i++) b.step();
			moved[fw] = b.units[shooter].pos.x - 5.5f;
		}
		CHECK(moved[0] < 0.05f && moved[1] > 0.5f, "forward：使いながら目標へ近づく（無ければ止まる）");
	}
	{   // 召喚（#1583）：rush 体を目標の向こう側（check あり）に出す。上限（summon_max）で止まり、呼び手が倒れたら消える。
		Battle b; map(b);
		UnitType a = idle_type(1000); a.reach = 8; a.ranged = true; a.vt.action_speed = 4000; a.classic_summon_max = 3;
		const int ta = b.add_unit_type(a);
		const int tf = b.add_unit_type(idle_type(100000));
		const int tc = b.add_unit_type(idle_type(50));
		const int tc2 = b.add_unit_type(idle_type(60));
		ClassicPart p; p.func = CLASSIC_SUMMON; p.rush = 2; p.summon_list = {tc, tc2}; p.next_order = true; p.summon_level = 50;
		CHECK(b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 320), "召喚の技を持たせる");
		b.begin(9);
		const int caller = leader(b, 0, ta, Vec2(5.5f, 5.5f));
		const int foe = leader(b, 1, tf, Vec2(12.5f, 5.5f));
		b.finish_setup();
		b.units[caller].target = foe;
		// 召喚の光（#2243）が飛んで着き、time のコマが経ってから出るので、出るまで進める。
		auto summoned = [&]() {
			for (const Unit &u : b.units) if (u.summon_source == caller) return true;
			return false;
		};
		for (int i = 0; i < 60 && !summoned(); i++) b.step();
		int made = 0, first = -1;
		for (const Unit &u : b.units) {
			if (u.summon_source == caller && u.alive) {
				made++;
				if (first < 0) first = u.id;
			}
		}
		CHECK(made == 2, "召喚：rush の数だけ出る");
		CHECK(first >= 0 && b.units[first].type == tc && b.units[first + 1].type == tc2, "召喚：next_order なら候補を順に選ぶ");
		CHECK(first >= 0 && b.units[first].pos.distance_to(Vec2(13.5f, 5.5f)) < 1.5f && b.units[first].team == 0,
				"召喚：check があれば目標の中心から同じ向きへ 32px の所（目標の向こう側）に、味方として出る");
		CHECK(first >= 0 && std::fabs(b.units[first].classic_summon_level - 50.0f) < 1e-4f, "召喚：強さの % を持つ");
		const std::vector<uint8_t> saved = b.capture_checkpoint();
		const int counted = b.units[caller].classic_summons;   // 数は発動の時に数える（光を待つ注文の分も入る、#2243）
		CHECK(saved.size() > 8 && saved[4] == 35, "召喚のある戦闘は版35で保存する（#1495 以降の原作式の技の欄）");
		for (int i = 0; i < 80; i++) b.step();
		made = 0;
		for (const Unit &u : b.units) made += u.summon_source == caller ? 1 : 0;
		// 上限 3・1回 2 体：2 体のときはまだ呼べ、4 体になったら止まる（原作は呼ぶ前に数を比べる）。
		CHECK(made == 4 && b.units[caller].classic_summons == 4, "召喚：呼んだ数が summon_max に届いたら呼ばない");
		CHECK(b.restore_checkpoint(saved.data(), saved.size()) && b.units[caller].classic_summons == counted, "召喚の途中保存を読み戻せる");
		b.kill(b.units[caller]);
		int alive = 0;
		for (const Unit &u : b.units) alive += u.summon_source == caller && u.alive ? 1 : 0;
		CHECK(alive == 0, "召喚：呼び手が倒れたら呼んだユニットも倒れる");
	}
	{   // 召喚の上限：special が 0 以外なら summon_max を見ない（100 以上なら何回でも、#1586）。
		int counts[2] = {0, 0};
		for (int sp = 0; sp < 2; sp++) {
			Battle b; map(b);
			UnitType a = idle_type(1000); a.reach = 8; a.ranged = true; a.vt.action_speed = 4000; a.classic_summon_max = 1;
			const int ta = b.add_unit_type(a);
			const int tf = b.add_unit_type(idle_type(100000));
			const int tc = b.add_unit_type(idle_type(50));
			ClassicPart p; p.func = CLASSIC_SUMMON; p.summon_type = tc; p.special = sp * 100;
			b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 0);
			b.begin(9);
			const int caller = leader(b, 0, ta, Vec2(5.5f, 5.5f));
			const int foe = leader(b, 1, tf, Vec2(12.5f, 5.5f));
			b.finish_setup();
			b.units[caller].target = foe;
			for (int i = 0; i < 80; i++) b.step();   // 召喚の光が着くまで待つ（#2243）
			for (const Unit &u : b.units) counts[sp] += u.summon_source == caller ? 1 : 0;
		}
		CHECK(counts[0] == 1 && counts[1] > 1, "召喚：special なら上限を見ない");
	}
	{   // 必殺技（special、#1586）：使える回数まで、召喚でなければ体力が半分を切ってから。
		int casts[3] = {0, 0, 0};
		int left[3] = {0, 0, 0};
		const int specials[3] = {2, 2, 100};
		const float hps[3] = {1000.0f, 400.0f, 400.0f};
		for (int k = 0; k < 3; k++) {
			Battle b; map(b);
			UnitType a = idle_type(1000); a.reach = 8; a.ranged = true; a.vt.action_speed = 4000;
			const int ta = b.add_unit_type(a);
			const int tf = b.add_unit_type(idle_type(100000));
			ClassicPart p; p.func = CLASSIC_MISSILE; p.speed = 0; p.time = 1; p.w = 8; p.h = 8; p.special = specials[k];
			b.set_unit_type_classic_skill(ta, b.add_classic_skill(b.add_classic_part(p)), 0, 0);
			b.begin(9);
			const int caster = leader(b, 0, ta, Vec2(5.5f, 5.5f));
			const int foe = leader(b, 1, tf, Vec2(12.5f, 5.5f));
			b.finish_setup();
			b.units[caster].hp = hps[k];
			b.units[caster].target = foe;
			for (int i = 0; i < 20; i++) b.step();
			casts[k] = b.units[caster].classic_specials;
			if (k == 1) {
				const std::vector<uint8_t> saved = b.capture_checkpoint();
				left[0] = saved.size() > 8 ? saved[4] : 0;
				left[1] = b.restore_checkpoint(saved.data(), saved.size()) ? b.units[caster].classic_specials : -1;
			}
		}
		CHECK(casts[0] == 0, "必殺技：体力が半分以上なら使わない");
		CHECK(casts[1] == 2, "必殺技：special の回数まで使う");
		CHECK(casts[2] > 2, "必殺技：100 以上なら何回でも使う");
		CHECK(left[0] == 35 && left[1] == 2, "必殺技：使った回数を版35の途中保存に残す");
	}
	{   // #1800：決着したら原作式の弾も消す（ほかの弾と同じ。決着の後は進まないので、残ると画面に止まったまま残る）。
		Setup s; setup(s, 8.0f, 0);
		for (int i = 0; i < 40 && s.b.classic.shots.empty(); i++) s.b.step();
		const bool flying = !s.b.classic.shots.empty();
		s.b.resolve_battle(0);
		CHECK(flying && s.b.classic.shots.empty() && s.b.classic.pending.empty(), "#1800 決着で原作式の弾が消える");
	}
	std::printf(fails ? "FAILED %d\n" : "ALL OK\n", fails);
	return fails ? 1 : 0;
}
