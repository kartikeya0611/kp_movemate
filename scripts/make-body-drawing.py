#!/usr/bin/env python3
"""Makes data/body-drawing.json: the body's shapes, named by the app's parts.

The shapes come from Jsplice/MuscleMap (MIT, data/body-drawing-LICENSE.txt), in the two
files saved in docs/superpowers/specs/slice-13-mockups/body-source/. The source's own
names are partly wrong, so the parts below were matched by hand (the table in the
slice 13 design, "The drawing"). Run from anywhere: python3 scripts/make-body-drawing.py
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs/superpowers/specs/slice-13-mockups/body-source"
OUTPUT = ROOT / "data/body-drawing.json"

# A shape is cut in two by a line: what is inside the outline below is one part, the rest
# the other. Drawn for the half with small x, and mirrored for the other half.
CHEST = ("M340 300 L512 300 L512 350 C470 352 420 372 385 405 L340 420 Z", "upperChest", "lowerChest")
# The long head is the outer half.
BICEPS = ("M240 340 L360.6 340 L290.1 600 L240 600 Z", "bicepsLong", "bicepsShort")
# x becomes MIRROR - x on the other half.
MIRROR = 1023.5

# part: [(shape, pieces)]. A shape's number is its position in the source file's MUSCLES list
# and a piece's number its position within the shape, both from 0. None means every piece.
# What isn't named here is drawn and never lit.
FRONT = {
    "frontShoulder": [(4, None), (9, None)],
    "sideShoulder": [(5, None), (10, None)],
    "upperForearm": [(8, [1]), (13, [0])],
    "upperTraps": [(0, None), (1, None)],
    "upperAbs": [(15, [2, 3]), (16, [0, 1])],
    "lowerAbs": [(15, [0, 1]), (16, [2, 3])],
    "sideAbs": [(14, None), (17, None)],
    "outerQuad": [(18, None), (21, None)],
    "innerQuad": [(19, [0]), (20, [0])],
    "middleQuad": [(19, [2]), (20, [1])],
    "innerThighs": [(26, None), (27, None)],
    "upperCalf": [(24, [2]), (25, [3])],
    # No lower calf from the front: 24.1 is on the inside of one leg and 25.1 on the outside
    # of the other, so they aren't the same muscle. It is lit on the back only.
}
BACK = {
    "sideShoulder": [(3, None), (5, None)],
    "rearShoulder": [(2, None), (4, None)],
    "tricepsLong": [(6, [1]), (8, [0])],
    "tricepsRest": [(6, [0, 2]), (8, [1, 2])],
    "lats": [(14, None), (15, None)],
    "upperBack": [(11, None), (12, None)],
    "upperTraps": [(0, None), (1, None)],
    "lowerBack": [(16, None), (17, None)],
    "sideAbs": [(18, None), (19, None)],
    "hamstrings": [(26, None), (27, None)],
    "mainGlutes": [(20, [0]), (21, [0])],
    "upperGlutes": [(20, [1]), (21, [1])],
    "sideGlutes": [(20, [2]), (21, [2])],
    "innerThighs": [(24, None), (25, None)],
    "upperCalf": [(28, [1, 3]), (29, [2, 3])],
    "lowerCalf": [(28, [0]), (29, [0])],
}
# shape: (cut, mirrored)
FRONT_CUTS = {2: (CHEST, False), 3: (CHEST, True), 11: (BICEPS, False), 6: (BICEPS, True)}


def fail(message):
    sys.exit(f"make-body-drawing: {message}")


def pieces(d):
    """A shape's pieces: it is split at every M."""
    unknown = set(re.findall(r"[A-Za-z]", d)) - set("MLCZ")
    if unknown:
        fail(f"unknown path command {sorted(unknown)}")
    return ["M" + piece.strip() for piece in d.split("M") if piece.strip()]


def mirrored(d):
    """The same path on the other half. Numbers come in x, y pairs."""
    count = 0

    def flip(match):
        nonlocal count
        count += 1
        value = float(match.group())
        return f"{MIRROR - value if count % 2 else value:g}"

    return re.sub(r"\d+(?:\.\d+)?", flip, d)


def read(name):
    """The outline and the MUSCLES list of one source file."""
    text = (SOURCE / name).read_text()
    outline, muscles = text.split("const MUSCLES", 1)
    paths = r'\bd: "([^"]*)"'
    return re.findall(paths, outline), re.findall(paths, muscles)


def side(name, table, cuts):
    outline, muscles = read(name)
    shapes = [pieces(d) for d in muscles]

    parts = {}
    for part, entries in table.items():
        for number, wanted in entries:
            if number >= len(shapes):
                fail(f"{name} has no shape {number} ({part})")
            for piece in range(len(shapes[number])) if wanted is None else wanted:
                if piece >= len(shapes[number]):
                    fail(f"{name} has no shape {number}.{piece} ({part})")
                if (number, piece) in parts:
                    fail(f"{name} shape {number}.{piece} is named twice")
                parts[number, piece] = part
    for number in cuts:
        if number >= len(shapes):
            fail(f"{name} has no shape {number} (cut)")

    result = []
    for number, shape in enumerate(shapes):
        for piece, d in enumerate(shape):
            if number in cuts:
                (line, inside, outside), flipped = cuts[number]
                cut = mirrored(line) if flipped else line
                result.append({"cut": cut, "inside": inside, "outside": outside, "d": d})
            else:
                result.append({"part": parts.get((number, piece)), "d": d})
    return {"outline": " ".join(piece for d in outline for piece in pieces(d)), "shapes": result}


def main():
    front = side("male-front.ts", FRONT, FRONT_CUTS)
    back = side("male-back.ts", BACK, {})

    # One shape per line, so a change can be read.
    def block(data):
        shapes = ",\n".join(json.dumps(shape, separators=(",", ":")) for shape in data["shapes"])
        return f'{{"outline":{json.dumps(data["outline"])},"shapes":[\n{shapes}\n]}}'

    OUTPUT.write_text(f'{{"version":1,\n"front":{block(front)},\n"back":{block(back)}}}\n')
    print(f'{OUTPUT.relative_to(ROOT)}: {len(front["shapes"])} front and {len(back["shapes"])} back shapes')


if __name__ == "__main__":
    main()
