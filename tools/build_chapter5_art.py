#!/usr/bin/env python3
"""Chapter 5 «Край карты»: cut the approved v5.3 strip into game art at 1:1 (like chapter 4 v2).

Source (persistent copy): walking-sim/strip/full/ch5_strip_v53_play.png (10530×2532, road line 1720,
nine 1170-px panels, the hero stands at the panel centre). Characters, taps and items come from
walking-sim/ch5_world/{chars,taps,items}. Writes Postman/GameAssets/Chapter5/ and places.json meta
(used by build_chapter5_world.py). Nothing is generated: only cutting, masking and copying.

  places/place_<id>_main.png   panel objects above the road (sky made transparent; hanging clouds
                               on strings dropped: nothing hangs in the sky, as in chapter 4)
  road/road_main_<id>_{1,2}.png  2400×440 road band, only low roadside things kept
  underground/ug_<id>.png      2296×830 cross-section under each place, edges blended into
  underground/ug_neutral_tile  one seamless neutral tile
  ambient/<id>.png + <id>_sheet.png (12 fps idle sheet) · residents/<id>/full.png · taps/ · items/
"""
from __future__ import annotations
import json, shutil, sys
from pathlib import Path
import numpy as np, cv2
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/workspace/walking-sim")
STRIP = ART / "strip/full/ch5_strip_v53_play.png"
W5 = ART / "ch5_world"
OUT = ROOT / "Postman/GameAssets/Chapter5"
GY, PW = 1720, 1170
KEYS = ["okraina", "stolby", "dachi", "veshki", "kolyuchka", "pole", "post", "greben", "kray"]
# s3_sky.py keyframes: (strip x, sky top, sky bottom) — the strip sky is this gradient plus texture.
KF = [(0, (35,44,61), (58,62,80)), (120, (40,50,68), (70,74,92)),
      (760, (172,182,194), (226,214,200)), (1755, (184,190,194), (230,218,198)),
      (2925, (194,198,200), (234,226,210)), (4095, (194,198,198), (232,224,208)),
      (5265, (188,184,180), (228,212,192)), (6435, (172,170,172), (226,204,180)),
      (7605, (118,104,118), (214,162,126)), (8775, (86,94,112), (156,154,164)),
      (9945, (198,182,198), (244,224,216)), (10530, (200,184,200), (246,226,218))]

def sky_target(w):
    xs = np.array([k[0] for k in KF], float)
    top = np.stack([np.interp(np.arange(w), xs, [k[1][c] for k in KF]) for c in range(3)], 1)
    bot = np.stack([np.interp(np.arange(w), xs, [k[2][c] for k in KF]) for c in range(3)], 1)
    t = (np.arange(GY) / GY)[:, None, None] ** 1.3
    return top[None] * (1 - t) + bot[None] * t

