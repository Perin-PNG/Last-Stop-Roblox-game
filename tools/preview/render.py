#!/usr/bin/env python3
"""Draw a preview.json (from preview.luau) to a PNG with a small software rasterizer.

    python3 tools/preview/render.py in.json out.png --eye x,y,z --at x,y,z [--fov 60]
        [--size 960x540] [--night] [--cut "z>10"] [--hide name1,name2]

Blocks, wedges, corner wedges, cylinders and balls; flat shading from a key light, a fill
and an ambient term, glass blended over what's behind it, Neon drawn bright. Only for
checking shapes, proportions and colours; it is not what Roblox will look like.
"""
import argparse
import json
import math

import numpy as np
from PIL import Image


def rot_from(cf):
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf
    return np.array([x, y, z]), np.array([[r00, r01, r02], [r10, r11, r12], [r20, r21, r22]])


def box_mesh(sx, sy, sz):
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    v = np.array([[x, y, z] for x in (-hx, hx) for y in (-hy, hy) for z in (-hz, hz)])
    # index = xi*4 + yi*2 + zi
    quads = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    tris = []
    for a, b, c, d in quads:
        tris += [(a, b, c), (a, c, d)]
    return v, tris


def wedge_mesh(sx, sy, sz):
    # Roblox WedgePart: full bottom, full back (+Z) face, slope from top-back to bottom-front.
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    v = np.array([
        [-hx, -hy, -hz], [hx, -hy, -hz], [hx, -hy, hz], [-hx, -hy, hz],
        [-hx, hy, hz], [hx, hy, hz],
    ])
    tris = [(0, 1, 2), (0, 2, 3), (3, 2, 5), (3, 5, 4), (0, 4, 5), (0, 5, 1), (0, 3, 4), (1, 5, 2)]
    return v, tris


def corner_wedge_mesh(sx, sy, sz):
    # Peak above (+X, +Y, -Z) corner... approximate: tetra-ish shape on the bottom face.
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    v = np.array([[-hx, -hy, -hz], [hx, -hy, -hz], [hx, -hy, hz], [-hx, -hy, hz], [hx, hy, -hz]])
    tris = [(0, 1, 2), (0, 2, 3), (0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0)]
    return v, tris


def cylinder_mesh(sx, sy, sz, n=18):
    # Axis along X; radius from the smaller of Y and Z.
    r = min(sy, sz) / 2
    hx = sx / 2
    v = []
    for i in range(n):
        a = 2 * math.pi * i / n
        v.append([-hx, r * math.cos(a), r * math.sin(a)])
        v.append([hx, r * math.cos(a), r * math.sin(a)])
    v.append([-hx, 0, 0])
    v.append([hx, 0, 0])
    tris = []
    for i in range(n):
        a0, a1 = 2 * i, 2 * i + 1
        b0, b1 = 2 * ((i + 1) % n), 2 * ((i + 1) % n) + 1
        tris += [(a0, b0, b1), (a0, b1, a1), (2 * n, b0, a0), (2 * n + 1, a1, b1)]
    return np.array(v), tris


def ball_mesh(sx, sy, sz, n=10):
    r = min(sx, sy, sz) / 2
    v = []
    for i in range(n + 1):
        th = math.pi * i / n
        for j in range(2 * n):
            ph = 2 * math.pi * j / (2 * n)
            v.append([r * math.sin(th) * math.cos(ph), r * math.cos(th), r * math.sin(th) * math.sin(ph)])
    tris = []
    for i in range(n):
        for j in range(2 * n):
            a = i * 2 * n + j
            b = i * 2 * n + (j + 1) % (2 * n)
            c = (i + 1) * 2 * n + j
            d = (i + 1) * 2 * n + (j + 1) % (2 * n)
            tris += [(a, c, d), (a, d, b)]
    return np.array(v), tris


MESHES = {
    "Block": box_mesh,
    "Wedge": wedge_mesh,
    "CornerWedge": corner_wedge_mesh,
    "Cylinder": cylinder_mesh,
    "Ball": ball_mesh,
}

MATERIAL_TINT = {
    "Neon": 1.0,
    "Glass": 1.0,
    "Metal": 0.95,
    "DiamondPlate": 0.9,
    "Asphalt": 0.85,
    "Concrete": 0.9,
    "Fabric": 0.9,
    "Wood": 0.95,
}


def look_at(eye, at):
    f = at - eye
    f = f / np.linalg.norm(f)
    up = np.array([0.0, 1.0, 0.0])
    r = np.cross(f, up)
    if np.linalg.norm(r) < 1e-6:
        r = np.array([1.0, 0, 0])
    r = r / np.linalg.norm(r)
    u = np.cross(r, f)
    return r, u, f


