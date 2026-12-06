#!/usr/bin/env python3
"""Chapter 5 «Край карты» world layout (built like chapter 4 v2, art from build_chapter5_art.py).

Chapter-local steps 0…45000 (world 120000…165000). Layers:
  main  9 places cut from the v5.3 strip (sink 40), road strips per stretch (2400 px = 2051 steps),
        tap sprites standing by the road, ambient animals (12 fps sheets) in front of the places
  ug    one module under every place + the chapter's neutral tile (2296×830, scale 1.0)
  sky   per-chapter gradient stops (morning → bleached day → Post evening → cold ridge → pearl dawn)
"""
from __future__ import annotations
import json, random
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
A = ROOT / "Postman/GameAssets/Chapter5"
PPS = 1.17
META = json.loads((A / "places.json").read_text(encoding="utf-8"))

def size(rel):
    with Image.open(A / f"{rel}.png") as im:
        return [im.width, im.height]

def prop(image, layer, step, dx, height, sink, z):
    return dict(image=image, layer=layer, step=int(step), dx=round(float(dx), 1), height=round(float(height), 1),
                sink=sink, z=z, pixelSize=size(image))

# place id → chapter step where the hero stands in the strip panel's centre
PLACES = [("okraina", 500), ("stolby", 4000), ("dachi", 8600), ("veshki", 15600), ("kolyuchka", 22600),
          ("pole", 31500), ("post", 36400), ("greben", 41500), ("kray", 44300)]
PLACE_STEP = dict(PLACES)
# road stretch: the strip under the nearest place, from the midpoint to the previous place
def themes():
    out, prev = [], 0
    for i, (pid, st) in enumerate(PLACES):
        end = 47200 if i == len(PLACES) - 1 else (st + PLACES[i + 1][1]) // 2
        out.append((pid, prev, end)); prev = end
    return out

# ambient: (character, step, dx from the hero, sink, z) — heights from rig game_height_px
AMBIENT = [("hen_brown", 1700, 120, 0, 61), ("hen_white", 1800, -160, 0, 61), ("cat_okraina", 900, 360, 0, 62),
           ("sparrow", 1250, -260, 6, 63), ("crow", 3000, 180, 6, 63), ("lizard", 5600, -80, 4, 61),
           ("crow_fly", 6800, 200, -520, 64), ("cat_dachi", 9000, 300, 0, 62), ("sparrow", 10200, 160, 6, 63),
           ("magpie", 16000, 150, 6, 63), ("hedgehog_veshki", 17600, -120, 0, 61), ("magpie", 24300, -200, 6, 63),
           ("fox", 23700, 320, 0, 62), ("raven", 29650, 140, 6, 63), ("hare_pole", 30000, 360, 0, 62),
           ("fox", 33500, -300, 0, 62), ("dog_post", 37000, 260, 0, 62), ("raven", 41850, 220, 6, 63)]

def build_props():
    random.seed(5)
    props, anchors = [], {}
    for z, (pid, st) in enumerate(PLACES):
        m = META["places"][pid]
        img = f"places/place_{pid}_main"
        props.append(prop(img, "main", st, m["dx"], m["height"], 40, 1 + z * 2))
        anchors[f"place_{pid}"] = props[-1]
    for ti, (th, a, b) in enumerate(themes()):
        s, k = a, 0
        while s < b:
            img = f"road/road_main_{th}_{1 + k % 2}"
            p = prop(img, "main", s, 0.0, size(img)[1], 40, round(-30 + ti * 0.1 + k * 0.001, 3))
            props.append(p); s += 2051; k += 1
    return props, anchors

def ambient_props():
    out = []
    for cid, st, dx, sink, z in AMBIENT:
        c = META["chars"][cid]
        out.append(prop(f"ambient/{cid}", "main", st, dx, c["height"], sink, z))
    return out

def anim_meta():
    """ambient/anim.json — the idle sheet per animal (frame size, ground line, fps)."""
    data = {}
    for cid, c in META["chars"].items():
        if c["kind"] != "resident" and c["idle"]:
            i = c["idle"]
            data[cid] = {"frames": i["frames"], "fps": i["fps"], "frameSize": i["frameSize"],
                         "groundY": i["groundY"], "fullSize": c["pixelSize"]}
    (A / "ambient/anim.json").write_text(json.dumps(data, indent=1) + "\n", encoding="utf-8")

