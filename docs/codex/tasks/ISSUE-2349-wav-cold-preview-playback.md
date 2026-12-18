# ISSUE-2349 編集下見の既存外部WAVを初回再生前に一件準備する

対象: #2349、元台帳92。担当 2番。起点 prototypes-02-09 a34125997706d4e72a8acc9fc0b3ba5072e17278（初版）、b0a7b19954ee64c778f09bbc9135522ac7b44c12（終端操作追補）、枝 dot/2349-wav-cold-preview-playback。[担当・限定5パス・先行順の承認](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7818389135)。
最新の実行起点は `bb13c05b30d6168788dced9175647a1325ac07a7`（#2418統合後）。従来の承認範囲・合格条件は変更しない。

## 対象

既存場面でまだ読まれていない外部の単体PCM16 WAVだけ、編集プレビューで再生を指示したとき、最初の実音源を従来の同期読込で止めずに用意する。既存の44バイトヘッダー（RIFF/WAVE/PCM16、monoまたはstereo、8–96 kHz、最大32 MiB/600 s）の範囲を使う。取り込みや既存素材を自動変更せず、開始位置で音が有効な通常音声帯1本に限る。ゲーム、他形式、使用形式や容量の拡張、子場面・会話音・音声効果・待ち・複数音、読み込み済み音源、プレビューの判定が明確でない場面は従来。別ライブラリや永久キャッシュを使わない。

## 合格

P1. 受理された再生指示で、1作業だけが元を読取り、既存AudioStreamとPCM/形式/長さが一致するものを一度だけ渡す。秒・字幕・Player・音量・状態は準備完了まで進めない。結果採用時には従来と同じ再生開始と描画を呼ぶ。再生中の時計、音声・字幕の同期補正、ミックスを変更しない。初回・途中開始・キャッシュありを分ける。
P2. 停止、二度目の押下、同じ時刻へのシーク、A→B→A、別場面、素材差替え、Undo、持ち主の窓を閉じる・移す場合は、古い結果を音やキャッシュに反映しない。外れた作業を待つため画面を止めず、新規作業と退役を合わせ1件と最新の待ち1件に制限。ファイル世代が一致せず判定が不明な結果を採用しない。同名でサイズ・更新時刻を意図的に保持した外部上書きの完全検知は対象外。
P3. 同じ確認済み世代の長さを音源の終端の表示に使い、準備中に既存WAVをもう一度丸読みしない。選択・入力と音源終端表記の意味、保存・履歴を変えない。対象外や準備失敗は現指示が有効なときだけ従来へ戻す。
P3a. 実行中の素材とは異なる場合も、単一枠の「最新待ち」に登録された現在有効な場面・窓・素材版では、準備中に音源の終端を確認する操作で同じ全PCMを同期読みしない。既検査の長さは現所有者と一致する版に限り、古い場面・取消・別版の長さを渡さない。同じ版でない、または確証がない間は対象作業を回収後に既存の確認を行い、形式外は従来どおり。別素材で二つの編集欄がある対照も行う。
P3b. 終端を確認できない間は設定欄の旧表示と終端秒を残さず、「音源の終わりへ」を無効にする。前の素材の終端や未確定の -1 秒を使って移動しない。現世代を確認できた場合だけ既存条件で表示と操作を戻す。同じ所有者で前回の終端が表示された場合と一度も表示されていない場合の正規設定欄を対照する。複数欄への通知方式、音声、時計、再生指示の処理は変更しない。[追補 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7819363162)。
P4. 公式Godot 4.7.2、同一の専用試験で旧版の明確な失敗と新版合格、既存PCM波形と直接音声の回帰を確認。Dummy AudioEffectCaptureのミックス内部PCMと論理字幕、物理音と実画面を分ける。入力・作業完了・採用・内部PCM・操作停止は独立に計測し、置き換えが速いだけで物理同期合格としない。

[PR #1477](https://github.com/ButaMonky/vahren-extension/pull/1477) のseek/_render_time・FX、[PR #1514](https://github.com/ButaMonky/vahren-extension/pull/1514) の終了・素材選択・変換／バックグラウンド取り込みは変更しない。既存Reader/Canvas/Nativeも変更しない。独立確認と最新CIを通過するまで統合しない。

```scope
allow: docs/codex/tasks/ISSUE-2349-wav-cold-preview-playback.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_wav_preview_playback_prepare.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_wav_cold_preview_playback.gd
allow: docs/codex/reports/2026-12-18_ISSUE-2349-wav-cold-preview-playback.md
```
