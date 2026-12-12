# ISSUE-1512 演出の帯を同じ時刻差で移す共通処理

担当 Codex。基準 `98c8f6c3`、枝 `codex/1512-band-time-translation`。親 #1158・#1160、関連 #1455・#228。

- 帯IDを指定し、共通の差を適用した候補全体を検査する。帯の長さ、相対位置、曲線の基準、音声と参照演出の素材時刻を維持する。
- 放せない移動は候補を返さず、元の演出を変更しない。同じ段の衝突、場面外、鍵、分割片の干渉も照合する。
- 既存の単帯ドラッグの確定を共通処理へつなぐ。ガイドの出し方・吸着・ドラッグの指定・複数選択は現状の操作を保つ。複数帯向け入力と衝突時のUI判断は #1158 で扱う。
- 周回付きの分割演出では素材の時計の始点が場面の0秒より前でも、周回の開始・終点を維持する。
- 専用試験で複数帯の成功・失敗と素材時刻を照合。通常ドラッグ、段交換中の帯識別、Undo/Redoの関連試験を実施。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/check_issue_1512_band_translation.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1512-band-time-translation.md
```
