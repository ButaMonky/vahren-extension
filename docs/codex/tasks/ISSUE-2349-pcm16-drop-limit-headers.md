# #2349 取り込める秒数を超えるPCM16 WAVを早めに知らせる

[#228 c7804797011](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7804797011) の限定変更。既存の「一度に取り込める音声は合計10分までです。」と600秒の上限を使う。受理の可否や元音源の再生を変えず、明らかに超過する一部のWAVで、長さ確認だけの全読み込みを省く。

- 対象は外部ファイルの RIFF/WAVE、リトルエンディアンPCM16、monoまたはstereo、8,000〜96,000 Hz。物理ファイルの長さとRIFFが宣言する長さが一致し、既存Readerでfmt/dataの構造・データ区間を確認できるもの。確認できるチャンクはfmt/dataおよび奇数・偶数の任意のJUNKだけ。波形取得用Readerの従来の有効範囲、数え方、返す極値は変えない。
- 複数素材では既存の順に処理する。その時点で本来の処理が既に確認した秒数と、現在のWAVの確実な秒数を足し、600秒を超える場合だけ早期に同じ文言で拒否する。600秒ちょうど、許容内、元ファイルや取り込み先の状態が不確かなら、今までの検査と受理を続ける。先に壊れた素材が来ていたら、先に見つけたエラーが優先。
- 超過のために後で同じパスを開き直し、物理長・更新時刻・RIFFとPCMの寸法・チャンク列を再確認する。差し替わった、切断された、読み取れない、RIFF以外、PCM16以外、LIST等の解釈が必要、プロジェクト内の素材なら早期拒否しない。ヘッダーの再検査は外部変更の完全な検出を意味しない。作業終了の通知があれば従来どおり帯を作らない。
- MediaDropJobの既存の長さ検査の直前とReaderの専用入口に限定する。Canvas・音声バイナリ・ファイル選択ダイアログ・変換音声・波形の保存や画面・再生/初音の経路・既存の短いPCM16 WAV高速経路には手を入れない。

合格条件：610秒、600秒、600秒＋1フレーム、可変JUNK、LIST、宣言610秒で実ファイル590秒へ切断、データ後の切断、複数310+300と310+290、先行エラー、同名同量同時刻への差替え、RF64/Extensible、プロジェクト内素材、取消を比較する。物理ファイルからのヘッダー読取とPCM本体を別計数。受理や初音の短縮を主張しない。

```scope
allow: docs/codex/tasks/ISSUE-2349-pcm16-drop-limit-headers.md
allow: docs/codex/reports/2026-12-17_ISSUE-2349-pcm16-drop-limit-headers.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_visible_wav_waveform.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_pcm16_drop_limit_headers.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_wav_drop_prepared.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```
