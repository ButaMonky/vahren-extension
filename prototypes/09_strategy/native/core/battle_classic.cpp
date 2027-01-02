// 原作式の技（#1493 段階2、仕様 docs/codex/tasks/CLASSIC-SKILL.md §2）：戦闘の側のつなぎ。
// 位置は Ex のマス（1マス＝原作の 32px）。弾の係（classic_core.cpp の ClassicRunner）には px で渡す。
// ・ClassicBridge：弾の係から戦闘を見る窓（生きているか・位置・当たり・ダメージ）。
// ・cast_classic：技を使う。技の選択は battle_attack_ai.cpp。advance_classic_shots：弾を進める。
// ・突撃（try_classic_charge）・回復（resolve_classic_heal）・召喚（order_classic_summon）・押し出し（slides・knocks）。
// 技の部品（欄）の読み込みは GDScript の scripts/classic_skill.gd、弾の動きそのものは classic_core.cpp。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"
#include "classic_support_arc.h"

namespace vx {

// 研究 §39.4（0x4E5ADE、0x4E6509）。縦長の直進弾は、
// 静止光線も鞭も回転して拡大する検出器も、絵の向きに沿う四角の列として調べる。
// 単体・範囲とも候補1人につき1回だけ判定し、隣接する四角をまたいでも重ねて当てない。
struct LongShotBounds {
	int count = 0;
	float half_side = 0;
	Vec2 first, step, axis;

	LongShotBounds(const ClassicShot &shot, const ClassicPart &part) {
		if (!part.d360 || !classic_moves_as_missile(part.func) || part.movetype != CLASSIC_MOVE_STRAIGHT ||
				shot.dir.length_sq() < 1e-6f) return;
		const int width = std::max(32, (int)std::fabs(shot.w));
		const int height = std::max(32, (int)std::fabs(shot.h));
		const int divisions = height / width;
		if (divisions < 2) return;
		const int side = height / divisions;
		count = std::min(100, divisions);
		half_side = (float)(side / 2);
		const float angle = shot.image_angle * (3.14159265f / 180.0f);
		Vec2 dir = part.rotate == 0 ? shot.dir.normalized() : Vec2{std::cos(angle), std::sin(angle)};
		if (part.vt_d360_hitbox && part.d360_adj != 0.0f) {
			// 原作の正角は画面の反時計回り。描画と同じ符号で判定を回す。
			const float adj = -part.d360_adj * (3.14159265f / 180.0f);
			const float c = std::cos(adj), s = std::sin(adj);
			dir = {dir.x * c - dir.y * s, dir.x * s + dir.y * c};
		}
		axis = dir;
		first = shot.pos + dir * (height / 2 - half_side);
		step = dir * (float)-side;
	}

