"""Bake EDNA's illustrative gas and dust fields. Run at repo root with NumPy, SciPy and Pillow.

The atlas is a data texture. Each 512-square tile holds 8x8 Z slices of a
64-cubed field. R and G are two independent emission bands, B is extinction.
The last tile holds periodic turbulence for small-scale details in the shader.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates

N = 64
z, y, x = np.mgrid[-1:1:64j, -1:1:64j, -1:1:64j].astype(np.float32)
r = np.sqrt(x*x + y*y + z*z)
rng = np.random.default_rng(9071)


def noise(scale):
    # Repeating fields with matching end planes. Each octave has unit variance.
    data = rng.standard_normal((scale,)*3).astype(np.float32)
    values = map_coordinates(data, [(a+1)*scale/2 for a in (z, y, x)], mode='grid-wrap')
    return (values-values.mean()) / values.std()


def turbulence():
    return sum(noise(s)*w for s, w in [(4, .72), (8, .48), (16, .32), (32, .21), (58, .14)])


def falloff(distance, width):
    return np.exp(-(distance/width)**2)


def volume(name):
    if name == 'detail':
        return [np.clip(.5 + .16*turbulence(), 0, 1) for _ in range(3)]

    # Warp the contours at several scales before adding shock fronts and dust.
    warp = .035 if name in ('ring', 'planetary', 'bipolar', 'horsehead', 'pillars') else .078
    u, v, w = [a + warp*turbulence() for a in (x, y, z)]
    t, f = turbulence(), turbulence()
    filaments = falloff(f, .28)
    gas = np.exp(.85*t - .28) * (.45 + filaments + .45*falloff(f, .9))
    dust = np.exp(1.3*f - .5)
    radius = np.sqrt(u*u + v*v + w*w)
    plane = np.hypot(u, v)
    outer = inner = dark = 0

    def cloud(cx, cy, cz, a, b, c):
        return np.exp(-((u-cx)/a)**2 - ((v-cy)/b)**2 - ((w-cz)/c)**2)

    if name in ('planetary', 'ring', 'remnant', 'rosette'):
        ellipsoid = np.sqrt(u*u + (v*1.17)**2 + (w*.90)**2)
        knots = .35 + .5*gas + .8*filaments
        if name == 'planetary':
            outer = falloff(ellipsoid-.58, .061)*knots + .07*falloff(ellipsoid-.73, .13)*gas
            inner = (.06*falloff(ellipsoid, .43) + .89*falloff(ellipsoid-.38, .047))*knots
            inner *= .35 + 1.5*falloff(w, .19)
        elif name == 'ring':
            torus = np.hypot(plane-.52, w*.78)
            outer = 1.64*falloff(torus, .087)*knots + .043*falloff(ellipsoid-.68, .105)*gas
            inner = 1.86*falloff(plane-.486, .045)*falloff(w, .113)*knots
        elif name == 'remnant':
            outer = falloff(ellipsoid-.48, .21)*(.02 + 3.7*falloff(f, .18))*gas
            inner = falloff(ellipsoid, .34)*(.14 + .66*gas)
        else:
            outer = falloff(plane-.49, .19)*falloff(w, .34)*gas
            inner = falloff(plane-.33, .079)*falloff(w, .28)*knots
            dark = .63*dust*falloff(plane-.55, .19)*falloff(w+.16, .3)
    elif name == 'bipolar':
        lobe = np.hypot(v, w) - .07 - .58*abs(u)
        outer = falloff(lobe, .10)*falloff(u, .7)*(.6 + gas)
        inner = falloff(lobe+.1, .14)*falloff(u, .48)*(.48 + gas)
        dark = cloud(0, 0, 0, .068, .36, .34)*dust
    elif name == 'loop':
        arc = np.hypot(u*.88, v) - .60
        outer = falloff(arc, .12)*falloff(w, .31)*(.6+gas)
        outer *= np.clip(.85-1.6*u-.55*v, 0, 1)
        inner = .63*outer*falloff(arc+.076, .065)
        dark = .28*outer*dust
    elif name == 'california':
        fold = v - .11*np.sin(5*u) - .14*u
        front = np.hypot(fold, w*.78) - .16
        outer = falloff(front, .135)*falloff(u, .72)*gas
        inner = outer*falloff(fold+.158, .066)
        dark = .35*dust*falloff(fold, .13)*falloff(w+.15, .24)
    elif name == 'veil':
        wave = v-.22*np.sin(u*4+w*3)
        outer = falloff(wave, .155)*falloff(w, .36)*falloff(u, .68)*gas
        inner = .78*outer*falloff(wave-.08, .066)
        dark = .35*dust*falloff(wave+.125, .16)*falloff(w+.15, .31)
    elif name in ('dark', 'horsehead', 'pillars'):
        outer = cloud(0, .08, .23, .61, .65, .26)*(.59+.48*gas)
        inner = .33*outer*(.22+filaments)
        if name == 'dark':
            dark = cloud(.0, .0, -.07, .5, .45, .34)*(1+dust)
            inner += .19*gas*falloff(radius-.5, .16)
        elif name == 'horsehead':
            # A broad bank rising into a narrow, wind-sculpted pillar.
            neck = falloff(u+.13+.12*v, .103+np.maximum(0, -v*.25))*falloff(v+.09, .31)
            crest = falloff(v-.196+.25*u, .088)*falloff(u, .196)
            muzzle = falloff(u-.137, .076)*falloff(v-.108, .077)
            bank = falloff(v+.57-.15*u, .19)*falloff(u, .76)
            ridge = (neck+crest+muzzle+bank)*falloff(w+.14, .22)
            inner += .43*gas*falloff(ridge-.12, .09)*falloff(w+.04, .16)
            dark = np.clip(3*ridge-.38, 0, 1)*(.93 + .53*dust)
        else:
            for a, b in [(-.31, .12), (-.03, .27), (.25, -.04)]:
                col = np.hypot(u-a-.28*v, w+.16)
                dark += falloff(col, .114)*np.clip((b-v)/.15, 0, 1)
                inner += falloff(col-.115, .085)*falloff(v-b+.095, .145)*gas
            dark *= 1.15+.68*dust
    elif name == 'reflection':
        outer = .45*cloud(0, 0, 0, .58, .46, .42)*gas
        for a,b,c in [(-.36,.1,.18), (.0,.0,.0), (.24,-.25,-.16), (.45,.16,.12), (-.13,.37,-.24)]:
            inner += cloud(a, b, c, .18, .16, .18)*(.42 + .46*gas)
            outer += .27*cloud(a, b, c, .3, .28, .32)*gas
        dark = .32*dust*falloff(radius, .49)
    else:
        wings = v-.42*abs(u)+.14*np.sin(5*u)
        outer = cloud(0, 0, .0, .64, .48, .39)*gas
        outer += .69*falloff(wings, .19)*falloff(w, .31)*gas
        inner = (cloud(.0, .04, -.02, .27, .23, .27) + .45*falloff(wings, .1)*falloff(w+.1, .23))*(.4+gas)
        dark = (.33 if name == 'orion' else .63)*cloud(.02, -.1, -.2, .58, .29, .17)*dust
        if name == 'orion':
            inner += 2.8*cloud(.04, .02, -.15, .16, .14, .19)
            dark += cloud(-.16, .28, -.16, .12, .39, .21)*(.8+dust)
        if name == 'flame':
            dark += falloff(u+.13*np.sin(6*v), .09)*cloud(0, 0, -.20, .47, .6, .14)*(2+dust)

    # Square-root encoding preserves faint outskirts. The field goes smoothly
    # to zero before the sphere boundary, including when viewed from inside.
    edge = np.clip((1-r)*4.3, 0, 1)
    return [np.sqrt(1-np.exp(-a*.62))*edge for a in (outer, inner, dark)]


atlas = np.zeros((2048, 2048, 3), dtype=np.uint8)
for index, model in enumerate(['emission', 'dark', 'bipolar', 'planetary',
                               'ring', 'veil', 'reflection', 'remnant',
                               'orion', 'horsehead', 'loop', 'rosette',
                               'pillars', 'flame', 'california', 'detail']):
    cube = np.stack(volume(model), axis=-1)
    col, row = index % 4 * 512, index // 4 * 512
    tile = cube.reshape(8, 8, N, N, 3).transpose(0, 2, 1, 3, 4)
    atlas[row:row+512, col:col+512] = np.rint(tile.reshape(512, 512, 3)*255)

Image.fromarray(atlas).save(Path('assets/galaxy/nebulae/fields.png'), compress_level=9)
