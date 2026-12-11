#!/usr/bin/env python3
"""演出の旧形式（caption 帯）を、テキストの物（text）へ書き換える道具。

使い方（標準ライブラリだけ。`python3 -I` で動かす）:
  python3 -I tools/convert_cutscene_text.py --check [パス...]   変換が残っていれば終了コード1
  python3 -I tools/convert_cutscene_text.py --write [パス...]   ファイルを書き換える

パスを省略すると prototypes/09_strategy/data/**/*.json を対象にする。
- 演出（"tracks" の一覧を持つ辞書。入れ子も）の caption 帯だけを書き換える。
- 書き換えは帯の部分だけをその場で置き換え、ほかの行の並びや字下げは変えない。
- 2回目は何も変わらない。
- 段階①：caption → text。段階②：message → 窓（message_window）＋各行の text。

caption → text の規則:
  kind を "text" に替え、properties の speaker を帯の speaker へ移し、
  properties に align:"center" を足す。ほかは保つ。
  keys に text・speaker・reveal_speed があれば書き換えず、ファイルと帯 id を出して失敗する。

message → 窓＋text の規則（段 L の message 帯 1 本について）:
  段 L に message_window（帯の開始〜終了。行だけの窓の style で色・画像が変わるところで分割）、
  段 L+1 に各行の text。元の L+1 以下の帯は 1 つ下げる（段の無い演出は先に 1 本ずつ別の段を付ける）。
  text の start＝帯の start+at、end＝次の行の at（最後は帯の end）。
  x＝窓x+padding、y＝窓y+padding+40、line_width＝幅−2×padding、color＝text_color、縁取り 0、align left、
  name_dy＝−(50+padding)、name_plate_color＝name_color。show_name が false なら話し手は空。
  wait が "click"（既定）なら本文の最後に <p>。本文中の「<」は <<、<w秒> はそのまま。
"""
import re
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
            if name in keys:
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


MESSAGE_DEFAULTS = {"x": 160.0, "y": 768.0, "width": 1600.0, "height": 240.0, "padding": 30.0,
                    "reveal_speed": 30.0, "color": "#101828e8", "border_color": "#c8d4e0ff",
                    "name_color": "#203048f0", "text_color": "#ffffffff", "radius": 12.0,
                    "show_name": True, "image": "", "slice": 24.0}
WINDOW_KEYS = ("color", "border_color", "image")
_WAIT_TAG = re.compile(r"<w([^<>]*)>")
_NUMBER = re.compile(r"^(\d+(\.\d*)?|\.\d+)$")


def _number(value):
    """JSON の数を、整数で書けるものは整数にして返す（200.0 → 200）。"""
    if isinstance(value, float) and value == int(value):
        return int(value)
    return value


def _body_with_pause(source, click):
    """旧本文を新しい本文へ。<w秒> は残し、そのほかの「<」は <<、click なら最後に <p>。"""
    out = []
    index = 0
    for match in _WAIT_TAG.finditer(source):
        out.append(source[index:match.start()].replace("<", "<<"))
        out.append(match.group(0) if _NUMBER.match(match.group(1)) else match.group(0).replace("<", "<<"))
        index = match.end()
    out.append(source[index:].replace("<", "<<"))
    return "".join(out) + ("<p>" if click else "")


def _assign_layers(tracks):
    """段の無い帯に段を付け、段の番号順（同じなら元の順）に並べる。"""
    def valid(track):
        value = track.get("layer")
        return isinstance(value, (int, float)) and not isinstance(value, bool) and value >= 1 and value == int(value)
    if all(valid(track) for track in tracks):
        pass
    elif not any(valid(track) for track in tracks):
        for index, track in enumerate(tracks):
            track["layer"] = index + 1
    else:
        top = max(int(track["layer"]) for track in tracks if valid(track))
        for track in tracks:
            if not valid(track):
                top += 1
                track["layer"] = top
    return sorted(tracks, key=lambda track: int(track["layer"]))


