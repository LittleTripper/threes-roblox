"""
Threes character kit, modelled in Blender.

Run inside Blender (through the Blender MCP, or pasted into Blender's Python console)
with OUT_DIR set to a folder. It builds every piece of the kit in a scene of its own
called "ThreesKit", then writes to OUT_DIR:

    kit_geometry.json        every piece as triangles with their shading normals, in
                             kit space, plus where the joints are
    characters_preview.png   the four species standing, and one mid-stride, as a check

art/character_kit.py turns the JSON into the .glb that Roblox imports and the Luau
skeleton the game poses it by; art/character_textures.py draws the painted layers to
fit it. Nothing here touches any other scene or object in the open file.

Kit space, in studs: feet on the ground at z = 0, the face looking down -y, and x
across. The limbs and the joints named R are built on the +x side; the game makes the
other side by mirroring (in Roblox the R side lands at -X, the side the table's rig has
always called right).

Each limb is straight up and down from side to side (its joints share one x), so the
game can make the other side by moving it across without having to mirror the mesh.

Every animal is the same body: one head, one torso, one neck, one arm (upper arm and
forearm with a paw) and one leg (thigh, and a shin with its foot). Species differ only
in their ears and tail. Anything that is a picture (eyes, mouth, markings, prints) is
painted on by the game as a Decal, so the head has a flat front to paint on.
"""

import json
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

OUT_DIR = globals().get("OUT_DIR") or "/tmp"
SCENE = "ThreesKit"
SMOOTH_UP_TO = math.radians(40)  # faces meeting at less than this are shaded as one surface

# ---------------------------------------------------------------- proportions

GROUND = 0.0
HIP = Vector((0.38, 0.0, 1.0))
KNEE = Vector((0.38, 0.0, 0.55))
ANKLE = Vector((0.38, 0.0, 0.22))
WAIST = Vector((0.0, 0.0, 1.57))  # the middle of the torso: what the body turns about
SHOULDER = Vector((0.82, 0.0, 2.05))
ELBOW = Vector((0.82, 0.0, 1.56))
WRIST = Vector((0.82, -0.02, 1.16))
NECK = Vector((0.0, 0.0, 2.33))  # the bottom of the head: what the head turns about (it sits on the shoulders)
TAIL_ROOT = Vector((0.0, 0.5, 1.15))

TORSO_SIZE = Vector((1.45, 1.1, 1.55))  # width at the hem, depth, height
TORSO_TOP = 0.86  # the shoulders are this much of the hem's width
HEAD_SIZE = Vector((2.55, 1.95, 2.0))
HEAD_TOP = 0.9  # the crown is this much of the cheeks' width
HEAD_ROUND = 0.74

# ---------------------------------------------------------------- building blocks


def joined(parts):
    """One bmesh made of several."""
    out = bmesh.new()
    scratch = bpy.data.meshes.new("threes_scratch")
    for part in parts:
        part.to_mesh(scratch)
        out.from_mesh(scratch)
        part.free()
    bpy.data.meshes.remove(scratch)
    return out


