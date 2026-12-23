"""Generate seamless colour and relief maps for the facility with stdlib only."""
from math import cos, floor, hypot, pi, sqrt
from pathlib import Path
from random import Random
import struct
import zlib

SIZE = 512
OUT = Path(__file__).resolve().parents[1] / "apps/cockpit_mk1/assets/facility"


def save_png(path, pixels):
    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff))

    rows = b"".join(b"\x00" + pixels[i:i+SIZE*3] for i in range(0, len(pixels), SIZE*3))
    header = struct.pack(">2I5B", SIZE, SIZE, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(rows, 8)) + chunk(b"IEND", b""))


def interpolate_grid(frequency, rng):
    grid = [[rng.random() for _ in range(frequency)] for _ in range(frequency)]
    samples = []
    for i in range(SIZE):
        pos = i * frequency / SIZE
        cell = floor(pos)
        frac = pos - cell
        samples.append((cell, (cell+1) % frequency, frac*frac*(3-2*frac)))
    result = []
    for a, b, v in samples:
        for x, y, u in samples:
            top = grid[a][x]*(1-u) + grid[a][y]*u
            bottom = grid[b][x]*(1-u) + grid[b][y]*u
            result.append(top*(1-v) + bottom*v)
    return result


def byte(value):
    return round(max(0, min(1, value))*255)


def bake(name, base, roughness, metallic, seed, relief):
    rng = Random(seed)
    broad = interpolate_grid(4, rng)
    mottling = interpolate_grid(27, rng)
    pores = interpolate_grid(121, rng)
    albedo = bytearray()
    heights = []
    for i, fleck in enumerate(pores):
        x = (i % SIZE) / SIZE
        y = (i // SIZE) / SIZE
        low = broad[i] - 0.5
        middle = mottling[i] - 0.5
        grain = fleck - 0.5
        seam = 0.0
        brush = 0.0
        if name == "concrete":
            distance = min(x,1-x,y,1-y)
            seam = max(0, 1-distance*240)
        if name == "alloy":
            brush = 0.055*cos(y*2*pi*65 + broad[i]*1.8) + 0.037*cos(y*2*pi*157)
            grain *= 0.29
        if name == "basalt":
            grain *= 1.27
        colour = 0.14*low + 0.07*middle + 0.06*grain + 0.25*brush - 0.14*seam
        albedo.extend(byte(c+colour) for c in base)
        heights.append(relief*(0.27*grain+0.32*middle+brush-0.65*seam))

    normal = bytearray()
    orm = bytearray()
    # Offline height-field AO: average horizon occlusion in eight
    # directions. Retain the highest slope found at four sample distances.
    dirs = [(1,0),(-1,0),(0,1),(0,-1),(1,1),(-1,1),(1,-1),(-1,-1)]
    offsets = [[(dx*d,dy*d,1/(hypot(dx,dy)*d)) for d in (1,3,8,18)] for dx,dy in dirs]
    mask = SIZE-1
    for y in range(SIZE):
        row = y*SIZE
        for x in range(SIZE):
            i = row+x
            height = heights[i]
            dx = 0.5*(heights[row+((x+1)&mask)]-heights[row+((x-1)&mask)])
            dy = 0.5*(heights[((y+1)&mask)*SIZE+x]-heights[((y-1)&mask)*SIZE+x])
            scale = 1/sqrt(dx*dx+dy*dy+1)
            normal.extend((byte(0.5-0.5*dx*scale), byte(0.5-0.5*dy*scale), byte(0.5+0.5*scale)))
            occlusion = 0.0
            for direction in offsets:
                slope = max(0.0,max((heights[((y+sy)&mask)*SIZE+((x+sx)&mask)]-height)*weight
                                    for sx,sy,weight in direction))
                occlusion += slope/sqrt(1+slope*slope)
            orm.extend((byte(1-0.85*occlusion/8), byte(roughness+(mottling[i]-0.5)*0.17), byte(metallic)))

    for channel, data in (("color",albedo),("normal",normal),("orm",orm)):
        save_png(OUT / f"{name}_{channel}.png",data)


if __name__ == "__main__":
    OUT.mkdir(parents=True,exist_ok=True)
    bake("concrete", (0.51,0.50,0.47), 0.87, 0.0, 114, 1.7)
    bake("asphalt", (0.30,0.31,0.31), 0.94, 0.0, 319, 2.3)
    bake("alloy", (0.66,0.68,0.69), 0.5, 0.45, 541, 1.35)
    bake("basalt", (0.49,0.46,0.42), 0.91, 0.0, 719, 2.6)
    print("12 PBR textures generated in", OUT)
