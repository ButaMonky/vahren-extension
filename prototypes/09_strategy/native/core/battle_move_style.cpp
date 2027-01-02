// 動き方の型（move_style、#1813）：CPU の部隊の動かし方の種類。
// classic は原作の動き（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22。静的解析だけで実機の照合はまだ）を、この戦闘の考え方に写したもの。
//   原作の「部隊（Troop）」＝ここの部隊、原作の「部隊の中心（最初の生きているユニット）」＝ここの隊長（倒れたら次の人が隊長になる）。
//   原作の px はこの戦闘のマス×32（原作式の技と同じ換算 CLASSIC_PX）。原作のコマ（1秒＝100コマ）は刻みに直す（classic_ticks）。
// 入口：CPU の思考の型 SquadTacticsClassic（battle_tactics_classic.cpp）から呼ばれる。判断は classic_decide、命令は classic_issue。
// 新しい CPU の考え方を足すときは battle_tactics.h の手順を見る。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"

namespace vx {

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
			units[id].mv.cav_stop = false;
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
		if (!o.alive || o.id == u.id || o.team == u.team) continue;
		const float d = u.pos.distance_to(o.pos) - o.radius - u.radius;
		if ((best < 0 || d < best_d) && enemy_candidate(u, o, needs_live)) {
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
	if (u.mv.marching) return army_march_left(u) * CLASSIC_PX;   // 軍の作戦の進み方：自分の枠までの道（#2425 ②）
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

// 隣に敵がいる（§22.3 の latch）：行動するまで歩かない。
//   近接型：自分の最初の技（兵種の技）が届く所まで寄っている。
//   射撃型：隙間が hand_px 以内。
//   ほかの技が届くだけでは隣とみなさない（#2124。遠くまで届く一度きりの技を使った後、近接の兵が
//   その場で止まり続けていた）。
bool Battle::classic_latched(const Unit &u, const Unit &o) const {
	const UnitType &t = types[u.type];
	const float gap = u.pos.distance_to(o.pos) - u.radius - o.radius;
	if (!t.ranged || classic_forward(t)) return gap <= t.reach + u.m_range;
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
	if (rules.vt.cavalry_range) {
		// 戦いに加わった数え（原作 §3.2：max(attack_range, escape_range) ≥ 距離 なら +0x1A8 = 1）。軍の印（update_army_cavalry）が使う。
		const float escape = t.move_tuning.escape_range >= 0.0f ? t.move_tuning.escape_range : p.escape_range_px;
		if (std::max(classic_attack_range_px(t), escape) >= distance) m.engage = 1;
	}
	// 騎兵などの距離を保つ動き（cavalry_range）。働いたら、下の追う・下がるの決め方は使わない。
	if (classic_cavalry(u, sq, tgt)) return;
	// 軍の作戦 3（battle_army_tactics.cpp）：CPU の兵は1人で目標を追う（§22.4 の individual：AI で作戦の値 3）。
	//   近接は追い続ける。射撃も目標へ寄り、近づかれたら下の決まりで下がる（原作 0x57D1D0 の「追う」→ 0x57D680）。
	const bool individual = ai && army_tactics_drive(sq) && army_mode[sq.team] == 3;
	if (individual) {
		m.chase = true;
		m.marching = false;   // 1人で追うので隊列の道は捨てる（射撃の兵も）
		m.march_waiting = true;
	}
	if (!t.ranged || classic_forward(t)) {
		// 近接：attack_range 以内で、隊列の残りの道が 64px（CPU）／32px（人）以下なら、隊列を離れて目標を追う。
		// 追い始めたら隊列の道は捨てたことになる（原作）ので、続けて追う間は残りの道を見ない。
		const float limit = ai ? p.chase_path_ai_px : p.chase_path_player_px;
		m.chase = individual || (distance <= classic_attack_range_px(t) && (was_chasing || formation_left_px(u, sq) <= limit));
		if (m.chase && army_tactics_drive(sq)) {   // 追い始めたら隊列の道は捨て、追い終わったらその場で待つ（原作 0x57D1D0）
			m.marching = false;
			m.march_waiting = true;
			m.march_path.clear();
		}
		return;
	}
	// 射撃：追わない。escape_range 以内に近づかれたら、目標から離れる向きへ escape_run 下がる。
	const float range = t.move_tuning.escape_range >= 0.0f ? t.move_tuning.escape_range : p.escape_range_px;
	if (range <= 0.0f || distance > range) return;
	if (!individual && formation_left_px(u, sq) > (ai ? range : p.chase_path_player_px)) return;
	const float run = t.move_tuning.escape_run >= 0.0f ? t.move_tuning.escape_run : p.escape_run_px;
	Vec2 away = u.pos - o.pos;
	away = away.length_sq() > 1e-8f ? away.normalized() : u.facing * -1.0f;
	Vec2 to = u.pos + away * (run / CLASSIC_PX);
	to.x = std::clamp(to.x, 0.01f, (float)W - 0.01f);
	to.y = std::clamp(to.y, 0.01f, (float)H - 0.01f);
	m.escape = true;
	m.escape_to = to;
	m.chase = false;   // 下がるときは追わない（作戦 3 で追っていた射撃の兵も）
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
	if (m.cav_stop) {
		// cavalry_range：距離を保つため、次の部隊の命令まで立ち止まる。ただし軍の印が「使わない」に変わった等で
		//   もう働かない（cavalry_applies が偽）なら、残っていた止まりを消してふつうに動く。
		if (cavalry_applies(u, sq, u)) return;   // 狙いの生死は見ない条件だけ使うので、自分を渡す
		m.cav_stop = false;
	}
	if (sq.leader == u.id && sq.mv.regroup) return;   // 組み直しの間、中心は待つ（兵は隊列の位置へ戻る）
	// 軍の作戦の進み方（#2425 ②）：自分の枠へ自分の速さで歩く。着いた後はその場で待つ（原作は次の命令まで動かない）。
	if (u.mv.marching) {
		army_march_step(u);
		return;
	}
	// 着いた後・追い終わった後は、次の命令まで立って待つ（原作 0x57D1D0：部隊の兵は追う先を消すだけ）。組み直しの間は隊列へ戻る。
	//   保存から開き直した後など、待つ印が無い兵は今までどおり隊列に付いて行く（止まり続けないように）。
	if (u.mv.march_waiting && army_tactics_drive(sq) && !sq.mv.regroup) return;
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
void Battle::classic_issue(Squad &sq, const Unit &leader, bool force, std::vector<int> *orders) {
	if (sq.mv.target < 0 || !units[sq.mv.target].alive) return;
	const Unit &o = units[sq.mv.target];
	cavalry_order(sq);   // 命令の回ごとに、立ち止まっている騎兵などを歩かせるか決め直す（原作 0x57DEE0）
	if (!force && sq.order == ORDER_ATTACK && sq.goal.distance_to(o.pos) < 1.0f) return;
	sq.order = ORDER_ATTACK;
	sq.has_arrive_facing = false;
	sq.target_squad = o.squad;
	sq.goal = o.pos;
	make_path(sq, leader);
	// 軍の作戦の部隊は、狙いの位置に隊列の枠を作り、兵それぞれが自分の枠へ歩く（#2425 ②）。
	//   向きは中心から狙いへ（原作は角度 + π で隊列の後ろ向きを決める。ここの隊列は隊長が前なので、そのまま狙いの向き）。
	if (army_tactics_drive(sq)) army_march(sq, o.pos, o.pos - leader.pos, orders);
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
				army_march_stop(sq);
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
	// 軍の作戦（rules.vt.army_tactics、battle_army_tactics.cpp）で動く部隊は、狙いを自分で見直さない。
	//   原作の CPU の部隊は、軍の作戦の見直しのときだけ命令を受け、その間は命令の時の位置へ進むだけ（0x56AB20 の
	//   100 反復ごとの出し直しは、明示の行き先がある部隊だけ。§22.5・§AH）。
	if (army_tactics_drive(sq)) {
		if (m.target >= 0 && !units[m.target].alive) m.target = -1;
		return true;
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
			m.delay = (int)((float)frames * (float)rules.tick_rate / rules.vt.frames_per_sec);   // 原作のコマ → 刻み（#2129）
		}
	} else if (m.delay < 0 && !m.regroup) {
		classic_issue(sq, leader, false);   // 同じ狙い：動いていれば今の位置へ出し直す
	}
	return true;
}

// ===== 騎兵などの距離を保つ動き（cavalry_range、#2425）=====
// 原作（研究 REF_BATTLE_AI_MORALE §W・§AG、REF_SIMPLE_BATTLE_ENGINE §5.7。静的解析だけで、実機の照合はまだ）：
//   兵種に cavalry_range（px）がある CPU の兵は、行動の回ごとに狙い（いちばん近い敵）との距離を見て
//     ・撃たれていない（被弾の残り ≤ 0）で、距離 > cavalry_range → 立ち止まる（道・追う先・下がる先を消す。0x57DD10 → 0x576620）
//     ・距離 ≤ cavalry_range（等しいときも）、または撃たれて間もない → 狙いから離れる向きへ escape_run × 2 下がる
//       （下がる先が地図の端から 100px より内側のときだけ。0x420900・0x4C1860）
//   部隊の命令の回には、狙いとの距離 ≤ cavalry_range + 100 なら隊列の道を消す（0x57DEE0）。
//   つまり「隊列で近づき、敵の手前（cavalry_range〜+100）で止まって待ち、近づかれたら下がる」動きになる。
//   軍（陣営）が「今は使わない」と決めた間（原作 管理者 +0xAA、ここでは army_cav_off）は働かない（update_army_cavalry）。
// 人が操作する部隊・人の命令の部隊（manual・hold）には効かせない（原作も CPU だけ）。

// この兵に cavalry_range を効かせてよいか（狙い o に関係しない条件）。
bool Battle::cavalry_applies(const Unit &u, const Squad &sq, const Unit &o) const {
	if (!rules.vt.cavalry_range || types[u.type].move_tuning.cavalry_range <= 0.0f) return false;
	if (sq.mv.style != MOVE_STYLE_CLASSIC || !cpu_drives(sq) || sq.manual || sq.hold) return false;
	if (!u.alive || u.fixed || u.retreating || u.team < 0 || u.team >= 4 || army_cav_off[u.team]) return false;
	return o.alive;
}

// 行動の回（ここでは敵を探した刻み）の判断（原作 0x57DD10）。働いたら true（追う・下がるを決めた）。
bool Battle::classic_cavalry(Unit &u, Squad &sq, int tgt) {
	if (tgt < 0) return false;
	const Unit &o = units[tgt];
	// 隣に敵がいる（原作の近接ラッチ +0x1E570）ときは使わない：そのまま戦う。
	if (!cavalry_applies(u, sq, o) || classic_latched(u, o)) return false;
	const MoveStyleParams::Classic &p = move_params.classic;
	const UnitType &t = types[u.type];
	UnitMoveState &m = u.mv;
	const float distance = u.pos.distance_to(o.pos) * CLASSIC_PX;
	// 命令で歩き出したばかり（1マス歩くまで）は判断しない。原作は1歩（32px）の途中では行動せず、この判断も歩き終えてからなので、
	//   ここで止めると命令の回と判断の回が重なったときに一歩も進めなくなる。追う・下がるもしない（原作も歩いている途中は決めない）。
	if (m.cav_walk > 0.0f) return true;
	if (m.hit_frames <= 0.0f && distance > t.move_tuning.cavalry_range) {
		// 遠い：立ち止まる。追う・下がるもやめる。次の部隊の命令まで歩かない。
		m.chase = false;
		m.escape = false;
		m.cav_stop = true;
		if (m.marching) {
			m.marching = false;
			m.march_waiting = true;
			m.march_path.clear();
		}
		return true;
	}
	// 近い・撃たれて間もない：狙いから離れる向きへ escape_run の 2 倍下がる。
	const float run = 2.0f * (t.move_tuning.escape_run >= 0.0f ? t.move_tuning.escape_run : p.escape_run_px);
	Vec2 away = u.pos - o.pos;
	away = away.length_sq() > 1e-8f ? away.normalized() : u.facing * -1.0f;
	const Vec2 to = u.pos + away * (run / CLASSIC_PX);
	const float margin = 100.0f / CLASSIC_PX;   // 地図の端から 100px より内側でなければ下がらない
	if (to.x < margin || to.y < margin || to.x > (float)W - margin || to.y > (float)H - margin) return false;
	m.escape = true;
	m.escape_to = to;
	m.chase = false;
	m.cav_stop = false;
	if (m.marching) {
		m.marching = false;
		m.march_waiting = true;
		m.march_path.clear();
	}
	return true;
}

// 部隊の命令の回（原作 0x5769B0 → 0x57DEE0）：狙いとの距離 ≤ cavalry_range + 100 の兵は止まったまま、それより遠い兵は歩き出す。
void Battle::cavalry_order(Squad &sq) {
	for (int id : sq.members) {
		Unit &u = units[id];
		const int h = u.target;
		bool stop = false;
		if (h >= 0 && h < (int)units.size() && cavalry_applies(u, sq, units[h])) {
			stop = u.pos.distance_to(units[h].pos) * CLASSIC_PX <= types[u.type].move_tuning.cavalry_range + 100.0f;
		}
		if (u.mv.cav_stop && !stop) u.mv.cav_walk = 1.0f;   // 止まっていた兵が歩き出す：1マス歩くまで次の判断をしない
		u.mv.cav_stop = stop;
	}
}

// 撃たれて生き残ったとき（原作 0x57842B）：cavalry_range の無い兵にも hit_frames と engage を足す。
//   engage は軍の印の「戦いが始まった」判定（自軍の全員の平均）に全員分が要るため。hit_frames は cavalry_range の無い兵では使われないだけ。
// 被弾の残りを 144 +（前の残り を 8 で割った余り）コマにし、戦いの数えを 1 足す。
void Battle::cavalry_hurt(Unit &o) {
	if (!rules.vt.cavalry_range || !o.alive || o.hp <= 0.0f) return;
	const int before = (int)o.mv.hit_frames;
	o.mv.hit_frames = (float)(144 + before % 8);
	o.mv.engage++;
}

// 軍（陣営）ごとに「距離を保つ動きを今は使わない」を決める（原作 0x44A260 → 管理者 +0xAA。研究 §AG）。
//   見直しの間隔は軍の作戦と同じ army_review_frames。使わない（true）になる条件：
//     ・自軍に cavalry_range の兵がいない（原作 +0xA9 の代わり。仮）
//     ・作戦 3（兵が1人ずつ追う）、または 今の自軍の戦力 ÷ 最初の自軍の戦力 ≤ 0.4
//     ・c＝生きている自軍のうち cavalry_range の兵の割合、h＝それ以外の兵の体力の割合の平均、
//       F＝「戦いが始まった」（自軍の兵の数え engage の平均 > 2。倒れた部隊の兵は 10000 と数える。原作 0x449420(2.0)）として、
//       F でない：c > 0.6／F で作戦 1：c > 0.4 か h < 0.6／F で作戦 2：c > 0.3 か h < 0.6
//     ・敵（cavalry_range でない、生きている兵）を X＝近接 と Y＝それ以外 に分け、どちらかが空
//     ・F のとき：X の戦力の合計 ≤ cavalry_range の兵の戦力の合計、または X の人数 ≤ cavalry_range の兵の人数、
//       または X ÷ Y の人数が 作戦 1 で 0.5〜3.5、作戦 2 で 0.66〜3.0 の外
//   軍の作戦（army_tactics）を使わない戦場は作戦 1 として見る（仮）。原作の別の分岐（戦場 +0x1EF244）は入れていない。
void Battle::update_army_cavalry() {
	const int period = std::max(1, (int)std::lround(rules.vt.army_review_frames / std::max(0.001f, classic_frames_per_tick())));
	if ((tick - 1) % period != 0) return;
	if (std::none_of(types.begin(), types.end(), [](const UnitType &t) { return t.move_tuning.cavalry_range > 0.0f; })) return;
	for (int team = 0; team < 4; team++) {
		int alive = 0, cav = 0, others = 0, counted = 0;
		float own = 0.0f, cav_power = 0.0f, hp_sum = 0.0f, engage_sum = 0.0f;
		for (const Unit &u : units) {
			if (u.fixed || u.team != team) continue;
			counted++;
			engage_sum += (!u.alive && u.squad >= 0) ? 10000.0f : (float)u.mv.engage;
			if (!u.alive) continue;
			const float s = army_strength_of(u);
			alive++;
			own += s;
			if (types[u.type].move_tuning.cavalry_range > 0.0f) {
				cav++;
				cav_power += s;
			} else {
				others++;
				hp_sum += u.max_hp > 0.0f ? u.hp / u.max_hp : 0.0f;
			}
		}
		if (army_cav_base[team] <= 0.0f) army_cav_base[team] = own > 0.0f ? own : 1.0f;   // 最初の自軍の戦力（0 なら 1）
		bool off = cav == 0;
		const int mode = (rules.vt.army_tactics && army_mode[team] != 0) ? army_mode[team] : 1;
		if (!off && (mode == 3 || own / army_cav_base[team] <= 0.4f)) off = true;
		if (!off) {
			const bool started = counted > 0 && engage_sum / (float)counted > 2.0f;
			const float c = (float)cav / (float)alive;
			const float h = others > 0 ? hp_sum / (float)others : 1.0f;
			if (!started) off = c > 0.6f;
			else if (mode == 2) off = c > 0.3f || h < 0.6f;
			else off = c > 0.4f || h < 0.6f;
			int x = 0, y = 0;
			float x_power = 0.0f;
			for (const Unit &e : units) {
				if (!e.alive || e.fixed || e.team == team || e.team < 0) continue;
				if (types[e.type].move_tuning.cavalry_range > 0.0f) continue;
				if (army_role(e) == 0) {
					x++;
					x_power += army_strength_of(e);
				} else {
					y++;
				}
			}
			if (x == 0 || y == 0) off = true;
			if (!off && started) {
				const float ratio = (float)x / (float)y;
				if (!(x_power > cav_power && x > cav)) off = true;
				else if (mode == 2) off = ratio < 0.66f || ratio > 3.0f;
				else off = ratio < 0.5f || ratio > 3.5f;
			}
		}
		army_cav_off[team] = off;
	}
}

} // namespace vx
