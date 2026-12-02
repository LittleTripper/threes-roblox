"""
Draws the pictures laid over the character kit: eyes, mouths, ear linings, fur
patterns and what is printed on a top.

    python3 art/character_textures.py out/textures

A picture goes on as a Decal over one face of a piece's bounding box (see
character_kit.py), so each is square and fills that box exactly: the front of the
head, the front of a pair of ears, the front of the torso, or the back of the head.
Positions below are in the piece's own space (studs from its joint: x to the animal's
left, z up), so nothing here is in pixels.

Most pictures are white on clear and are tinted in the game, which is what lets one
picture be any colour. Eyes carry their own black and white.
"""

import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
from character_kit import bounds  # noqa: E402

OVERSAMPLE = 3  # drawn this many times larger, then shrunk, for smooth edges


class Sheet:
    """One picture being drawn: a mask of where it is solid, over a piece's box."""

    def __init__(self, piece, pixels=512, back=False):
        self.box, self.pixels, self.back = bounds(piece), pixels, back
        self.px = pixels * OVERSAMPLE
        self.mask = Image.new("L", (self.px, self.px), 0)
        self.draw = ImageDraw.Draw(self.mask)

    def at(self, x, z):
        x0, x1, z0, z1 = self.box
        u, v = (x - x0) / (x1 - x0), (z - z0) / (z1 - z0)
        # Seen from the front the animal's left is on the right of the picture; from
        # behind it is on the left.
        return ((1 - u if self.back else u) * self.px, (1 - v) * self.px)

    def scale(self):
        x0, x1, z0, z1 = self.box
        return self.px / (x1 - x0), self.px / (z1 - z0)

    def ellipse(self, x, z, rx, rz, fill=255):
        cx, cy = self.at(x, z)
        sx, sz = self.scale()
        self.draw.ellipse((cx - rx * sx, cy - rz * sz, cx + rx * sx, cy + rz * sz), fill=fill)

    def polygon(self, points, fill=255):
        self.draw.polygon([self.at(x, z) for x, z in points], fill=fill)

    def line(self, points, width, fill=255):
        sx, sz = self.scale()
        self.draw.line([self.at(x, z) for x, z in points], fill=fill, width=max(1, round(width * sx)), joint="curve")
        for x, z in (points[0], points[-1]):
            self.ellipse(x, z, width / 2, width / 2 * sx / sz, fill)

    def arc(self, x, z, rx, rz, start, end, width):
        """Part of an ellipse's outline, angles in degrees anticlockwise from +x."""
        steps = 24
        angles = [math.radians(start + (end - start) * i / steps) for i in range(steps + 1)]
        self.line([(x + rx * math.cos(a), z + rz * math.sin(a)) for a in angles], width)

    def shrunk(self, image):
        return image.resize((self.pixels, self.pixels), Image.LANCZOS)

    def white(self):
        """The mask as a white picture: colour everywhere, so edges never fringe."""
        image = Image.new("RGBA", self.mask.size, (255, 255, 255, 0))
        image.putalpha(self.mask)
        return self.shrunk(image)


def mirrored(draw_one):
    for side in (-1, 1):
        draw_one(side)


# ---------------------------------------------------------------- the head

HEAD = "Head"
EYE_X, EYE_Z = 0.52, 1.04


def eyes_round():
    sheet = Sheet(HEAD)
    mirrored(lambda s: sheet.ellipse(s * EYE_X, EYE_Z, 0.21, 0.27))
    glints = Sheet(HEAD)
    mirrored(lambda s: glints.ellipse(s * EYE_X + 0.07, EYE_Z + 0.1, 0.075, 0.075))
    mirrored(lambda s: glints.ellipse(s * EYE_X - 0.07, EYE_Z - 0.11, 0.035, 0.035))
    return ink_with_white(sheet, glints)


