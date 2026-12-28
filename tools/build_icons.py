#!/usr/bin/env python3
"""Rebuild original geometric BagMarks pictograms (development only: Pillow).

The masks are white with dark outlines for tinting in WoW.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SCALE = 8

# A dollar sign on the 16-unit grid: an S curve and the bar through it.
DOLLAR_S = ((11.6, 4.3), (10.6, 3.3), (9, 2.8), (7, 2.8), (5.4, 3.4), (4.5, 4.6), (4.6, 6), (5.6, 7),
            (7.2, 7.6), (8.8, 8.1), (10.4, 8.8), (11.4, 9.9), (11.4, 11.4), (10.5, 12.6), (9, 13.2),
            (7, 13.2), (5.4, 12.7), (4.3, 11.6))
DOLLAR_BAR = ((8, 1), (8, 15))


def dollar_paths(cx=8, cy=8, scale=1, bar=1):
    """The dollar sign moved to (cx, cy) and scaled; bar trims the vertical stroke."""
    def place(points):
        return tuple((cx + (x - 8) * scale, cy + (y - 8) * scale) for x, y in points)
    (_, top), (_, bottom) = DOLLAR_BAR
    trimmed = ((8, 8 - (8 - top) * bar), (8, 8 + (bottom - 8) * bar))
    return place(DOLLAR_S), place(trimmed)


def icon(kind):
    image = Image.new("RGBA", (16 * SCALE, 16 * SCALE))
    draw = ImageDraw.Draw(image)

    def line(points, fill, width=1):
        draw.line([(int(x * SCALE), int(y * SCALE)) for x, y in points], fill=fill,
                  width=int(width * SCALE), joint="curve")

    def box(bounds, fill, radius=0):
        draw.rounded_rectangle(tuple(int(v * SCALE) for v in bounds),
                               radius=int(radius * SCALE), fill=fill)

    white, dark = (255, 255, 255, 255), (16, 20, 25, 255)

    def outlined(paths, inner, outer):
        # Draw every outline first so the white strokes stay joined where they cross.
        for color, width in ((dark, outer), (white, inner)):
            radius = width * SCALE / 2
            for path in paths:
                line(path, color, width)
                for x, y in (path[0], path[-1]):
                    draw.ellipse((x * SCALE - radius, y * SCALE - radius, x * SCALE + radius, y * SCALE + radius), fill=color)

    if kind == "Auction":  # A bold dollar sign
        outlined(dollar_paths(), 2.5, 4.4)
    elif kind == "Lock":
        box((3.25, .6, 12.75, 11), dark, 4.5)
        box((4.4, 1.7, 11.6, 10.5), white, 3.4)
        box((6.1, 3.45, 9.9, 8.3), dark, 1.9)
        box((1.5, 6, 14.5, 15.5), dark, 2)
        box((2.8, 7.2, 13.2, 14.25), white, 1)
        box((6.6, 8.7, 9.4, 11.4), dark, 1.35)
        box((7.25, 10, 8.75, 12.75), dark, .4)
    elif kind == "Junk":
        box((2.5, 4, 13.5, 15.4), dark, 2)
        box((3.8, 5.3, 12.2, 14.15), white, 1.2)
        box((5, .8, 11, 4.5), dark, 1.4)
        box((6.2, 1.9, 9.8, 4.5), white, .4)
        box((.8, 3, 15.2, 6.3), dark, 1)
        box((1.9, 4, 14.1, 5.15), white, .5)
        for x in (6.4, 9.6):
            box((x - .55, 7.7, x + .55, 12.35), dark, .4)
    elif kind == "Bank":  # A columned bank hall
        draw.polygon([(int(x * SCALE), int(y * SCALE)) for x, y in ((.4, 6.4), (8, .4), (15.6, 6.4))], fill=dark)
        draw.polygon([(int(x * SCALE), int(y * SCALE)) for x, y in ((3.1, 5.2), (8, 1.9), (12.9, 5.2))], fill=white)
        box((1, 5.4, 15, 7.6), dark, .4)
        box((2.1, 6.1, 13.9, 6.9), white, .2)
        for x in (3.6, 8, 12.4):
            box((x - 1.6, 7.2, x + 1.6, 12.8), dark, .4)
            box((x - .7, 7.6, x + .7, 12.4), white, .2)
        box((.6, 12.2, 15.4, 15.6), dark, .8)
        box((1.8, 13.2, 14.2, 14.6), white, .4)
    elif kind == "BankAlt":  # A person, unlike the Bank mark's building
        box((.8, 8.2, 15.2, 15.6), dark, 5)
        box((2.2, 9.6, 13.8, 14.3), white, 3.6)
        box((3.5, .3, 12.5, 9.5), dark, 4.5)
        box((4.9, 1.7, 11.1, 8.1), white, 3.1)
    elif kind == "Disenchant":  # Faceted shard and a detached splinter
        shard = [(4, 3), (9, .6), (12, 5), (7, 15.4), (2, 10)]
        draw.polygon([(int(x * SCALE), int(y * SCALE)) for x, y in shard], fill=white)
        line(shard + shard[:1], dark, 1.3)
        line([(9, 1), (6.5, 6.5), (7, 14.5)], dark, 1)
        line([(3, 6), (6.5, 6.5), (11.4, 5)], dark, 1)
        chip = [(13.6, 8.5), (15.5, 11), (11.1, 14), (11.7, 10.4)]
        draw.polygon([(int(x * SCALE), int(y * SCALE)) for x, y in chip], fill=white)
        line(chip + chip[:1], dark, 1)
    else:
        box((.5, 2.5, 15.5, 14), dark, 1.9)
        box((1.85, 3.8, 14.15, 12.7), white, .75)
        line([(1.7, 4.25), (8, 9.4), (14.3, 4.25)], dark, 1.6)
    return image.resize((32, 32), Image.Resampling.LANCZOS)


def themed_icon(theme, kind):
    image = Image.new("RGBA", (16 * SCALE, 16 * SCALE))
    draw = ImageDraw.Draw(image)
    ink, paper = "#10151b", "#ffffff"

    def points(vertices):
        return [(round(x * SCALE), round(y * SCALE)) for x, y in vertices]

    def shape(*vertices):
        path = points(vertices)
        draw.polygon(path, fill=paper)
        draw.line(path + path[:1], fill=ink, width=round(SCALE * 1.25), joint="curve")

    def cut(*vertices):
        draw.line(points(vertices), fill=ink, width=round(SCALE * 1.3), joint="curve")

    def stroke(*vertices, width=2):
        for color, weight in ((ink, width + 1.8), (paper, width)):
            path = points(vertices)
            draw.line(path, fill=color, width=round(SCALE * weight), joint="curve")
            radius = round(SCALE * weight / 2)
            for x, y in (path[0], path[-1]):
                draw.ellipse((x-radius, y-radius, x+radius, y+radius), fill=color)

    def disc(bounds, fill=paper):
        draw.ellipse(tuple(round(v * SCALE) for v in bounds), fill=fill, outline=ink, width=round(SCALE * 1.2))

    def strokes(*paths, width=2):
        # Outlines first, so crossing strokes stay joined in the tinted color.
        for color, weight in ((ink, width + 1.8), (paper, width)):
            radius = round(SCALE * weight / 2)
            for vertices in paths:
                path = points(vertices)
                draw.line(path, fill=color, width=round(SCALE * weight), joint="curve")
                for x, y in (path[0], path[-1]):
                    draw.ellipse((x-radius, y-radius, x+radius, y+radius), fill=color)

    def dollar_cut(cx, cy, scale, width=1.3):
        for path in dollar_paths(cx, cy, scale, .85):
            draw.line(points(path), fill=ink, width=round(SCALE * width), joint="curve")

    if kind == "Auction":
        if theme == "Heraldry":  # A bezant: a plain gold roundel
            disc((1, 1, 15, 15)); dollar_cut(8, 8, .72)
        elif theme == "Runic":  # An angular, carved dollar
            strokes(((11.5, 3), (4.5, 3), (4.5, 7.6), (11.5, 8.4), (11.5, 13), (4.5, 13)), ((8, 1), (8, 15)), width=2)
        elif theme == "Workshop":  # Price tag
            shape((1, 8), (5, 3), (15, 3), (15, 13), (5, 13))
            disc((2.9, 6.9, 5.1, 9.1), ink); dollar_cut(10.4, 8, .52, 1.1)
        elif theme == "Ledger":  # Penned dollar
            strokes(*dollar_paths(), width=2.2)
        elif theme == "Nautical":  # A piece of eight
            shape((5.3, 1), (10.7, 1), (15, 5.3), (15, 10.7), (10.7, 15), (5.3, 15), (1, 10.7), (1, 5.3))
            dollar_cut(8, 8, .7)
        elif theme == "Postage":  # Dollar on a perforated stamp
            shape((1.5, 1.5), (5, 1.5), (6, 3), (8, 1.5), (10, 3), (11, 1.5), (14.5, 1.5),
                  (14.5, 14.5), (11, 14.5), (10, 13), (8, 14.5), (6, 13), (5, 14.5), (1.5, 14.5))
            dollar_cut(8, 8, .62)
        else:  # Letters
            strokes(*dollar_paths(), width=2.8)
        return image.resize((32, 32), Image.Resampling.LANCZOS)

    if kind == "Bank":
        if theme == "Heraldry":  # A castle keep
            shape((2, 15), (2, 2), (4.7, 2), (4.7, 4.5), (6.7, 4.5), (6.7, 2), (9.3, 2), (9.3, 4.5),
                  (11.3, 4.5), (11.3, 2), (14, 2), (14, 15))
            draw.polygon(points(((6.3, 15), (6.3, 10.5), (8, 8.8), (9.7, 10.5), (9.7, 15))), fill=ink)
        elif theme == "Runic":  # Othala, the rune of an estate
            strokes(((8, 1.2), (12.6, 5.8), (4.6, 13.8)), ((8, 1.2), (3.4, 5.8), (11.4, 13.8)), width=1.9)
        elif theme == "Workshop":  # A strongbox with a dial
            shape((1.5, 1.5), (14.5, 1.5), (14.5, 13.2), (1.5, 13.2))
            disc((5, 4.2, 11, 10.2)); disc((7.2, 6.4, 8.8, 8), ink)
            draw.rectangle(tuple(round(v * SCALE) for v in (2.5, 13.2, 4.5, 15)), fill=ink)
            draw.rectangle(tuple(round(v * SCALE) for v in (11.5, 13.2, 13.5, 15)), fill=ink)
        elif theme == "Ledger":  # A deposit arrow into a tray
            strokes(((8, 1.5), (8, 9)), ((4.6, 5.8), (8, 9.2), (11.4, 5.8)), ((2, 10), (2, 14), (14, 14), (14, 10)), width=2)
        elif theme == "Nautical":  # A treasure chest
            shape((1.5, 7), (14.5, 7), (14.5, 14.5), (1.5, 14.5))
            shape((1.5, 7), (2.5, 3), (5, 1.8), (11, 1.8), (13.5, 3), (14.5, 7))
            draw.rectangle(tuple(round(v * SCALE) for v in (6.8, 5.8, 9.2, 9.6)), fill=ink)
        elif theme == "Postage":  # A bank hall on a perforated stamp
            shape((1.5, 1.5), (5, 1.5), (6, 3), (8, 1.5), (10, 3), (11, 1.5), (14.5, 1.5),
                  (14.5, 14.5), (11, 14.5), (10, 13), (8, 14.5), (6, 13), (5, 14.5), (1.5, 14.5))
            draw.polygon(points(((3.8, 6.8), (8, 3.8), (12.2, 6.8))), fill=ink)
            for x in (5, 8, 11):
                draw.rectangle(tuple(round(v * SCALE) for v in (x - .7, 7.4, x + .7, 10.8)), fill=ink)
            draw.rectangle(tuple(round(v * SCALE) for v in (3.8, 11.3, 12.2, 12.5)), fill=ink)
        else:  # Letters
            stroke((3.5, 8), (9, 8), (11, 7.2), (11.8, 5.2), (11, 3.3), (9, 2.5), (3.5, 2.5), (3.5, 13.5),
                   (9.8, 13.5), (11.9, 12.7), (12.8, 10.8), (11.8, 8.9), (9.5, 8), (3.5, 8), width=2.8)
        return image.resize((32, 32), Image.Resampling.LANCZOS)

    if kind == "BankAlt":  # Always a person, so it never reads as a bank
        if theme == "Heraldry":  # A knight's helm
            shape((8, 1), (12, 2.6), (13.6, 6.5), (13, 12), (8, 15), (3, 12), (2.4, 6.5), (4, 2.6))
            cut((4, 7), (12, 7)); cut((8, 7), (8, 13))
        elif theme == "Runic":  # Mannaz, the rune of a person
            strokes(((3, 14.5), (3, 1.8), (13, 8.2)), ((13, 14.5), (13, 1.8), (3, 8.2)), width=1.9)
        elif theme == "Workshop":  # A worker in a flat cap
            shape((1.5, 15), (2.5, 11), (6, 9.2), (10, 9.2), (13.5, 11), (14.5, 15))
            disc((4.2, 2.4, 11.8, 10)); shape((3.4, 5), (4.5, 1.6), (10.5, 1.2), (12, 3.6), (15, 5))
        elif theme == "Ledger":  # A penned figure
            strokes(((8, 1.8), (10.4, 2.9), (11.2, 5), (10.4, 7.1), (8, 8.2), (5.6, 7.1), (4.8, 5), (5.6, 2.9), (8, 1.8)),
                    ((1.9, 14), (3.4, 11.8), (6, 10.9), (10, 10.9), (12.6, 11.8), (14.1, 14)), width=1.9)
        elif theme == "Nautical":  # A captain in a cocked hat
            shape((1.5, 15), (2.5, 11.4), (6, 10), (10, 10), (13.5, 11.4), (14.5, 15))
            disc((4.4, 3.4, 11.6, 10.6)); shape((.8, 5.6), (3.6, 1.8), (8, .8), (12.4, 1.8), (15.2, 5.6), (8, 4.6))
        elif theme == "Postage":  # A portrait on a perforated stamp
            shape((1.5, 1.5), (5, 1.5), (6, 3), (8, 1.5), (10, 3), (11, 1.5), (14.5, 1.5),
                  (14.5, 14.5), (11, 14.5), (10, 13), (8, 14.5), (6, 13), (5, 14.5), (1.5, 14.5))
            disc((5.7, 3.6, 10.3, 8.2), ink)
            draw.polygon(points(((3.9, 12.2), (4.6, 10), (6.4, 9), (9.6, 9), (11.4, 10), (12.1, 12.2))), fill=ink)
        else:  # Letters: C for character
            stroke((12.4, 4.6), (10.8, 3), (8.4, 2.5), (5.8, 3.2), (4, 5.2), (3.5, 8), (4, 10.8), (5.8, 12.8),
                   (8.4, 13.5), (10.8, 13), (12.4, 11.4), width=2.8)
        return image.resize((32, 32), Image.Resampling.LANCZOS)

    if theme == "Heraldry":
        if kind == "Lock":  # Heater shield
            shape((2, 2), (8, 3), (14, 2), (13, 9), (11, 12), (8, 15), (5, 13), (3, 10))
            cut((4.6, 6), (8, 8.4), (11.4, 6))
        elif kind == "Junk":  # Broken sword
            shape((1.3, 1), (6, 2.5), (8, 5.5), (4.5, 7.7), (2, 5))
            stroke((7.4, 8.3), (13.7, 14.1), width=2.3)
            stroke((7.2, 13.1), (12.7, 7.4), width=2)
        elif kind == "Disenchant":  # A heraldic star
            shape((8, .7), (10, 5.7), (15, 7.5), (10.2, 10), (8, 15.3), (5.8, 10), (1, 7.5), (6, 5.7))
            cut((8, 4.4), (8, 10))
        else:  # Messenger's pennant
            stroke((3, 14), (3, 2), width=1.5)
            shape((3, 1.5), (15, 2), (11.5, 6), (15, 9.5), (3, 9))
    elif theme == "Runic":
        if kind == "Lock":
            shape((8, 1), (14, 7), (11, 13), (8, 15), (5, 13), (2, 7))
            cut((5, 8.5), (8, 4.5), (11, 8.5))
        elif kind == "Junk":
            shape((7, 1), (14, 4.5), (10, 5.5), (11, 6.5), (2, 8.5))
            shape((14, 8), (9, 15), (2, 12.5), (6.5, 10.5), (5.5, 9.5))
        elif kind == "Disenchant":  # Forked lightning rune
            shape((9, .7), (14, .7), (9, 6.5), (13.3, 6.5), (3.2, 15.4), (6.9, 9), (2.2, 9))
        else:
            shape((2, 1), (14, 8), (2, 15), (6, 8))
            cut((5, 5), (10, 8), (5, 11))
    elif theme == "Workshop":
        if kind == "Lock":  # Ward key
            stroke((8, 7), (14, 13), (12, 15), width=2)
            disc((1, 1, 10, 10)); disc((3.5, 3.5, 7, 7), ink)
        elif kind == "Junk":  # Damaged gear
            shape((6, 1), (10, 1), (11, 4), (14, 3), (15, 6), (12, 8), (15, 11), (12, 14), (9, 12), (8, 15), (4, 14), (4, 11), (1, 10), (2, 6), (5, 6))
            disc((5, 5, 10, 10), ink)
        elif kind == "Disenchant":  # Jeweler's hammer and crystal
            stroke((3, 14), (8, 5), width=2.1)
            shape((4, 1), (8, 1), (12, 5), (10, 8), (6, 5), (3, 4))
            shape((12.5, 9), (15, 11), (12, 15), (10, 12))
        else:  # Packed crate
            shape((1, 4), (8, 1), (15, 4), (15, 12), (8, 15), (1, 12))
            cut((1, 4), (8, 7.7), (15, 4)); cut((8, 7.7), (8, 14))
    elif theme == "Ledger":
        if kind == "Lock":
            stroke((2.3, 8.3), (6.1, 12), (13.7, 3.6), width=3.2)
        elif kind == "Junk":
            shape((3.5, 1.2), (8, 5.8), (12.5, 1.2), (14.8, 3.5), (10.2, 8), (14.8, 12.5), (12.5, 14.8), (8, 10.2), (3.5, 14.8), (1.2, 12.5), (5.8, 8), (1.2, 3.5))
        elif kind == "Disenchant":  # Asterisk
            stroke((8, 2), (8, 14), width=2.3)
            stroke((2.6, 4.7), (13.4, 11.3), width=2.3)
            stroke((2.6, 11.3), (13.4, 4.7), width=2.3)
        else:
            shape((1, 7), (15, 1), (11, 15), (7, 11), (5, 14), (5, 9))
            cut((5.1, 9.5), (11.8, 4.5))
    elif theme == "Nautical":
        if kind == "Lock":
            stroke((8, 5), (8, 13), width=2)
            shape((1, 7), (5, 10), (4, 11), (8, 12), (12, 11), (11, 10), (15, 7), (14, 12), (8, 15), (2, 12))
            disc((4.7, .8, 11.3, 7.4)); disc((6.7, 2.8, 9.3, 5.4), ink)
        elif kind == "Junk":  # Fish bones
            stroke((3, 8), (12, 8), width=1.8)
            stroke((6, 4), (8, 8), (6, 12), width=2)
            shape((10, 3.5), (15.4, 8), (10, 12.5))
            shape((.8, 4.5), (5.5, 8), (.8, 11.5))
        elif kind == "Disenchant":  # Compass rose
            disc((2.3, 2.3, 13.7, 13.7))
            shape((11.7, .7), (10, 10), (4.3, 15.3), (6, 6))
            cut((6, 6), (10, 10))
        else:
            shape((8.5, .8), (8.5, 10), (1.5, 10)); shape((10, 4), (14.7, 10), (10, 10))
            shape((.8, 11.5), (15.2, 11.5), (12, 15), (4, 15))
    elif theme == "Postage":
        if kind == "Lock":  # Wax seal
            shape((5, 8), (12, 8), (14, 15), (10, 13), (8, 15), (6, 12), (2, 14))
            disc((2, .8, 13.5, 12)); cut((4.6, 6), (7, 8.4), (10.6, 4.5))
        elif kind == "Junk":  # Rejected tag
            shape((1, 6), (6, 1), (15, 10), (10, 15))
            disc((4, 3.8, 6.5, 6.3), ink); cut((7.7, 11.4), (11.4, 7.7))
        elif kind == "Disenchant":  # Diamond on a perforated stamp
            shape((1.5, 1.5), (5, 1.5), (6, 3), (8, 1.5), (10, 3), (11, 1.5), (14.5, 1.5),
                  (14.5, 14.5), (11, 14.5), (10, 13), (8, 14.5), (6, 13), (5, 14.5), (1.5, 14.5))
            draw.polygon(points(((8, 4), (11.5, 8), (8, 12), (4.5, 8))), fill=ink)
        else:  # Postcard and stamp
            shape((1, 2), (15, 2), (15, 14), (1, 14))
            cut((3.5, 10), (8.5, 10))
            draw.rectangle((10*SCALE, 4*SCALE, 13*SCALE, 7*SCALE), fill=ink)
    elif theme == "Letters":
        # Single paths keep the colored strokes continuous inside their dark outline.
        letters = {
            "Mail": ((2.5, 13.5), (2.5, 2.5), (8, 8.8), (13.5, 2.5), (13.5, 13.5)),
            "Junk": ((7, 2.5), (12, 2.5), (12, 9.3), (11.5, 11.4),
                     (10, 13), (8, 13.5), (6, 13.3), (4.4, 12.2), (3.5, 10.3)),
            "Disenchant": ((3.5, 2.5), (8, 2.5), (10.5, 3.2), (12.1, 4.7), (13, 7), (13, 9),
                           (12.1, 11.3), (10.5, 12.8), (8, 13.5), (3.5, 13.5), (3.5, 2.5)),
            "Lock": ((4, 2.5), (4, 13.5), (12.5, 13.5)),
        }
        stroke(*letters[kind], width=2.8)
    return image.resize((32, 32), Image.Resampling.LANCZOS)


def color_masks(media):
    # All marks use the same silhouette. WoW applies the state color.
    edge = 32 * SCALE - 1
    bounds = (0, 0, edge, edge)
    ink = "#10151b"
    border = Image.new("RGBA", (edge + 1, edge + 1))
    draw = ImageDraw.Draw(border)
    draw.rounded_rectangle(bounds, radius=3 * SCALE, outline=ink, width=5 * SCALE)
    draw.rounded_rectangle(bounds, radius=3 * SCALE, outline="white", width=4 * SCALE)
    border.resize((32, 32), Image.Resampling.LANCZOS).save(media / "Border.tga", compression=None)

    circle = Image.new("RGBA", border.size)
    draw = ImageDraw.Draw(circle)
    draw.ellipse((SCALE, SCALE, edge - SCALE, edge - SCALE), fill="white", outline=ink, width=2 * SCALE)
    circle.resize((32, 32), Image.Resampling.LANCZOS).save(media / "Circles.tga", compression=None)


def navigation(media):
    """Eleven page icons in Settings.lua order, followed by five control icons."""
    size = 20 * SCALE
    sheet = Image.new("RGBA", (size * 4, size * 4))

    def stroke(*points, weight=1.65):
        path = [(round(x * SCALE), round(y * SCALE)) for x, y in points]
        width = round(weight * SCALE)
        draw.line(path, "white", width=width, joint="curve")
        radius = width // 2
        for x, y in (path[0], path[-1]):
            draw.ellipse((x-radius, y-radius, x+radius, y+radius), fill="white")

    def frame(x1, y1, x2, y2, radius=1.4):
        bounds = tuple(round(n * SCALE) for n in (x1, y1, x2, y2))
        draw.rounded_rectangle(bounds, radius=round(radius * SCALE), outline="white", width=round(1.7 * SCALE))

    for i in range(16):
        tile = Image.new("RGBA", (size, size))
        draw = ImageDraw.Draw(tile)
        if i == 0:  # Inventory slots
            for x in (2, 11):
                for y in (2, 11):
                    frame(x, y, x + 7, y + 7)
        elif i == 1:  # Checked list
            for y in (4, 10, 16):
                stroke((2.5, y), (4, y + 1.5), (7, y - 1.5))
                stroke((10.5, y), (17.5, y))
        elif i == 2:  # Crate
            stroke((2.5, 6), (10, 2), (17.5, 6), (17.5, 14), (10, 18), (2.5, 14), (2.5, 6))
            stroke((2.5, 6), (10, 10), (17.5, 6))
            stroke((10, 10), (10, 18))
            stroke((6.2, 4), (13.8, 8), weight=1.4)
        elif i == 3:  # Branching paths
            stroke((3, 15), (7, 15), (12, 5), (17, 5))
            stroke((3, 5), (7, 5), (8, 7))
            stroke((11, 13), (12, 15), (17, 15))
            for y in (5, 15):
                stroke((14.5, y - 2.5), (17, y), (14.5, y + 2.5))
        elif i == 4:  # Envelope
            frame(1.5, 3.5, 18.5, 16.5, 1.8)
            stroke((2.5, 5), (10, 11), (17.5, 5))
        elif i == 5:  # Anvil
            stroke((2, 5), (7, 5), (7, 3), (18, 3), (18, 8), (14, 9), (13, 13),
                   (16, 15), (16, 17), (5, 17), (5, 15), (8, 13), (7, 10), (4, 9), (2, 5))
            stroke((8, 7), (17, 7), weight=1.3)
        elif i == 6:  # Shield
            stroke((10, 2), (17, 4.5), (16, 12), (14, 15), (10, 18), (6, 15),
                   (4, 12), (3, 4.5), (10, 2))
            stroke((7, 9.5), (9, 11.5), (13, 7.5))
        elif i == 7:  # Settings
            for x, y in ((7, 4), (13, 10), (7, 16)):
                stroke((2.5, y), (x - 2.1, y))
                stroke((x + 2.1, y), (17.5, y))
                frame(x - 2.5, y - 2.5, x + 2.5, y + 2.5, 2.5)
        elif i == 8:  # Item tag
            stroke((2.5, 3), (10.5, 3), (18, 10.5), (10.5, 18), (2.5, 10), (2.5, 3))
            frame(5.5, 5.8, 9, 9.3, 1.75)
        elif i == 9:  # Faceted gem
            stroke((2, 7), (6, 3), (14, 3), (18, 7), (10, 17.5), (2, 7), (18, 7))
            stroke((10, 17), (7, 7), (10, 3), (13, 7), (10, 17), weight=1.3)
        elif i == 10:  # Archive
            frame(1.5, 2.5, 18.5, 7.6)
            stroke((3.5, 7), (3.5, 17), (16.5, 17), (16.5, 7))
            stroke((8, 10.5), (12, 10.5))
        elif i == 11:  # All characters
            frame(4, 2.5, 11, 9.5, 3.5)
            stroke((2, 17), (2, 15), (3, 13), (5, 12), (10, 12), (12, 13), (13, 15), (13, 17))
            stroke((13.5, 3.5), (15.5, 5), (15.5, 8), (13.5, 9.5))
            stroke((14.5, 12), (17, 13.5), (18, 15.5), (18, 17))
        elif i == 12:  # Current character
            frame(6, 2, 14, 10, 4)
            stroke((3, 17.5), (3, 16), (4.5, 13.5), (7, 12.5), (13, 12.5), (15.5, 13.5),
                   (17, 16), (17, 17.5))
        elif i == 13:
            stroke((4, 13), (10, 7), (16, 13), weight=2.2)
        elif i == 14:
            stroke((4, 7), (10, 13), (16, 7), weight=2.2)
        else:  # Requires review
            stroke((2, 16.5), (10, 2.5), (18, 16.5), (2, 16.5))
            stroke((10, 8), (10, 10.5))
            stroke((10, 13.5), (10, 13.5))
        sheet.paste(tile, ((i % 4) * size, (i // 4) * size))
    sheet.resize((128, 128), Image.Resampling.LANCZOS).save(media / "Navigation.tga", compression=None)


if __name__ == "__main__":
    media = ROOT / "Media"
    media.mkdir(exist_ok=True)
    color_masks(media)
    navigation(media)
    for name in ("Lock", "Junk", "Mail", "Disenchant", "Auction", "Bank", "BankAlt"):
        icon(name).save(media / f"{name}.tga", compression=None)
        for theme in ("Heraldry", "Runic", "Workshop", "Ledger", "Nautical", "Postage", "Letters"):
            themed_icon(theme, name).save(media / f"{theme}{name}.tga", compression=None)
    print("Built the BagMarks 32x32 RGBA icon sets.")