def rounded_box(size, centre, radius, segments=3, top=1.0, top_depth=None):
    """A box with rounded edges; `top` narrows its upper face (and `top_depth` its depth)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x, y, z = v.co.x * size.x, v.co.y * size.y, v.co.z * size.z
        if v.co.z > 0:
            x *= top
            y *= top if top_depth is None else top_depth
        v.co = Vector((x, y, z))
    bmesh.ops.bevel(
        bm,
        geom=list(bm.edges),
        offset=radius,
        offset_type="OFFSET",
        segments=segments,
        profile=0.5,
        affect="EDGES",
        clamp_overlap=True,
    )
    bmesh.ops.translate(bm, verts=bm.verts, vec=centre)
    return bm


def capsule(a, b, ra, rb, segments=10, flatten=1.0):
    """A rounded rod from a (radius ra) to b (radius rb). `flatten` squashes it front to back."""
    bm = bmesh.new()
    axis = b - a
    length = axis.length
    turn = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix()
    rings = []  # (height along the rod, radius) from the bottom pole to the top pole
    for degrees in (-60, -30, 0):
        rings.append((math.sin(math.radians(degrees)) * ra, math.cos(math.radians(degrees)) * ra))
    for degrees in (0, 30, 60):
        rings.append((length + math.sin(math.radians(degrees)) * rb, math.cos(math.radians(degrees)) * rb))

    def place(x, y, z):
        return a + turn @ Vector((x, y * flatten, z))

    bottom = bm.verts.new(place(0, 0, -ra))
    top = bm.verts.new(place(0, 0, length + rb))
    loops = []
    for height, radius in rings:
        loops.append([
            bm.verts.new(place(math.cos(t) * radius, math.sin(t) * radius, height))
            for t in (2 * math.pi * i / segments for i in range(segments))
        ])
    for i in range(segments):
        j = (i + 1) % segments
        bm.faces.new((bottom, loops[0][j], loops[0][i]))
        bm.faces.new((top, loops[-1][i], loops[-1][j]))
        for low, high in zip(loops, loops[1:]):
            bm.faces.new((low[i], low[j], high[j], high[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def ball(centre, radii, segments=10, rings=7):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((centre[0] + v.co.x * radii[0], centre[1] + v.co.y * radii[1], centre[2] + v.co.z * radii[2]))
    return bm


def cylinder(centre, radius, height, segments=10):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=height)
    bmesh.ops.translate(bm, verts=bm.verts, vec=centre)
    return bm


def ring(centre, major, minor, segments=16, sides=8, squash=0.8):
    """A doughnut lying flat (a scarf wound round the neck)."""
    bm = bmesh.new()
    grid = []
    for i in range(segments):
        u = 2 * math.pi * i / segments
        row = []
        for j in range(sides):
            v = 2 * math.pi * j / sides
            r = major + minor * math.cos(v)
            row.append(bm.verts.new(Vector((
                centre[0] + r * math.cos(u),
                centre[1] + r * math.sin(u),
                centre[2] + minor * math.sin(v) * squash,
            ))))
        grid.append(row)
    for i in range(segments):
        for j in range(sides):
            a, b = grid[i][j], grid[(i + 1) % segments][j]
            c, d = grid[(i + 1) % segments][(j + 1) % sides], grid[i][(j + 1) % sides]
            bm.faces.new((a, b, c, d))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def wedge_ear(base, width, depth, height, lean_back, tilt):
    """A four-sided ear rising from `base`, its point leaning back and out. Returns the
    ear and the flat lining that lies on its front face."""
    corners = [Vector((sx * width / 2, sy * depth / 2, 0)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    apex = Vector((0, lean_back, height))

    def place(p):
        # lean outward about the ear's own base, then stand it on the head
        c, s = math.cos(tilt), math.sin(tilt)
        q = Vector((p.x * c + p.z * s, p.y, -p.x * s + p.z * c))
        return base + q

    bm = bmesh.new()
    low = [bm.verts.new(place(p)) for p in corners]
    point = bm.verts.new(place(apex))
    for i in range(4):
        bm.faces.new((low[i], low[(i + 1) % 4], point))
    bm.faces.new(list(reversed(low)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.05, offset_type="OFFSET", segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)

    # the lining: the front face, shrunk toward its middle and lifted just off it
    front = [place(corners[0]), place(corners[1]), place(apex)]
    middle = (front[0] + front[1] + front[2]) / 3
    normal = (front[1] - front[0]).cross(front[2] - front[0]).normalized()
    if normal.y > 0:
        normal = -normal
    shrunk = [middle + (p - middle) * 0.6 + normal * 0.035 for p in front]
    shrunk[0].z += 0.06
    shrunk[1].z += 0.06
    lining = bmesh.new()
    face = [lining.verts.new(p) for p in shrunk]
    back = [lining.verts.new(p - normal * 0.05) for p in shrunk]
    lining.faces.new(face)
    lining.faces.new(list(reversed(back)))
    for i in range(3):
        j = (i + 1) % 3
        lining.faces.new((face[j], face[i], back[i], back[j]))
    bmesh.ops.recalc_face_normals(lining, faces=lining.faces)
    return bm, lining


def mirrored_pair(make):
    """Builds a part on both sides of the head (make(+1) and make(-1))."""
    outer, inner = [], []
    for side in (1, -1):
        o, i = make(side)
        outer.append(o)
        inner.append(i)
    return joined(outer), joined(inner)


# ---------------------------------------------------------------- the pieces

HEAD_MIDDLE = NECK + Vector((0, 0, HEAD_SIZE.z / 2))
CROWN = NECK.z + HEAD_SIZE.z


def head():
    return rounded_box(HEAD_SIZE, HEAD_MIDDLE, HEAD_ROUND, 4, top=HEAD_TOP, top_depth=0.94)


def ears_cat():
    return mirrored_pair(lambda s: wedge_ear(Vector((s * 0.7, 0.08, CROWN - 0.22)), 0.86, 0.42, 0.85, 0.12, s * 0.32))


def ears_fox():
    return mirrored_pair(lambda s: wedge_ear(Vector((s * 0.68, 0.08, CROWN - 0.22)), 0.8, 0.38, 1.2, 0.16, s * 0.24))


def ears_bunny():
    def one(s):
        base = Vector((s * 0.5, 0.1, CROWN - 0.2))
        tip = base + Vector((s * 0.22, 0.12, 1.6))
        outer = capsule(base, tip, 0.27, 0.22, segments=10, flatten=0.5)
        inner = capsule(
            base + Vector((0, -0.11, 0.28)), tip + Vector((0, -0.11, -0.12)), 0.15, 0.12, segments=10, flatten=0.35
        )
        return outer, inner
    return mirrored_pair(one)


def ears_bear():
    def one(s):
        at = Vector((s * 0.94, 0.06, CROWN - 0.12))
        return ball(at, (0.42, 0.2, 0.4)), ball(at + Vector((0, -0.12, -0.03)), (0.25, 0.1, 0.23))
    return mirrored_pair(one)


def torso():
    return rounded_box(TORSO_SIZE, WAIST, 0.42, 3, top=TORSO_TOP, top_depth=0.88)


def neck():
    return cylinder(NECK + Vector((0, 0, -0.08)), 0.36, 0.5, 12)


# At each elbow and knee the lower piece is narrower than the upper one where they meet,
# so the upper one (a sleeve, a trouser leg) closes over the join and no seam shows,
# however far it bends.


def upper_arm():
    return capsule(SHOULDER, ELBOW, 0.22, 0.225)


def forearm():
    paw = ball(WRIST + Vector((0, -0.02, -0.08)), (0.26, 0.24, 0.23))
    return joined([capsule(ELBOW, WRIST, 0.16, 0.18), paw])


def thigh():
    return capsule(HIP, KNEE, 0.28, 0.27)


def shin():
    foot = rounded_box(Vector((0.52, 0.8, 0.3)), Vector((ANKLE.x, -0.14, 0.15)), 0.13, 2)
    return joined([capsule(KNEE, ANKLE, 0.2, 0.22), foot])


# Tails: a cat's goes straight back, then up; a fox's brush sweeps back and a little up.
TAIL_MIDS = {
    "cat": Vector((0.0, 1.12, 1.28)),
    "fox": Vector((0.0, 1.12, 1.18)),
}


def tails():
    cat_mid, fox_mid = TAIL_MIDS["cat"], TAIL_MIDS["fox"]
    return {
        "TailCat": capsule(TAIL_ROOT, cat_mid, 0.14, 0.13),
        "TailCatTip": capsule(cat_mid, Vector((0.0, 1.32, 2.04)), 0.13, 0.11),
        "TailFox": capsule(TAIL_ROOT, fox_mid, 0.17, 0.4, segments=12),
        "TailFoxTip": capsule(fox_mid, Vector((0.0, 1.6, 1.62)), 0.4, 0.24, segments=12),
        "TailBunny": ball(TAIL_ROOT + Vector((0, 0.12, -0.05)), (0.32, 0.3, 0.3)),
        "TailBear": ball(TAIL_ROOT + Vector((0, 0.06, -0.05)), (0.22, 0.2, 0.2)),
    }


def scarf():
    wound = ring(NECK + Vector((0, 0, -0.1)), 0.5, 0.16)
    end = rounded_box(Vector((0.3, 0.1, 0.64)), Vector((0.26, -0.5, NECK.z - 0.46)), 0.04, 2)
    return joined([wound, end])


def bowtie():
    knot = rounded_box(Vector((0.2, 0.14, 0.18)), Vector((0, -0.52, NECK.z - 0.2)), 0.05, 2)
    wings = []
    for s in (1, -1):
        wing = bmesh.new()
        bmesh.ops.create_cone(wing, cap_ends=True, segments=4, radius1=0.2, radius2=0.05, depth=0.36)
        # lay it along x, its narrow end at the knot, flattened front to back
        for v in wing.verts:
            x, y, z = v.co.x, v.co.y, v.co.z
            v.co = Vector((-z * s + s * 0.27, y * 0.45, x))
        bmesh.ops.translate(wing, verts=wing.verts, vec=Vector((0, -0.5, NECK.z - 0.2)))
        wings.append(wing)
    return joined([knot] + wings)


def build():
    pieces = {
        "Head": head(),
        "Torso": torso(),
        "Neck": neck(),
        "UpperArm": upper_arm(),
        "Forearm": forearm(),
        "Thigh": thigh(),
        "Shin": shin(),
        "Scarf": scarf(),
        "Bowtie": bowtie(),
    }
    for species, make in (("Cat", ears_cat), ("Fox", ears_fox), ("Bunny", ears_bunny), ("Bear", ears_bear)):
        outer, inner = make()
        pieces["Ears" + species] = outer
        pieces["EarsInner" + species] = inner
    pieces.update(tails())
    return pieces


JOINTS = {
    "neck": NECK,
    "waist": WAIST,
    "shoulder": SHOULDER,
    "elbow": ELBOW,
    "hip": HIP,
    "knee": KNEE,
    "tailRoot": TAIL_ROOT,
    "tailMidCat": TAIL_MIDS["cat"],
    "tailMidFox": TAIL_MIDS["fox"],
}
MEASURES = {
    "rump": WAIST.z - TORSO_SIZE.z / 2,  # the bottom of the torso: what sits on a chair
    "crown": CROWN,  # the top of the head, without ears
    "eyes": NECK.z + 0.98,
    "headWidth": HEAD_SIZE.x,
}

# ---------------------------------------------------------------- into Blender, and out


def scene():
    found = bpy.data.scenes.get(SCENE) or bpy.data.scenes.new(SCENE)
    for collection in list(found.collection.children):
        for ob in list(collection.objects):
            data = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            if data is not None and data.users == 0:
                if isinstance(data, bpy.types.Mesh):
                    bpy.data.meshes.remove(data)
        bpy.data.collections.remove(collection)
    return found


def as_mesh(name, bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.get("Threes" + name)
    if mesh is None:
        mesh = bpy.data.meshes.new("Threes" + name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=SMOOTH_UP_TO)
    mesh.update()
    return mesh


def geometry_of(mesh):
    mesh.calc_loop_triangles()
    vertices = mesh.vertices
    triangles, normals = [], []
    for tri in mesh.loop_triangles:
        triangles.append([[round(c, 5) for c in vertices[i].co] for i in tri.vertices])
        normals.append([[round(c, 5) for c in n] for n in tri.split_normals])
    return triangles, normals


def write(meshes):
    data = {
        "joints": {k: [round(c, 5) for c in v] for k, v in JOINTS.items()},
        "measures": {k: round(v, 5) for k, v in MEASURES.items()},
        "pieces": {},
    }
    for name, mesh in meshes.items():
        triangles, normals = geometry_of(mesh)
        data["pieces"][name] = {"triangles": triangles, "normals": normals}
    path = os.path.join(OUT_DIR, "kit_geometry.json")
    with open(path, "w") as file:
        json.dump(data, file, separators=(",", ":"))
    return path, {name: len(p["triangles"]) for name, p in data["pieces"].items()}


# ---------------------------------------------------------------- a picture to check by

PREVIEW = [  # species, fur, top, ears lining, neckwear colour
    ("Cat", (0.48, 0.52, 0.62), (0.96, 0.94, 0.88), (0.94, 0.66, 0.7), ("Bowtie", (0.2, 0.36, 0.67))),
    ("Fox", (0.89, 0.48, 0.22), (0.17, 0.23, 0.36), (0.29, 0.18, 0.16), ("Scarf", (0.77, 0.2, 0.19))),
    ("Bunny", (0.96, 0.94, 0.91), (0.77, 0.69, 0.84), (0.94, 0.66, 0.7), None),
    ("Bear", (0.77, 0.5, 0.26), (0.21, 0.49, 0.31), (0.93, 0.75, 0.55), ("Bowtie", (0.78, 0.2, 0.2))),
]


def posed(meshes, collection, species, offset, colours, stride=0.0):
    """Stands one animal at `offset`; with `stride` (radians through a step) it is mid-walk."""
    fur, top, lining, neckwear = colours

    def put(name, mesh_name, colour, mirror=False, chain=()):
        ob = bpy.data.objects.new(name, meshes[mesh_name])
        ob.color = (*colour, 1)
        matrix = Matrix.Scale(-1, 4, Vector((1, 0, 0))) if mirror else Matrix.Identity(4)
        for pivot, angle in chain:  # innermost joint first
            p = Vector((-pivot.x, pivot.y, pivot.z)) if mirror else pivot
            matrix = Matrix.Translation(p) @ Matrix.Rotation(angle, 4, "X") @ Matrix.Translation(-p) @ matrix
        ob.matrix_world = Matrix.Translation(offset) @ matrix
        collection.objects.link(ob)

    put("Torso", "Torso", top)
    put("Neck", "Neck", fur)
    put("Head", "Head", fur)
    put("Ears", "Ears" + species, fur)
    put("Lining", "EarsInner" + species, lining)
    for mirror, sign in ((False, 1), (True, -1)):
        leg = math.sin(stride) * 0.7 * sign if stride else 0.0
        knee = -max(0.0, math.cos(stride) * sign) * 1.0 if stride else 0.0
        arm = -leg * 0.7
        put("UpperArm", "UpperArm", top, mirror, [(SHOULDER, arm)])
        put("Forearm", "Forearm", fur, mirror, [(ELBOW, -0.35 if stride else 0.0), (SHOULDER, arm)])
        put("Thigh", "Thigh", fur, mirror, [(HIP, leg)])
        put("Shin", "Shin", fur, mirror, [(KNEE, knee), (HIP, leg)])
    put("Tail", "Tail" + species, fur)
    if species in ("Cat", "Fox"):
        put("TailTip", "Tail" + species + "Tip", fur if species == "Cat" else (0.97, 0.94, 0.88))
    if neckwear:
        put("Neckwear", neckwear[0], neckwear[1])


def shoot(found, camera, eye, at, path):
    camera.location = eye
    camera.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    found.render.filepath = path
    bpy.ops.render.render(write_still=True, scene=found.name)
    return path


def preview(meshes, found):
    collection = bpy.data.collections.new("ThreesKitPreview")
    found.collection.children.link(collection)
    for i, (species, fur, top, lining, neckwear) in enumerate(PREVIEW):
        posed(meshes, collection, species, Vector(((i - 2) * 3.4, 0, 0)), (fur, top, lining, neckwear))
    posed(meshes, collection, "Cat", Vector((2 * 3.4, 0, 0)), PREVIEW[0][1:], stride=math.pi / 2)
    camera_data = bpy.data.cameras.get("ThreesKitCamera") or bpy.data.cameras.new("ThreesKitCamera")
    camera_data.lens = 50
    camera = bpy.data.objects.new("ThreesKitCamera", camera_data)
    collection.objects.link(camera)
    found.camera = camera
    found.render.engine = "BLENDER_WORKBENCH"
    found.display.shading.light = "STUDIO"
    found.display.shading.color_type = "OBJECT"
    found.display.shading.show_cavity = True
    found.render.resolution_x, found.render.resolution_y = 1800, 760
    found.world = bpy.data.worlds.get("ThreesKitWorld") or bpy.data.worlds.new("ThreesKitWorld")
    front = shoot(found, camera, (1.7, -19, 5.2), (1.7, 0, 2.4), os.path.join(OUT_DIR, "characters_preview.png"))
    back = shoot(found, camera, (12, 14, 6.5), (1.7, 0, 2.2), os.path.join(OUT_DIR, "characters_preview_back.png"))
    return [front, back]


def main():
    found = scene()
    pieces = build()
    meshes = {name: as_mesh(name, bm) for name, bm in pieces.items()}
    path, counts = write(meshes)
    picture = preview(meshes, found)
    return {"json": path, "preview": picture, "triangles": counts}


result = main()
