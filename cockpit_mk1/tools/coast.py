"""Bake deterministic field data and original shader textures. Requires NumPy only."""
import struct
import zlib
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1] / 'apps/cockpit_mk1/assets/field'
ROOT.mkdir(exist_ok=True)
rng = np.random.default_rng(20691)


def png(name, *channels):
    data = np.clip(np.stack(channels, -1), 0, 255).astype('uint8')
    h, w, n = data.shape

    def chunk(key, value):
        return (struct.pack('>I', len(value)) + key + value
                + struct.pack('>I', zlib.crc32(key + value) & 0xffffffff))

    header = struct.pack('>2I5B', w, h, 8, 6 if n == 4 else 2, 0, 0, 0)
    rows = b''.join(b'\0' + row.tobytes() for row in data)
    (ROOT / (name+'.png')).write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header)
                                       + chunk(b'IDAT', zlib.compress(rows, 8)) + chunk(b'IEND', b''))


def ramp(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def noise(size, cells):
    # Periodic lattice with smooth interpolation. Texture edges share the same neighbours.
    lattice = rng.uniform(-1, 1, (cells, cells)).astype('f')
    p = np.arange(size, dtype='f') * cells / size
    i = p.astype(int)
    j = (i+1) % cells
    f = ramp(0, 1, p-i.astype('f'))
    row = lattice[:, i]*(1-f) + lattice[:, j]*f
    return row[i, :]*(1-f[:, None]) + row[j, :]*f[:, None]


def terrain():
    size = 1025
    axis = np.arange(size, dtype='f') * 4 - 2048
    x, z = axis[None, :], axis[:, None]
    broad, mid, fine, grain, grit, speck = [noise(size, n) for n in (12, 32, 75, 154, 341, 650)]
    rough = fine + .6*grain + .32*grit + .21*speck
    # A sheltered cove between two headlands, with a second, exposed outer coast.
    shore = (195 + 36*np.sin(z*.013) + 24*np.cos(z*.024) + 30*mid + 11*rough
             + 420*np.exp(-((z+824)/257)**2) + 230*np.exp(-((z-554)/181)**2)
             + 168*np.sin(z*.007)*ramp(240, 1000, abs(z)))
    inland = np.minimum(shore-x, 1800-np.hypot(x+170, z+64)+85*mid+20*rough)
    # An uninterrupted strip of level ground for the two pads, aprons and training rails.
    radius = np.hypot(np.maximum(abs(x)-86, 0), np.maximum(abs(z+111)-152, 0))
    cliffs = ramp(255, 490, abs(z)) * ramp(-7, 54, inland)
    bed = -6 + np.minimum(inland*(.23+.047*mid), 6) + cliffs*(18+13*mid+5*rough)
    foothill = np.clip(radius-22+mid*13+rough*6, 0, 240)
    bank = ramp(0, 160, foothill)
    height = 18*bank + ramp(30, 350, radius)*(20+mid*13+rough*5)
    for cx, cz, wx, wz, peak in [(-445,-285,219,294,122), (-220,-648,317,171,87),
                                (135,-776,150,190,102), (-770,-1005,309,284,240),
                                (-925,140,253,360,230), (-285,324,172,193,83),
                                (-430,846,372,237,175), (275,606,159,125,62),
                                (392,-899,175,145,44), (-669,-1415,680,178,158),
                                (-1330,-545,200,460,165)]:
        height += peak*np.exp(-((x+38*mid-cx)/wx)**2-((z+42*broad-cz)/wz)**2)
    ridges = (1.03 + .26*broad - .26*abs(mid+.3*fine) + .095*rough)
    relief = ramp(11, 154, radius+mid*18+rough*5)
    h = bed + height*relief*ridges*ramp(16, 141+65*broad, inland)
    h += (1.2*rough + mid*2)*ramp(6, 64, radius)*ramp(-14, 32, inland)
    # Outcrops, stacks and wooded islets.
    for cx, cz, wx, wz, peak in [(470,-281,119,48,28),(508,-281,60,47,32),(433,-300,73,35,21),
                                (571,-327,57,35,16),(520,-223,21,18,8),(377,-254,26,20,12),
                                (355,117,32,42,18),(298,90,12,17,7),(789,334,101,156,46),
                                (842,-657,65,71,39),(952,-720,35,41,15),(1223,-860,200,297,118),
                                (1206,750,145,212,68),(768,155,24,39,14)]:
        d = np.hypot((x-cx+8*rough)/wx, (z-cz+5*rough+.22*(x-cx))/wz)
        h = np.maximum(h, -6+(peak+7)*(1-d**1.65)+peak*(.14*rough+.23*mid))
    h = np.maximum(h, -28)
    h[radius <= 8] = 0
    # Cavity shade and patchy forest cover stored alongside the surface elevation.
    slope = np.hypot(*np.gradient(h, 4))
    occ = 0
    for offset in (2, 6, 16, 40):
        neighbours = sum(np.roll(h, s*offset, a) for s in (-1, 1) for a in (0, 1))*.25
        occ += np.maximum(neighbours-h, 0) / (4*offset)
    cover = ramp(.06, .86, .77+noise(size, 43)*.54+.32*grain+.17*grit)
    cover *= (ramp(6, 38, radius+rough*8)*ramp(0, 6, h)
              * ramp(1.42, .69, slope)*ramp(239, 143, h+rough*29))
    cover[radius <= 8] = 0
    raw = np.rint((h+32)*128).astype('int32')
    png('survey', raw >> 8, raw & 255, 255*np.clip(1-.65*occ, .33, 1), 255*cover)
    print('height range', h.min(), h.max(), 'forest ha', round(cover.sum()*.0016))
    for x0, z0 in [(-175,90),(-160,15),(-230,165),(315,216),(146,21),(110,-368),(-400,-220)]:
        print(x0,z0, h[512+z0//4,512+x0//4])


def weather():
    # Red is cloud/soil, GB encode the slope of ripples with multi-scale detail.
    n = 512
    cloud = sum(noise(n, 4 << i)*.54**i for i in range(7))
    wave = sum(noise(n, 8 << i)*.76**i for i in range(6))
    dy, dx = [(np.roll(wave, 1, a)-np.roll(wave, -1, a)) for a in (0, 1)]
    png('weather', 128+cloud*92, 128+dx*171, 128+dy*171)


def conifer():
    # Layer irregular boughs with downward twig fans, dark near the trunk.
    y, x = np.mgrid[0:512, 0:256]
    trunk = abs(x-128) < (y*.008+1.0)
    shade = np.where(trunk, .34, 0.)
    for row in range(79):
        top = 425-row*5.34
        for side in [-1, 1]:
            span = (top*.232+5)*rng.uniform(.41, 1.14)
            base = top+rng.normal()*4
            tilt = rng.uniform(.12,.68)
            light = rng.uniform(.55,1.10)
            for t in np.linspace(0, 1, 35):
                bx = 128+int(t*span*side+2*rng.normal())
                by = int(base+t*span*(tilt-.32*t)+3*rng.normal())
                length = int((1-t*.76)*rng.uniform(.10,.56)*span)+2
                i = np.arange(length)
                u = (bx+side*i*rng.uniform(.09,.82)+rng.normal(size=length)*1.9).astype(int)
                v = (by+i+rng.normal(size=length)*1.5).astype(int)
                good = (u>0)&(u<255)&(v>=0)&(v<499)
                shade[v[good],u[good]] = (light*(.67+.32*t)*(1-.54*i[good]/length))
    alpha = shade>0
    value = np.maximum(shade,np.roll(shade, 1, 1)*.84)
    value += rng.normal(0,.05,value.shape)*alpha
    value *= 1.21-y*.00062
    png('fir', value*202, value*244, value*190, (alpha | (value>0))*255)


if __name__ == '__main__':
    terrain()
    weather()
    conifer()
