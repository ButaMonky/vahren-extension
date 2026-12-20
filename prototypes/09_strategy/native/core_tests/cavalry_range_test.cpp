// 騎兵などの距離を保つ動き（cavalry_range、#2425、原作 0x57DD10・0x57DEE0・0x44A260）の試験。
//   狙いが cavalry_range より遠ければ立ち止まる、以内なら escape_run × 2 下がる、撃たれて間もない間は遠くても下がる、
//   部隊の命令の回は cavalry_range + 100 以内なら止まったまま、人の操作・決まりを切ったときは働かない、
//   軍の印（敵に近接とそれ以外の両方がいないと使わない）、途中保存の往復、を確かめる。
// 組み立て：cd native/core && g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -I. ../core_tests/cavalry_range_test.cpp battle_*.cpp classic_core.cpp -o /tmp/cr && /tmp/cr
// 全部まとめて回すときは native で：bash core_tests/run_all.sh
#define private public
#include "battle_core.h"
#undef private
#include <cstdio>
#include <cmath>
using namespace vx;
static int fails = 0;
#define CHECK(c, msg) do { if (!(c)) { std::printf("NG %s\n", msg); fails++; } else { std::printf("ok %s\n", msg); } } while (0)

struct Field { int cav_squad = -1, cav = -1, foot_squad = -1, foe_melee = -1, foe_bow = -1; };

// 陣営 0（CPU）：cavalry_range 160px（5マス）の騎兵 1 人の部隊と、ふつうの歩兵 4 人の部隊（その場を守る）。
// 陣営 1：近接 2 人と射撃 2 人（その場を守る）。mixed = false なら敵は近接だけ（軍の印で使わなくなる）。
static Field setup(Battle &b, bool mixed = true, bool rule = true, int melee_n = 2, int bow_n = 2) {
	const int W = 60, H = 40;
	b.set_map(W, H, std::vector<int>(W * H, 0), std::vector<uint8_t>(W * H, 1), std::vector<int>(W * H, 10),
			std::vector<uint32_t>(W * H, 0));
	b.rules.vt.cavalry_range = rule;
	UnitType blade; blade.hp = 300; blade.atk = 1; blade.reach = 0.3f; blade.cooldown = 1; blade.speed = 1.4f; blade.radius = 0.35f;
	blade.army_strength = 10;
	UnitType horse = blade;
	horse.speed = 2.0f;
	horse.move_tuning.cavalry_range = 160.0f;
	horse.move_tuning.escape_run = 64.0f;
	UnitType bow = blade;
	bow.ranged = true;
	bow.reach = 4.0f;
	const int tb = b.add_unit_type(blade), th = b.add_unit_type(horse), tw = b.add_unit_type(bow);
	b.begin(2425);
	Field f;
	f.cav_squad = b.add_squad(0, th, Vec2(10, 20), Vec2(1, 0));
	b.set_squad_move_style(f.cav_squad, MOVE_STYLE_CLASSIC, false);
	f.foot_squad = b.add_squad(0, tb, Vec2(6, 30), Vec2(1, 0));
	b.set_squad_hold(f.foot_squad, true);
	b.set_squad_move_style(f.foot_squad, MOVE_STYLE_CLASSIC, false);
	b.add_troops(f.foot_squad, {tb, tb, tb});
	f.foe_melee = b.add_squad(1, tb, Vec2(40, 20), Vec2(-1, 0));
	b.set_squad_hold(f.foe_melee, true);
	b.set_squad_move_style(f.foe_melee, MOVE_STYLE_CLASSIC, false);
	for (int i = 1; i < melee_n; i++) b.add_troops(f.foe_melee, {tb});
	f.foe_bow = b.add_squad(1, mixed ? tw : tb, Vec2(44, 10), Vec2(-1, 0));
	b.set_squad_hold(f.foe_bow, true);
	b.set_squad_move_style(f.foe_bow, MOVE_STYLE_CLASSIC, false);
	for (int i = 1; i < bow_n; i++) b.add_troops(f.foe_bow, {mixed ? tw : tb});
	b.finish_setup();
	f.cav = b.squads[f.cav_squad].leader;
	return f;
}

// 騎兵を狙い（敵の近接の隊長）から dist マスの所に置いて、判断を1回させる。
static void decide_at(Battle &b, const Field &f, float dist) {
	Unit &u = b.units[f.cav];
	const Unit &o = b.units[b.squads[f.foe_melee].leader];
	u.pos = o.pos + Vec2(-dist, 0.0f);
	u.target = o.id;
	u.mv.cav_stop = false;
	u.mv.cav_walk = 0.0f;
	u.mv.escape = false;
	u.mv.chase = false;
	b.classic_decide(u, b.squads[f.cav_squad], o.id);
}

