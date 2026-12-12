#!/usr/bin/env bash
# 公式ソースを固定し、Windows x86-64 用の音声デコーダーと再構築用の資料を作る。
set -euo pipefail

readonly source_version=9.1
readonly source_name="ffmpeg-$source_version.tar.xz"
readonly source_url="https://ffmpeg.org/releases/$source_name"
readonly source_sha256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433

readonly -a bundle_files=(
	ffmpeg.exe
	"source/$source_name"
	source/COPYING.LGPLv2.1
	source/BUILD.txt
	source/build_audio_decoder.sh
)

# 同梱した5ファイルだけを検査し、上流のソースは固定ハッシュとも照合する。
verify_bundle() (
	cd -- "$1"
	if [[ ! -d source || -L source || ! -f SHA256SUMS || -L SHA256SUMS ]]; then
		printf '音声デコーダーのソースまたはチェックサム一覧がありません。\n' >&2
		exit 1
	fi
	for member in "${bundle_files[@]}"; do
		if [[ ! -s "$member" || -L "$member" ]]; then
			printf '音声デコーダーに必要なファイルを読めません: %s\n' "$member" >&2
			exit 1
		fi
	done
	if ! printf '%s  source/%s\n' "$source_sha256" "$source_name" | sha256sum --check --status; then
		printf '上流ソースのSHA-256が一致しません。\n' >&2
		exit 1
	fi
	if ! sha256sum -- "${bundle_files[@]}" | cmp -s - SHA256SUMS; then
		printf '同梱ファイルの内容がチェックサム一覧と一致しません。\n' >&2
		exit 1
	fi
)

if [[ "${1:-}" == --verify-bundle && $# -eq 2 && -n "$2" ]]; then
	verify_bundle "$2"
	exit
fi
if [[ $# -ne 1 || -z "$1" || "$1" == --verify-bundle ]]; then
	printf '使い方: bash %s <出力フォルダー> または --verify-bundle <出力フォルダー>\n' "$(basename -- "$0")" >&2
	exit 2
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
script_path="$script_dir/$(basename -- "${BASH_SOURCE[0]}")"
compile_prefix=
platform_flags=()
case "$OSTYPE" in
	msys*|cygwin*|win32*) ;;
	*)
		compile_prefix=x86_64-w64-mingw32-
		platform_flags=(--enable-cross-compile "--cross-prefix=$compile_prefix")
		;;
esac

make_tool="${MAKE:-make}"
if [[ "$make_tool" == make ]] && ! command -v make >/dev/null; then
	make_tool=mingw32-make
fi
build_jobs="${JOBS:-4}"
if [[ ! "$build_jobs" =~ ^[1-9][0-9]*$ ]]; then
	printf 'JOBSには正の整数を指定してください。\n' >&2
	exit 2
fi

bundled_archive="$script_dir/$source_name"
tools=(sha256sum tar xz mktemp nasm "${compile_prefix}gcc" "$make_tool")
if [[ ! -f "$bundled_archive" ]]; then
	tools+=(curl)
fi
for command_name in "${tools[@]}"; do
	if ! command -v "$command_name" >/dev/null; then
		printf 'ビルドに必要なコマンドが見つかりません: %s\n' "$command_name" >&2
		exit 2
	fi
done

temp_parent="$(cd -- "${TMPDIR:-/tmp}" && pwd -P)"
scratch="$(mktemp -d "$temp_parent/vahren-audio-decoder.XXXXXXXX")"

# mktemp で今回作ったビルド用フォルダーだけを消す。
cleanup() {
	if [[ "$(dirname -- "$scratch")" == "$temp_parent" && "$(basename -- "$scratch")" == vahren-audio-decoder.* ]]; then
		rm -rf -- "$scratch"
	fi
}
trap cleanup EXIT

archive="$scratch/$source_name"
if [[ -f "$bundled_archive" ]]; then
	cp -- "$bundled_archive" "$archive"
else
	curl --fail --silent --show-error --location --retry 2 --proto '=https' --proto-redir '=https' \
		"$source_url" --output "$archive"
fi
printf '%s  %s\n' "$source_sha256" "$archive" | sha256sum --check
tar --extract --xz --file "$archive" --directory "$scratch"

# FFmpegの登録名はpcm_s16le、実行時の形式名はs16le。標準出力へヘッダーなしのPCMを出す。
demuxers="aac,ac3,eac3,aiff,amr,ape,asf,au,caf,flac,matroska,mov,mp3,ogg,tta,w64,wav,wv"
decoders="aac,aac_latm,ac3,adpcm_ima_qt,adpcm_ima_wav,adpcm_ms,alac,amrnb,amrwb,ape,eac3,flac,mp3,mp3float,opus,pcm_*,tta,vorbis,wavpack,wmalossless,wmapro,wmav1,wmav2,wmavoice"
parsers="aac,aac_latm,ac3,flac,mpegaudio,opus,vorbis"
configure_flags=(
	--target-os=mingw32
	--arch=x86_64
	"${platform_flags[@]}"
	--disable-autodetect
	--disable-everything
	--disable-network
	--disable-gpl
	--disable-nonfree
	--disable-version3
	--disable-debug
	--disable-doc
	--disable-ffplay
	--disable-ffprobe
	--disable-avdevice
	--disable-pthreads
	--enable-w32threads
	--enable-small
	--enable-static
	--disable-shared
	--extra-ldflags=-static
	--enable-protocol=file,pipe
	"--enable-demuxer=$demuxers"
	"--enable-decoder=$decoders"
	"--enable-parser=$parsers"
	--enable-muxer=pcm_s16le
	--enable-encoder=pcm_s16le
	--enable-filter=aresample,asetpts,asetnsamples
)

source_dir="$scratch/ffmpeg-$source_version"
(
	cd -- "$source_dir"
	if ! ./configure "${configure_flags[@]}"; then
		if [[ -f ffbuild/config.log ]]; then
			tail -n 50 ffbuild/config.log >&2
		fi
		exit 1
	fi
	"$make_tool" -j "$build_jobs" ffmpeg.exe
)
[[ -s "$source_dir/ffmpeg.exe" ]]

mkdir -p -- "$1/source"
output="$(cd -- "$1" && pwd -P)"
cp -- "$source_dir/ffmpeg.exe" "$output/ffmpeg.exe"
cp -- "$archive" "$source_dir/COPYING.LGPLv2.1" "$output/source/"
if [[ "$script_path" != "$output/source/build_audio_decoder.sh" ]]; then
	cp -- "$script_path" "$output/source/build_audio_decoder.sh"
fi

{
	printf 'FFmpeg %s for Windows x86-64\n' "$source_version"
	printf 'Source: %s\nSHA-256: %s\n' "$source_url" "$source_sha256"
	printf 'License: GNU LGPL version 2.1 or later.\n'
	printf 'Rebuild: from this directory, run bash ./build_audio_decoder.sh <output-directory> with Bash, GNU Make, NASM and MinGW-w64 GCC.\n'
	printf 'Configure: ./configure'
	printf ' %q' "${configure_flags[@]}"
	printf '\nBuild: %q -j %q ffmpeg.exe\n\n' "$make_tool" "$build_jobs"
	"${compile_prefix}gcc" --version
	"$make_tool" --version
	nasm -v
} > "$output/source/BUILD.txt"

(
	cd -- "$output"
	sha256sum -- "${bundle_files[@]}" > SHA256SUMS
)
verify_bundle "$output"
