"""
Turns the character kit modelled in Blender into what the game uses.

    python3 art/character_kit.py

reads art/build/kit_geometry.json (written by art/blender_character_kit.py, run inside
Blender) and writes:

    art/build/threes_character_kit.glb   every piece, for uploading to Roblox
    src/shared/Animal/Skeleton.luau      where the joints are, for posing the pieces

A Decal shows on every triangle of its part, front and back alike, so the painted
pieces (head and torso) are each split into a front and a back half: see `halves`.

Spaces. Kit space is Blender's: feet on the ground at z = 0, the face looking down -y,
the limbs named R at +x, in studs. Once imported and set straight in Studio (see
src/build/ImportCharacterKit), Roblox space is kit space turned to face -Z: a kit point
(x, y, z) is at (-x, z, y). Skeleton.luau is written in Roblox space.
"""

import json
import os
import struct

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
GEOMETRY = os.path.join(HERE, "build", "kit_geometry.json")
GLB = os.path.join(HERE, "build", "threes_character_kit.glb")
SKELETON = os.path.join(ROOT, "src", "shared", "Animal", "Skeleton.luau")

PAINTED = ("Head", "Torso")  # split into a front and a "Back" half
SPECK = 0.002

# Which joint each painted piece turns about: pictures are drawn in studs from it.
JOINT_OF = {"Head": "neck", "HeadBack": "neck", "Torso": "waist", "TorsoBack": "waist"}


def load():
    with open(GEOMETRY) as file:
        return json.load(file)


def to_roblox(p):
    return np.array([-p[0], p[2], p[1]])


def face_normal(triangle):
    n = np.cross(triangle[1] - triangle[0], triangle[2] - triangle[0])
    length = np.linalg.norm(n)
    return n / length if length > 0 else np.array([0.0, 0.0, 1.0])


def halves(triangles, normals):
    """Splits a piece into the triangles facing forwards and those facing back.

    Each half gets a speck at two opposite corners of the whole piece's box, so both
    keep that box and a picture made for the piece fits either half.
    """
    points = np.concatenate(triangles)
    low, high = points.min(axis=0), points.max(axis=0)
    middle = (low[1] + high[1]) / 2
    specks = []
    for x, z in ((low[0], low[2]), (high[0] - SPECK, high[2] - SPECK)):
        tri = np.array([[x, middle, z], [x + SPECK, middle, z], [x, middle, z + SPECK]])
        specks.append((tri, np.array([face_normal(tri)] * 3)))
    front, back = list(specks), list(specks)
    for triangle, corner_normals in zip(triangles, normals):
        (front if face_normal(triangle)[1] < 0 else back).append((triangle, corner_normals))
    return front, back


def pieces(data):
    out = {}
    for name, piece in data["pieces"].items():
        triangles = [np.array(t, dtype=float) for t in piece["triangles"]]
        normals = [np.array(n, dtype=float) for n in piece["normals"]]
        if name in PAINTED:
            out[name], out[name + "Back"] = halves(triangles, normals)
        else:
            out[name] = list(zip(triangles, normals))
    return out


def box(piece):
    points = np.concatenate([t for t, _ in piece])
    return points.min(axis=0), points.max(axis=0)


def bounds(name, data=None):
    """A painted piece's box as (x from, x to, z from, z to) in studs from its joint:
    what a picture on its front (or back) fills."""
    data = data or load()
    low, high = box(pieces(data)[name])
    joint = np.array(data["joints"][JOINT_OF[name]])
    return (low[0] - joint[0], high[0] - joint[0], low[2] - joint[2], high[2] - joint[2])


