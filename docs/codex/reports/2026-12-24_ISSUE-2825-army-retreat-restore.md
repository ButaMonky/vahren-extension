# #2825 途中保存を読み戻すと全軍の撤退の閾値が既定に戻る

## 再現
新しい C++ 試験 `native/core_tests/issue_2825_army_retreat_restore_test.cpp`（classic_battle_test の全軍の撤退と同じ自作の組み）。
開始直後に保存して同じ組みの戦闘へ読み戻すと、陣営ごとの閾値（`army_retreat_at`）が既定の 1000000 になり、敵の戦力が10倍でも全軍の撤退が起きなかった。
地図切替の後の読み戻しで作る新しい計算（#2817 の `adopt_registered`）にも閾値が写っていなかった。

## 原因
閾値は開始時（`Battle::begin`）に種から決め、途中保存には入らない。`restore_checkpoint` は新しく組み立てた計算で今の計算を置き換えるため、
閾値が既定の値に戻っていた（`battle_core.h` のコメントは「種から作り直し」だったが、作り直す処理が無かった）。

## 直し方
- `restore_checkpoint`：規則の新方式の欄と一緒に、今の計算の閾値を残す。
- `adopt_registered`：今の戦闘の閾値も写す。
- 撤退中かどうか（`army_retreating`）は今までどおり保存せず、読み戻した後の次の見直しで決め直す（遊び方は変えていない）。保存形式も変えていない。
- 同梱の `bin/libbattle.linux.x86_64.so` と `bin/libbattle.windows.x86_64.dll` を組み直した。

## 試験
- issue_2825_army_retreat_restore_test 6/6（修正前は3件失敗）。
- `core_tests/run_all.sh`：成功 35・失敗 1（classic_battle_test の召喚1件は変更前からの既知の失敗）。
- Godot（Linux、組み直した .so）：check_issue_2817_switch_type_fields 8/0、check_battle_checkpoint 26/0、check_issue_2770_switch_classic 18/0、
  check_durable_map_switch 37/0、check_battle_rewind 101/0、check_issue_2530_checkpoint 16/0。