def eyes_dot():
    sheet = Sheet(HEAD)
    mirrored(lambda s: sheet.ellipse(s * EYE_X, EYE_Z, 0.11, 0.12))
    glints = Sheet(HEAD)
    mirrored(lambda s: glints.ellipse(s * EYE_X + 0.035, EYE_Z + 0.04, 0.03, 0.03))
    return ink_with_white(sheet, glints)


def eyes_happy():
    sheet = Sheet(HEAD)
    mirrored(lambda s: sheet.arc(s * EYE_X, EYE_Z - 0.08, 0.2, 0.2, 20, 160, 0.075))
    return ink_with_white(sheet, Sheet(HEAD))


def ink_with_white(solid, glints):
    """Eyes: black where `solid` is, white where `glints` is."""
    image = Image.new("RGBA", solid.mask.size, (26, 22, 28, 0))
    white = Image.new("RGBA", solid.mask.size, (255, 255, 255, 0))
    image.paste(white, (0, 0), glints.mask)
    image.putalpha(ImageChops.lighter(solid.mask, glints.mask))
    return solid.shrunk(image)


def mouth_smile():
    sheet = Sheet(HEAD)
    sheet.polygon([(-0.085, 0.76), (0.085, 0.76), (0, 0.66)])  # nose
    sheet.line([(0, 0.67), (0, 0.58)], 0.04)
    mirrored(lambda s: sheet.arc(s * 0.13, 0.6, 0.13, 0.11, 180, 360, 0.045))
    return sheet.white()


def mouth_flat():
    sheet = Sheet(HEAD)
    sheet.ellipse(0, 0.72, 0.08, 0.055)
    sheet.line([(-0.12, 0.56), (0.12, 0.56)], 0.045)
    return sheet.white()


def mouth_tongue():
    sheet = Sheet(HEAD)
    sheet.polygon([(-0.085, 0.76), (0.085, 0.76), (0, 0.66)])
    sheet.line([(0, 0.67), (0, 0.58)], 0.04)
    mirrored(lambda s: sheet.arc(s * 0.13, 0.6, 0.13, 0.11, 180, 360, 0.045))
    sheet.ellipse(0, 0.46, 0.085, 0.11)
    return sheet.white()


def blush():
    sheet = Sheet(HEAD)
    mirrored(lambda s: sheet.ellipse(s * 0.86, 0.74, 0.17, 0.1))
    return sheet.white()


def ears_cat():
    sheet = Sheet("EarsCat", 256)
    mirrored(lambda s: sheet.polygon([(s * 0.56, 1.72), (s * 0.98, 1.68), (s * 0.93, 2.16)]))
    return sheet.white()


def ears_fox():
    sheet = Sheet("EarsFox", 256)
    mirrored(lambda s: sheet.polygon([(s * 0.52, 1.72), (s * 0.93, 1.7), (s * 0.9, 2.48)]))
    return sheet.white()


def ears_bunny():
    sheet = Sheet("EarsBunny", 256)
    mirrored(lambda s: sheet.line([(s * 0.52, 1.95), (s * 0.69, 3.12)], 0.2))
    return sheet.white()


def ears_bear():
    sheet = Sheet("EarsBear", 256)
    mirrored(lambda s: sheet.ellipse(s * 0.95, 1.8, 0.24, 0.24))
    return sheet.white()


def pattern_tabby():
    sheet = Sheet(HEAD)
    for x, top, low in ((0, 1.97, 1.48), (-0.3, 1.94, 1.56), (0.3, 1.94, 1.56)):
        sheet.polygon([(x - 0.08, top), (x + 0.08, top), (x, low)])
    for s in (-1, 1):
        for z in (0.98, 0.68):
            sheet.polygon([(s * 1.4, z + 0.09), (s * 1.4, z - 0.09), (s * 0.98, z - 0.03)])
    return sheet.white()


