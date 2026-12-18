# 作業報告：ISSUE-2349 単独外部Ogg Vorbisの一時リソース生成

- 作業：音声取り込み担当（固定2番）、2026-12-19 JST
- 本線起点：`5d6d3d3323c06795c0215406dae83c9d725e49fc`、枝：`dot/2349-single-vorbis-provisional-source-end`
- 仕様：`docs/codex/tasks/ISSUE-2349-single-vorbis-provisional-source-end.md`
- 作業場所：公式本線を元とする独立作業枝。起案時点は非公開。

## 1. 変更
外部Ogg Vorbisを1本直接置く場合だけ、Inspectorの途中更新で直後に捨てていた音声リソースを作らない。確定段の音源・終端は以前どおり。既存の仮終端所有者とGodotのOggデコーダーを使用し、ライブラリ・設定・素材バイナリは追加しない。実I/O・処理時間・RSS・画素・物理音の改善は未計測。

## 2. 変更箇所と結果
| 箇所 | 内容 |
| --- | --- |
| 先行仕様 | 単独外部Vorbisだけに限定。 |
| 専用試験 | 実Timeline DropとBoard。旧側でも解析できるよう候補の識別呼出しだけを候補分岐で解決。#1569の自作短音3952 Bは入力バイト列として再用し、旧試験scriptを依存にしない。 |
| Editor | `_import_dropped_media`、`_apply_dropped_media`、内部の `_external_vorbis_identification(String) -> bool`。識別は先頭の最大312 Bで、内容全体の検証ではない。 |
| この報告 | 再現手順と版別の証拠。 |

## 3. 実証の版と未確認
- 旧の隔離Linux `ba313b7a0f20e2af9c16172c6b831425cb50d8de`、V2試験：3操作成立、599秒で別々の終端用リソース2件を確認、意図OS 1、stderr空、両EOF、所有残留0。601秒拒否の後のUndo実値は成功（当時は表示ラベルだけ誤り。後続でラベルを修正）。
- 新の隔離Linux `35cf714979f78a3b186d5b3971dec5e71ff7c78c` ＋ Editor blob `6a0e7aa9fbcf81f4146363b7aababe51a8b3f3e5` ＋ V4.1試験：599秒1件、3操作、対象外実Drop4・動画差替拒否1・識別7、既存WAVバッチ3/3。各実OS 0、stderr空、両EOF、所有残留0。先行V4は旧#1569のCompile Error（stderr 1,310 B）で保留。V4.1は素材データだけを持ち、旧試験の変更・除外はしていない。
- 最新公式旧 `5d6d3d3323c06795c0215406dae83c9d725e49fc` でも、正規Nativeで同じ正対照3操作と599秒の2資源、300.096秒の実Dummy位置を確認。意図OS 1、標準エラー空、両EOF、所有残留0。stdout 3,673 B / SHA256 `21cca5c75259085a0c93fcb5024eb56894b7496dcbe9ece3c1d929b0961a3e7e`。これは配置最適化なしの旧証拠で、正式枝の専用試験葉そのものの実行結果ではない。
- 公式枝の新しい起点は戦闘/既存Nativeバイナリ更新後（関連Editorは同じ）。この枝の専用試験 `993ca725f93b47293d4168a965e886dad28d3aec6d14b1bd9662031abe07a2bd` は旧版にも置ける形に分けた。正式枝の旧新・同じ版の保護・独立査読・最新CIは別に確認する。Windows/実画面/物理音/実ファイル読込回数・長尺Opusは未。Linux Opusは短尺の識別のみ。

## 4. Linuxでの再現
正規Godot 4.7.2と公式Native/importを準備済みの独立作業ツリーを使う。旧側は同じ専用試験1葉だけを配置し製品差を入れない。各実行は新規の所有環境で下記の無音合成を行う。実物の配布・テスト自体からのFFmpeg起動はない。FFmpegのOgg serialやencoderにより別生成のSHAは同一とは限らないため、各試行が使うバイトをmanifestに固定し、旧新で同一生成物のバイトを別の新規プロファイルに使う。

