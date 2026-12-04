# 制限時間の設定と、戦闘エンジンが返す時間切れの値。
extends RefCounted

const DEFAULT_SECONDS := 300
const MAX_AUTHORED_SECONDS := 3600
const BASE_FIELD := "battle_time_limit_sec"
const RULE_FIELD := "time_limit_sec"
const TIMEOUT_WINNER := 2


# 指定がない戦闘や範囲外の指定は、従来の戦闘ルールに任せる。
static func authored_seconds(value: Variant) -> int:
	if not (value is int or value is float):
		return 0
	var seconds := float(value)
	if not is_finite(seconds) or seconds < 1.0 or seconds > MAX_AUTHORED_SECONDS or floorf(seconds) != seconds:
		return 0
	return int(seconds)
