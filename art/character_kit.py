"""
Builds the Threes character kit: the low-poly pieces every animal is put together from.

    python3 art/character_kit.py out/threes_character_kit.glb

Head, four pairs of ears (cat, fox, bunny, bear), Torso, Arm, Leg and four tails. The
painted pieces (head, ears, torso) each come as a front and a back half: see `halves`. Arm and Leg are used on both sides, and every animal shares the one Head,
so one set of painted faces fits them all. Every piece is faceted on purpose: eyes,
mouths, fur patterns and clothes are pictures laid over it (see character_textures.py),
not more geometry.

A picture goes on as a Decal, and Roblox lays a Decal over one face of a mesh's
bounding box, not by the mesh's own UV layout. So what matters to the pictures is each
piece's box, which `bounds()` gives; the UVs written here are a plain front projection,
kept only so the meshes are complete.

Space while building: x to the animal's left, y backwards (the face looks down -y),
z up, in studs, each piece about its own joint. The file is written y-up with the
face looking down +z, as glTF expects, which Roblox brings in as a part's Front.
"""

import json
import math
import struct
import sys

import numpy as np

# Where each piece's joint sits in a standing animal (the same space, feet at z = 0).
JOINTS = {
    "Torso": (0.0, 0.0, 1.55),
    "Head": (0.0, 0.0, 2.3),
    "Ears": (0.0, 0.0, 2.3),
    "Arm": (0.74, 0.0, 2.02),
    "Leg": (0.36, 0.0, 0.96),
    "Tail": (0.0, 0.5, 1.2),
}


