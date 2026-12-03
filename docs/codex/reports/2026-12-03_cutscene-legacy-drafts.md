# 省略された欄のある演出を開いて編集する

旧作品では、素材名・設定・キーを省略した帯も有効。編集画面がその欄を直接読んで止まっていた。音の波形、帯と項目の表示、時間表、素材と時間の設定では、空の欄と既定値を使う。実際に素材・設定・キーを入力したときだけ、対応する欄を作品に記録する。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 古い演出の編集（1920×1080で開く、下見、変更、保存・再読込） | 16 | 0 |
| 音の波形 | 17 | 0 |
| 口の形と戦闘演出 | 44 | 0 |
| 演出の時間評価 | 9 | 0 |
| 演出の粒子 | 35 | 0 |

1. 以前の作品で戦略イベントの「演出」を開く。
2. 帯、項目、時間表を切り替え、音声素材の未選択や空のキー表を確認する。
3. 字幕の設定・時刻のキー・背景素材を編集して保存し、開き直す。

作業元は 24a7b1c。作業場所は C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-legacy-drafts-dec03。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-03_cutscene-legacy-drafts.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_legacy_drafts.gd（許可：prototypes/09_strategy/tests/editor_cutscene_legacy_drafts.gd）
結果：OK 3 件、NG 0 件
```
