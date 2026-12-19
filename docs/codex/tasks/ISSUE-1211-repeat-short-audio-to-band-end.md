# ISSUE-1211 普通の環境音を帯の終わりまで繰り返す

担当 2。照合起点 `5f7ced926c6b2c42af0eb31ad0afd039228a71d9`（`prototypes-02-09`）。[要望と実機対照 #1211](https://github.com/ButaMonky/vahren-extension/issues/1211)、[担当・限定範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7860762619)。製品候補は `dot2/1211-short-audio-repeat` に分け、正式採択後に別途扱う。

## 対象と仕様

- 通常の音声帯の［素材と時間］へ、既定OFFの［帯の終わりまで繰り返す］を追加する。4秒の環境音を0〜10秒の帯に置いた場合、ONだけが4秒・8秒で折り返し、帯末尾で停止する。途中から使う場合は選択した素材開始から末尾までを使う。分割帯では既存の素材時計を継続し、新しい再生時計は作らない。
- 台詞に分類している間はチェック項目を操作できず、繰り返さない。普通の効果音へ戻したときは前の設定を復帰し、区分の変更だけで値を消さない。読めない素材、空、開始が素材末尾以降の場合は繰り返さず、元の扱いと理由表示を維持する。台詞再生・動画付属音・通常OFF・既存の子演出ループは変えない。
- 音量、定位、音声バス、クリック待ち／再開、通常停止の開始位置への復帰、既存の素材末尾判定は保持する。任意のA/B、ギャップレス、波形の反復、保存処理・新しい保存形式、変換・Native・他の演出は対象外。

## 確認

既存の専用試験一葉に限り、同じ正式雨音4秒の原本で、作者画面のON/OFF、通常Timelineの停止と開始位置復帰、台詞区分の無効と普通音へ戻したときの復帰、折返し後のシーク、素材途中開始、クリック待ち／再開、自然な帯末尾停止を確認する。通常ScenarioEventViewの経路も同じ入力で確認する。2周目以降のシークや内部の再生位置は、連続した継ぎ目や実聴を証明するものではない。

旧で項目が無いことだけを意図した負対照とし、元の再生と4秒停止が実際に成立してから判定する。新は同じ試験の全項目と自然終了を要求する。素材の同一性・実NoDevice・所有退役・私有素材だけの後片付けは別々に記録する。標準CIと専用試験・画面・実出音を混同しない。専用試験の実行と統合は別判断。

## 並行作業

A案や波形系とは独立の候補とし、同じ版に積まない。#1477 は同じ Canvas の `_sync_audio` と Sample の音声検証周辺を変更するため、共同取り込みや先行変更後は素材位置・再起動／停止を再照合し、共同回帰と独立確認なしに進めない。#1215 と #1645 の試聴制御も別候補のまま扱う。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/tests/acceptance/author_repeat_short_audio_to_band_end.gd
```