def object_mask(strip):
    """1 = object/ground, 0 = sky. Only things standing on the ground survive."""
    W = strip.shape[1]
    up = strip[:GY].astype(np.float32)
    d = np.linalg.norm(up - sky_target(W), axis=2)
    g = cv2.cvtColor(strip[:GY], cv2.COLOR_RGB2GRAY).astype(np.float32)
    mu = cv2.blur(g, (9, 9)); var = np.clip(cv2.blur(g * g, (9, 9)) - mu * mu, 0, None)
    tol = np.where(np.arange(GY)[:, None] > 1150, 46, 34)     # haze near the horizon is paler
    sky = ((d < tol) & (var < 120)).astype(np.uint8)
    sky = cv2.morphologyEx(sky, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    obj = np.zeros((GY + 60, W), np.uint8); obj[:GY] = 1 - sky; obj[GY - 60:] = 1
    obj = cv2.morphologyEx(obj, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    # break thin strings so a hanging cloud is not "connected" to a roof, then keep ground-connected
    thick = cv2.morphologyEx(obj, cv2.MORPH_OPEN, np.ones((9, 9), np.uint8))
    n, lab, st, _ = cv2.connectedComponentsWithStats(thick, 8)
    keep = np.zeros(n, bool)
    for j in range(1, n):
        keep[j] = st[j, 1] + st[j, 3] >= GY - 20
    grounded = cv2.dilate(keep[lab].astype(np.uint8), np.ones((11, 11), np.uint8))
    obj = obj & grounded
    n, lab, st, _ = cv2.connectedComponentsWithStats(obj, 8)
    keep = np.zeros(n, bool)
    for j in range(1, n):
        keep[j] = st[j, 1] + st[j, 3] >= GY - 20
    obj = keep[lab].astype(np.uint8)
    inv = 1 - obj
    n, lab, st, _ = cv2.connectedComponentsWithStats(inv, 4)
    for j in range(1, n):
        if st[j, 4] < 1500: obj[lab == j] = 1
    return obj

def save(arr, rel):
    p = OUT / f"{rel}.png"; p.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr).save(p, optimize=True)
    return list(arr.shape[1::-1])

def hramp(w, edge):
    x = np.arange(w, dtype=np.float32)
    return np.clip(np.minimum(x, w - 1 - x) / edge, 0, 1)

# Per-place clean-up of what the sky mask cannot tell apart (panel coords, x from the panel's left):
# the night junction column left of Окраина, hanging clouds, the pale haze around the Дачи house.
CLEAR = {"okraina": [(0, 0, 470, 1040), (0, 0, 70, 1500)],
         "dachi": [(0, 0, 180, 770)],
         "veshki": [(0, 0, 1170, 1050)],
         "stolby": [(930, 0, 1170, 760)],
         "post": [(360, 0, 1170, 1090)],
         "greben": [(1080, 0, 1170, 900)],
         # kray: hanging sky remnant over the pole top (left column)
         "kray": [(0, 0, 130, 600)]}
HAZE = {"dachi": 1320}
# Края: три мешка у шлагбаума стёрты с места — на мешках сидит Агния (свой спрайт, свои три мешка),
# иначе в кадре шесть мешков. Box in the cropped place PNG; the bottom 24 px fade into the sand.
ERASE_PLACE = {"kray": (175, 845, 775, 1050)}

def erase_place(k, rgba):
    if k not in ERASE_PLACE:
        return
    x0, y0, x1, y1 = ERASE_PLACE[k]
    fade = 24
    rgba[y0:y1 - fade, x0:x1, 3] = 0
    for i in range(fade):
        y = y1 - fade + i
        rgba[y, x0:x1, 3] = (rgba[y, x0:x1, 3].astype(np.float32) * (i / fade)).astype(np.uint8)


def cut_places(strip, obj, meta):
    alpha_full = cv2.GaussianBlur(obj.astype(np.float32), (0, 0), 1.1)
    for i, k in enumerate(KEYS):
        x0, x1 = i * PW, (i + 1) * PW
        a = alpha_full[:GY + 40, x0:x1].copy()
        for (cx0, cy0, cx1, cy1) in CLEAR.get(k, []):
            a[cy0:cy1, cx0:cx1] = 0
        if k in HAZE:
            px = strip[:HAZE[k], x0:x1].astype(np.int16)
            pale = (px.min(axis=2) > 214) & (px.max(axis=2) - px.min(axis=2) < 22)
            pale = cv2.dilate(pale.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
            a[:HAZE[k]][pale] = 0
            a[:HAZE[k]] = cv2.GaussianBlur(a[:HAZE[k]], (0, 0), 1.0)
        # ground band only near the objects: fade the sides so a place does not end in a hard edge
        a[GY - 120:] *= hramp(PW, 160)[None]
        a[:GY - 120] *= hramp(PW, 40)[None]
        ys, xs = np.where(a > 0.05)
        top = max(0, int(ys.min()) - 4)
        la, ra = int(xs.min()), int(xs.max()) + 1
        rgb = strip[top:GY + 40, x0 + la:x0 + ra]
        rgba = np.dstack([rgb, (a[top:, la:ra] * 255).astype(np.uint8)])
        erase_place(k, rgba)
        size = save(rgba, f"places/place_{k}_main")
        # hero stands at the panel centre (x 585) on the road line; dx = left edge from the hero
        meta["places"][k] = {"pixelSize": size, "dx": la - 585, "height": size[1]}

def cut_road(strip, obj):
    band = strip[GY - 400:GY + 40]
    ob = obj[GY - 400:GY + 60].copy()
    low = np.zeros_like(ob)
    low[340:] = 1                                  # road surface and verge
    n, lab, st, _ = cv2.connectedComponentsWithStats(ob[:340].copy(), 8)
    for j in range(1, n):
        y, h = st[j, 1], st[j, 3]
        if y > 8 and h < 230:                      # small things fully inside the band (grass, stones, fences)
            low[:340][lab == j] = 1
    a = cv2.GaussianBlur(low[:440].astype(np.float32), (0, 0), 1.0)
    out = {}
    for i, k in enumerate(KEYS):
        c = i * PW + 585
        for v, off in ((1, -600), (2, 600)):
            x0 = int(np.clip(c + off - 1200, 0, strip.shape[1] - 2400))
            rgba = np.dstack([band[:, x0:x0 + 2400], (a[:, x0:x0 + 2400] * 255).astype(np.uint8)])
            out[f"{k}_{v}"] = save(rgba, f"road/road_main_{k}_{v}")
    return out

def cut_underground(strip):
    ug = strip[1700:2530]                           # 830 rows from the cross-section top
    H = ug.shape[0]
    pad = np.zeros((830, 0, 3), np.uint8)
    # neutral: the chapter's own layers without objects — per-row median colour of the whole
    # cross-section + soft clay texture (high-pass of a quiet window, clamped), seamless by wrap-blend
    w, ov = 2296, 504
    base = np.median(ug.astype(np.float32), axis=1)                       # (830, 3)
    base = cv2.GaussianBlur(base[:, None, :], (1, 0), sigmaX=0.1, sigmaY=2.0)[:, 0, :]
    src = ug[:, 6435 - 1400:6435 + 1400].astype(np.float32)
    hp = np.clip(src - cv2.GaussianBlur(src, (0, 0), 6), -24, 24)
    tex = hp[:, :w].copy()
    t = np.linspace(0, 1, ov, dtype=np.float32)[None, :, None]
    tex[:, :ov] = hp[:, w:w + ov] * (1 - t) + hp[:, :ov] * t
    neutral = np.clip(base[:, None, :] + tex, 0, 255).astype(np.uint8)
    save(neutral, "underground/ug_neutral_tile")
    for i, k in enumerate(KEYS):
        c = i * PW + 585
        x0 = int(np.clip(c - w // 2, 0, strip.shape[1] - w))
        m = ug[:, x0:x0 + w].astype(np.float32)
        r = np.clip(np.minimum(np.arange(w), w - 1 - np.arange(w)) / 420.0, 0, 1)[None, :, None]
        out = m * r + neutral.astype(np.float32) * (1 - r)   # edges = neutral → seamless joins
        save(out.astype(np.uint8), f"underground/ug_{k}")

def transparent(rel, size=(64, 64)):
    save(np.zeros((size[1], size[0], 4), np.uint8), rel)

def copy_chars(meta):
    chars = W5 / "chars"
    meta["chars"] = {}
    for d in sorted(p for p in chars.iterdir() if (p / "rig.json").exists()):
        rig = json.loads((d / "rig.json").read_text(encoding="utf-8"))
        cid = d.name
        idle = (rig.get("anims") or {}).get("idle") or (rig.get("anims") or {}).get("fly")
        if rig.get("kind") == "resident":
            dest = OUT / "residents" / cid; dest.mkdir(parents=True, exist_ok=True)
            shutil.copy2(d / "full.png", dest / "full.png")
        else:
            dest = OUT / "ambient"; dest.mkdir(parents=True, exist_ok=True)
            shutil.copy2(d / "full.png", dest / f"{cid}.png")
            if idle:
                shutil.copy2(d / idle["spritesheet"], dest / f"{cid}_sheet.png")
        with Image.open(d / "full.png") as im:
            meta["chars"][cid] = {"kind": rig.get("kind"), "pixelSize": list(im.size),
                                  "height": rig.get("game_height_px"),
                                  "idle": None if not idle else {"frames": idle["frames"], "fps": idle["fps"],
                                                                 "frameSize": idle["frame_size"],
                                                                 "groundY": idle.get("frame_ground_y")}}

def copy_flat(sub):
    src = W5 / sub; dest = OUT / sub; dest.mkdir(parents=True, exist_ok=True)
    for f in sorted(src.glob("*.png")):
        shutil.copy2(f, dest / f.name)

def main():
    strip = np.array(Image.open(STRIP).convert("RGB"))
    assert strip.shape[:2] == (2532, 10530), strip.shape
    if OUT.exists():
        shutil.rmtree(OUT)
    meta = {"places": {}, "source": "walking-sim/strip/full/ch5_strip_v53_play.png"}
    obj = object_mask(strip)
    cut_places(strip, obj, meta)
    meta["road"] = cut_road(strip, obj)
    cut_underground(strip)
    transparent("places/bg_far_ridges_tile"); transparent("places/bg_mid_fields_tile")
    copy_chars(meta)
    copy_flat("taps"); copy_flat("items")
    (OUT / "places.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("Chapter5 art:", len(meta["places"]), "places,", len(meta["road"]), "road strips,", len(meta["chars"]), "characters")

if __name__ == "__main__":
    main()
