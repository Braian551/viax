#!/usr/bin/env python3
"""Genera el indicador de navegación de VIAX en GLB, sin dependencias externas."""

import argparse
import json
import math
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / "assets/models/driver_navigation_puck.glb"


def rounded_outline():
    # Coordenadas locales (derecha, adelante). Los cortes redondean cada esquina.
    corners = [(0, .50), (-.44, -.36), (0, -.23), (.44, -.36)]
    cuts = [.28, .19, .10, .19]
    points = []
    for i, corner in enumerate(corners):
        previous, following = corners[i - 1], corners[(i + 1) % len(corners)]

        def toward(other):
            dx, dy = other[0] - corner[0], other[1] - corner[1]
            length = math.hypot(dx, dy)
            return (corner[0] + dx * cuts[i] / length,
                    corner[1] + dy * cuts[i] / length)

        start, end = toward(previous), toward(following)
        for step in range(9):
            t = step / 8
            points.append(tuple((1-t)**2 * start[j] + 2*(1-t)*t * corner[j]
                                + t*t * end[j] for j in range(2)))
    return points


def linear(value):
    value /= 255
    return value / 12.92 if value <= .04045 else ((value + .055) / 1.055)**2.4


def blue_rgb(u, v):
    t = max(0, min(1, .50 + .60*v - .28*u))
    low, high = (25, 118, 210), (66, 165, 255)
    return [low[i] + (high[i] - low[i])*t for i in range(3)]


def blue_color(u, v):
    return [linear(c) for c in blue_rgb(u, v)] + [1]


def blue_texture(size=64):
    # Una textura integrada conserva el degradado en los renderizadores de Mapbox.
    def chunk(kind, content):
        return (struct.pack(">I", len(content)) + kind + content +
                struct.pack(">I", zlib.crc32(kind + content) & 0xffffffff))

    rows = bytearray()
    for y in range(size):
        rows.append(0)
        for x in range(size):
            rows.extend(round(c) for c in blue_rgb(x/(size-1)-.5, .5-y/(size-1)))
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def position(u, v, height):
    # glTF usa Y como eje vertical. El frente apunta a +X antes de girar en Mapbox.
    return (v, height, u)


def make_surface(outline, rings, material, colored=False, cap=False):
    vertices, colors, faces = [], [], []
    count = len(outline)
    for scale, height in rings:
        for u, v in outline:
            u, v = u*scale, v*scale
            vertices.append(position(u, v, height))
            if colored:
                colors.append(blue_color(u, v))
    for ring in range(len(rings) - 1):
        for i in range(count):
            a, b = ring*count + i, ring*count + (i+1) % count
            c, d = a+count, b+count
            faces.extend([(a, b, c), (b, d, c)])
    if cap:
        center = len(vertices)
        vertices.append(position(0, -.025, rings[-1][1]))
        if colored:
            colors.append(blue_color(0, -.025))
        last = (len(rings)-1)*count
        faces.extend((last+i, last+(i+1) % count, center) for i in range(count))

    normals = [[0., 0., 0.] for _ in vertices]
    for a, b, c in faces:
        x = [vertices[b][j]-vertices[a][j] for j in range(3)]
        y = [vertices[c][j]-vertices[a][j] for j in range(3)]
        n = (x[1]*y[2]-x[2]*y[1], x[2]*y[0]-x[0]*y[2], x[0]*y[1]-x[1]*y[0])
        for index in (a, b, c):
            for j in range(3):
                normals[index][j] += n[j]
    for n in normals:
        length = math.sqrt(sum(v*v for v in n)) or 1
        for j in range(3):
            n[j] /= length
    return dict(vertices=vertices, normals=normals, colors=colors, faces=faces, material=material)


def surfaces(contact_shadow=False):
    outline = rounded_outline()
    # Las superficies independientes conservan la separación de materiales.
    result = [
        make_surface(outline, [(.94, .012), (.985, .025), (1, .045),
                              (1, .125), (.985, .148)], 0),
        make_surface(outline, [(.985, .148), (.955, .165), (.91, .172),
                              (.84, .172)], 1),
        make_surface(outline, [(.84, .172), (.825, .176), (.81, .181),
                              (.79, .183)], 2, colored=True, cap=True),
        make_surface(outline, [(.001, .012), (.94, .012)], 0),
    ]
    if contact_shadow:
        # La huella viaja y gira con el indicador dentro del mismo modelo.
        shadow = make_surface(outline, [(1.14, .006)], 3, cap=True)
        shadow["vertices"] = [(x + .025, y, z - .025)
                              for x, y, z in shadow["vertices"]]
        result.append(shadow)
    return result


