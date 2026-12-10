# AGENTS.md（試作09：C++・GDExtension）

ルートと試作09の AGENTS.md を継承。C++ と bin/ の変更は正式仕様書で許可された場合のみ。

## 7. C++ を変えるとき（仕様書で許したときだけ）
- この PC には MinGW-w64・SCons・godot-cpp が入っていて、Windows 用の DLL を組み立てられる。
- 組み立てのコマンドは次の1つだけ（`prototypes/09_strategy/native` で）：
  `scons platform=windows target=template_release use_mingw=yes`
  調べるときだけ `debug_symbols=yes` を足してよい。**その DLL はコミットしない**（最後に上のコマンドで作り直す）。
- **`SConstruct` は変えない。** 引数で最適化の設定（`-ffast-math`・`-O3` など）を足さない。「同じ種なら同じ結果」を守るための設定（浮動小数点の最適化を切る）が入っているため。
- 借りたライブラリ（`native/third_party/`）は変えない。
- C++ の計算の中心（`native/core/`）は Godot に頼らない普通の C++ のまま書く。Godot の型を使うのは `native/godot/`（つなぎ役）だけ。
- 乱数は自前のもの（`battle_core.h` の乱数）だけを使う。`rand()`・`std::random_device`・時刻を使わない。
- 辞書（`std::unordered_map` など）の並び順で結果が変わる作りにしない。ユニットなどは番号の順に処理する。
- 変えたら必ず、仕様書の「同じ種なら同じ結果」の試験を回す。**照合値が変わってよいのは、仕様書に「変わる」と書いたときだけ。**
- Linux 用の `.so` は作らない・変えない（Claude が組み立て直して照合値を比べる）。
- 報告書には、組み立てのコマンド・出力の最後の20行・使った MinGW / SCons / godot-cpp の版・照合値の出力を貼る。
