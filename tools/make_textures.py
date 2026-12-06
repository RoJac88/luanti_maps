#!/usr/bin/env python3
"""Draws lv_maps' marker textures into textures/. Run from the mod's root: python3 tools/make_textures.py

Every texture is at twice a map pixel: a 16-pixel arrow covers 8 of a map's 128 pixels, as Java's markers do.
Arrows are white, to be tinted with ^[multiply; arrow_N is turned N x 22.5 degrees counterclockwise, and ^[transformR
turns it on by quarters, which gives the 16 facings.
"""
import math
import os
import struct
import zlib

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")


def write_png(path, w, h, pixels):
	raw = b"".join(b"\x00" + bytes(c for p in pixels[y * w:(y + 1) * w] for c in p) for y in range(h))

	def chunk(kind, data):
		return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)

	with open(path, "wb") as f:
		f.write(b"\x89PNG\r\n\x1a\n")
		f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
		f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
		f.write(chunk(b"IEND", b""))


def inside(poly, x, y):
	hit = False
	n = len(poly)
	for i in range(n):
		x1, y1 = poly[i]
		x2, y2 = poly[(i + 1) % n]
		if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
			hit = not hit
	return hit


def raster(size, test, fill, outline=(20, 20, 20, 255), ss=4):
	"""Supersampled coverage of `test`, filled, with a one-pixel dark outline around it."""
	cover = [[0.0] * size for _ in range(size)]
	for y in range(size):
		for x in range(size):
			n = 0
			for sy in range(ss):
				for sx in range(ss):
					if test(x + (sx + 0.5) / ss, y + (sy + 0.5) / ss):
						n += 1
			cover[y][x] = n / (ss * ss)
	pixels = []
	for y in range(size):
		for x in range(size):
			c = cover[y][x]
			if c >= 0.5:
				pixels.append(fill)
				continue
			near = max((cover[y + dy][x + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)
				if 0 <= y + dy < size and 0 <= x + dx < size), default=0)
			pixels.append(outline if near >= 0.5 else (0, 0, 0, 0))
	return pixels


def arrow(step):
	# Pointing up (north) at step 0; y grows down, so counterclockwise on screen is a negative angle.
	a = -math.radians(22.5 * step)
	shape = [(0, -6.5), (4.6, 5.5), (0, 2.6), (-4.6, 5.5)]
	poly = [(8 + x * math.cos(a) - y * math.sin(a), 8 + x * math.sin(a) + y * math.cos(a)) for x, y in shape]
	return raster(16, lambda x, y: inside(poly, x, y), (255, 255, 255, 255))


def dot(radius):
	return raster(16, lambda x, y: (x - 8) ** 2 + (y - 8) ** 2 <= radius ** 2, (255, 255, 255, 255))


def banner():
	pole = [(4, 1), (5.5, 1), (5.5, 15), (4, 15)]
	cloth = [(5.5, 2), (13, 2), (13, 10), (9.25, 8.2), (5.5, 10)]
	px = raster(16, lambda x, y: inside(cloth, x, y), (255, 255, 255, 255))
	for y in range(16):
		for x in range(16):
			if inside(pole, x + 0.5, y + 0.5):
				px[y * 16 + x] = (90, 64, 40, 255)
	return px


