# ビルドと試験の手順（CLAUDE.mdから移設）

対象作業の前に必要な節を読む。旧CLAUDE.mdの技術・試作確認手順を原文保存。2026-12-02の設計方針により厳密な決定性自体は目標ではないが、既存の乱数・最適化設定、試験条件と期待値を勝手に変更しない。SConstructの変更はClaudeの担当かつ明示許可・独立レビューが必要。現行仕様と食い違う場合は保留して報告する。

## 技術
- Godot 4.7（4.8 が出たら上げる）。
- 言語の分担【決定】：毎刻み何百回も回る重い計算（戦闘の移動・敵探し・押し合い・攻撃・飛び道具・道探し）は C++ で書き、GDExtension で Godot につなぐ。画面・操作・ツール・部隊の作戦などは GDScript。
  - C++ の計算の中心は Godot に頼らない普通の C++ として書き、Godot とは薄い「つなぎ役」だけでつなぐ（計算と表示を分ける柱と同じ。将来エンジンを替えても持って行ける）。
  - C++ の組み立て（ビルド）：Windows 用の .dll は、作業用の環境で MinGW-w64 のクロスコンパイル（`scons platform=windows target=template_release use_mingw=yes`）でも作れる。Codex が PC で作ってもよい。Claude は確認のとき Linux 用の .so も作り直して照合値を比べる。組み立ての設定（SConstruct）は Claude だけが変える。
  - 「同じ種なら同じ結果」を守るため、C++ では自前の乱数を使い、浮動小数点の最適化（-ffast-math、FMA の自動使用）を切る。
- 作業する PC は Windows（`Documents\迫真戦記\vahren-extension`）。

## 試作・確認の仕方
- 作業用の環境に Godot 4.7.2 を入れて、`godot --headless --path <プロジェクト> --script res://tests/...` で画面なしに確かめる。
- 画面の確認は `xvfb-run` で画像に書き出して見る。
- PC の Godot は winget で入っている（`%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\`）。`godot` コマンドは無いので、起動用の bat を用意する。
