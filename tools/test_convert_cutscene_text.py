#!/usr/bin/env python3
"""tools/convert_cutscene_text.py の試験（標準ライブラリだけ。python3 -I で動かす）。"""
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import convert_cutscene_text as tool  # noqa: E402


def convert(data, indent=2):
    return tool.convert_text(json.dumps(data, indent=indent, ensure_ascii=False))


class ConvertRules(unittest.TestCase):
    def test_kind_becomes_text_and_align_center(self):
        out, n = convert({"tracks": [{"id": "a", "kind": "caption", "start": 0, "end": 1,
                                      "properties": {"text": "あ", "x": 5}}]})
        track = json.loads(out)["tracks"][0]
        self.assertEqual(n, 1)
        self.assertEqual(track["kind"], "text")
        self.assertEqual(track["properties"]["align"], "center")
        self.assertEqual(track["properties"]["text"], "あ")
        self.assertEqual(track["properties"]["x"], 5)

    def test_speaker_moves_to_track(self):
        out, _ = convert({"tracks": [{"id": "a", "kind": "caption",
                                      "properties": {"text": "あ", "speaker": "ミオ"}}]})
        track = json.loads(out)["tracks"][0]
        self.assertEqual(track["speaker"], "ミオ")
        self.assertNotIn("speaker", track["properties"])

    def test_existing_align_is_kept(self):
        out, _ = convert({"tracks": [{"id": "a", "kind": "caption", "properties": {"align": "left"}}]})
        self.assertEqual(json.loads(out)["tracks"][0]["properties"]["align"], "left")

    def test_missing_properties_get_align(self):
        out, _ = convert({"tracks": [{"id": "a", "kind": "caption"}]})
        self.assertEqual(json.loads(out)["tracks"][0]["properties"], {"align": "center"})

    def test_other_keys_and_order_are_kept(self):
        track = {"id": "a", "layer": 3, "kind": "caption", "start": 0, "end": 1,
                 "keys": {"x": [[0, 1], [1, 2]]}, "properties": {"text": "あ"}}
        out, _ = convert({"tracks": [track]})
        result = json.loads(out)["tracks"][0]
        self.assertEqual(list(result), ["id", "layer", "kind", "start", "end", "keys", "properties"])
        self.assertEqual(result["keys"], track["keys"])

    def test_nested_shot_and_other_kinds(self):
        data = {"events": [{"nodes": [{"shot": {"tracks": [
            {"id": "b", "kind": "background"}, {"id": "c", "kind": "caption"}]}}]}]}
        out, n = convert(data)
        tracks = json.loads(out)["events"][0]["nodes"][0]["shot"]["tracks"]
        self.assertEqual(n, 1)
        self.assertEqual([t["kind"] for t in tracks], ["background", "text"])

    def test_second_run_changes_nothing(self):
        once, _ = convert({"tracks": [{"id": "a", "kind": "caption", "properties": {"text": "あ"}}], "x": [1, 2]})
        twice, n = tool.convert_text(once)
        self.assertEqual(n, 0)
        self.assertEqual(once, twice)

    def test_untouched_lines_stay_byte_identical(self):
        source = '{\n  "a": [1,   2],\n  "tracks": [\n    {"id": "a", "kind": "caption"}\n  ]\n}\n'
        out, _ = tool.convert_text(source)
        self.assertTrue(out.startswith('{\n  "a": [1,   2],\n  "tracks": [\n    '))
        self.assertTrue(out.endswith("\n  ]\n}\n"))

    def test_keyed_text_speaker_reveal_speed_fail(self):
        for name in ("text", "speaker", "reveal_speed"):
            with self.subTest(name=name):
                data = {"tracks": [{"id": "keyed", "kind": "caption", "keys": {name: [[0.5, "x"]]}}]}
                with self.assertRaises(tool.ConversionError) as caught:
                    tool.convert_text(json.dumps(data), "a.json")
                self.assertIn("keyed", str(caught.exception))
                self.assertIn("a.json", str(caught.exception))

    def test_keyed_file_is_not_rewritten(self):
        data = {"tracks": [{"id": "ok", "kind": "caption"},
                           {"id": "keyed", "kind": "caption", "keys": {"text": [[1, "x"]]}}]}
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "k.json")
            text = json.dumps(data)
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(text)
            self.assertEqual(tool.main(["--write", path]), 2)
            with open(path, encoding="utf-8") as handle:
                self.assertEqual(handle.read(), text)

    def test_check_and_write_exit_codes(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "c.json")
            with open(path, "w", encoding="utf-8") as handle:
                json.dump({"tracks": [{"id": "a", "kind": "caption"}]}, handle)
            self.assertEqual(tool.main(["--check", path]), 1)
            self.assertEqual(tool.main(["--write", path]), 0)
            self.assertEqual(tool.main(["--check", path]), 0)