# Icons: 9 by 9 drawings, "." clear, doubled to 18 by 18.
ICONS = {
	"ocean_temple": ({"k": (16, 28, 40), "a": (64, 196, 184), "b": (24, 118, 120)}, [
		"....k....",
		"...kak...",
		"..kaaak..",
		"..kbbbk..",
		".kaaaaak.",
		".kbbbbbk.",
		"kaaaaaaak",
		"kbbabbabk",
		"kkkkkkkkk",
	]),
	"woodland_cabin": ({"k": (24, 20, 16), "g": (150, 44, 32), "w": (214, 182, 128), "d": (92, 58, 32)}, [
		"....k....",
		"...kgk...",
		"..kgggk..",
		".kgggggk.",
		"kkkkkkkkk",
		".kwwwwwk.",
		".kwkwdwk.",
		".kwwwdwk.",
		".kkkkkkk.",
	]),
	"buried_treasure": ({"r": (200, 30, 30), "k": (60, 10, 10)}, [
		"kk.....kk",
		"krk...krk",
		".krk.krk.",
		"..krkrk..",
		"...krk...",
		"..krkrk..",
		".krk.krk.",
		"krk...krk",
		"kk.....kk",
	]),
	"trial_chambers": ({"k": (30, 24, 20), "c": (196, 112, 60), "t": (70, 150, 160)}, [
		".kkkkkkk.",
		"kccccccck",
		"kctttttck",
		"kctkkktck",
		"kctk.ktck",
		"kctkkktck",
		"kctttttck",
		"kccccccck",
		".kkkkkkk.",
	]),
	"desert_pyramid": ({"k": (60, 40, 20), "s": (226, 196, 120), "o": (196, 120, 50)}, [
		"....k....",
		"...ksk...",
		"..kssok..",
		"..ksssk..",
		".ksosssk.",
		".kssssok.",
		"kssssosk.",
		"ksossssk.",
		"kkkkkkkkk",
	]),
	"jungle_pyramid": ({"k": (24, 32, 20), "m": (120, 130, 100), "g": (60, 130, 50)}, [
		"...kkk...",
		"...kmk...",
		"..kmmmk..",
		"..kgmgk..",
		".kmmmmmk.",
		".kmgmmgk.",
		"kmmmmmmmk",
		"kgmmgmmgk",
		"kkkkkkkkk",
	]),
	"swamp_hut": ({"k": (24, 24, 16), "p": (110, 60, 120), "w": (120, 90, 60), "d": (60, 40, 24)}, [
		"....k....",
		"...kpk...",
		"..kpppk..",
		".kpppppk.",
		"kkkkkkkkk",
		".kwwwwwk.",
		".kwwdwwk.",
		".kkkkkkk.",
		".k.k.k.k.",
	]),
	"ocean_ruins": ({"k": (20, 30, 30), "s": (120, 140, 130), "m": (70, 110, 90)}, [
		".........",
		".k.....k.",
		"ksk...kmk",
		"kmk.k.ksk",
		"ksk.ksksk",
		"kskkkmksk",
		"kmssssssk",
		"kssmssmsk",
		"kkkkkkkkk",
	]),
	"mineshaft": ({"k": (30, 24, 16), "w": (150, 110, 60), "r": (150, 150, 150)}, [
		"kkkkkkkkk",
		"kwwwwwwwk",
		"kwk...kwk",
		"kwk...kwk",
		"kwk.r.kwk",
		"kwkrrrkwk",
		"kwrrkrrwk",
		"kwk...kwk",
		"kkk...kkk",
	]),
}


def icon(palette, rows):
	px = []
	for row in rows:
		line = []
		for ch in row:
			c = palette.get(ch)
			line.append((c[0], c[1], c[2], 255) if c else (0, 0, 0, 0))
		doubled = [p for p in line for _ in range(2)]
		px.extend(doubled)
		px.extend(doubled)
	return px


def main():
	os.makedirs(OUT, exist_ok=True)
	for step in range(4):
		write_png(os.path.join(OUT, "lv_maps_arrow_%d.png" % step), 16, 16, arrow(step))
	write_png(os.path.join(OUT, "lv_maps_dot_large.png"), 16, 16, dot(3.5))
	write_png(os.path.join(OUT, "lv_maps_dot_small.png"), 16, 16, dot(2.2))
	write_png(os.path.join(OUT, "lv_maps_banner.png"), 16, 16, banner())
	for name, (palette, rows) in ICONS.items():
		assert len(rows) == 9 and all(len(r) == 9 for r in rows), name
		write_png(os.path.join(OUT, "lv_maps_icon_%s.png" % name), 18, 18, icon(palette, rows))


if __name__ == "__main__":
	main()
