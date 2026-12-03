"""隔離検証用の火・煙・閃光と、対応する画像を作る。"""
import math
import struct
import sys
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path


def png_chunk(kind, payload):
    return struct.pack(">I", len(payload)) + kind + payload + struct.pack(">I", zlib.crc32(kind + payload))


def write_texture(path, color, shape):
    size = 48
    rows = bytearray()
    for y in range(size):
        rows.append(0)
        for x in range(size):
            dx = abs((x + 0.5) / (size / 2) - 1)
            dy = abs((y + 0.5) / (size / 2) - 1)
            dist = dx + dy if shape == "flash" else math.hypot(dx, dy)
            alpha = max(0.0, 1.0 - dist)
            if shape == "smoke":
                alpha *= 0.58 * (0.8 + 0.2 * math.cos(9 * dx + 7 * dy))
            rows.extend((*color, round(255 * alpha)))
    header = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    image = b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", header) + png_chunk(b"IDAT", zlib.compress(rows))
    path.write_bytes(image + png_chunk(b"IEND", b""))


def add(parent, name, value=None):
    element = ET.SubElement(parent, name)
    if value is not None:
        element.text = str(value)
    return element


def random_value(parent, name, center, spread=0):
    value = add(parent, name)
    add(value, "Center", center)
    add(value, "Min", center - spread)
    add(value, "Max", center + spread)


def make_effect(root, name, color, count, lifetime, interval, speed, size):
    write_texture(root / "textures" / f"{name}.png", color, name)
    project = ET.Element("EffekseerProject")
    add(project, "ToolVersion", "1.80.5")
    add(project, "Version", 3)
    add(project, "StartFrame", 0)
    add(project, "EndFrame", 150)
    add(project, "IsLoop", "False")
    add(add(project, "Global"), "RandomSeed", 237265)
    node = add(add(add(project, "Root"), "Children"), "Node")
    add(node, "Name", name)
    add(node, "IsRendered", "True")
    common = add(node, "CommonValues")
    generation = add(common, "MaxGeneration")
    add(generation, "Value", count)
    add(generation, "Infinite", "False")
    random_value(common, "Life", lifetime)
    random_value(common, "GenerationTime", interval)
    location = add(node, "LocationValues")
    add(location, "Type", 1)
    velocity = add(add(location, "PVA"), "Velocity")
    random_value(velocity, "X", 0, 0.45 if name != "flash" else 0)
    random_value(velocity, "Y", speed, 0.18 if name != "flash" else 0)
    scaling = add(node, "ScalingValues")
    add(scaling, "Type", 0)
    scale = add(add(scaling, "Fixed"), "Scale")
    for axis in "XYZ":
        add(scale, axis, size)
    render = add(node, "RendererCommonValues")
    add(render, "ColorTexture", f"textures/{name}.png")
    add(add(node, "DrawingValues"), "Type", 2)
    ET.indent(project, space="  ")
    ET.ElementTree(project).write(root / f"{name}.efkproj", encoding="utf-8", xml_declaration=True)


def main():
    output = Path(sys.argv[1])
    (output / "textures").mkdir(parents=True, exist_ok=True)
    make_effect(output, "fire", (255, 112, 27), 24, 41, 3, -0.56, 33)
    make_effect(output, "smoke", (150, 168, 181), 18, 72, 5, -0.44, 47)
    make_effect(output, "flash", (255, 233, 166), 1, 15, 1, 0, 92)


if __name__ == "__main__":
    main()