def build_glb(contact_shadow=False):
    data = bytearray()
    views, accessors, primitives = [], [], []

    def accessor(values, fmt, kind, component, target, bounds=False):
        while len(data) % 4:
            data.append(0)
        offset = len(data)
        for value in values:
            data.extend(struct.pack("<" + fmt, *value))
        views.append(dict(buffer=0, byteOffset=offset, byteLength=len(data)-offset, target=target))
        entry = dict(bufferView=len(views)-1, componentType=component, count=len(values), type=kind)
        if bounds:
            # Los límites deben corresponder a los valores float32 escritos en el GLB.
            stored = list(struct.iter_unpack("<" + fmt, data[offset:]))
            entry["min"] = [min(v[j] for v in stored) for j in range(len(stored[0]))]
            entry["max"] = [max(v[j] for v in stored) for j in range(len(stored[0]))]
        accessors.append(entry)
        return len(accessors)-1

    for surface in surfaces(contact_shadow):
        attrs = {
            "POSITION": accessor(surface["vertices"], "fff", "VEC3", 5126, 34962, True),
            "NORMAL": accessor(surface["normals"], "fff", "VEC3", 5126, 34962),
        }
        if surface["colors"]:
            # Coordenadas planas del material superior, con origen en la esquina superior izquierda.
            uv = [(u + .5, .5 - v) for v, h, u in surface["vertices"]]
            attrs["TEXCOORD_0"] = accessor(uv, "ff", "VEC2", 5126, 34962)
        indices = [(i,) for face in surface["faces"] for i in face]
        index = accessor(indices, "H", "SCALAR", 5123, 34963)
        primitives.append(dict(attributes=attrs, indices=index, material=surface["material"]))

    while len(data) % 4:
        data.append(0)
    texture = blue_texture()
    views.append(dict(buffer=0, byteOffset=len(data), byteLength=len(texture)))
    data.extend(texture)
    image_view = len(views)-1

    def material(name, color, roughness):
        return dict(name=name, pbrMetallicRoughness=dict(
            baseColorFactor=color, metallicFactor=0, roughnessFactor=roughness))

    blue_material = material("Azul VIAX", [1, 1, 1, 1], .48)
    blue_material["pbrMetallicRoughness"]["baseColorTexture"] = dict(index=0)

    materials = [
        material("Base blanca gris clara", [.72, .77, .83, 1], .72),
        material("Contorno blanco", [.96, .97, .99, 1], .55),
        blue_material,
    ]
    if contact_shadow:
        shadow_material = material("Sombra de contacto", [.015, .022, .035, .30], 1)
        shadow_material.update(alphaMode="BLEND", doubleSided=True)
        materials.append(shadow_material)

    document = dict(
        asset=dict(version="2.0", generator="VIAX navigation puck generator"),
        scene=0, scenes=[dict(nodes=[0])], nodes=[dict(mesh=0, name="VIAX Navigation Puck")],
        meshes=[dict(primitives=primitives)],
        materials=materials,
        images=[dict(bufferView=image_view, mimeType="image/png")],
        textures=[dict(source=0, sampler=0)],
        samplers=[dict(magFilter=9729, minFilter=9729, wrapS=33071, wrapT=33071)],
        buffers=[dict(byteLength=len(data))], bufferViews=views, accessors=accessors,
    )
    json_bytes = json.dumps(document, separators=(",", ":")).encode()
    json_bytes += b" " * (-len(json_bytes) % 4)
    data.extend(b"\0" * (-len(data) % 4))
    total = 12 + 8 + len(json_bytes) + 8 + len(data)
    return (struct.pack("<4sII", b"glTF", 2, total) +
            struct.pack("<I4s", len(json_bytes), b"JSON") + json_bytes +
            struct.pack("<I4s", len(data), b"BIN\0") + data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Comprueba que el GLB coincide con la fuente")
    parser.add_argument("--contact-shadow", action="store_true",
                        help="Genera el indicador con sombra de contacto integrada")
    args = parser.parse_args()
    target = MODEL.with_name("driver_navigation_puck_contact.glb") if args.contact_shadow else MODEL
    result = build_glb(args.contact_shadow)
    if args.check:
        if not target.exists() or target.read_bytes() != result:
            raise SystemExit("El GLB no coincide con el generador")
        print("GLB reproducible")
    else:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(result)
        print(f"{target} ({len(result)} bytes)")


if __name__ == "__main__":
    main()