```bash
# bash、ffmpeg(libvorbis/libopus付き)、ffprobe、Python 3。既存プロファイルは使わない。
set -euo pipefail
root=$(mktemp -d)
export HOME="$root/home" XDG_CONFIG_HOME="$root/config"
export XDG_DATA_HOME="$root/data" XDG_CACHE_HOME="$root/cache"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
fixture="$XDG_DATA_HOME/godot/app_userdata/試作09 戦略画面の雛形/bgm-vorbis-fixture"
mkdir -p "$fixture"
(
  cd "$fixture"
  ff=(ffmpeg -hide_banner -loglevel error -nostdin -n -f lavfi -i)
  opts=(-map 0:a:0 -threads 1)
  for sec in 599 601; do
    "${ff[@]}" "aevalsrc=0.25*sin(2*PI*(421*t+366*max(0\\,t-299))):s=24000:d=$sec" \
      "${opts[@]}" -c:a libvorbis -q:a 2 -f ogg "vorbis$sec.ogg"
  done
  "${ff[@]}" 'sine=frequency=523:sample_rate=48000:duration=0.6' "${opts[@]}" -c:a libopus -f ogg opus-short.ogg
  "${ff[@]}" 'sine=frequency=523:sample_rate=48000:duration=2' "${opts[@]}" -c:a pcm_s16le -f wav pcm-short.wav
  python3 - <<'PY'
from hashlib import sha256
from pathlib import Path
import json, subprocess
expected = {
    "vorbis599.ogg": ("vorbis", 24000, 599.0),
    "vorbis601.ogg": ("vorbis", 24000, 601.0),
    "opus-short.ogg": ("opus", 48000, 0.6065),
    "pcm-short.wav": ("pcm_s16le", 48000, 2.0),
}
manifest = {}
for name, (codec, hz, seconds) in expected.items():
    p = Path(name)
    q = subprocess.run(
        ["ffprobe", "-hide_banner", "-v", "error", "-protocol_whitelist", "file",
         "-show_entries", "stream=codec_type,codec_name,sample_rate,channels,duration:format=size",
         "-of", "json", "-i", name], check=True, capture_output=True, timeout=15)
    if q.stderr:
        raise SystemExit("ffprobe diagnostic: " + name)
    data = json.loads(q.stdout)
    streams = data["streams"]
    if len(streams) != 1 or not 0 < p.stat().st_size <= 8 * 1024 * 1024:
        raise SystemExit("unexpected streams or size: " + name)
    s = streams[0]
    if (s["codec_type"], s["codec_name"], int(s["sample_rate"]), s["channels"]) != ("audio", codec, hz, 1):
        raise SystemExit("unexpected codec: " + name)
    if abs(float(s["duration"]) - seconds) > 0.0001 or int(data["format"]["size"]) != p.stat().st_size:
        raise SystemExit("unexpected duration or size: " + name)
    manifest[name] = sha256(p.read_bytes()).hexdigest()
with Path("fixture.json").open("x", encoding="utf-8") as dest:
    json.dump(manifest, dest, sort_keys=True)
PY
)
```

正式監督に正規 `GODOT` 実行ファイル、公式 `PROJECT` の `prototypes/09_strategy` 絶対パスを渡し、専用試験の自然実OS・標準出力/標準エラー・両EOF・所有終了を別々に採る。旧は `MODE=old`、新は `MODE=candidate`。BASE環境変数は試験プロトコルの既存pinで、実際のチェックアウトSHAは監督で別採取する。

```bash
DOT2_VORBIS_BGM_BASE=ba313b7a0f20e2af9c16172c6b831425cb50d8de \
DOT2_VORBIS_BGM_LANE=linux-vorbis-wav DOT2_VORBIS_BGM_EXPECT="$MODE" \
  "$GODOT" --headless --audio-driver Dummy --path "$PROJECT" \
  --script "res://tests/acceptance/author_single_vorbis_provisional_source_end.gd"
```

旧は `VORBIS_BGM_RESULT` の `DUPLICATE_CONFIRMED` と子OS 1、新は `FIX_VERIFIED` と子OS 0。未知の診断・所有不明・環境不足・fixture差はHOLD。別の空プロファイルで既存 `res://tests/editor_issue_2349_batch_wav_provisional_source_end.gd` を同じ headless/Dummy で実行し3/3を確認。Linuxの3腕にOpus再生は含めない。同梱decoderの正規来歴・監督なしには4腕目を許可しない。既存CI緑はこれら専用結果の代わりではない。

## 正式専用試験：5d6dでの旧・修正候補比較（2026-12-19 JST）

- Godot 4.7.2 / Linux headless / Dummy。公式起点 `5d6d3d3323c06795c0215406dae83c9d725e49fc`、Linux Native実体 `770370cd572efe440968e4e9ce006054e7c520d9`。最終専用試験の同一バイトを、旧の私有テスト名と候補の正式テスト名でそれぞれ実行。
- 旧は3操作合格、単独Vorbisの終端リソース2個で意図したOS 1。候補は3操作合格かつ同1個（最終キャッシュと一致）、フォルダ・対象外混在・WAV混在・同一パス重複の4ケース、動画差替の拒否、識別7点を維持。既存WAVバッチの短長両順・JUNKは別プロセスで3/3。候補とWAVはOS 0。
- いずれも実プロセスの両出力EOF・空stderr・所有グループ残留なし。stdout SHA256：旧 `2efae377c0b333e97649a1d135a32b6b106397f0eeaa302fa1ad652675ade7fc`、候補 `714dfc48d0ef7bbdb567f6bddc5cb488940b1399194c41e5e3f95d9a326f39ac`、既存WAV `95a310ed3367b775485a71569d8df15742ac1cdd22f71e987b6e2e8055d6d333`。独立レビューとPRの最新合成CIはこの実測とは別の統合ゲート。
- 実画面、実スピーカー、Opus実再生、ディスクI/Oや速度の改善はこの試験で確認していない。