	bool overlaps(Vec2 center, float radius) const {
		// Ex のユニット中心と半径から当たりの四角を作る。辺だけの接触は含めない。
		const float reach = radius + half_side;
		Vec2 at = first;
		for (int i = 0; i < count; ++i, at = at + step) {
			if (std::fabs(at.x - center.x) < reach && std::fabs(at.y - center.y) < reach) return true;
		}
		return false;
	}
};

Vec2 Battle::classic_hitbox_axis(const ClassicShot &shot) const {
	if (shot.part < 0 || shot.part >= (int)classic_book.parts.size()) return {};
	const ClassicPart &part = classic_book.parts[shot.part];
	if (!part.vt_d360_hitbox || part.d360_adj == 0.0f) return {};
	const LongShotBounds beam(shot, part);
	return beam.axis;
}


struct Battle::ClassicBridge : ClassicWorld {
	Battle &b;
	// 物（blocks_shots）・下を通れる橋がある地図だけ、弾が止められるかを調べる（#3117・#49。無い地図は今までと同じ道）
	explicit ClassicBridge(Battle &p_b) : b(p_b) { shot_lines = b.shot_lines_matter(); }
	void launched(ClassicShot &shot) override { b.classic_shot_launch(shot); }
	bool shot_stopped(ClassicShot &shot, const ClassicPart &part, Vec2 from, int &struck) override {
		return b.classic_shot_stopped(shot, part, from, struck);
	}
	bool unit_alive(int unit) const override {
		return unit >= 0 && unit < (int)b.units.size() && b.units[unit].alive;
	}
	Vec2 unit_center_px(int unit) const override { return b.units[unit].pos * CLASSIC_PX; }
	// 連鎖では親弾が決めた発生位置に出す。入口の射程判定・MP消費は繰り返さない。
	// 弾更新中に units を拡張すると参照が無効になるので、配置は通常の召喚と同じ刻み末。
	void summon_child(ClassicShot &shot, const ClassicPart &part) override {
		// 持ち主が倒れていれば呼ばない。ただし倒れたときの技（break）の系統は倒れた後に呼ぶ技なので呼ぶ（#2244）。
		if (shot.owner < 0 || shot.owner >= (int)b.units.size() || (part.summon_type < 0 && part.summon_list.empty())) return;
		if (!b.units[shot.owner].alive && !shot.death_line) return;
		Unit &caster = b.units[shot.owner];
		if (caster.summon_source >= 0 && caster.classic_summon_level < 0.0f) return;
		// 弾から出た召喚（通常 0x54DF0D〜0x54DF2D）は軍の数（btl_unitmax）だけを見る。個人の上限 summon_max は
		// 直接の召喚（0x57F20B）だけが見るので、ここでは見ず、数にも入れない（#2243。動かない大図書館の
		// 正規兵で出た動員兵が、自分の賢者の石の枠を使わない）。
		ClassicSummonOrder order;
		// 召喚の光が着く所に出す。弾が来た所から range だけ先（0 以下ならその場）。
		// collision・afterdeath で出た召喚の部品（plain）は光を持たないので、今までどおりその場にすぐ出す。
		const bool flash = shot.summon_phase != 0;
		order.anchor = (flash ? shot.goal : shot.pos) * (1.0f / CLASSIC_PX);
		if (!b.in_map(order.anchor)) return;
		// 連射は spawn_part で既に展開済み。各弾から1体だけ予約し、同じ刻みの注文も数える。
		if (b.classic_summon_room(caster.team) <= 0) return;
		order.caster = shot.owner;
		order.death_line = shot.death_line;
		order.part = shot.part;
		order.first_pick = shot.order_cursor;
		order.chain = true;
		order.count = 1;
		// 兵種と場所は今決める（原作 0x54F07A〜0x54F239）。光は決めた場所へ飛ぶ。
		if (b.plan_classic_summon(order, caster.team) <= 0) return;
		if (flash) shot.goal = order.spots[0] * CLASSIC_PX;
		order.due = b.classic.frame_count + (flash ? classic_summon_flash_delay(part, shot.pos, shot.goal) : 0);
		b.classic_summon_orders.push_back(order);
		caster.classic_chain_summons++;
	}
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
		// 飛んでいく回復の弾（#2198）：選んだ味方（目標）にだけ当たる。目標が倒れていれば何もしない。
		//   技の入口の回復（resolve_classic_heal が出した弾）だけ。次の部品としての回復は今までどおり範囲で当たる。
		if (part.func == CLASSIC_HEAL && part.speed != 0.0f && us == 0 && shot.skill >= 0
				&& shot.skill < (int)b.classic_book.skills.size() && b.classic_book.skills[shot.skill].entry == shot.part) {
			if (shot.target < 0 || shot.target >= (int)b.units.size() || !b.units[shot.target].alive) return;
			const Unit &o = b.units[shot.target];
			const Vec2 p = o.pos * CLASSIC_PX;
			const float rad = o.radius * CLASSIC_PX;
			const float dx = std::max(0.0f, std::abs(p.x - shot.pos.x) - shot.w * 0.5f);
			const float dy = std::max(0.0f, std::abs(p.y - shot.pos.y) - shot.h * 0.5f);
			if (dx * dx + dy * dy <= rad * rad) out.push_back(o.id);
			return;
		}
		const LongShotBounds beam(shot, part);
		// 橋の上と下（#49）：橋の下から撃ったまっすぐ飛ぶ弾は橋の上の兵に、橋の上から撃った弾は橋の下の兵に当たらない（板が間にある）。
		//   layer は止める物か下を通れる橋がある地図で出た弾だけが持つ（ほかは −1）。下を通れる橋の上か下で出た弾だけ下の道で外す。
		const int deck = shot.layer > 0 && b.has_under() && b.classic_shot_line(shot, part) == Battle::AIM_LINE_STRAIGHT ? shot.layer : 0;
		// 爆風は壁を越えない（#3117 の続き）：止める物か下を通れる橋がある地図だけ、爆発・投げる弾などの当たりは
		//   弾の真ん中から相手への線が物・橋の板に遮られたら外す（Battle::blast_reaches・classic_blast。
		//   まっすぐ飛ぶ矢・光線の形の弾は今までどおり）。
		const bool blast = shot_lines && !beam.count && b.classic_blast(shot, part);
		if (us == 0 && !flip && !beam.count && deck == 0 && !blast) {
			units_in_rect(shot.team, shot.pos, shot.w, shot.h, first, out);
			return;
		}
		const Vec2 center = blast ? shot.pos * (1.0f / CLASSIC_PX) : Vec2();
		const int blast_layer = blast ? b.blast_layer(center, shot.layer) : 0;
		for (const Unit &o : b.units) {
			if (!o.alive || (deck != 0 && Battle::deck_between(deck, o))) continue;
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
			if (beam.count) {
				if (!beam.overlaps(p, rad)) continue;
				out.push_back(o.id);
				if (first) return;
				continue;
			}
			const float dx = std::max(0.0f, std::abs(p.x - shot.pos.x) - shot.w * 0.5f);
			const float dy = std::max(0.0f, std::abs(p.y - shot.pos.y) - shot.h * 0.5f);
			if (dx * dx + dy * dy <= rad * rad) {
				if (blast && !b.blast_reaches(center, blast_layer, o)) continue;
				out.push_back(o.id);
				if (first) return;
			}
		}
	}
	Vec2 unit_facing(int unit) const override {
		return unit >= 0 && unit < (int)b.units.size() ? b.units[unit].facing : Vec2(1, 0);
	}
	void support_arrived(int target, int stat) override {
		b.events.push_back({EV_SUPPORT_ICON, target, -1, 0, (float)stat, -1});
	}
	void turn_unit(int unit, Vec2 dir) override {
		if (unit >= 0 && unit < (int)b.units.size() && dir.length_sq() > 1e-6f) b.units[unit].set_facing(dir.normalized());
	}
	void turn_unit_preserving_sprite(int unit, Vec2 dir) override {
		if (unit < 0 || unit >= (int)b.units.size() || dir.length_sq() <= 1e-6f) return;
		Unit &owner = b.units[unit];
		// Aiming can already have overwritten facing during this same tick.
		const int8_t initial_side = owner.classic_sprite_mirror_before_update;
		const bool mirrored = initial_side != 0 ? initial_side < 0 : owner.sprite_mirrored();
		owner.set_facing(dir.normalized());
		owner.classic_sprite_mirror = mirrored ? -1 : 1;
	}
	int unit_kind(int unit) const override {
		const Unit &o = b.units[unit];
		return o.fixed ? CLASSIC_DEATH_OBJECT : o.summon_source >= 0 ? CLASSIC_DEATH_SUMMON : 0;
	}
	bool hit(const ClassicShot &shot, const ClassicPart &part, int victim) override {
		if (shot.owner < 0 || shot.owner >= (int)b.units.size()) return false;
		Unit &u = b.units[shot.owner];
		Unit &o = b.units[victim];
		if (part.func == CLASSIC_HEAL) {
			heal_hit(shot, part, u, o);
			return false;
		}
		// 高い所の補正は今の攻撃と同じ（Ex で足した仕組み）。
		const int dh = std::clamp(u.h - o.h, 0, b.rules.high_ground_damage_max_steps);
		const float high = 1.0f + b.rules.high_ground_damage_per_step * (float)dh;
		const float dmg = b.vt_damage_of(u, o, part.vt, part.range / CLASSIC_PX, 1.0f, true) * high;
		o.hp -= dmg;
		b.cavalry_hurt(o);   // 撃たれて生き残ったら、騎兵などが下がる時間を始める（cavalry_range）
		Event e;
		e.type = EV_HIT;
		e.a = u.id;
		e.b = o.id;
		e.flags = (classic_moves_as_missile(part.func) ? 1 : 0) | (dh > 0 ? 2 : 0);
		// exp_per（#1985）：倍率（%）＋1 を 256 倍して flags の上の桁に入れる（0 なら書いていない）。成長の数え方が読む。
		if (part.exp_per >= 0) e.flags |= (part.exp_per + 1) << 8;
		e.value = dmg;
		e.cast_profile = -1;
		b.events.push_back(e);
		const auto flash_event_index = b.events.size();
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
			// Remove only the flash for this lethal contact, not earlier flashes in this tick.
			// kill() may append death/child-death events, so preserve their order.
			if (!o.alive && part.flash_hit) b.events.erase(b.events.begin() + flash_event_index);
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
	// 回復の部品の弾が当たった（#2037、原作 0x551490）。ダメージではなく、量（技の強さ）を足す。
	//   何に足すかは部品の stat（Battle::classic_heal_apply）。負の量は減らす（倒れはしない）。
	void heal_hit(const ClassicShot &shot, const ClassicPart &part, Unit &u, Unit &o) {
		const float amount = b.vt_strength_of(u, part.vt, true);
		if (!std::isfinite(amount) || amount == 0.0f) return;
		const float recovered = b.classic_heal_apply(o, part.stat, amount);
		if (recovered > 0.0f) b.events.push_back({EV_HEAL, u.id, o.id, 0, recovered, -1});
		if (part.flash_hit) b.events.push_back({EV_CLASSIC_FLASH, o.id, -1, 0, (float)shot.part, -1});
	}
	// 吹き飛ばし（#1892、原作 0x578431〜0x578543）。倒れなかった相手だけ。
	//   乱数 floor(rand × (knock_power + 1)) が相手の no_knock 以上なら吹き飛ぶ（乱数は knock のある部品だけ引く）。
	//   向き（原作 0x54D9A0）：速さのあるまっすぐの弾なら弾の進む向き、そうでなければ弾から相手へ。負の knock は逆向き。
	//   もう一度当たったら残りを上書きする（原作も +0x1E4E0 を書きかえる）。
	//   動かない物（城門・家などの fixed）は吹き飛ばない（#2726）。当たり判定だけが動いて地図の門とずれるため。
	//   原作も壁は通常の兵の吹き飛ばしの予約を通らない。乱数も引かない。
	void knock(const ClassicShot &shot, const ClassicPart &part, Unit &o) {
		if (o.fixed) return;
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
		// 0 だけ既定の速さ（原作 0x5784F5–51A）。負の速さはそのまま持ち、動きで「1区間を1コマ」にする（#2315）。
		k.speed = part.knock_speed != 0.0f ? part.knock_speed : CLASSIC_KNOCK_SPEED;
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
	// The new edges passed the bounds check. Only a reference to a transient
	// Lua part could become dangling after restart or checkpoint restoration.
	if (part < checked_parts && !classic_lua_parts.empty()) checked_parts = part;
	classic_book.parts[part].list(list) = next;
	return true;
}

// 部品の結線後、技の登録時に一度だけ調べる。攻撃を兼ねる入口は通常の必殺技に残す。
// ループを含む next でも各部品を一度だけ訪問する。命中・撃破時だけの派生は含めない。
static bool starts_summon_chain(const ClassicBook &book, int entry) {
	const auto &first = book.parts[entry];
	if (first.func != CLASSIC_MISSILE || first.special <= 0 || first.special >= 100 || first.has_str) return false;
	std::vector<int> todo{entry};
	std::vector<bool> seen(book.parts.size());
	seen[entry] = true;
	while (!todo.empty()) {
		const auto &part = book.parts[todo.back()];
		todo.pop_back();
		// 参照先のない部品を優先すると、通常攻撃を中断し消費だけが起きる。
		if (part.func == CLASSIC_SUMMON && (part.summon_type >= 0 || !part.summon_list.empty())) return true;
		for (int list = CLASSIC_NEXT; list <= CLASSIC_NEXT4; list++) {
			for (int id : part.next[list]) {
				if (id < 0 || id >= (int)seen.size() || seen[id]) continue;
				seen[id] = true;
				todo.push_back(id);
			}
		}
	}
	return false;
}

int Battle::add_classic_skill(int entry_part) {
	if (entry_part < 0 || entry_part >= (int)classic_book.parts.size()) return -1;
	classic_book.skills.push_back({entry_part, starts_summon_chain(classic_book, entry_part),
			classic_book.parts[entry_part].func == CLASSIC_HEAL});
	return (int)classic_book.skills.size() - 1;
}

bool Battle::set_unit_type_classic_skill(int type, int skill, float range_min_px, float check_px) {
	if (type < 0 || type >= (int)types.size() || skill < -1 || skill >= (int)classic_book.skills.size()) return false;
	// 部品の next が範囲の外を指していたら登録しない（読み込む側の誤り）。
	// Only append operations and validated rewiring can change the fixed graph.
	// Do not advance the prefix on error, or while temporary parts are present.
	const int count = int(classic_book.parts.size());
	for (int part = checked_parts; part < count; ++part) {
		const ClassicPart &p = classic_book.parts[part];
		for (int i = 0; i < CLASSIC_PART_LISTS; i++) {
			for (int n : p.list(i)) {
				if (n < 0 || n >= count) return false;
			}
		}
	}
	if (classic_lua_parts.empty()) checked_parts = count;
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
	if (type < 0 || type >= (int)types.size() || profiles.size() > 31) return false;
	if (!profiles.empty() && !types[type].skill_alternates.empty()) return false;   // 新方式のほかの技（#1112）と混ぜない
	for (int p : profiles) {
		if (p < 0 || p >= (int)types.size() || p == type || types[p].classic_skill < 0) return false;
	}
	types[type].classic_alternates = profiles;
	return true;
}

// 1人に複数の技（#1112、新方式の技）：ほかの技の型の番号を使う順に渡す。原作式の技・回復・補助の型は入れられない
//   （それぞれ別の道で選ぶため）。自分が原作式の技を持つ型にも付けない。空の一覧で外す。
bool Battle::set_unit_type_skill_alternates(int type, const std::vector<int> &profiles) {
	if (type < 0 || type >= (int)types.size() || profiles.size() > 31) return false;
	const UnitType &base = types[type];
	if (!profiles.empty() && (base.classic_skill >= 0 || !base.classic_alternates.empty())) return false;
	for (int p : profiles) {
		if (p < 0 || p >= (int)types.size() || p == type) return false;
		const UnitType &t = types[p];
		if (t.classic_skill >= 0 || t.ally_heal_amount > 0 || t.ally_buff.enabled) return false;
	}
	types[type].skill_alternates = profiles;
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
// 止まっている間は原作も増減しない（歩いた後に立ち止まっても「歩いてきた」ままで、先制の条件は真のまま）。
void Battle::classic_charge_walked(Unit &u, Vec2 before) {
	const UnitType &t = types[u.type];
	if (!classic_counts_steps(t) || u.classic_knock.active() || u.classic_slide.active()) return;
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

// 突撃を撃つ（原作 0x546A30）。rules.vt.charge_dash が on なら classic_charge_dash（原作の通常戦闘 0x57E1D0 の駆け込み）、
// off なら下の今までの動き。
//   今までの動き：溜めが技の height 以上で、目標が前（8方向で左右 2 つ以内）にいれば、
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
	if (rules.vt.charge_dash) return classic_charge_dash(u, target, charge, entry, d);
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
	if (fired) u.set_facing(d.normalized());
	return fired;
}

// 突撃の駆け込み（rules.vt.charge_dash、#2425 ⑦、原作の通常戦闘 0x57E1D0）。条件（溜め ≥ height・目標が前）は呼び出し側で確かめ済み。
//   ・溜めの減り：h＝max(1, height)。rush > 0 なら min(溜め, rush×h)−h、そうでなければ 0。rush は溜めの計算にだけ使い、撃つ回数には使わない。
//   ・突撃の技そのものは弾として出さない。技の damage ≥ 0 で str があれば、目標へ当たりを1回すぐ与える（0x550E70）。
//   ・撃ち手が目標へ駆け込む（0x579290、ふつうの slide と同じ仕組み）：距離＝目標までの距離 ×（slide が 0 でなければ slide×0.01、0 なら 1.0）。
//   ・次の部品（next の1つ目、無ければ next2 から乱数で1つ）：next_first があれば駆け込みの始めに目標へ向けて出す。
//     無ければ、いちばん遠い所に着いた瞬間に出す（原作は滑りの半分のコマ。advance_classic_slides）。狙いは駆け込みを始めたときの目標の位置。
bool Battle::classic_charge_dash(Unit &u, Unit &target, const UnitType &charge, const ClassicPart &entry, Vec2 d) {
	const int h = std::max(1, (int)entry.height);
	if (entry.rush > 0) {
		u.classic_charge = std::min(u.classic_charge, entry.rush * h) - h;
	} else {
		u.classic_charge = 0;
	}
	const int part_index = classic_book.skills[charge.classic_skill].entry;
	const Vec2 start_aim = target.pos;   // 駆け込みを始めたときの目標の位置
	// 即時の当たり（0x550E70）。弾は出さない。
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick - 1);
	{
		ClassicBridge bridge(*this);
		classic.hit_now(classic_book, part_index, charge.classic_skill, u.id, u.team, target.id, bridge);
	}
	// 駆け込み（0x579290）。ふつうの slide と同じ：速さ・遅れ・留まるかは技の値、留まらなければ滑った分だけ戻る。
	const float scale = entry.slide != 0.0f ? std::fabs(entry.slide) * 0.01f : 1.0f;
	const float out = u.pos.distance_to(target.pos) * CLASSIC_PX * scale;
	const Vec2 dir = d.normalized();
	ClassicSlide &s = u.classic_slide;
	s = ClassicSlide{};
	if (out > 0.0f) {
		s.dir = entry.slide < 0.0f ? dir * -1.0f : dir;
		s.out = out;
		s.speed = entry.slide_speed > 0.0f ? entry.slide_speed : 4.0f;
		s.delay = (float)std::max(0, entry.slide_delay);
		s.stamp = entry.slide_stamp;
		has_classic_slides = true;
	}
	// 次の部品：next の1つ目、無ければ next2 から乱数で1つ。どちらも無ければ何も出さない。
	int next = -1;
	if (!entry.next[CLASSIC_NEXT].empty()) {
		next = entry.next[CLASSIC_NEXT].front();
	} else if (!entry.next[CLASSIC_NEXT2].empty()) {
		const int n = (int)entry.next[CLASSIC_NEXT2].size();
		next = entry.next[CLASSIC_NEXT2][std::min(n - 1, (int)(rng.randf() * (float)n))];
	}
	if (next >= 0) {
		if (entry.next_first || s.out <= 0.0f) {
			fire_charge_next(u, next, target.id, start_aim);
		} else {
			s.pending = next;
			s.pending_target = target.id;
			s.pending_aim = start_aim;
		}
	}
	u.set_facing(dir);
	return true;
}

// 突撃の駆け込みの次の部品を、撃ち手の今の位置から aim（マスの座標）へ向けて出す。
void Battle::fire_charge_next(Unit &u, int part, int target, Vec2 aim) {
	if (part < 0 || part >= (int)classic_book.parts.size()) return;
	const int charge = types[u.type].classic_charge;
	const int skill = charge >= 0 ? types[charge].classic_skill : -1;
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick - 1);
	ClassicBridge bridge(*this);
	const int tgt = target >= 0 && target < (int)units.size() && units[target].alive ? target : -1;
	classic.cast_part(classic_book, part, skill, u.id, u.team, u.pos * CLASSIC_PX, aim * CLASSIC_PX, tgt, bridge);
}

// 歩いた歩数（原作 +0x1868C）を数える兵か。原作はすべての兵が数える。Ex は突撃の技を持つ兵と、先制を使う原作式の技の兵だけ。
bool Battle::classic_counts_steps(const UnitType &t) const {
	if (t.classic_charge >= 0) return true;
	return rules.vt.enabled && rules.vt.first_strike && (t.classic_skill >= 0 || !t.classic_alternates.empty());
}

// 隣の敵（原作 TargetLatch 0x4E53B0 の近い形）：自分のマスと隣の 8 マスにいる、いちばん近い敵。いなければ −1。
int Battle::classic_adjacent_enemy(const Unit &u) const {
	const int o = nearest_enemy(u, 1.5f);
	if (o < 0) return -1;
	const Unit &e = units[o];
	if (std::abs((int)std::floor(e.pos.x) - (int)std::floor(u.pos.x)) > 1 ||
			std::abs((int)std::floor(e.pos.y) - (int)std::floor(u.pos.y)) > 1) return -1;
	return o;
}

// 先制に使う近接の技（原作 0x57BBA0）：技の一覧を先頭から見て、special が 0 以下の sword の技。
//   自分の型の技なら −1、別の技の型なら その番号、無ければ −2。
int Battle::classic_first_sword(const UnitType &t) const {
	const auto sword = [this](const UnitType &x) {
		if (x.classic_skill < 0) return false;
		const ClassicPart &e = classic_book.parts[classic_book.skills[x.classic_skill].entry];
		return e.func == CLASSIC_SWORD && e.special < 1;
	};
	if (sword(t)) return -1;
	for (int alt : t.classic_alternates) {
		if (sword(types[alt])) return alt;
	}
	return -2;
}

// 接敵したての先制（#2425、原作 Unit_UpdateBattleFrame 0x57AD56〜0x57AEAD → 0x57BBA0）。
//   原作は毎コマ隣の敵（+0x1E570）を確かめ、歩いてきた（+0x1868C > 0）兵が「前のコマは隣に敵がいなかった」のに
//   今いるなら「先制」の印を立てる。近接型（区分 +0x1A4 = 0）はいつも、ほかの区分は sword の技を持ち（+0x134）
//   R(0,100) < brave（+0x18600）のときだけ。行動のゲージがまだ溜まっていない間にこの印が立つと、ゲージを待たずに
//   近接の技を出す。人が動かす兵（原作 0x571A40 が真）は、選んでいる技が近接のときだけ（Ex は近接型の兵だけ、仮）。
//   この関数は印を決めるだけ（隣の敵を毎刻み覚え直す）。印が立てば true。
bool Battle::classic_first_check(Unit &u, const Squad &sq, const UnitType &t, bool afraid) {
	if (!rules.vt.enabled || !rules.vt.first_strike) return false;
	if (t.classic_skill < 0 && t.classic_alternates.empty()) return false;
	const int prev = u.classic_latch;
	const int latch = afraid ? -1 : classic_adjacent_enemy(u);   // 恐怖の間は隣の敵を見ない（原作 +0xD4 < 0）
	u.classic_latch = latch;
	// 前の刻みも隣に敵がいた、または前の刻みを見ていない（開き直した直後など）なら「新しく出会った」ではない。
	if (latch < 0 || prev != -1 || u.classic_charge <= 0) return false;
	if (classic_first_sword(t) == -2) return false;
	if (army_role(u) != 0) {
		if (!cpu_drives(sq)) return false;
		if (rng_index(101) >= t.vt.brave) return false;   // 原作 R(0,100) < brave（乱数は1回）
	}
	return true;
}

// 先制の印が立った刻みに、ゲージを待たずに近接の技を出す（原作 0x57BBA0 → vf+0x7C）。打てたら true。
//   原作が飛ばすのは行動のゲージ（技選びの順番待ち）だけ。Ex では、ゲージ以外の「技を使える」条件
//   （魔力・必殺技の回数・delay と gun_delay の待ち・台本の許可）はふだんどおりに見る。
bool Battle::classic_first_fire(Unit &u, const UnitType &t, const SkillCastGate &casts) {
	if (u.classic_latch < 0) return false;
	Unit &o = units[u.classic_latch];
	const int sword = classic_first_sword(t);
	if (sword == -2 || !o.alive || !can_attack(u, o, 0, false, sword)) return false;
	if (!classic_choice_usable(u, o, sword, 0, false)) return false;
	if (classic_gun_waiting(u, types[sword < 0 ? u.type : sword])) return false;
	if (!casts.permits(u, &o, tick, sword)) return false;
	const Vec2 d = o.pos - u.pos;
	if (d.length_sq() > 0) u.set_facing(d.normalized());
	start_attack(u, &o, o.pos, 0, sword);
	return true;
}

bool Battle::classic_heals(const UnitType &t) const {
	if (classic_heal_part(t) != nullptr) return true;
	for (int alt : t.classic_alternates) {
		if (classic_heal_part(types[alt]) != nullptr) return true;
	}
	return false;
}

// 複数の技（#1797）：この技の型（profile、−1 なら自分の型）で、今 o へ使えるか。
// 単体治療は状態異常の発生条件と同じ負の値だけ。全体技は既存の0を含む判定を維持。
static bool needs_cure(const Unit &ally, int stat, bool area) {
	const auto active = [area](float v) { return area ? v <= 0.0f : v < 0.0f; };
	if (stat == HEAL_STAT_ALL) return std::any_of(ally.vt_status.begin(), ally.vt_status.end(), active);
	return stat >= HEAL_STAT_STATUS && stat < HEAL_STAT_ALL && active(ally.vt_status[stat - HEAL_STAT_STATUS]);
}

// 魔力の回復の候補（原作 0x599360：魔力 < 最大魔力）。最大魔力が 0 以下の兵は割合を出せないので外す（原作の挙動は未確認）。
//   rules.vt.enabled が off の古いデータでは魔力（vt_mp）が常に 0 で、減ったかどうか分からない。
//   そのまま比べると全員が「足りない」になるので、off のときは候補にしない（今までどおり魔力の技は選ばれない）。
static bool needs_mp(const Unit &ally, float max_mp, bool vt_enabled) {
	return vt_enabled && max_mp > 0.0f && ally.vt_mp < max_mp;
}

// 単体支援の安定順は、全候補の上位4人と射程内の最上位だけで決まる。
// 上位全員が射程外なら、並べ替え後に5人目以降を探す結果は後者と同じ。
// 同点では先に調べた兵を残す。割合は昇順、能力値は符号を反転して降順。
namespace {
struct SupportPick {
	struct Entry {
		Unit *unit;
		float rank, distance;
		bool in_range;
		bool before(const Entry &other) const {
			return rank == other.rank ? distance < other.distance : rank < other.rank;
		}
	};
	Entry top[4], fallback{};
	int count = 0;