def build_underground():
    mods = []
    for pid, st in PLACES:
        m = META["places"][pid]
        mods.append({"image": f"underground/ug_{pid}", "step": st, "dx": round(m["dx"] + m["pixelSize"][0] / 2, 1)})
    xs = sorted(m["step"] * PPS + m["dx"] for m in mods)
    for a, b in zip(xs, xs[1:]):
        assert b - a >= 2295, f"underground modules overlap: {a:.0f} {b:.0f}"
    return {"neutralTile": "underground/ug_neutral_tile", "top": 1700, "scale": 1.0,
            "tilePixelSize": [2296, 830], "minGapFraction": 0.3, "modules": mods}

# Tap texts: chapter5_taps.json (approved, «всё норм»), voice pass by skill-1793958847720 (see pipeline log).
# Region taps on the place art: (place, centre x, centre y from the top, width, height) as fractions.
TAP_REGION = {"dachi_fencebox": ("dachi", 0.47, 0.83, 0.22, 0.12), "veshki_stake": ("veshki", 0.83, 0.72, 0.14, 0.30),
              "kolyuchka_hole": ("kolyuchka", 0.62, 0.70, 0.22, 0.25), "pole_wind": ("pole", 0.5, 0.75, 0.6, 0.35),
              "greben_wind": ("greben", 0.55, 0.55, 0.5, 0.3),
              # Край: столб, шлагбаум и три мешка нарисованы в самом месте — тап по ним, а не спрайт после места.
              "kray_pole": ("kray", 0.07, 0.45, 0.11, 0.85), "kray_barrier": ("kray", 0.62, 0.68, 0.42, 0.12),
              "kray_sacks": ("kray", 0.40, 0.81, 0.42, 0.18)}
# Спрайт-тапы, у которых своё место на дороге (котелок висит у столба до Края: p_kettle 43500).
TAP_STEP = {"kray_kettle": 43500}

def taps(anchors, ambient, src):
    out, by_place = [], {}
    for t in src:
        by_place.setdefault(t["place"], []).append(t)
    for pid, lst in by_place.items():
        base = PLACE_STEP[pid]
        m = META["places"][pid]
        right = base + (m["dx"] + m["pixelSize"][0]) / PPS     # first free step after the place art
        free = right + 140
        for t in lst:
            tid = t["id"]
            d = {"id": tid, "react": t["react"]}
            if tid in TAP_REGION:
                _, cx, cy, rw, rh = TAP_REGION[tid]
                p = anchors[f"place_{pid}"]; h = p["height"]; w = h * p["pixelSize"][0] / p["pixelSize"][1]
                d.update(step=p["step"], dx=round(p["dx"] + cx * w, 1), sprite=f"Chapter5/{p['image']}",
                         height=round(rh * h, 1), width=round(rw * w, 1),
                         sink=round(p["sink"] - (1 - cy - rh / 2) * h, 1), z=12, draw=False, at=[0.5, 0.5])
            elif t.get("target") and t["target"].startswith("ambient/"):
                name = t["target"]
                cands = [a for a in ambient if a["image"] == name]
                p = min(cands, key=lambda a: abs(a["step"] - t["step"]))
                w = p["height"] * p["pixelSize"][0] / p["pixelSize"][1]
                d.update(step=p["step"], dx=round(p["dx"] + w / 2, 1), sprite=f"Chapter5/{p['image']}",
                         height=p["height"], sink=p["sink"], z=12, draw=False, target=f"{p['image']}|{p['step']}")
            else:
                spr = t["sprite"].replace("Chapter5/", "")
                pw, ph = size(spr)
                if tid in TAP_STEP:
                    step = TAP_STEP[tid]
                else:
                    step = int(free); free += (pw + 120) / PPS
                d.update(step=step, dx=0.0, sprite=f"Chapter5/{spr}", height=float(ph), z=14, draw=True, sink=34)
                if t["react"] in ("steam", "flash", "dust"):
                    d["at"] = [0.5, 0.6]
            out.append(d)
    return out

SKY = {"topColor": "#B6BEC8", "bottomColor": "#E4D8C8",
       "stops": [{"step": 0, "top": "#2C3446", "bottom": "#4A4E5E"}, {"step": 900, "top": "#ACB6C2", "bottom": "#E2D6C8"},
                 {"step": 8600, "top": "#C2C6C8", "bottom": "#EAE2D2"}, {"step": 22600, "top": "#BCB8B4", "bottom": "#E4D4C0"},
                 {"step": 31500, "top": "#ACAAAC", "bottom": "#E2CCB4"}, {"step": 36400, "top": "#766876", "bottom": "#D6A27E"},
                 {"step": 41500, "top": "#565E70", "bottom": "#9C9AA4"}, {"step": 44300, "top": "#C6B6C6", "bottom": "#F4E0D8"}]}

if __name__ == "__main__":
    p, a = build_props(); print(len(p), "props", len(build_underground()["modules"]), "ug")
