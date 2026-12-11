#!/usr/bin/env python3
"""演出の旧形式（caption 帯）を、テキストの物（text）へ書き換える道具。

使い方（標準ライブラリだけ。`python3 -I` で動かす）:
  python3 -I tools/convert_cutscene_text.py --check [パス...]   変換が残っていれば終了コード1
  python3 -I tools/convert_cutscene_text.py --write [パス...]   ファイルを書き換える

パスを省略すると prototypes/09_strategy/data/**/*.json を対象にする。
- 演出（"tracks" の一覧を持つ辞書。入れ子も）の caption 帯だけを書き換える。
- 書き換えは帯の部分だけをその場で置き換え、ほかの行の並びや字下げは変えない。
- 2回目は何も変わらない。
- 段階①：caption → text。message 帯の変換は段階②で足す。

caption → text の規則:
  kind を "text" に替え、properties の speaker を帯の speaker へ移し、
  properties に align:"center" を足す。ほかは保つ。
  keys に text・speaker・reveal_speed があれば書き換えず、ファイルと帯 id を出して失敗する。
"""
import argparse
import glob
import json
import json.decoder
import json.scanner
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_GLOB = os.path.join(ROOT, "prototypes", "09_strategy", "data", "**", "*.json")
KEYED_BLOCKERS = ("text", "speaker", "reveal_speed")


class ConversionError(Exception):
    """キー付きなど、自動では直せない帯。"""


def _parse_with_spans(source):
    """JSON を読み、辞書ごとの文字位置（開始, 終了）を id で記録して返す。"""
    spans = {}
    decoder = json.JSONDecoder()

    def parse_object(s_and_end, *args, **kwargs):
        start = s_and_end[1] - 1
        value, end = json.decoder.JSONObject(s_and_end, *args, **kwargs)
        spans[id(value)] = (start, end)
        return value, end

    decoder.parse_object = parse_object
    decoder.scan_once = json.scanner.py_make_scanner(decoder)
    start = len(source) - len(source.lstrip())
    value, end = decoder.raw_decode(source, start)
    if source[end:].strip():
        raise ValueError("JSON の後ろに余計な文字があります。")
    return value, spans


def _walk_shots(value):
    """演出（tracks の一覧を持つ辞書）を入れ子も含めて順に返す。"""
    if isinstance(value, dict):
        if isinstance(value.get("tracks"), list):
            yield value
        for child in value.values():
            yield from _walk_shots(child)
    elif isinstance(value, list):
        for child in value:
            yield from _walk_shots(child)


def convert_caption(track):
    """caption の帯 1 本を text の帯にした新しい辞書を返す。"""
    keys = track.get("keys", {})
    if isinstance(keys, dict):
        for name in KEYED_BLOCKERS:
            if keys.get(name):
                raise ConversionError("キー「%s」が付いています。" % name)
    result = {}
    properties = track.get("properties", {})
    properties = dict(properties) if isinstance(properties, dict) else {}
    speaker = properties.pop("speaker", None)
    for name, item in track.items():
        if name == "kind":
            result["kind"] = "text"
        elif name == "properties":
            if speaker:
                result["speaker"] = speaker
            properties.setdefault("align", "center")
            result["properties"] = properties
        else:
            result[name] = item
    if "properties" not in track:
        if speaker:
            result["speaker"] = speaker
        result["properties"] = {"align": "center"}
    return result


def _indent_unit(source):
    """字下げの 1 段分（空白かタブ）を 2 行目以降から読む。"""
    for line in source.split("\n")[1:]:
        stripped = line.lstrip(" \t")
        if stripped and len(stripped) != len(line):
            lead = line[:len(line) - len(stripped)]
            return "\t" if lead.startswith("\t") else lead
    return "  "


def convert_text(source, label="<text>"):
    """ファイルの文字列を変換して (新しい文字列, 変換した帯の数) を返す。"""
    data, spans = _parse_with_spans(source)
    unit = _indent_unit(source)
    edits = []
    for shot in _walk_shots(data):
        for track in shot["tracks"]:
            if not isinstance(track, dict) or track.get("kind") != "caption":
                continue
            try:
                converted = convert_caption(track)
            except ConversionError as error:
                raise ConversionError("%s：帯「%s」：%s" % (label, track.get("id", "?"), error))
            start, end = spans[id(track)]
            line_start = source.rfind("\n", 0, start) + 1
            lead = source[line_start:start]
            base = lead if not lead.strip() else lead[:len(lead) - len(lead.lstrip(" \t"))]
            text = json.dumps(converted, indent=unit, ensure_ascii=False)
            edits.append((start, end, text.replace("\n", "\n" + base)))
    for start, end, text in sorted(edits, reverse=True):
        source = source[:start] + text + source[end:]
    return source, len(edits)


def main(argv=None):
    parser = argparse.ArgumentParser(description="演出の caption 帯を text の物へ変換する")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="変換が残っていれば終了コード1")
    mode.add_argument("--write", action="store_true", help="ファイルを書き換える")
    parser.add_argument("paths", nargs="*", help="対象の JSON（省略時は data 以下の全部）")
    args = parser.parse_args(argv)
    paths = args.paths or sorted(glob.glob(DEFAULT_GLOB, recursive=True))
    pending = 0
    failed = 0
    for path in paths:
        with open(path, encoding="utf-8", newline="") as handle:
            source = handle.read()
        if '"caption"' not in source:
            continue
        try:
            converted, count = convert_text(source, os.path.relpath(path, ROOT))
        except ConversionError as error:
            print("失敗 " + str(error), file=sys.stderr)
            failed += 1
            continue
        if count == 0:
            continue
        pending += count
        print("%s：caption %d 本" % (os.path.relpath(path, ROOT), count))
        if args.write:
            with open(path, "w", encoding="utf-8", newline="") as handle:
                handle.write(converted)
    if failed:
        return 2
    if args.check and pending:
        print("変換が残っています：%d 本" % pending, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