	void add(Unit &ally, float rank, float distance, bool in_range) {
		const Entry entry{&ally, rank, distance, in_range};
		if (in_range && (!fallback.unit || entry.before(fallback))) fallback = entry;
		int i = std::min(count++, 4);
		while (i > 0 && entry.before(top[i - 1])) {
			if (i < 4) top[i] = top[i - 1];
			--i;
		}
		if (i < 4) top[i] = entry;
	}

	Unit *pick(Rng &rng) {
		// 0x57F84B。射程外も含めて5人以上のときだけ従来どおり乱数を3回使う。
		if (count > 4) {
			for (int k = 2; k <= 4; ++k) std::swap(top[k - 1], top[std::min(k - 1, (int)(rng.randf() * k))]);
		}
		for (int i = 0; i < std::min(count, 4); ++i) if (top[i].in_range) return top[i].unit;
		return fallback.unit;
	}
};

bool support_in_range(const ClassicPart &heal, float distance) {
	return !(distance < heal.random_space_min || (heal.range > 0.0f) && distance > heal.range);
}
} // namespace

// 原作は技の種類ごとに調べる（0x57C180 から 0x57EB40・0x57F190 など）。ここでは Ex にある決まり
// （魔力・届く距離・range_min・special・召喚の上限、回復なら届く所に傷ついた味方がいるか）で見る（仮）。
bool Battle::classic_choice_usable(const Unit &u, const Unit &o, int profile, float lunge, bool ready, bool in_range, AttackScan *scan) const {
	const UnitType &t = types[profile < 0 ? u.type : profile];
	if (t.classic_skill < 0 || t.classic_skill >= (int)classic_book.skills.size()) return profile < 0 && (!ready || skill_ready(u));
	const ClassicPart &entry = classic_book.parts[classic_book.skills[t.classic_skill].entry];
	// func を書いていない技（働きなし）は直接は使えない（原作 0x57C36D・0x545EC5 は func 1〜4 だけ選ぶ。#2288）。
	if (entry.func == CLASSIC_NONE) return false;
	if (ready && !skill_ready(u, profile)) return false;
	// 魔力が足りない技は、待っても使えるとは限らない（原作は使えない技として飛ばして動く）。
	if (!ready && rules.vt.enabled && !vt_mp_enough(u, profile)) return false;
	if (ready && classic_gun_waiting(u, t)) return false;   // gun_delay・delay の待ち（#1824・#1862）
	// 必殺技の回数（#2140）。回復の技も見る（原作 0x57BC10 は func に関係なく先に回数を比べる）。
	if (classic_special_spent(u, t.classic_skill, entry.special)) return false;
	if (entry.func == CLASSIC_HEAL) {
		if (!special_allowed(u, nullptr, t, entry)) return false;
		if (entry.stat >= HEAL_STAT_STATUS && entry.stat <= HEAL_STAT_ALL &&
				!may_need_cure(u, entry.stat, entry.allfunc)) return false;
		// 単一能力の強化はHPの減少を必要としない。
		if (scan && scan->ally_skill == t.classic_skill) return scan->has_ally;
		if (scan) { scan->ally_skill = t.classic_skill; scan->has_ally = false; }
		const Vec2 origin = u.pos * CLASSIC_PX;
		for (const Unit &ally : units) {
			if (!ally.alive || ally.fixed || ally.team != u.team) continue;
			// 射程外なら強化上限や状態の照会は不要。判定距離は従来の式のまま。
			const float distance = origin.distance_to(ally.pos * CLASSIC_PX);
			if (!(entry.range <= 0.0f || distance <= entry.range)) continue;
			if (entry.stat >= STAT_ATTACK && entry.stat < STAT_COUNT) {
				if (!classic_buff_target(ally, entry.stat) || distance < entry.random_space_min) continue;
				if (entry.stat == STAT_MOVE && entry.range == 0 && ally.id != u.id) continue;
			} else if (entry.stat >= HEAL_STAT_STATUS && entry.stat <= HEAL_STAT_ALL) {
				if (!needs_cure(ally, entry.stat, entry.allfunc) || distance < entry.random_space_min) continue;
			} else if ((entry.stat == STAT_MP || entry.stat <= STAT_HP) && classic_support_applies(u)) {
				// 回復役の原作の選び方（#2425 ⑥）：魔力は魔力の足りない人（0x599360）、体力は戻せる残り（heal_max）が
				//   ある傷ついた人（0x599330）。距離は random_space_min 以上（classic_support_pick と同じ）。
				if (entry.stat == STAT_MP ? !needs_mp(ally, types[ally.type].vt.mp, rules.vt.enabled)
						: (ally.hp >= ally.max_hp || classic_heal_room(ally) <= 0.0f)) continue;
				if (distance < entry.random_space_min) continue;
			} else if (ally.hp >= ally.max_hp || (entry.stat <= STAT_HP && !entry.allfunc && distance < entry.random_space_min)) {
				continue;
			}
			if (scan) scan->has_ally = true;
			return true;
		}
		return false;
	}
	// 自分の技（profile < 0）も届く距離を見る（#1815：ほかの技だけが届くときに、届かない自分の技を撃っていた）。
	if (!in_range && !can_attack(u, o, lunge, false, profile, scan)) return false;
	float distance = 0;
	if (t.classic_range_min > 0.0f || (entry.func == CLASSIC_SUMMON && t.classic_check > 0.0f)) {
		// Keep pixel-space rounding separate from tile distance.
		distance = scan && scan->pixel_target == o.id ? scan->pixels : (u.pos * CLASSIC_PX).distance_to(o.pos * CLASSIC_PX);
		if (scan) { scan->pixel_target = o.id; scan->pixels = distance; }
	}
	if (t.classic_range_min > 0.0f && distance < t.classic_range_min) return false;
	if (!special_allowed(u, &o, t, entry)) return false;
	if (entry.func == CLASSIC_SUMMON) {
		if (entry.special == 0 && u.classic_summons >= t.classic_summon_max) return false;
		if (t.classic_check > 0.0f && distance > t.classic_check) return false;
	}
	return true;
}

bool Battle::classic_any_usable_later(const Unit &u, const Unit &o, float lunge, int first_reached, AttackScan *scan) const {
	// 直前の移動判断で、最初に届いた技までの射程だけ確定済み。
	// 回復は味方を探す。原作式の定義がない主技も元の判定を通す。
	const auto usable = [&](int profile, int index) {
		if (index < first_reached) {
			const int k = types[profile < 0 ? u.type : profile].classic_skill;
			if (k >= 0 && k < (int)classic_book.skills.size() &&
					!classic_book.skills[k].targets_ally)
				return false;
		}
		return classic_choice_usable(u, o, profile, lunge, false, index == first_reached, scan);
	};
	if (usable(-1, 0)) return true;
	int index = 0;
	for (int alt : types[u.type].classic_alternates) {
		if (usable(alt, ++index)) return true;
	}
	return false;
}

// 回復の部品の量を1つの名前に足す（原作 0x551490 の 0x5516D0〜0x551C79）。
//   体力：最大で止め、戻した量を吸血の残り（heal_max）から引く（原作 +0xD8。回復そのものは残りで止めない）。
//   魔力：0〜最大で止める（最大を超えて貯めた魔力も最大に戻る。原作と同じ）。
//   能力：戦闘中の足し分（上限・下限は add_stat_bonus）。状態異常の値：status_floor〜status_hp で止める。all は 7 つ全部。
float Battle::classic_heal_one(Unit &o, int stat, float amount, bool show_stat_icon) {
	if (stat == -1 || stat == STAT_HP) {
		const float before = o.hp;
		o.hp = std::clamp(o.hp + amount, std::min(o.hp, 1.0f), o.max_hp);
		const float recovered = o.hp - before;
		if (amount >= 0.0f) o.classic_suck_used += recovered;
		return std::max(0.0f, recovered);
	}
	if (stat == STAT_MP) {
		o.vt_mp = std::clamp(o.vt_mp + amount, 0.0f, std::max(0.0f, types[o.type].vt.mp));
	} else if (stat >= STAT_ATTACK && stat < STAT_COUNT) {
		const float changed = add_stat_bonus(o, stat, amount);
		if (show_stat_icon && changed != 0.0f)
			events.push_back({EV_SUPPORT_ICON, o.id, -1, SUPPORT_ICON_DIRECT | (changed < 0.0f ? SUPPORT_ICON_DOWN : 0), (float)stat, -1});
	} else if (stat >= HEAL_STAT_STATUS && stat <= HEAL_STAT_ALL) {
		const int first = stat == HEAL_STAT_ALL ? 0 : stat - HEAL_STAT_STATUS;
		const int last = stat == HEAL_STAT_ALL ? VT_STATUS_COUNT - 1 : first;
		for (int k = first; k <= last; k++) {
			o.vt_status[k] = std::clamp(o.vt_status[k] + amount, rules.vt.status_floor, rules.vt.status_hp);
			note_cure(o, k);
		}
	}
	return 0.0f;   // HEAL_STAT_NOTHING（表に無い名前）は何もしない
}

// 部品の stat どおりに足す。add2 の並びなら、add_all で全部、そうでなければ当たるたびに1つを乱数で選ぶ（原作 0x5514F0〜0x551574）。
float Battle::classic_heal_apply(Unit &o, int stat, float amount, bool show_stat_icon) {
	if (!(stat >= 0 && (stat & HEAL_STAT_LIST))) return classic_heal_one(o, stat, amount, show_stat_icon);
	const int mask = stat & HEAL_STAT_MASK;
	int names[HEAL_STAT_ALL + 1];
	int count = 0;
	for (int i = 0; i <= HEAL_STAT_ALL; i++) {
		if (mask & (1 << i)) names[count++] = i;
	}
	if (count == 0) return 0.0f;
	if (stat & HEAL_STAT_PICK_ONE) {
		const int pick = std::min(count - 1, (int)std::floor(rng.randf() * (float)count));
		return classic_heal_one(o, names[pick], amount, show_stat_icon);
	}
	float recovered = 0.0f;
	for (int i = 0; i < count; i++) recovered += classic_heal_one(o, names[i], amount, show_stat_icon);
	return recovered;
}

const ClassicPart *Battle::classic_heal_part(const UnitType &t) const {
	if (t.classic_skill < 0 || t.classic_skill >= (int)classic_book.skills.size()) return nullptr;
	const int entry = classic_book.skills[t.classic_skill].entry;
	if (entry < 0 || entry >= (int)classic_book.parts.size()) return nullptr;
	const ClassicPart &p = classic_book.parts[entry];
	return p.func == CLASSIC_HEAL ? &p : nullptr;
}

// 通常支援（研究 REF_BATTLE_AI_MORALE §O/P）。能力ごとの上限は
// add_stat_bonus と同じ丸め。満HPも強化できる。移動力も同じ単位に戻して判定。
static bool buff_value(const Battle &battle, const Unit &ally, const UnitType &type, int stat, float &value) {
	if (stat < STAT_ATTACK || stat >= STAT_COUNT) return false;
	const int pct = type.vt.stat_max_pct[stat];
	if (pct <= 0) return false;
	const float base = battle.combat().base_stat(battle, ally, type, stat);
	const float scale = stat == STAT_MOVE ? type.vt.classic_move_scale : 1.0f;
	const double points = stat == STAT_MOVE ? std::round((double)base / scale) : (double)base;
	value = battle.combat().stat(battle, ally, type, stat);
	return value < (float)std::floor(points * pct * 0.01 + 0.5) * scale;
}

bool Battle::classic_buff_target(const Unit &ally, int stat) const {
	float value;
	return buff_value(*this, ally, types[ally.type], stat, value);
}

// 原作式CPUだけに適用する回復上限と魔力選択の条件。
bool Battle::classic_support_applies(const Unit &caster) const {
	if (!rules.vt.classic_support_ai || caster.squad < 0 || caster.squad >= (int)squads.size()) return false;
	const Squad &sq = squads[caster.squad];
	return sq.mv.style == MOVE_STYLE_CLASSIC && sq.team >= 0 && sq.team < 3 && cpu_drives(sq) && !sq.manual;
}

// 戻せる残り（原作 +0xD8）。吸血（battle_damage.cpp）と同じ式：最大体力 × heal_max%（0 は最大体力、負は戻らない）。
float Battle::classic_heal_room(const Unit &u) const {
	const float hm = types[u.type].vt.heal_max;
	const float limit = hm == 0.0f ? u.max_hp : std::floor(u.max_hp * hm * 0.01f + 0.5f);
	return limit - u.classic_suck_used;
}

// 自動の単体HP回復と治療は、届く味方のうち残りHPの割合が低い順。
// 同率なら近い順、さらに同じなら兵番号順。魔力回復は従来の抽選を維持。
Unit *Battle::classic_support_pick(const Unit &caster, const ClassicPart &heal) {
	SupportPick selection;
	const Vec2 origin = caster.pos * CLASSIC_PX;
	const bool hp = heal.stat <= STAT_HP, mp = heal.stat == STAT_MP;
	const bool cap = hp && classic_support_applies(caster);
	Unit *best = nullptr;
	double best_rate = 0;
	float best_distance = 0;
	for (Unit &ally : units) {
		if (!ally.alive || ally.fixed || ally.team != caster.team) continue;
		if (hp) {
			if (ally.hp >= ally.max_hp || (cap && classic_heal_room(ally) <= 0.0f)) continue;
		} else if (mp) {
			if (!needs_mp(ally, types[ally.type].vt.mp, rules.vt.enabled)) continue;
		} else if (!needs_cure(ally, heal.stat, false)) continue;
		const float distance = origin.distance_to(ally.pos * CLASSIC_PX);
		const bool in_range = support_in_range(heal, distance);
		if (!mp && (!in_range || ally.max_hp <= 0)) continue;
		if (mp) {
			selection.add(ally, ally.vt_mp / types[ally.type].vt.mp, distance, in_range);
			continue;
		}
		const double rate = double(ally.hp) / ally.max_hp;
		if (!best || rate < best_rate || (rate == best_rate &&
				(distance < best_distance || (distance == best_distance && ally.id < best->id)))) {
			best = &ally;
			best_rate = rate;
			best_distance = distance;
		}
	}
	return mp ? selection.pick(rng) : best;
}

void Battle::resolve_classic_heal(Unit &caster, const UnitType &type, const ClassicPart &heal, std::vector<Unit *> &wounded,
		const SkillCastGate &casts) {
	if (classic_gun_waiting(caster, type)) return;   // gun_delay の待ち（#1824）
	// 必殺技（special）の回復（#2140）：回数と、攻撃AIの条件を別に見る。
	if (classic_special_spent(caster, type.classic_skill, heal.special)) return;
	if (!special_allowed(caster, nullptr, type, heal)) return;
	if (heal.range_min > 0.0f && nearest_enemy(caster, rules.engage_radius) >= 0) {
		const Unit &near = units[nearest_enemy(caster, rules.engage_radius)];
		if (std::max(0.0f, caster.pos.distance_to(near.pos) - caster.radius - near.radius) <= 0.5f) return;
	}
	const Vec2 origin = caster.pos * CLASSIC_PX;
	std::vector<Unit *> chosen;
	Unit *best = nullptr;
	float best_loss = 0, best_distance = 0;
	const bool classic_ai = classic_support_applies(caster);
	const bool cure = heal.stat >= HEAL_STAT_STATUS && heal.stat <= HEAL_STAT_ALL;
	if (cure && !may_need_cure(caster, heal.stat, heal.allfunc)) return;
	if (!heal.allfunc && (heal.stat <= STAT_HP || cure || (classic_ai && heal.stat == STAT_MP))) {
		best = classic_support_pick(caster, heal);
	} else if (classic_ai && (heal.stat == STAT_MP || heal.stat <= STAT_HP)) {
		// 全体の回復（原作 0x57FC90）：距離が random_space_min 以上・range 以下（両端を含む）の候補全員。
		//   状態の治療の全体は下の今までの処理（すでに両端を含む）。
		for (Unit &ally : units) {
			if (!ally.alive || ally.fixed || ally.team != caster.team) continue;
			if (heal.stat == STAT_MP ? !needs_mp(ally, types[ally.type].vt.mp, rules.vt.enabled)
					: (ally.hp >= ally.max_hp || classic_heal_room(ally) <= 0.0f)) continue;
			const float distance = origin.distance_to(ally.pos * CLASSIC_PX);
			if (distance < heal.random_space_min || (heal.range > 0.0f && distance > heal.range)) continue;
			chosen.push_back(&ally);
		}
	} else if (heal.stat >= STAT_ATTACK && heal.stat < STAT_COUNT) {
		SupportPick selection;
		for (Unit &ally : units) {
			if (!ally.alive || ally.fixed || ally.team != caster.team) continue;
			if (heal.stat == STAT_MOVE && heal.range == 0 && ally.id != caster.id) continue;
			const float distance = origin.distance_to(ally.pos * CLASSIC_PX);
			const bool in_range = support_in_range(heal, distance);
			// 単体技は射程外の候補も上位4人の抽選に必要。全体技だけ先に除く。
			if (heal.allfunc && !in_range) continue;
			float value;
			if (!buff_value(*this, ally, types[ally.type], heal.stat, value)) continue;
			if (heal.allfunc) chosen.push_back(&ally);
			else selection.add(ally, -value, distance, in_range);
		}
		if (!heal.allfunc) best = selection.pick(rng);
	} else if (heal.stat >= HEAL_STAT_STATUS && heal.stat <= HEAL_STAT_ALL) {
		// 状態治療は距離の近い順。負傷リストにいない満HPの味方も対象。
		for (Unit &ally : units) {
			if (!ally.alive || ally.fixed || ally.team != caster.team || !needs_cure(ally, heal.stat, heal.allfunc)) continue;
			const float distance = origin.distance_to(ally.pos * CLASSIC_PX);
			if (distance < heal.random_space_min || (heal.range > 0 && distance > heal.range)) continue;
			if (heal.allfunc) chosen.push_back(&ally);
			else if (!best || distance < best_distance) {
				best = &ally;
				best_distance = distance;
			}
		}
	} else for (Unit *target : wounded) {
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
	const float amount = std::max(0.0f, vt_strength_of(caster, heal.vt, true));
	if (amount <= 0.0f) return;
	ClassicBridge bridge(*this);
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick - 1);
	const int part_index = (int)(&heal - classic_book.parts.data());
	bool any = false;
	for (Unit *target : chosen) {
		// 速さのある回復（#2198、原作は回復の弾が味方へ飛び、当たって回復する）：選んだ味方へ弾として出す。
		//   能力強化以外の回復・光は当たったとき（heal_hit）。足りているかは撃つ時に見る（体力の回復で満タンなら撃たない）。
		if (heal.speed != 0.0f) {
			if ((heal.stat == -1 || heal.stat == STAT_HP) && target->hp >= target->max_hp) continue;
			const Vec2 aim = target->pos * CLASSIC_PX;
			if (classic.cast_part(classic_book, part_index, type.classic_skill, caster.id, caster.team, origin, aim, target->id,
					bridge) > 0) {
				// 原作0x54E304。能力を付与してから到達時に画像だけを出す。
				if (support_arc(heal)) classic_heal_apply(*target, heal.stat, amount, false);
				any = true;
			}
			continue;
		}
		// 何に足すかは部品の stat（体力以外も同じ所で足す）。
		const float recovered = classic_heal_apply(*target, heal.stat, amount);
		if (recovered <= 0.0f && (heal.stat == -1 || heal.stat == STAT_HP)) continue;
		any = true;
		if (recovered > 0.0f) events.push_back({EV_HEAL, caster.id, target->id, 0, recovered, -1});
		const Vec2 at = target->pos * CLASSIC_PX;
		classic.follow(classic_book, part_index, type.classic_skill, caster.id, caster.team, at, at - origin, target->id,
				bridge);
	}
	if (!any) return;
	// 通常戦闘 0x57FBAC（単体）・0x57FE2C→0x57FEFF（全体）。
	// 回復先ごとの処理に成功したあと、術者の位置に一度だけ付随演出を出す。
	// 対象人数分の重複や、ほかの技能の消費・待機の追加を避ける。
	for (int child : heal.next[CLASSIC_PAIR_NEXT]) {
		classic.cast_part(classic_book, child, type.classic_skill, caster.id, caster.team, origin,
				origin + caster.facing, -1, bridge);
	}
	classic_special_count(caster, type.classic_skill, heal.special);
	const Vec2 direction = chosen.front()->pos - caster.pos;
	if (!heal.allfunc && direction.length_sq() > 0) caster.set_facing(direction.normalized());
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
		if (entry.func == CLASSIC_NONE) return false;   // 働きなしは直接使えない（#2288）
		// 必殺技（special、#1586。原作 0x57BC10）：100 未満なら使えるのはその回数まで。体力条件は候補選択時と同じ。
		if (classic_special_spent(u, t.classic_skill, entry.special)) return false;   // 技ごとの回数（#2140）
		if (!special_allowed(u, target, t, entry)) return false;
		// 幻覚（#1894、原作 0x546D58・0x57E788）：幻覚の値が負なら、乱数 0〜99 が illusion_miss 未満のとき技の中身を出さない。
		// 待ちと魔力は使ったことにする（true を返す）。
		if (vt_has_status(u, VT_ST_ILLUSION) && vt_roll(100) < rules.vt.illusion_miss) return true;
		// 召喚（#1583）：弾を出さず、刻みの終わりにユニットを出す。
		if (entry.func == CLASSIC_SUMMON) {
			if (!order_classic_summon(u, target, t, entry)) return false;
			classic_special_count(u, t.classic_skill, entry.special);
			return true;
		}
	}
	// 弾が無かったあいだのコマは数えない（前の刻みまでに追いついた所から動き始める）。
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick - 1);
	ClassicBridge bridge(*this);
	if (classic.cast(classic_book, t.classic_skill, u.id, u.team, origin, aim, target ? target->id : -1, bridge) <= 0) return false;
	classic_special_count(u, t.classic_skill, classic_book.parts[classic_book.skills[t.classic_skill].entry].special);
	// slide（#1690）：入口の部品に slide があれば撃ち手を滑らせる（正＝目標の側）。
	const ClassicPart &entry = classic_book.parts[classic_book.skills[t.classic_skill].entry];
	if (entry.slide != 0.0f && entry.slide_speed > 0.0f) {
		Vec2 dir = (target ? target->pos : point) - u.pos;
		dir = dir.length_sq() > 1e-6f ? dir.normalized() : u.facing;
		ClassicSlide &s = u.classic_slide;
		s.dir = entry.slide > 0.0f ? dir : dir * -1.0f;
		s.out = std::fabs(entry.slide);
		s.back = 0;
		s.pending = -1;
		s.pending_target = -1;
		s.speed = entry.slide_speed;
		s.delay = (float)std::max(0, entry.slide_delay);
		s.stamp = entry.slide_stamp;
		has_classic_slides = true;
	}
	return true;
}

