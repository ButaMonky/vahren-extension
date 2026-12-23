# #2315 負の knock_speed が既定の速さになる

## 状況
- knock_power の 100万超は、現行の本線では保持されている（Issue のコメント 2026-12-20 の切り分けどおり。`number_ok` と C++ の上限 1億）。今回は変更なし。
- 負の knock_speed は GDScript が渡さず、C++ でも 0 以上に切っていたため、既定の 4px/コマになっていた。

## 原作の決まり
0 だけ context の既定（400×0.01）に置き換える（0x5784F5–51A）。吹き飛ばしは長さ L＝max(4, min(残り, 半径)) の区間ずつ進み、区間のコマ数は max(1, trunc(距離/速さ+0.5), …)。負の速さでは1コマになる（REF_SKILL_POST_ACTION.md「技中移動力の正規化と吹き飛ばし経路の予約」）。

## 直し方
- `scripts/classic_skill.gd`：0 以外の knock_speed を ×0.01 で渡す（負も）。説明文を更新。
- `native/godot/battle_native_classic.cpp`：負の値を受け取る。
- `native/core/battle_classic.cpp`：既定に置き換えるのは 0 だけ。負の速さは1コマに1区間 max(4, min(残り, 体の半径 px)) ずつ、区間ごとに道を調べて進む（塞がったらその区間を引いて止まる）。正の速さは従来どおり。区間ごとの経路予約・段差の扱いは Ex の連続移動のまま（Issue の注意どおり、負の速さで残りが増える実装にはしていない）。

## 確かめたこと
- `tests/check_issue_1892_classic_knock.gd` に3件追加（負の値を渡す・既定より速く飛ぶ・地図の端の手前）。21 成功。
- C++ 単体試験 31 成功 / 1 失敗（召喚の位置、変更前から）。check_determinism・check_classic_skill・check_classic_missile・check_classic_status 成功。`.so`／`.dll` 作り直し済み。
- 未確認：原作の区間予約・段差・障害物での距離消費との一致、簡易戦闘。
