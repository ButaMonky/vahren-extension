# ISSUE-1569 カットシーンのOGG音声波形
Codex、起点1951f2df、枝 codex/1569-ogg-waveform。親 #1563、関連 #1226。
Ogg Vorbisの台詞をタイムラインで見ながら字幕を合わせられるようにする。内蔵のデコードと既存の波形処理を共用。通常開始・途中開始の発音位置と波形の実画素、同じ素材の共有、再生、保存データ不変、WAV/MP3回帰を確認。UI配置・音声再生処理・素材ファイルは変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd
allow: prototypes/09_strategy/tests/editor_issue_1569_ogg_waveform.gd
allow: prototypes/09_strategy/tests/editor_issue_1569_ogg_waveform.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1569-ogg-waveform.md
```
