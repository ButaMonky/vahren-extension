# ISSUE-1422 壊れた音源の検査から入れ子の帯を修復する

- 担当 Codex、起点 `c5bf307db8f96b1d786c1b2578a964bf621288e4`、枝 `codex/1422-nested-audio-repair`。親 #1137、関連 #668・#1160、先行 #1227・#1420。
- 戦略の演出の音の帯で、WAV・OGG・MP3 が欠落または読めない場合に素材修復の対象にする。入れ子の帯と同じファイルを共有する別の帯は、名前でなく帯の経路で照合する。
- 既存の時刻診断と重複させず、表示範囲内の問題は親の時間へ換算した秒数を維持する。範囲外でも配布を止める音源は素材の使用箇所から修復できる。鍵と古い一覧の確認を既存どおり適用する。
- 配布済み作品の同梱音が破損した場合も編集用に開いて修復でき、正常な音源で配布と移設後の再生を確認する。台詞の声、戦場内部素材、UI設計は対象外。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_diagnostics.gd
allow: prototypes/09_strategy/tests/editor_issue_1422_nested_audio_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_1422_nested_audio_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1422-nested-audio-repair.md
```