int main() {
	{   // 軍の印：敵に近接とそれ以外の両方がいて、騎兵が少数なら使う。敵が近接だけなら使わない。
		Battle b; setup(b);
		b.step();
		CHECK(!b.army_cav_off[0], "軍の印：敵が近接と射撃の混成なら距離を保つ動きを使う");
		CHECK(b.army_cav_off[1], "軍の印：cavalry_range の兵がいない陣営は使わない");
		Battle c; setup(c, false);
		c.step();
		CHECK(c.army_cav_off[0], "軍の印：敵が近接だけなら使わない（原作 §AG の X・Y が両方いること）");
	}
	{   // 距離 > cavalry_range：立ち止まる。≤ cavalry_range：escape_run × 2 下がる。
		Battle b; const Field f = setup(b);
		b.step();
		decide_at(b, f, 8.0f);   // 256px > 160px
		const Unit &u = b.units[f.cav];
		CHECK(u.mv.cav_stop && !u.mv.escape && !u.mv.chase, "距離 > cavalry_range：立ち止まり、追わない");
		decide_at(b, f, 4.0f);   // 128px ≤ 160px
		const Unit &o = b.units[b.squads[f.foe_melee].leader];
		CHECK(u.mv.escape && !u.mv.cav_stop && !u.mv.chase, "距離 ≤ cavalry_range：下がる");
		CHECK(std::fabs(u.mv.escape_to.distance_to(u.pos) - 4.0f) < 1e-3f, "下がる距離は escape_run の 2 倍（128px＝4マス）");
		CHECK(u.mv.escape_to.distance_to(o.pos) > u.pos.distance_to(o.pos), "下がる向きは狙いから離れる向き");
		decide_at(b, f, 5.0f);   // ちょうど 160px（等しいときは下がる側）
		CHECK(u.mv.escape, "距離 = cavalry_range は下がる側");
	}
	{   // 撃たれて間もない間は、遠くても下がる。残りは 144〜151 コマで、刻みごとに減る。
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		b.cavalry_hurt(u);
		CHECK(u.mv.hit_frames >= 144.0f && u.mv.hit_frames <= 151.0f, "撃たれたら被弾の残りは 144〜151 コマ");
		CHECK(u.mv.engage == 1, "撃たれたら戦いの数えが 1 増える");
		decide_at(b, f, 8.0f);
		CHECK(u.mv.escape && !u.mv.cav_stop, "撃たれて間もない間は、遠くても下がる");
		const float before = u.mv.hit_frames;
		b.step();
		CHECK(b.units[f.cav].mv.hit_frames < before, "被弾の残りは刻みごとに減る");
		u.mv.hit_frames = 0.0f;
		decide_at(b, f, 8.0f);
		CHECK(u.mv.cav_stop && !u.mv.escape, "残りが 0 に戻れば、遠い間は立ち止まる");
	}
	{   // 地図の端から 100px 以内へは下がらない（下がらずにふつうの決め方へ）
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		Unit &o = b.units[b.squads[f.foe_melee].leader];
		o.pos = Vec2(5.0f, 20.0f);
		u.pos = Vec2(2.0f, 20.0f);   // 下がる先 x＝-2 は地図の外
		u.target = o.id;
		u.mv.cav_stop = false;
		b.classic_decide(u, b.squads[f.cav_squad], o.id);
		CHECK(!u.mv.escape && !u.mv.cav_stop, "下がる先が地図の端から 100px 以内なら下がらない");
	}
	{   // 部隊の命令の回：狙いとの距離 ≤ cavalry_range + 100 なら止まったまま、遠ければ歩き出す
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		const Unit &o = b.units[b.squads[f.foe_melee].leader];
		u.target = o.id;
		u.pos = o.pos + Vec2(-7.5f, 0.0f);   // 240px ≤ 260px
		b.cavalry_order(b.squads[f.cav_squad]);
		CHECK(u.mv.cav_stop, "命令の回：cavalry_range + 100 以内なら隊列の道を消して止まる");
		u.pos = o.pos + Vec2(-9.0f, 0.0f);   // 288px > 260px
		b.cavalry_order(b.squads[f.cav_squad]);
		CHECK(!u.mv.cav_stop, "命令の回：それより遠ければ隊列で歩き出す");
		CHECK(u.mv.cav_walk == 1.0f, "歩き出したら1マス歩くまで立ち止まらない（原作は1歩の途中で判断しない）");
		b.classic_decide(u, b.squads[f.cav_squad], o.id);
		CHECK(!u.mv.cav_stop, "1マス歩く前の判断では止まらない");
	}
	{   // 人が操作する部隊・人の命令の部隊・決まりを切ったときは働かない
		Battle b; const Field f = setup(b);
		b.step();
		b.squads[f.cav_squad].manual = true;
		decide_at(b, f, 8.0f);
		CHECK(!b.units[f.cav].mv.cav_stop, "人の命令の部隊（manual）では働かない");
		b.squads[f.cav_squad].manual = false;
		b.auto_team[0] = false;
		decide_at(b, f, 8.0f);
		CHECK(!b.units[f.cav].mv.cav_stop, "人が操作する陣営では働かない");
		b.auto_team[0] = true;
		Battle c; const Field g = setup(c, true, false);
		c.step();
		decide_at(c, g, 8.0f);
		CHECK(!c.units[g.cav].mv.cav_stop && !c.units[g.cav].mv.escape, "rules.vt.cavalry_range を切れば働かない");
		decide_at(c, g, 4.0f);
		CHECK(!c.units[g.cav].mv.escape, "切れば近づかれても cavalry_range では下がらない");
	}
	{   // 動かしてみる：騎兵は敵の手前で止まり、決まりを切れば敵まで寄る
		Battle b; const Field f = setup(b);
		Battle c; const Field g = setup(c, true, false);
		float near_on = 1e9f, near_off = 1e9f;
		for (int i = 0; i < 1500; i++) {
			b.step();
			c.step();
			const Unit &u = b.units[f.cav], &v = c.units[g.cav];
			for (const Unit &o : b.units) if (o.team == 1 && o.alive) near_on = std::min(near_on, u.pos.distance_to(o.pos));
			for (const Unit &o : c.units) if (o.team == 1 && o.alive) near_off = std::min(near_off, v.pos.distance_to(o.pos));
		}
		std::printf("いちばん近づいた距離（マス）：使う %.2f／切る %.2f\n", near_on, near_off);
		CHECK(near_on > 3.0f, "使う：騎兵は敵へ寄り切らずに距離を保つ");
		CHECK(near_off < 1.5f, "切る：騎兵は敵まで寄る");
	}
	{   // cav_walk は歩けなくても 2 秒で区切る（止まり続けない）
		Battle b; const Field f = setup(b);
		b.step();
		b.types[b.units[f.cav].type].speed = 0.0f;   // 歩けない
		b.rules.vt.cavalry_range = false;            // 命令の回に歩き出しの残りを付け直されないようにする
		Unit &u = b.units[f.cav];
		u.mv.cav_walk = 1.0f;
		const int two_sec = 2 * b.rules.tick_rate;
		for (int i = 0; i < two_sec - 2; i++) b.step();
		CHECK(b.units[f.cav].mv.cav_walk > 0.0f, "歩けなくても 2 秒の手前ではまだ残っている");
		for (int i = 0; i < 6; i++) b.step();
		CHECK(b.units[f.cav].mv.cav_walk == 0.0f, "歩けなくても 2 秒で区切る");
	}
	{   // 軍の印の境目（自軍の戦力 ÷ 最初の戦力 ≤ 0.4、c ≤ 0.6、F のときの人数の比 0.5〜3.5）
		Battle b; const Field f = setup(b);
		b.step();
		float own = 0.0f;
		for (const Unit &u : b.units) if (u.team == 0 && u.alive) own += b.army_strength_of(u);
		b.tick = 1;
		b.army_cav_base[0] = own * 2.5f;   // own ÷ base = 0.4（割り算は丸めが同じなので 0.4f と等しい）
		b.update_army_cavalry();
		CHECK(b.army_cav_off[0], "戦力の割合がちょうど 0.4 なら使わない");
		b.army_cav_base[0] = own * 2.4f;
		b.update_army_cavalry();
		CHECK(!b.army_cav_off[0], "戦力の割合が 0.4 を少し超えれば使う");
		// c（騎兵の割合）：自軍 5 人のうち 3 人 = 0.6 は使う、4 人 = 0.8 は使わない
		b.army_cav_base[0] = own;
		int turned = 0;
		for (Unit &u : b.units) if (u.team == 0 && u.alive && u.id != f.cav && turned < 2) { u.type = b.units[f.cav].type; turned++; }
		b.update_army_cavalry();
		CHECK(!b.army_cav_off[0], "騎兵の割合がちょうど 0.6（まだ戦いが始まっていない）なら使う");
		for (Unit &u : b.units) if (u.team == 0 && u.alive && u.type != b.units[f.cav].type) { u.type = b.units[f.cav].type; break; }
		b.update_army_cavalry();
		CHECK(b.army_cav_off[0], "騎兵の割合が 0.6 を超えれば使わない");
	}
	{   // 戦いが始まった後の、敵の近接 ÷ それ以外の人数の比（作戦 1：0.5〜3.5 の両端は使う）
		const int cases[5][3] = {{2, 4, 0}, {2, 5, 1}, {7, 2, 0}, {8, 2, 1}, {3, 2, 0}};   // 近接・それ以外・使わないか
		const char *names[5] = {"比 0.5 は使う", "比 0.4 は使わない", "比 3.5 は使う", "比 4.0 は使わない", "比 1.5 は使う"};
		for (int k = 0; k < 5; k++) {
			Battle b; const Field f = setup(b, true, true, cases[k][0], cases[k][1]);
			b.step();
			float own = 0.0f;
			for (Unit &u : b.units) if (u.team == 0 && u.alive) { u.mv.engage = 3; own += b.army_strength_of(u); }
			b.army_cav_base[0] = own;
			b.tick = 1;
			b.update_army_cavalry();
			CHECK(b.army_cav_off[0] == (cases[k][2] != 0), names[k]);
		}
	}
	{   // 被弾の余り：前の残りが非 0 のとき 144 +（前の残りを 8 で割った余り）
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		u.mv.hit_frames = 13.0f;
		b.cavalry_hurt(u);
		CHECK(u.mv.hit_frames == 149.0f, "前の残り 13 → 144 + 13 % 8 = 149");
		b.cavalry_hurt(u);
		CHECK(u.mv.hit_frames == 149.0f, "前の残り 149 → 144 + 149 % 8 = 149");
		u.mv.hit_frames = 16.0f;
		b.cavalry_hurt(u);
		CHECK(u.mv.hit_frames == 144.0f, "前の残り 16 → 144");
		CHECK(u.mv.engage == 3, "撃たれるたびに戦いの数えが増える");
	}
	{   // 近づかれたら下がって止まり、また近づく往復はしない（距離が縮まらない）
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		const Unit &o = b.units[b.squads[f.foe_melee].leader];
		u.pos = o.pos + Vec2(-3.0f, 0.0f);
		float prev = u.pos.distance_to(o.pos), worst = 0.0f;
		for (int i = 0; i < 600; i++) {
			b.step();
			const float d = b.units[f.cav].pos.distance_to(o.pos);
			worst = std::max(worst, prev - d);
			prev = d;
		}
		std::printf("1 刻みで最も縮んだ距離：%.4f（最後の距離 %.2f）\n", worst, prev);
		CHECK(worst < 0.2f, "下がった後に敵へ寄り直さない（振動しない）");
		CHECK(prev > 3.0f, "近づかれたら離れる");
	}
	{   // 軍の印が「使わない」に変わったら、残っていた止まりを消してふつうに動く
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		u.mv.cav_stop = true;
		b.army_cav_off[0] = true;
		b.move_classic(u, b.squads[f.cav_squad], b.squads[f.foe_melee].leader);
		CHECK(!u.mv.cav_stop, "軍の印が使わないに変われば止まりを消す");
	}
	{   // 途中保存の往復（版35の欄）
		Battle b; const Field f = setup(b);
		b.step();
		Unit &u = b.units[f.cav];
		u.mv.cav_stop = true;
		u.mv.hit_frames = 147.5f;
		u.mv.engage = 3;
		u.mv.cav_walk = 0.75f;
		b.army_cav_base[0] = 123.5f;
		const std::vector<uint8_t> bytes = b.capture_checkpoint();
		Battle r; setup(r);
		const bool ok = r.restore_checkpoint(bytes.data(), bytes.size());
		const Unit &v = r.units[f.cav];
		CHECK(ok && v.mv.cav_stop && v.mv.hit_frames == 147.5f && v.mv.engage == 3 && v.mv.cav_walk == 0.75f, "途中保存：止まり・被弾の残り・戦いの数え・歩きの残りを読み戻せる");
		CHECK(r.army_cav_base[0] == 123.5f, "途中保存：最初の自軍の戦力を読み戻せる");
		std::vector<uint8_t> shorter(bytes.begin(), bytes.end() - 8 - 16);   // army_cav_base（4×4 バイト）が無い古い版35の形
		uint64_t hash = 14695981039346656037ULL;   // 末尾の確かめ値（FNV）を付け直して、中身の長さだけが足りない形にする
		for (uint8_t c : shorter) hash = (hash ^ c) * 1099511628211ULL;
		for (int i = 0; i < 8; i++) shorter.push_back((uint8_t)(hash >> (i * 8)));
		Battle r2; setup(r2);
		CHECK(!r2.restore_checkpoint(shorter.data(), shorter.size()), "足りない保存は読めない（安全に失敗）");
	}
	std::printf(fails == 0 ? "全部合格\n" : "失敗 %d 件\n", fails);
	return fails == 0 ? 0 : 1;
}