def pattern_tabby_back():
    sheet = Sheet(HEAD, back=True)
    for z in (1.6, 1.2, 0.8):  # three bars down the back of the head
        sheet.polygon([(-0.75, z + 0.1), (0.75, z + 0.1), (0.6, z - 0.08), (-0.6, z - 0.08)])
    return sheet.white()


def pattern_mask():
    sheet = Sheet(HEAD)
    sheet.ellipse(0, 0.42, 1.05, 0.56)  # a pale muzzle and cheeks
    sheet.polygon([(-0.16, 0.8), (0.16, 0.8), (0, 1.5)])  # running up between the eyes
    return sheet.white()


def pattern_patch():
    sheet = Sheet(HEAD)
    sheet.ellipse(EYE_X + 0.04, EYE_Z + 0.03, 0.42, 0.47)  # over one eye
    sheet.ellipse(-0.85, 1.72, 0.34, 0.28)  # at the base of the other ear
    return sheet.white()


def pattern_patch_back():
    sheet = Sheet(HEAD, back=True)
    sheet.ellipse(0.35, 1.25, 0.5, 0.42)
    sheet.ellipse(-0.6, 0.5, 0.3, 0.26)
    return sheet.white()


# ---------------------------------------------------------------- the body
# The torso itself is coloured as the top; these are what is printed on its front.

TORSO = "Torso"


def fur_belly():
    sheet = Sheet(TORSO, 256)
    sheet.ellipse(0, -0.2, 0.46, 0.52)
    return sheet.white()


def top_bib():
    sheet = Sheet(TORSO, 256)
    sheet.polygon([(-0.4, -0.82), (0.4, -0.82), (0.4, 0.36), (-0.4, 0.36)])
    for s in (-1, 1):
        sheet.polygon([(s * 0.27, 0.36), (s * 0.41, 0.36), (s * 0.41, 0.82), (s * 0.27, 0.82)])  # straps
    sheet.polygon([(-0.2, -0.02), (0.2, -0.02), (0.2, 0.2), (-0.2, 0.2)], fill=150)  # a pocket, a shade darker
    return sheet.white()


def top_buttons():
    sheet = Sheet(TORSO, 256)
    for z in (0.42, 0.1, -0.22):
        sheet.ellipse(0, z, 0.07, 0.07)
    return sheet.white()


def neck_scarf():
    sheet = Sheet(TORSO, 256)
    sheet.polygon([(-0.7, 0.5), (0.7, 0.5), (0.7, 0.82), (-0.7, 0.82)])
    sheet.polygon([(0.14, 0.52), (0.42, 0.52), (0.36, 0.0), (0.2, 0.06)])  # the end hanging down
    return sheet.white()


def neck_bowtie():
    sheet = Sheet(TORSO, 256)
    for s in (-1, 1):
        sheet.polygon([(0, 0.6), (s * 0.34, 0.76), (s * 0.34, 0.44)])
    sheet.ellipse(0, 0.6, 0.08, 0.08)
    return sheet.white()


PICTURES = {
    "EyesRound": eyes_round, "EyesDot": eyes_dot, "EyesHappy": eyes_happy,
    "MouthSmile": mouth_smile, "MouthFlat": mouth_flat, "MouthTongue": mouth_tongue,
    "Blush": blush,
    "EarsCat": ears_cat, "EarsFox": ears_fox, "EarsBunny": ears_bunny, "EarsBear": ears_bear,
    "PatternTabby": pattern_tabby, "PatternTabbyBack": pattern_tabby_back, "PatternMask": pattern_mask,
    "PatternPatch": pattern_patch, "PatternPatchBack": pattern_patch_back,
    "FurBelly": fur_belly, "TopBib": top_bib, "TopButtons": top_buttons,
    "NeckScarf": neck_scarf, "NeckBowtie": neck_bowtie,
}

if __name__ == "__main__":
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for name, draw in PICTURES.items():
        draw().save(os.path.join(folder, name + ".png"))
    print(len(PICTURES), "pictures written to", folder)