def parse_cut(expr):
    if not expr:
        return None
    axis = "xyz".index(expr[0])
    op = expr[1]
    val = float(expr[2:])
    return axis, op, val


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inp")
    ap.add_argument("out")
    ap.add_argument("--eye", default="40,25,-60")
    ap.add_argument("--at", default="0,5,0")
    ap.add_argument("--fov", type=float, default=55)
    ap.add_argument("--size", default="1100x620")
    ap.add_argument("--night", action="store_true")
    ap.add_argument("--cut", action="append", default=[], help='drop parts whose centre fails e.g. "x<5"')
    ap.add_argument("--hide", default="")
    ap.add_argument("--ortho", type=float, default=0, help="orthographic half-height in studs")
    args = ap.parse_args()

    data = json.load(open(args.inp))
    W, H = (int(t) for t in args.size.split("x"))
    eye = np.array([float(t) for t in args.eye.split(",")])
    at = np.array([float(t) for t in args.at.split(",")])
    r, u, f = look_at(eye, at)
    focal = (H / 2) / math.tan(math.radians(args.fov) / 2)
    cuts = [parse_cut(c) for c in args.cut]
    hide = set(h for h in args.hide.split(",") if h)

    sky = np.array([0.05, 0.06, 0.09]) if args.night else np.array([0.62, 0.70, 0.80])
    color = np.tile(sky, (H, W, 1)).astype(np.float32)
    # Gentle vertical gradient for the background.
    grad = np.linspace(1.15, 0.85, H)[:, None, None]
    color = (color * grad).astype(np.float32)
    zbuf = np.full((H, W), np.inf, dtype=np.float32)

    light = np.array([0.45, 0.8, -0.35])
    light = light / np.linalg.norm(light)
    fill = np.array([-0.6, 0.3, 0.7])
    fill = fill / np.linalg.norm(fill)
    lights = data.get("lights", [])

    def project(p):
        d = p - eye
        x, y, z = d @ r, d @ u, d @ f
        if args.ortho:
            s = (H / 2) / args.ortho
            return np.stack([W / 2 + x * s, H / 2 - y * s, z], axis=-1)
        z = np.maximum(z, 1e-3)
        return np.stack([W / 2 + focal * x / z, H / 2 - focal * y / z, z], axis=-1)

    transparent = []

    def shade(base, n, centre, material):
        if material == "Neon":
            return np.clip(base * 1.35 + 0.08, 0, 1)
        amb = 0.18 if args.night else 0.42
        diff = max(0.0, float(n @ light)) * (0.25 if args.night else 0.6)
        diff += max(0.0, float(n @ fill)) * (0.08 if args.night else 0.18)
        glow = np.zeros(3)
        for L in lights:
            lp = np.array(L["pos"])
            dvec = lp - centre
            dist = np.linalg.norm(dvec)
            rng = max(L.get("range", 8), 1)
            if dist < rng:
                fall = (1 - dist / rng) ** 2 * min(L.get("brightness", 1), 4) * 0.5
                facing = max(0.2, float(n @ (dvec / max(dist, 1e-3))))
                glow += np.array(L["color"]) * fall * facing
        tint = MATERIAL_TINT.get(material, 1.0)
        return np.clip(base * tint * (amb + diff) + base * glow, 0, 1)

    def raster(tri2, col, alpha):
        (x0, y0, z0), (x1, y1, z1), (x2, y2, z2) = tri2
        minx = max(int(math.floor(min(x0, x1, x2))), 0)
        maxx = min(int(math.ceil(max(x0, x1, x2))), W - 1)
        miny = max(int(math.floor(min(y0, y1, y2))), 0)
        maxy = min(int(math.ceil(max(y0, y1, y2))), H - 1)
        if minx > maxx or miny > maxy:
            return
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(area) < 1e-9:
            return
        xs, ys = np.meshgrid(np.arange(minx, maxx + 1) + 0.5, np.arange(miny, maxy + 1) + 0.5)
        w0 = ((x1 - xs) * (y2 - ys) - (x2 - xs) * (y1 - ys)) / area
        w1 = ((x2 - xs) * (y0 - ys) - (x0 - xs) * (y2 - ys)) / area
        w2 = 1 - w0 - w1
        inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not inside.any():
            return
        if args.ortho:
            z = w0 * z0 + w1 * z1 + w2 * z2
        else:
            z = 1 / (w0 / z0 + w1 / z1 + w2 / z2)
        sub = zbuf[miny:maxy + 1, minx:maxx + 1]
        csub = color[miny:maxy + 1, minx:maxx + 1]
        m = inside & (z < sub - 1e-4)
        if alpha >= 0.999:
            sub[m] = z[m]
            csub[m] = col
        else:
            csub[m] = csub[m] * (1 - alpha) + col * alpha

    count = 0
    for part in data["parts"]:
        if part["transparency"] >= 0.97 or part["name"] in hide:
            continue
        pos, R = rot_from(part["cf"])
        skip = False
        for axis, op, val in cuts:
            v = pos[axis]
            if (op == "<" and not v < val) or (op == ">" and not v > val):
                skip = True
        if skip:
            continue
        maker = MESHES.get(part["shape"], box_mesh)
        verts, tris = maker(*part["size"])
        world = verts @ R.T + pos
        scr = project(world)
        base = np.array(part["color"])
        alpha = 1 - part["transparency"]
        if part["material"] == "Glass":
            alpha = min(alpha, 0.45)
        for a, b, c in tris:
            pa, pb, pc = world[a], world[b], world[c]
            n = np.cross(pb - pa, pc - pa)
            ln = np.linalg.norm(n)
            if ln < 1e-9:
                continue
            n = n / ln
            centre = (pa + pb + pc) / 3
            to_eye = eye - centre if not args.ortho else -f
            if n @ to_eye < 0:
                n = -n  # draw both sides; flip normal toward the viewer
            if (scr[[a, b, c], 2] <= 1e-3).any() and not args.ortho:
                continue
            col = shade(base, n, centre, part["material"])
            if alpha < 0.999:
                transparent.append((scr[[a, b, c]], col, alpha, centre))
            else:
                raster(scr[[a, b, c]], col, 1.0)
                count += 1

    transparent.sort(key=lambda t: -np.linalg.norm(t[3] - eye))
    for tri, col, alpha, _ in transparent:
        raster(tri, col, alpha)

    img = Image.fromarray((np.clip(color, 0, 1) ** (1 / 1.1) * 255).astype(np.uint8))
    img.save(args.out)
    print(f"render: {len(data['parts'])} parts, {count} triangles -> {args.out}")


if __name__ == "__main__":
    main()
