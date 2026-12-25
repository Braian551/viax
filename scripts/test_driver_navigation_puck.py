"""Comprueba el GLB generado sin compilar la aplicación."""
import json
import math
import struct
import unittest

from generate_driver_navigation_puck import MODEL, build_glb, rounded_outline, surfaces


class NavigationPuckTest(unittest.TestCase):
    def test_asset_is_reproducible(self):
        self.assertEqual(MODEL.read_bytes(), build_glb())

    def test_glb_structure(self):
        data = MODEL.read_bytes()
        magic, version, size = struct.unpack_from("<4sII", data)
        self.assertEqual((magic, version, size), (b"glTF", 2, len(data)))
        length, kind = struct.unpack_from("<I4s", data, 12)
        self.assertEqual(kind, b"JSON")
        doc = json.loads(data[20:20+length])
        binary_length, binary_kind = struct.unpack_from("<I4s", data, 20+length)
        self.assertEqual(binary_kind, b"BIN\0")
        self.assertEqual(binary_length, len(data)-28-length)
        self.assertLessEqual(doc["buffers"][0]["byteLength"], binary_length)
        for view in doc["bufferViews"]:
            self.assertEqual(view["byteOffset"] % 4, 0)
            self.assertLessEqual(view["byteOffset"]+view["byteLength"], binary_length)
        for primitive in doc["meshes"][0]["primitives"]:
            attrs = primitive["attributes"]
            self.assertEqual(doc["accessors"][attrs["POSITION"]]["count"],
                             doc["accessors"][attrs["NORMAL"]]["count"])
            position = doc["accessors"][attrs["POSITION"]]
            view = doc["bufferViews"][position["bufferView"]]
            start = 28 + length + view["byteOffset"]
            vertices = list(struct.iter_unpack("<fff", data[start:start+view["byteLength"]]))
            for axis in range(3):
                self.assertEqual(position["min"][axis], min(v[axis] for v in vertices))
                self.assertEqual(position["max"][axis], max(v[axis] for v in vertices))
        self.assertIn("TEXCOORD_0", doc["meshes"][0]["primitives"][2]["attributes"])
        self.assertEqual(doc["images"][0]["mimeType"], "image/png")
        self.assertEqual(doc["materials"][2]["pbrMetallicRoughness"]["baseColorTexture"]["index"], 0)

    def test_geometry(self):
        outline = rounded_outline()
        area = sum(a[0]*b[1]-b[0]*a[1] for a, b in zip(outline, outline[1:]+outline[:1]))
        self.assertGreater(area, 0)
        for surface in surfaces():
            self.assertTrue(all(math.isfinite(x) for v in surface["vertices"] for x in v))
            for n in surface["normals"]:
                self.assertAlmostEqual(sum(x*x for x in n), 1, places=5)
            for face in surface["faces"]:
                self.assertTrue(all(0 <= i < len(surface["vertices"]) for i in face))
        top = surfaces()[2]
        self.assertTrue(all(n[1] > 0 for n in top["normals"]))


if __name__ == "__main__":
    unittest.main()