def write_glb(kit):
    binary, views, accessors, meshes, nodes = bytearray(), [], [], [], []

    def add(array, kind):
        while len(binary) % 4:
            binary.append(0)
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": array.nbytes, "target": 34962})
        binary.extend(array.tobytes())
        accessor = {"bufferView": len(views) - 1, "componentType": 5126, "count": len(array), "type": kind}
        if kind == "VEC3":
            accessor["min"], accessor["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        accessors.append(accessor)
        return len(accessors) - 1

    for name, piece in kit.items():
        low, high = box(piece)
        span = np.where(high - low > 0, high - low, 1)
        positions, normals, uvs = [], [], []
        for triangle, corner_normals in piece:
            for point, normal in zip(triangle, corner_normals):
                # glTF is y-up: the same turn as into Roblox, so the import faces -Z
                positions.append(to_roblox(point))
                normals.append(to_roblox(normal))
                uvs.append(((point[0] - low[0]) / span[0], 1 - (point[2] - low[2]) / span[2]))
        attributes = {
            "POSITION": add(np.array(positions, dtype=np.float32), "VEC3"),
            "NORMAL": add(np.array(normals, dtype=np.float32), "VEC3"),
            "TEXCOORD_0": add(np.array(uvs, dtype=np.float32), "VEC2"),
        }
        meshes.append({"name": name, "primitives": [{"attributes": attributes, "material": 0}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})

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
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    with open(GLB, "wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(binary)))
        file.write(struct.pack("<I4s", len(text), b"JSON") + text)
        file.write(struct.pack("<I4s", len(binary), b"BIN\0") + bytes(binary))


def lua_vector(v):
    x, y, z = (round(float(c), 4) + 0.0 for c in v)
    return f"Vector3.new({x:g}, {y:g}, {z:g})"


def write_skeleton(data, kit):
    joints = {name: to_roblox(np.array(p)) for name, p in data["joints"].items()}
    measures = dict(data["measures"])
    head_low, head_high = box(kit["Head"])  # measured, so a hat fits the head as built
    measures["crown"] = round(float(head_high[2]), 4)
    measures["headWidth"] = round(float(head_high[0] - head_low[0]), 4)
    lines = [
        "--!strict",
        "--[[",
        "\tSkeleton — where the character kit's joints are, and the sizes the game needs.",
        "",
        "\tWritten by art/character_kit.py from the kit modelled in Blender",
        "\t(art/blender_character_kit.py). Do not edit by hand: change the model and run",
        "\tthe script again.",
        "",
        "\tRoblox space, at the kit's own size: feet on the ground at Y = 0, facing -Z. The",
        "\tjoints named R are on the -X side; the other side is their mirror image.",
        "]]",
        "",
        "local Skeleton = {",
    ]
    names = {"shoulder": "shoulderR", "elbow": "elbowR", "hip": "hipR", "knee": "kneeR"}
    for name in ("neck", "waist", "shoulder", "elbow", "hip", "knee", "tailRoot", "tailMidCat", "tailMidFox"):
        lines.append(f"\t{names.get(name, name)} = {lua_vector(joints[name])},")
    lines += [
        f"\trump = {measures['rump']:g}, -- the bottom of the torso: what sits on a chair",
        f"\tcrown = {measures['crown']:g}, -- the top of the head, without ears",
        f"\teyes = {measures['eyes']:g},",
        f"\theadWidth = {measures['headWidth']:g},",
        "\t-- the middle of each piece's box: where an import of the kit must put each part",
        "\tcentres = {",
    ]
    for name, piece in sorted(kit.items()):
        low, high = box(piece)
        lines.append(f"\t\t{name} = {lua_vector(to_roblox((low + high) / 2))},")
    lines += ["\t},", "\t-- the size of each piece's box, to check an import was not squashed or stretched", "\tsizes = {"]
    for name, piece in sorted(kit.items()):
        low, high = box(piece)
        span = high - low
        lines.append(f"\t\t{name} = {lua_vector((span[0], span[2], span[1]))},")
    lines += ["\t},", "}", "", "return table.freeze(Skeleton)", ""]
    with open(SKELETON, "w") as file:
        file.write("\n".join(lines))


def main():
    data = load()
    kit = pieces(data)
    write_glb(kit)
    write_skeleton(data, kit)
    for name, piece in kit.items():
        low, high = box(piece)
        print(f"{name:16} {len(piece):4} triangles  size {np.round(high - low, 2)}")


if __name__ == "__main__":
    main()