def icosphere(subdivisions):
    t = (1 + 5**0.5) / 2
    verts = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t),
             (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    verts = [np.array(v, dtype=float) / np.linalg.norm(v) for v in verts]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4),
             (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8),
             (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(subdivisions):
        cache, split = {}, []

        def middle(a, b):
            key = (min(a, b), max(a, b))
            if key not in cache:
                m = verts[a] + verts[b]
                verts.append(m / np.linalg.norm(m))
                cache[key] = len(verts) - 1
            return cache[key]

        for a, b, c in faces:
            ab, bc, ca = middle(a, b), middle(b, c), middle(c, a)
            split += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        faces = split
    return [np.array([verts[i] for i in face]) for face in faces]


def outward(triangle, inside):
    normal = np.cross(triangle[1] - triangle[0], triangle[2] - triangle[0])
    if np.dot(normal, triangle.mean(axis=0) - inside) < 0:
        return triangle[[0, 2, 1]]
    return triangle


def blob(centre, radii, subdivisions=2, shape=None):
    """A faceted ball, squashed to `radii` and optionally bent by `shape`."""
    centre, radii = np.array(centre, dtype=float), np.array(radii, dtype=float)
    out = []
    for triangle in icosphere(subdivisions):
        points = np.array([shape(p.copy()) if shape else p for p in triangle])
        out.append(outward(points * radii + centre, centre))
    return out


def rotation(axis, angle):
    c, s = math.cos(angle), math.sin(angle)
    if axis == "x":
        return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def spike(base, half, height, top=0.0, tilt=0.0, lean=0.0):
    """A four-sided ear standing on `base`: a point, or cut flat when `top` > 0."""
    turn = rotation("y", tilt) @ rotation("x", lean)
    base = np.array(base, dtype=float)
    ring = [np.array([sx * half[0], sy * half[1], 0.0]) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    low = [base + turn @ p for p in ring]
    inside = base + turn @ np.array([0, 0, height * 0.4])
    out = []
    if top > 0:
        high = [base + turn @ (p * top + np.array([0, 0, height])) for p in ring]
        for i in range(4):
            j = (i + 1) % 4
            out += [np.array([low[i], low[j], high[j]]), np.array([low[i], high[j], high[i]])]
        out += [np.array([high[0], high[1], high[2]]), np.array([high[0], high[2], high[3]])]
    else:
        apex = base + turn @ np.array([0, 0, height])
        for i in range(4):
            out.append(np.array([low[i], low[(i + 1) % 4], apex]))
    return [outward(t, inside) for t in out]


def tube(rings, segments=6):
    """A limb: rings of (z, radius x, radius y, y shift) from the joint outwards, capped."""
    loops = []
    for z, rx, ry, dy in rings:
        loops.append([np.array([math.cos(a) * rx, math.sin(a) * ry + dy, z])
                      for a in (2 * math.pi * (i + 0.5) / segments for i in range(segments))])
    out = []
    for (a, ring_a), (b, ring_b) in zip(zip(loops, rings), zip(loops[1:], rings[1:])):
        axis = np.array([0, (ring_a[3] + ring_b[3]) / 2, (ring_a[0] + ring_b[0]) / 2])
        for i in range(segments):
            j = (i + 1) % segments
            out += [outward(np.array([a[i], a[j], b[j]]), axis), outward(np.array([a[i], b[j], b[i]]), axis)]
    middle = np.array([0, 0, (rings[0][0] + rings[-1][0]) / 2])
    for loop in (loops[0], loops[-1]):
        for i in range(1, segments - 1):
            out.append(outward(np.array([loop[0], loop[i], loop[i + 1]]), middle))
    return out


def turned(triangles, lean):
    """Lays a piece built pointing up back by `lean` radians (a tail)."""
    turn = rotation("x", lean)
    return [np.array([turn @ p for p in t]) for t in triangles]


# ---------------------------------------------------------------- the pieces

HEAD_CENTRE = (0.0, 0.0, 0.95)


def head_shape(p):
    p[0] *= 1 + 0.16 * -p[2] if p[2] < 0 else 1 - 0.10 * p[2]  # cheeks out, crown in
    if p[1] < -0.7:
        p[1] = -0.7 - (p[1] + 0.7) * 0.3  # a flatter face for the painted features
    return p


def both(make):
    return make(-1) + make(1)


def pear(p):
    k = 1 + 0.2 * -p[2]
    p[0] *= k
    p[1] *= k
    return p


SPECK = 0.002


def halves(triangles):
    """Splits a piece into the triangles facing forwards and those facing back.

    A Decal shows on every triangle of the part it is on, whichever way the triangle
    faces, so a face painted on a whole head also shows on the back of it. Painted
    pieces are therefore two parts. Each half gets a speck at two opposite corners of
    the whole piece's box, so both keep that box and one picture fits either.
    """
    points = np.concatenate(triangles)
    low, high = points.min(axis=0), points.max(axis=0)
    middle = (low[1] + high[1]) / 2
    specks = [np.array([[x, middle, z], [x + SPECK, middle, z], [x, middle, z + SPECK]])
              for x, z in ((low[0], low[2]), (high[0] - SPECK, high[2] - SPECK))]
    front, back = [], []
    for triangle in triangles:
        normal = np.cross(triangle[1] - triangle[0], triangle[2] - triangle[0])
        (front if normal[1] < 0 else back).append(triangle)
    return front + specks, back + specks


def pieces():
    kit = {}
    for name, triangles in whole_pieces().items():
        if name in ("Head", "Torso") or name.startswith("Ears"):
            kit[name], kit[name + "Back"] = halves(triangles)
        else:
            kit[name] = triangles
    return kit


def whole_pieces():
    kit = {}
    kit["Head"] = blob(HEAD_CENTRE, (1.3, 1.02, 1.02), 1, head_shape)
    kit["EarsCat"] = both(lambda s: spike((s * 0.72, 0.05, 1.55), (0.42, 0.26), 0.85, tilt=s * 0.30))
    kit["EarsFox"] = both(lambda s: spike((s * 0.70, 0.05, 1.55), (0.40, 0.24), 1.20, tilt=s * 0.20)
                          + spike((s * 1.18, -0.1, 0.55), (0.30, 0.30), 0.55, tilt=s * 1.75))
    kit["EarsBunny"] = both(lambda s: spike((s * 0.48, 0.1, 1.70), (0.27, 0.15), 1.75, 0.55,
                                            tilt=s * 0.14, lean=-0.10))
    kit["EarsBear"] = both(lambda s: blob((s * 0.95, 0.05, 1.78), (0.44, 0.22, 0.44), 0))
    kit["Torso"] = blob((0, 0, 0), (0.70, 0.56, 0.82), 1, pear)
    kit["Arm"] = tube([(0.14, 0.14, 0.14, 0), (0.0, 0.21, 0.21, 0), (-0.85, 0.23, 0.23, 0),
                       (-1.06, 0.25, 0.25, -0.02), (-1.2, 0.15, 0.15, -0.02)])
    kit["Leg"] = tube([(0.2, 0.2, 0.2, 0), (0.0, 0.28, 0.28, 0), (-0.62, 0.29, 0.29, 0),
                       (-0.82, 0.33, 0.44, -0.12), (-0.96, 0.30, 0.42, -0.13)])
    # Tails stand up the animal's back and curl over, so from any side they read as a tail.
    kit["TailCat"] = tube([(0.0, 0.13, 0.13, 0), (0.3, 0.14, 0.14, 0.28), (0.9, 0.14, 0.14, 0.42),
                           (1.5, 0.12, 0.12, 0.36), (1.85, 0.10, 0.10, 0.18), (1.98, 0.04, 0.04, 0.06)], 5)
    kit["TailFox"] = tube([(0.0, 0.14, 0.14, 0), (0.3, 0.30, 0.30, 0.34), (0.9, 0.42, 0.42, 0.52),
                           (1.5, 0.30, 0.30, 0.44), (1.9, 0.05, 0.05, 0.30)], 6)
    kit["TailBunny"] = blob((0, 0, 0.18), (0.3, 0.3, 0.3), 0)
    kit["TailBear"] = blob((0, 0, 0.12), (0.22, 0.22, 0.2), 0)
    return kit


TAIL_LEAN = {"TailCat": 8, "TailFox": 12, "TailBunny": 80, "TailBear": 80}  # degrees back from upright


def kind_of(name):
    for kind in JOINTS:
        if name.startswith(kind):
            return kind
    raise KeyError(name)


def bounds(name):
    """A piece's box in its own space, as (x from, x to, z from, z to): what a picture on its front fills."""
    points = np.concatenate(pieces()[name])
    return (points[:, 0].min(), points[:, 0].max(), points[:, 2].min(), points[:, 2].max())


def uv_of(point, box):
    x0, x1, z0, z1 = box
    return ((point[0] - x0) / (x1 - x0), 1 - (point[2] - z0) / (z1 - z0))  # glTF counts v from the top


def to_file_space(p):
    return (p[0], p[2], -p[1])  # y up, the face looking down +z; a turn, not a mirror


def write_glb(path):
    binary, views, accessors, meshes, nodes, report = bytearray(), [], [], [], [], {}

    def add(array, target, kind):
        while len(binary) % 4:
            binary.append(0)
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": array.nbytes, "target": target})
        binary.extend(array.tobytes())
        accessor = {"bufferView": len(views) - 1, "componentType": 5126, "count": len(array), "type": kind}
        if kind == "VEC3":
            accessor["min"], accessor["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        accessors.append(accessor)
        return len(accessors) - 1

    for name, triangles in pieces().items():
        kind = kind_of(name)
        positions, normals, uvs = [], [], []
        points = np.concatenate(triangles)
        box = (points[:, 0].min(), points[:, 0].max(), points[:, 2].min(), points[:, 2].max())
        for triangle in triangles:
            for point in triangle:
                uvs.append(uv_of(point, box))
        if name in TAIL_LEAN:
            triangles = turned(triangles, math.radians(-TAIL_LEAN[name]))
        for triangle in triangles:
            normal = np.cross(triangle[1] - triangle[0], triangle[2] - triangle[0])
            normal /= np.linalg.norm(normal)
            for point in triangle:
                positions.append(to_file_space(point))
                normals.append(to_file_space(normal))
        positions = np.array(positions, dtype=np.float32)
        attributes = {
            "POSITION": add(positions, 34962, "VEC3"),
            "NORMAL": add(np.array(normals, dtype=np.float32), 34962, "VEC3"),
            "TEXCOORD_0": add(np.array(uvs, dtype=np.float32), 34962, "VEC2"),
        }
        meshes.append({"name": name, "primitives": [{"attributes": attributes, "material": 0}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1, "translation": list(to_file_space(JOINTS[kind]))})
        low, high = positions.min(axis=0), positions.max(axis=0)
        report[name] = {
            "triangles": len(triangles),
            # the middle of the piece's box from its joint, in the file's space: Roblox
            # places a mesh by that middle, so the builder needs it to find the joint
            "middle": [round(float(x), 4) for x in (low + high) / 2],
            "size": [round(float(x), 4) for x in high - low],
        }

    document = {
        "asset": {"version": "2.0", "generator": "threes character_kit.py"},
        "scene": 0,
        "scenes": [{"name": "ThreesCharacterKit", "nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": [{"name": "Fur", "pbrMetallicRoughness": {"baseColorFactor": [0.8, 0.62, 0.42, 1],
                                                                "metallicFactor": 0, "roughnessFactor": 0.9}}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(binary)}],
    }
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    binary += b"\0" * (-len(binary) % 4)
    with open(path, "wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(binary)))
        file.write(struct.pack("<I4s", len(text), b"JSON") + text)
        file.write(struct.pack("<I4s", len(binary), b"BIN\0") + bytes(binary))
    return report


if __name__ == "__main__":
    print(json.dumps(write_glb(sys.argv[1]), indent=1))