// 通常戦闘は所属する軍の管理値が btl_unitmax を超えると止まる（0x57F1F3・0x54DF27）。
// Ex では同軍の生存者とこの刻みの予約で近似し、等しいときは最後の1体だけ許す。
// 戦死して空きが戻る場合でも、生成は刻み末なのでその場で召喚が再帰することはない。
int Battle::classic_summon_room(int team) const {
	int room = rules.vt.btl_unitmax + 1;
	for (const Unit &unit : units) {
		if (unit.alive && unit.team == team && --room == 0) return 0;
	}
	for (const ClassicSummonOrder &order : classic_summon_orders) {
		if (units[order.caster].team == team) room -= order.count;
		if (room <= 0) return 0;
	}
	return room;
}

// 原作式の召喚の注文（CLASSIC-SKILL.md §2.6、解析 §16.1）。使えない条件に当たれば false。
// 出す所：向き d は目標への8方向（無ければ向いている方）。check があれば目標の中心 + 方向[d] × 32px、
// 無ければ自分の中心 + 方向[d] × range（0 なら 32px、仮）。方向[d] は斜めも成分 ±1（仮）。
bool Battle::order_classic_summon(Unit &u, Unit *target, const UnitType &t, const ClassicPart &part) {
	if (u.summon_source >= 0 && u.classic_summon_level < 0.0f) return false;   // 今の召喚物は原作式でも呼ばない（Ex の決まり）
	const int count = std::min(std::max(1, part.rush), classic_summon_room(u.team));
	if (count <= 0) return false;
	if (part.special == 0 && u.classic_summons >= t.classic_summon_max) return false;
	const float check = t.classic_check;
	if (check > 0.0f && (target == nullptr || u.pos.distance_to(target->pos) * CLASSIC_PX > check)) return false;
	if (part.summon_type < 0 && part.summon_list.empty()) return false;
	Vec2 toward = target ? target->pos - u.pos : u.facing;
	if (toward.length_sq() < 1e-8f) toward = u.facing;
	const float angle = std::round(std::atan2(toward.y, toward.x) / 0.78539816f);
	const Vec2 step(std::round(std::cos(angle * 0.78539816f)), std::round(std::sin(angle * 0.78539816f)));
	// 出す所（#2114）：呼び手から目標の向き（8 方向）へ range（0 なら原作の既定 96px）。召喚の始まりの光が range だけ飛んで、
	// 着いた所に出る（まとめ wiki の skill 構造体「range：術者から放たれた召喚エフェクトが飛ぶ距離」、作者の確認）。
	// 簡易戦闘の処理（0x547490）は check があると「目標の向こう側 32px」に置くが、目に見える戦闘は呼び手の周りに出る。
	const float reach = part.range > 0.0f ? part.range : 96.0f;
	const Vec2 base = u.pos;
	ClassicSummonOrder order;
	order.caster = u.id;
	order.part = (int)(&part - classic_book.parts.data());
	order.count = count;
	order.anchor = base + step * (reach / CLASSIC_PX);
	// 召喚の光（#2243、原作 0x54E7B0・0x54F490）：呼び手から着く所へ飛び、着いて time のコマでユニットが出る。
	// 原作は確保と配置の予約を発動の時にする（0x54F07A〜0x54F239）ので、数は今数え、出すのは光の時に合わせる。
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick - 1);
	order.first_pick = 0;
	const int placed_plan = plan_classic_summon(order, u.team);
	if (placed_plan <= 0) return false;
	order.count = placed_plan;
	const Vec2 from = u.pos * CLASSIC_PX, to = order.spots[0] * CLASSIC_PX;
	order.due = classic.frame_count + classic_summon_flash_delay(part, from, to);
	ClassicBridge bridge(*this);
	classic.spawn_summon_flash(classic_book, order.part, t.classic_skill, u.id, u.team, from, to, bridge);
	classic_summon_orders.push_back(order);
	u.classic_summons += order.count;
	return true;
}

