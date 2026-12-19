// #2425 ⑦：突撃の駆け込み（rules.vt.charge_dash、原作の通常戦闘 0x57E1D0・0x579290・0x550E70）の C++ 単体試験。自作の数値だけを使う。
//   突撃の技は弾として出さず、目標へ当たりを1回すぐ与え、撃ち手が目標へ駆け込み、次の部品を出す。溜めの減りは h＝max(1, height)。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/charge_dash_test.cpp battle_*.cpp classic_core.cpp -o /tmp/cd && /tmp/cd
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

static const int W = 60, H = 30;

struct Opt {
	bool dash = true;          // rules.vt.charge_dash
	bool has_str = true;       // 突撃の技に str を書く
	bool next_first = false;   // 次の部品を駆け込みの始めに出す
	bool with_next = true;     // 次の部品を持つ
	int height = 3, rush = 2;
	float slide = 50.0f;       // 技の slide（% として使う。0 なら 100%）
};
struct Field { Battle b; int me = -1, foe = -1; };

// me（陣営 0）を (5.5, 10.5)・敵（陣営 1）を (15.5, 10.5) に置く（10 マス＝320px）。どちらも動かない。
static void setup(Field &f, const Opt &o) {
	Battle &b = f.b;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	b.rules.damage_random = 0.0f;
	Rules::Vt v; v.enabled = true; v.damage_min = v.damage_max = 1.0f; v.charge_dash = o.dash;
	b.set_vt_rules(v);
	UnitType t; t.hp = 100000; t.atk = 30; t.def = 0; t.speed = 0; t.cooldown = 100; t.reach = 0.3f; t.radius = 0.35f;
	UnitType foe = t;
	const int tm = b.add_unit_type(t), tf = b.add_unit_type(foe), tc = b.add_unit_type(t);
	ClassicPart glow; glow.func = CLASSIC_MISSILE; glow.speed = 0; glow.time = 30; glow.damage = -2; glow.w = 8; glow.h = 8;
	const int glow_part = b.add_classic_part(glow);
	ClassicPart charge; charge.func = CLASSIC_CHARGE; charge.has_str = o.has_str; charge.vt.str_type = VT_STR_ATTACK; charge.vt.str_pct = 100;
	charge.height = o.height; charge.rush = o.rush; charge.slide = o.slide; charge.slide_speed = 8; charge.slide_stamp = true;
	charge.range = 600; charge.w = 8; charge.h = 8;
	charge.next_first = o.next_first;
	charge.next[CLASSIC_NEXT] = o.with_next ? std::vector<int>{glow_part} : std::vector<int>{};
	const int charge_part = b.add_classic_part(charge);
	if (o.with_next) b.set_classic_part_next(charge_part, CLASSIC_NEXT, {glow_part});
	b.set_unit_type_classic_skill(tc, b.add_classic_skill(charge_part), 0, 600);
	ClassicPart sword; sword.func = CLASSIC_SWORD; sword.has_str = true; sword.vt.str_type = VT_STR_ATTACK; sword.vt.str_pct = 100; sword.range = 32;
	b.set_unit_type_classic_skill(tm, b.add_classic_skill(b.add_classic_part(sword)), 0, 32);
	b.set_unit_type_classic_charge(tm, tc, {});
	b.begin(2425);
	f.me = b.squads[b.add_squad(0, tm, Vec2(5.5f, 10.5f), Vec2(1, 0))].leader;
	f.foe = b.squads[b.add_squad(1, tf, Vec2(15.5f, 10.5f), Vec2(-1, 0))].leader;
	b.set_squad_hold(b.units[f.foe].squad, true);
	b.set_squad_hold(b.units[f.me].squad, true);
	b.finish_setup();
}

static int shot_count(const Battle &b) { return (int)(b.classic.shots.size() + b.classic.pending.size()); }