def _unique_id(wanted, used):
    name = wanted
    count = 2
    while name in used:
        name = "%s-%d" % (wanted, count)
        count += 1
    used.add(name)
    return name


def convert_message(track, used_ids):
    """message 帯 1 本を (窓の帯の一覧, text の帯の一覧) にする。"""
    props = dict(MESSAGE_DEFAULTS)
    if isinstance(track.get("properties"), dict):
        props.update(track["properties"])
    layer = int(track["layer"])
    start = float(track["start"])
    end = float(track["end"])
    rows = [row for row in track.get("lines", []) if isinstance(row, dict)]
    pad = float(props["padding"])
    texts = []
    styles = []
    for index, row in enumerate(rows):
        own = row.get("style") if isinstance(row.get("style"), dict) else {}
        style = dict(props)
        style.update(own)
        row_start = start + float(row.get("at", 0))
        row_end = start + float(rows[index + 1].get("at", 0)) if index + 1 < len(rows) else end
        speaker = row.get("speaker", "") if style["show_name"] else ""
        text_props = {
            "text": _body_with_pause(str(row.get("text", "")), row.get("wait", "click") == "click"),
            "x": _number(float(props["x"]) + pad), "y": _number(float(props["y"]) + pad + 40),
            "align": "left", "line_width": _number(float(props["width"]) - 2 * pad),
            "color": style["text_color"], "outline_color": "#000000ff", "outline_size": 0,
            "reveal_speed": _number(props["reveal_speed"]), "name_dy": _number(-(50 + pad)),
            "name_plate_color": style["name_color"]}
        item = {"id": _unique_id(str(row.get("id", "%s-%d" % (track["id"], index + 1))), used_ids),
                "layer": layer + 1, "kind": "text", "start": _number(row_start), "end": _number(row_end)}
        if speaker:
            item["speaker"] = speaker
        if row.get("voice"):
            item["voice"] = row["voice"]
        if row.get("expressions"):
            item["expressions"] = row["expressions"]
        item["properties"] = text_props
        texts.append(item)
        styles.append(tuple(style[name] for name in WINDOW_KEYS))
    # 窓：見た目（色・枠・画像）が変わる行の開始で分割する。
    cuts = [(start, styles[0] if styles else tuple(props[name] for name in WINDOW_KEYS))]
    for index in range(1, len(rows)):
        if styles[index] != cuts[-1][1]:
            cuts.append((texts[index]["start"], styles[index]))
    windows = []
    for index, (cut_start, style) in enumerate(cuts):
        cut_end = cuts[index + 1][0] if index + 1 < len(cuts) else end
        window_props = {"x": _number(props["x"]), "y": _number(props["y"]),
                        "width": _number(props["width"]), "height": _number(props["height"]),
                        "radius": _number(props["radius"]), "color": style[0],
                        "border_color": style[1], "image": style[2], "slice": _number(props["slice"])}
        wanted = str(track["id"]) if index == 0 else "%s-w%d" % (track["id"], index + 1)
        windows.append({"id": _unique_id(wanted, used_ids), "layer": layer, "kind": "message_window",
                        "start": _number(cut_start), "end": _number(cut_end), "properties": window_props})
    return windows, texts


def convert_shot(shot):
    """演出の帯の一覧を新しい形にした新しい辞書と、変換した帯の数を返す。"""
    tracks = [dict(track) if isinstance(track, dict) else track for track in shot["tracks"]]
    count = 0
    for index, track in enumerate(tracks):
        if isinstance(track, dict) and track.get("kind") == "caption":
            tracks[index] = convert_caption(track)
            count += 1
    messages = [track for track in tracks if isinstance(track, dict) and track.get("kind") == "message"]
    if messages:
        tracks = _assign_layers(tracks)
        used_ids = {str(track.get("id")) for track in tracks if isinstance(track, dict)}
        for track in [t for t in tracks if isinstance(t, dict) and t.get("kind") == "message"]:
            layer = int(track["layer"])
            used_ids.discard(str(track.get("id")))
            windows, texts = convert_message(track, used_ids)
            position = tracks.index(track)
            for other in tracks:
                if isinstance(other, dict) and other is not track and int(other["layer"]) > layer:
                    other["layer"] = int(other["layer"]) + 1
            tracks[position:position + 1] = windows + texts
            count += 1
        tracks.sort(key=lambda track: int(track["layer"]))
    result = {name: (tracks if name == "tracks" else value) for name, value in shot.items()}
    return result, count