def message_band(**extra):
    band = {"id": "m", "layer": 2, "kind": "message", "start": 1, "end": 20,
            "properties": {"x": 100, "y": 700, "width": 1000, "height": 200, "padding": 20, "reveal_speed": 10,
                           "text_color": "#ff0000ff", "name_color": "#00ff00ff"},
            "lines": [{"id": "l1", "at": 0, "speaker": "ミオ", "text": "おはよう<w0.5>ね", "voice": "v.ogg",
                       "expressions": {"p": "smile"}, "wait": "click"},
                      {"id": "l2", "at": 5, "speaker": "ミオ", "text": "<p>と<<", "wait": "none"}]}
    band.update(extra)
    return band


class MessageRules(unittest.TestCase):
    def tracks(self, band, others=()):
        out, n = convert({"tracks": [{"id": "bg", "layer": 1, "kind": "background"}, band, *others]})
        return json.loads(out)["tracks"], n

    def test_window_and_texts_on_adjacent_layers(self):
        tracks, n = self.tracks(message_band(), [{"id": "fx", "layer": 3, "kind": "effect"}])
        self.assertEqual(n, 1)
        self.assertEqual([(t["id"], t["kind"], t["layer"]) for t in tracks],
                         [("bg", "background", 1), ("m", "message_window", 2), ("l1", "text", 3),
                          ("l2", "text", 3), ("fx", "effect", 4)])

    def test_time_and_geometry(self):
        tracks, _ = self.tracks(message_band())
        window, first, second = tracks[1:4]
        self.assertEqual((window["start"], window["end"]), (1, 20))
        self.assertEqual((first["start"], first["end"]), (1, 6))
        self.assertEqual((second["start"], second["end"]), (6, 20))
        props = first["properties"]
        self.assertEqual((props["x"], props["y"], props["line_width"]), (120, 760, 960))
        self.assertEqual((props["align"], props["color"], props["outline_size"]), ("left", "#ff0000ff", 0))
        self.assertEqual((props["name_dy"], props["name_plate_color"], props["reveal_speed"]), (-70, "#00ff00ff", 10))
        self.assertEqual(window["properties"]["width"], 1000)

    def test_speaker_voice_expressions(self):
        tracks, _ = self.tracks(message_band())
        first = tracks[2]
        self.assertEqual((first["speaker"], first["voice"], first["expressions"]), ("ミオ", "v.ogg", {"p": "smile"}))
        self.assertNotIn("voice", tracks[3])

    def test_click_adds_pause_and_escapes(self):
        tracks, _ = self.tracks(message_band())
        self.assertEqual(tracks[2]["properties"]["text"], "おはよう<w0.5>ね<p>")
        self.assertEqual(tracks[3]["properties"]["text"], "<<p>と<<<<")

    def test_show_name_false_clears_speaker(self):
        band = message_band()
        band["properties"]["show_name"] = False
        tracks, _ = self.tracks(band)
        self.assertNotIn("speaker", tracks[2])

    def test_line_style_splits_window(self):
        band = message_band()
        band["lines"][1]["style"] = {"color": "#112233ff", "text_color": "#0000ffff", "show_name": False}
        tracks, _ = self.tracks(band)
        windows = [t for t in tracks if t["kind"] == "message_window"]
        self.assertEqual([(w["start"], w["end"], w["properties"]["color"]) for w in windows],
                         [(1, 6, "#101828e8"), (6, 20, "#112233ff")])
        second = [t for t in tracks if t["id"] == "l2"][0]
        self.assertEqual(second["properties"]["color"], "#0000ffff")
        self.assertNotIn("speaker", second)

    def test_unlayered_shot_gets_layers(self):
        data = {"tracks": [{"id": "bg", "kind": "background"}, message_band(layer=None), {"id": "fx", "kind": "effect"}]}
        del data["tracks"][1]["layer"]
        out, _ = convert(data)
        tracks = json.loads(out)["tracks"]
        self.assertEqual([t["layer"] for t in tracks], [1, 2, 3, 3, 4])

    def test_second_run_changes_nothing(self):
        out, _ = convert({"tracks": [message_band()]})
        again, n = tool.convert_text(out)
        self.assertEqual((n, again), (0, out))

    def test_nested_shot(self):
        out, n = convert({"events": [{"shot": {"tracks": [message_band()]}}]})
        self.assertEqual(n, 1)
        kinds = [t["kind"] for t in json.loads(out)["events"][0]["shot"]["tracks"]]
        self.assertEqual(kinds, ["message_window", "text", "text"])


if __name__ == "__main__":
    unittest.main()