bool Battle::classic_spot_free(Vec2 at, int team, int type) const {
	const UnitType &t = types[type];
	const int cell = in_map(at) ? cidx(at) : -1;
	// 中心候補にも周囲候補と同じ敵門の制限を掛ける。
	return cell >= 0 && walk[cell] != 2 &&
			(t.fly || cell >= (int)gate_team.size() || gate_team[cell] < 0 || gate_team[cell] == team) &&
			walkable(cell, t.fly ? 1 : (layer(t.mt) != nullptr ? t.mt : 0)) &&
			!std::any_of(units.begin(), units.end(), [&](const Unit &o) {
				const float r = o.radius + t.radius;
				return o.alive && (o.pos - at).length_sq() < r * r;
			});
}

// anchor が空いていればそこ、無ければ周りの候補[0]。taken は先に決めた場所（仮の占有）で、決めた場所を足す。
Vec2 Battle::classic_pick_spot(Vec2 anchor, int team, int type, std::vector<std::pair<Vec2, float>> &taken, bool &found) const {
	const float rad = types[type].radius;
	const bool blocked = std::any_of(taken.begin(), taken.end(), [&](const std::pair<Vec2, float> &s) {
		const float r = s.second + rad;
		return (s.first - anchor).length_sq() < r * r;
	});
	found = true;
	if (!blocked && classic_spot_free(anchor, team, type)) {
		taken.push_back({anchor, rad});
		return anchor;
	}
	std::vector<std::pair<Vec2, float>> more = taken;
	if (summon_spots(anchor, team, types[type], 1, more) <= 0) {
		found = false;
		return anchor;
	}
	taken = more;
	return more.back().first;
}