def convert_deep(value):
    """値の中の演出を入れ子も含めて変換し、(新しい値, 変換数) を返す。"""
    if isinstance(value, dict):
        total = 0
        result = {}
        if isinstance(value.get("tracks"), list):
            value, total = convert_shot(value)
        for name, child in value.items():
            result[name], count = convert_deep(child)
            total += count
        return result, total
    if isinstance(value, list):
        total = 0
        result = []
        for child in value:
            item, count = convert_deep(child)
            result.append(item)
            total += count
        return result, total
    return value, 0


def _has_message(shot):
    return any(isinstance(track, dict) and track.get("kind") == "message" for track in shot["tracks"])


def _indent_unit(source):
    """字下げの 1 段分（空白かタブ）を 2 行目以降から読む。"""
    for line in source.split("\n")[1:]:
        stripped = line.lstrip(" \t")
        if stripped and len(stripped) != len(line):
            lead = line[:len(line) - len(stripped)]
            return "\t" if lead.startswith("\t") else lead
    return "  "


def _line_base(source, start):
    """start の行の字下げ（空白かタブ）を返す。"""
    line_start = source.rfind("\n", 0, start) + 1
    lead = source[line_start:start]
    return lead if not lead.strip() else lead[:len(lead) - len(lead.lstrip(" \t"))]


def _collect_edits(value, spans, source, unit, label, edits):
    """変換する場所を (開始, 終了, 新しい文字列) で集める。message を持つ演出は演出ごと置き換える。"""
    if isinstance(value, dict):
        if isinstance(value.get("tracks"), list):
            if _has_message(value):
                try:
                    converted, count = convert_deep(value)
                except ConversionError as error:
                    raise ConversionError("%s：%s" % (label, error))
                start, end = spans[id(value)]
                text = json.dumps(converted, indent=unit, ensure_ascii=False)
                edits.append((start, end, text.replace("\n", "\n" + _line_base(source, start)), count))
                return
            for track in value["tracks"]:
                if not isinstance(track, dict) or track.get("kind") != "caption":
                    continue
                try:
                    converted = convert_caption(track)
                except ConversionError as error:
                    raise ConversionError("%s：帯「%s」：%s" % (label, track.get("id", "?"), error))
                start, end = spans[id(track)]
                text = json.dumps(converted, indent=unit, ensure_ascii=False)
                edits.append((start, end, text.replace("\n", "\n" + _line_base(source, start)), 1))
        for child in value.values():
            _collect_edits(child, spans, source, unit, label, edits)
    elif isinstance(value, list):
        for child in value:
            _collect_edits(child, spans, source, unit, label, edits)


def convert_text(source, label="<text>"):
    """ファイルの文字列を変換して (新しい文字列, 変換した帯の数) を返す。"""
    data, spans = _parse_with_spans(source)
    unit = _indent_unit(source)
    edits = []
    _collect_edits(data, spans, source, unit, label, edits)
    count = 0
    for start, end, text, number in sorted(edits, reverse=True):
        source = source[:start] + text + source[end:]
        count += number
    return source, count


def main(argv=None):
    parser = argparse.ArgumentParser(description="演出の caption・message 帯を text・窓の物へ変換する")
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
        if '"caption"' not in source and '"message"' not in source:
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
        print("%s：旧形式の帯 %d 本" % (os.path.relpath(path, ROOT), count))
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
