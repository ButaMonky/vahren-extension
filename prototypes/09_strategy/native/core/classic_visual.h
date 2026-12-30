#pragma once
#include "classic_core.h"

namespace vx {
// 移動・壁との接触・場外処理を終えた後、寿命だけを進められる演出。
// 連射の次弾・軌道イベントは、この判定より先に従来順で実行する。
inline bool classic_visual_tail(const ClassicPart &p) {
	if (p.damage >= -1 || p.has_str || p.time < 0 || p.offset_mode || p.next_first ||
			p.next_last || p.next_interval || p.movetype != CLASSIC_MOVE_STRAIGHT ||
			(p.func != CLASSIC_NONE && p.func != CLASSIC_MISSILE) ||
			!p.collision.empty() || !p.afterhit.empty() || !p.afterdeath.empty()) return false;
	for (const auto &links : p.next) if (!links.empty()) return false;
	return true;
}
}