// 兵種（summon_type、無ければ summon_list から next_order なら順に、でなければ乱数）と置く場所を発動の時に決める。
int Battle::plan_classic_summon(ClassicSummonOrder &order, int team) {
	const ClassicPart &part = classic_book.parts[order.part];
	order.picks.clear();
	order.spots.clear();
	std::vector<std::pair<Vec2, float>> taken;
	// まだ出ていない他の注文の場所も仮の占有にする（同じ刻みの連鎖召喚が同じ場所を選ばないように）。
	for (const ClassicSummonOrder &other : classic_summon_orders) {
		for (size_t k = 0; k < other.spots.size() && k < other.picks.size(); k++) {
			taken.push_back({other.spots[k], types[other.picks[k]].radius});
		}
	}
	for (int i = 0; i < order.count; i++) {
		int type = part.summon_type;
		if (type < 0) {
			const int n = (int)part.summon_list.size();
			type = part.summon_list[part.next_order ? (order.first_pick + i) % n : std::min(n - 1, (int)(rng.randf() * (float)n))];
		}
		if (type < 0 || type >= (int)types.size()) continue;
		bool found = false;
		const Vec2 at = classic_pick_spot(order.anchor, team, type, taken, found);
		if (!found) continue;
		order.picks.push_back(type);
		order.spots.push_back(at);
	}
	return (int)order.picks.size();
}