int main() {
	{   // (1)(2)(3)(4) 既定：弾が出ず、すぐ当たり、距離×slide% 動き、遠い所で次の部品
		Field f; Opt o; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		const float hp0 = foe.hp, x0 = me.pos.x;
		const bool fired = f.b.try_classic_charge(me, foe);
		CHECK(fired, "撃てたら true");
		CHECK(shot_count(f.b) == 0, "(1) 撃っても突撃の技の弾は出ない（次の部品もまだ出ない）");
		CHECK(foe.hp < hp0, "(2) damage≥0 で str があれば目標の体力がすぐ減る");
		CHECK(me.classic_slide.pending >= 0, "(4) next_first なしなら次の部品は予約される");
		for (int i = 0; i < 400 && me.classic_slide.pending >= 0; i++) f.b.step();
		CHECK(shot_count(f.b) >= 1, "(4) 遠い所に着いたら次の部品が出る");
		for (int i = 0; i < 400; i++) f.b.step();
		const float moved = (me.pos.x - x0) * 32.0f;
		std::printf("   動いた px = %.2f\n", moved);
		CHECK(std::fabs(moved - 160.0f) < 6.0f, "(3) 撃ち手が目標の方へ距離（320px）× slide 50% 動く");
		CHECK(me.facing.x > 0.9f, "撃ち手は目標の方を向く");
	}
	{   // (2) str なし
		Field f; Opt o; o.has_str = false; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		const float hp0 = foe.hp;
		CHECK(f.b.try_classic_charge(me, foe) && foe.hp == hp0, "(2) str なしなら体力は減らない");
	}
	{   // (4) next_first あり
		Field f; Opt o; o.next_first = true; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		f.b.try_classic_charge(me, foe);
		CHECK(shot_count(f.b) >= 1 && me.classic_slide.pending < 0, "(4) next_first ありなら駆け込みの始めにすぐ出る");
	}
	{   // next なし
		Field f; Opt o; o.with_next = false; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		f.b.try_classic_charge(me, foe);
		for (int i = 0; i < 400; i++) f.b.step();
		CHECK(shot_count(f.b) == 0 && me.classic_slide.pending < 0, "next も next2 も無ければ何も出さない");
	}
	{   // slide 0 は 100%
		Field f; Opt o; o.slide = 0.0f; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		f.b.try_classic_charge(me, foe);
		CHECK(std::fabs(me.classic_slide.out - 320.0f) < 0.5f, "slide が 0 なら目標までの距離そのまま（320px）");
	}
	{   // (5) 溜めの減り方：height 0 でも h=1
		Field f; Opt o; o.height = 0; o.rush = 3; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		f.b.try_classic_charge(me, foe);
		CHECK(me.classic_charge == 2, "(5) height 0 でも h=1：min(10, 3×1)−1 = 2");
		Field g; Opt p; p.height = 3; p.rush = 2; setup(g, p);
		g.b.units[g.me].classic_charge = 10;
		g.b.try_classic_charge(g.b.units[g.me], g.b.units[g.foe]);
		CHECK(g.b.units[g.me].classic_charge == 3, "height 3・rush 2：min(10, 6)−3 = 3");
		Field k; Opt q; q.rush = 0; setup(k, q);
		k.b.units[k.me].classic_charge = 10;
		k.b.try_classic_charge(k.b.units[k.me], k.b.units[k.foe]);
		CHECK(k.b.units[k.me].classic_charge == 0, "rush 0 なら溜めは 0");
	}
	{   // (6) off：従来どおり rush 回撃つ
		Field f; Opt o; o.dash = false; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		const float x0 = me.pos.x;
		f.b.try_classic_charge(me, foe);
		CHECK(shot_count(f.b) >= 1 && me.classic_slide.pending < 0 && foe.hp == 100000.0f, "(6) off なら突撃の技そのものを弾として撃つ（すぐの当たりなし）");
		CHECK(me.classic_charge == 3 && me.pos.x == x0, "(6) off：溜めは min(10, 2×3)−3 = 3");
	}
	{   // (7) 途中保存
		Field f; Opt o; setup(f, o);
		Unit &me = f.b.units[f.me]; Unit &foe = f.b.units[f.foe];
		me.classic_charge = 10;
		f.b.try_classic_charge(me, foe);
		const int part = me.classic_slide.pending;
		const std::vector<uint8_t> bytes = f.b.capture_checkpoint();
		Field r; setup(r, o);
		const bool ok = r.b.restore_checkpoint(bytes.data(), bytes.size());
		const ClassicSlide &s = r.b.units[r.me].classic_slide;
		CHECK(ok && part >= 0 && s.pending == part && s.pending_target == f.foe && std::fabs(s.pending_aim.x - 15.5f) < 1e-4f,
				"(7) 途中保存→復元で次の部品の予約が残る");
		for (int i = 0; i < 400 && r.b.units[r.me].classic_slide.pending >= 0; i++) r.b.step();
		CHECK(shot_count(r.b) >= 1, "(7) 復元した後も着いたら次の部品が出る");
	}
	std::printf(fails == 0 ? "全部合格\n" : "失敗 %d 件\n", fails);
	return fails == 0 ? 0 : 1;
}
