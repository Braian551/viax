#!/usr/bin/env python3
"""Renderiza una vista comparativa local del modelo, sin iniciar Flutter o Mapbox."""
import math
from pathlib import Path
import struct
import zlib

from generate_driver_navigation_puck import surfaces

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "docs/conductor/navigation-puck-preview.png"
COLORS = [(.72, .77, .83), (.96, .97, .99), (1, 1, 1)]
DIGITS = {
    "0": "01110100011001110101110011000101110",
    "2": "01110100010000100010001000100011111",
    "3": "11110000010000101110000010000111110",
    "4": "00010001100101010010111110001000010",
    "5": "11111100001111000001000011000101110",
    "6": "00110010001000011110100011000101110",
    "°": "01100100100110000000000000000000000",
}


def srgb(x):
    x = max(0, min(1, x))
    return int(255 * (12.92*x if x <= .0031308 else 1.055*x**(1/2.4)-.055) + .5)


def render(pitch, dark, width=520, height=420):
    angle = math.radians(pitch)
    co, si = math.cos(angle), math.sin(angle)
    bg = bytearray(width * height * 3)
    depth = [float("inf")] * (width * height)
    # Fondo esquemático y sombra ambiental para comparar la silueta.
    ground = (40, 50, 57) if dark else (219, 231, 218)
    road = (60, 68, 78) if dark else (241, 241, 241)
    edge = (50, 60, 68) if dark else (207, 211, 209)
    for y in range(height):
        for x in range(width):
            distance = abs((x-width*.5) + (y-height*.5)*1.25)
            base = road if distance < width*.19 else edge if distance < width*.205 else ground
            shadow = .25 * math.exp(-(((x-width*.5)/(width*.25))**2 +
                                      ((y-height*.56)/(height*.15))**2)*2)
            offset = (y*width+x)*3
            bg[offset:offset+3] = bytes(int(c*(1-shadow)) for c in base)

    def project(p):
        v, h, u = p
        d = 4 + v*si - h*co
        factor = 4/d
        return (width*.5 + u*width*.62*factor,
                height*.48 + (-v*co-h*si)*width*.62*factor, d)

    light = (.25, .92, -.30)
    for surface in surfaces():
        points = [project(p) for p in surface["vertices"]]
        normals = surface["normals"]
        colors = surface["colors"]
        for ia, ib, ic in surface["faces"]:
            a, b, c = points[ia], points[ib], points[ic]
            area = (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
            if abs(area) < 1e-8:
                continue
            xmin, xmax = max(0, int(min(a[0], b[0], c[0]))), min(width-1, int(max(a[0], b[0], c[0]))+1)
            ymin, ymax = max(0, int(min(a[1], b[1], c[1]))), min(height-1, int(max(a[1], b[1], c[1]))+1)
            for y in range(ymin, ymax+1):
                for x in range(xmin, xmax+1):
                    px, py = x+.5-a[0], y+.5-a[1]
                    wb = (px*(c[1]-a[1])-py*(c[0]-a[0]))/area
                    wc = ((b[0]-a[0])*py-(b[1]-a[1])*px)/area
                    wa = 1-wb-wc
                    if min(wa, wb, wc) < 0:
                        continue
                    z = wa*a[2]+wb*b[2]+wc*c[2]
                    index = y*width+x
                    if z >= depth[index]:
                        continue
                    depth[index] = z
                    weights = (wa, wb, wc)
                    ids = (ia, ib, ic)
                    normal = [sum(w*normals[i][j] for w, i in zip(weights, ids)) for j in range(3)]
                    length = math.sqrt(sum(n*n for n in normal)) or 1
                    diffuse = max(0, sum(normal[j]*light[j] for j in range(3))/length)
                    shade = .67 + .39*diffuse
                    color = ([sum(w*colors[i][j] for w, i in zip(weights, ids)) for j in range(3)]
                             if colors else COLORS[surface["material"]])
                    bg[index*3:index*3+3] = bytes(srgb(v*shade) for v in color)
    return bg


def png(width, height, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind+data) & 0xffffffff)
    rows = b"".join(b"\0" + pixels[y*width*3:(y+1)*width*3] for y in range(height))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def main():
    tile_w, tile_h, label_h = 260, 210, 23
    width, height = tile_w*5, (tile_h+label_h)*2
    sheet = bytearray([25, 30, 36] * (width*height))
    for row, dark in enumerate((False, True)):
        for col, pitch in enumerate((0, 30, 45, 55, 65)):
            source = render(pitch, dark)
            ox, oy = col*tile_w, row*(tile_h+label_h)+label_h
            for y in range(tile_h):
                for x in range(tile_w):
                    for channel in range(3):
                        i = ((2*y)*tile_w*2+2*x)*3+channel
                        value = (source[i]+source[i+3]+source[i+tile_w*6]+source[i+tile_w*6+3])//4
                        sheet[((oy+y)*width+ox+x)*3+channel] = value
            label = str(pitch)+"°"
            for k, char in enumerate(label):
                for index, bit in enumerate(DIGITS[char]):
                    if bit == "1":
                        for dy in range(2):
                            for dx in range(2):
                                x = ox+10+k*13+(index % 5)*2+dx
                                y = oy-label_h+4+(index//5)*2+dy
                                sheet[(y*width+x)*3:(y*width+x)*3+3] = b"\xe4\xeb\xf2"
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_bytes(png(width, height, sheet))
    print(OUTPUT)


if __name__ == "__main__":
    main()