// 刻みの終わりに注文どおり出す。1回の注文で1つの部隊になる（先頭が隊長）。
// 兵種は summon_type、無ければ summon_list から next_order なら順に、でなければ1体ごとに乱数で選ぶ。
void Battle::resolve_classic_summons() {
	// 出す時（due）が来た注文だけ出す。残りは次の刻みへ（召喚の光がまだ着いていない、#2243）。
	std::vector<ClassicSummonOrder> orders;
	std::vector<ClassicSummonOrder> later;
	// 弾が無いあいだはコマを数えないので、光が先に消えても注文が止まらないよう追いつく。
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick);
	for (const ClassicSummonOrder &order : classic_summon_orders) (order.due <= classic.frame_count ? orders : later).push_back(order);
	if (orders.empty()) return;
	classic_summon_orders = std::move(later);
	const size_t before = units.size();
	for (const ClassicSummonOrder &order : orders) {
		// 呼び手が倒れていれば出さない。ただし倒れたときの技の注文は倒れた後に出すもの（#2244）。
		// 原作は予約済みの子の出現で親の生存を見ない（0x54F490〜0x54F71F・0x574F7C、研究 REF_UNIT_EXP_SUMMON §18.1）が、
		// ふつうの召喚まで広げるかは実機の比べが済んでから決める（後で変えられる所）。
		if (order.caster < 0 || order.caster >= (int)units.size() || (!units[order.caster].alive && !order.death_line)) continue;
		const ClassicPart &part = classic_book.parts[order.part];
		const std::vector<int> &picks = order.picks;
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
		for (size_t pi = 0; pi < picks.size(); pi++) {
			const int type = picks[pi];
			// 予約した場所へ。ふさがっていれば近くを探し直す。
			std::vector<std::pair<Vec2, float>> none;
			bool found = false;
			const Vec2 at = classic_pick_spot(order.spots[pi], team, type, none, found);
			if (!found) continue;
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
		// 予約したうち、置けなかった分だけ枠を戻す。次の召喚が失敗し続けるのを防ぐ。
		(order.chain ? units[caster].classic_chain_summons : units[caster].classic_summons) -= order.count - placed;
		if (placed == 0) squads.pop_back();
	}
	if (units.size() != before) next.resize(units.size(), -1);
}

bool Battle::classic_forward(const UnitType &t) const {
	if (t.classic_skill < 0 || t.classic_skill >= (int)classic_book.skills.size()) return false;
	const int entry = classic_book.skills[t.classic_skill].entry;
	return entry >= 0 && entry < (int)classic_book.parts.size() && classic_book.parts[entry].forward;
}

// slide を1刻み進める（原作は1コマずつ。1刻みは 1 秒のコマ数 ÷ 刻みの数 コマ）。行けない所に当たったら、
// 留まる型でも元の所へ戻る（原作の説明どおり。仮）。留まらない型は滑った分だけ戻る。
void Battle::advance_classic_slides() {
	const float frames = classic_frames_per_tick();   // 1 刻みに進む原作のコマ（#2129）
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
		// 突撃の駆け込み：いちばん遠い所に着いた瞬間（戻り始める前）に、予約した次の部品を出す（charge_dash）。
		if (going && s.out <= 0.0f && s.pending >= 0) {
			const int part = s.pending, target = s.pending_target;
			const Vec2 aim = s.pending_aim;
			s.pending = -1;
			s.pending_target = -1;
			fire_charge_next(u, part, target, aim);
		}
	}
	has_classic_slides = any;
}

// 吹き飛ばされている兵を動かす（#1892、原作 0x57ABB2〜0x57AD36）。1コマに speed px（負は1コマに1区間）、進めない所では動かずに残りを減らす。
// 原作は一度に動く長さ（4 px 以上）を決めて道を調べ、塞がっていたらその長さを半分にして残りから引く。ここでは刻みの分を引く（仮）。
void Battle::advance_classic_knocks() {
	const float frames = classic_frames_per_tick();   // 1 刻みに進む原作のコマ（#2129）
	bool any = false;
	for (Unit &u : units) {
		ClassicKnock &k = u.classic_knock;
		if (!k.active()) continue;
		if (!u.alive || u.fixed) {   // 動かない物は動かさない（#2726。古い途中保存に予約が残っていても）
			k = ClassicKnock{};
			continue;
		}
		// 吹き飛ばされている間は歩数（原作 +0x1868C）を減らす（原作は1コマに1、0x5458FE〜0x545963・0x57AA00。Ex は1刻みに1）。
		if (u.classic_charge > 0 && classic_counts_steps(types[u.type])) u.classic_charge--;
		if (k.speed > 0.0f) {
			const float want = std::min(k.left, k.speed * frames);
			const Vec2 goal = u.pos + k.dir * (want / CLASSIC_PX);
			if (lunge_path_open(u, goal)) u.pos = goal;
			k.left -= want;
		} else {
			// 負の速さ（#2315、原作 0x57ABB2・0x579150）：区間のコマ数 max(1, trunc(距離/速さ+0.5)) が1になるので、
			// 長さ L＝max(4, min(残り, 半径)) の区間を1コマに1つ進む。区間ごとに道を調べ、塞がったらその区間を引いて止まる。
			for (float budget = frames; budget > 1e-4f && k.left > 1e-4f; budget -= 1.0f) {
				const float seg = std::max(4.0f, std::min(k.left, u.radius * CLASSIC_PX));
				const float want = std::min(k.left, seg * std::min(1.0f, budget));
				const Vec2 goal = u.pos + k.dir * (want / CLASSIC_PX);
				k.left -= want;
				if (!lunge_path_open(u, goal)) break;
				u.pos = goal;
			}
		}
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

// dead_ok（#2034）：持ち主が倒れていても、倒れた所から撃つ（原作 skillTroop の dead_ok。倒れたときの士気の技など）。
// death_skill：倒れたときの技（break）として撃つ。出た弾とその後続は、持ち主が倒れていても召喚できる（#2244）。
int Battle::fire_classic_part(int part, int owner, int target, int at_unit, bool dead_ok, bool death_skill) {
	if (part < 0 || part >= (int)classic_book.parts.size()) return 0;
	if (owner < 0 || owner >= (int)units.size() || (!units[owner].alive && !dead_ok)) return 0;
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
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick);
	ClassicBridge bridge(*this);
	return classic.cast_part(classic_book, part, -1, u.id, u.team, origin * CLASSIC_PX, aim * CLASSIC_PX, aim_unit, bridge,
			death_skill);
}

// #2306 本体の絵を兼ねる先頭の常時演出は、編成時と召喚時に1回だけ起動。
// 敵の有無・HP・攻撃AIに依存させず、通常攻撃の行動ゲージも使わない。
// 既存の技別回数を記録するので、AIや途中保存からの再開で二重に出ない。
void Battle::start_classic_light(Unit &unit) {
	const int skill = types[unit.type].classic_skill;
	if (!classic_book.is_passive_light(skill)) return;
	ClassicBridge bridge(*this);
	const Vec2 origin = unit.pos * CLASSIC_PX;
	if (classic.shots.empty()) classic.frame_count = classic_frame_goal(tick);
	if (classic.cast(classic_book, skill, unit.id, unit.team, origin, origin, unit.id, bridge) > 0)
		classic_special_count(unit, skill, 1);
}

// 原作の 1 秒のコマ（rules.vt.frames_per_sec、#2129）。Ex の刻みの終わりまでに「刻み × コマ数 ÷ tick_rate」の切り捨てまでコマを進める。
void Battle::advance_classic_shots() {
	ClassicBridge bridge(*this);
	const int64_t goal = classic_frame_goal(tick);
	while (classic.frame_count < goal && !classic.shots.empty()) {
		classic.step_frame(classic_book, bridge);
	}
	// 弾が無いあいだはコマを数えずに追いつく（次の弾は今の刻みから数える）。
	if (classic.shots.empty()) classic.frame_count = goal;
}

} // namespace vx
