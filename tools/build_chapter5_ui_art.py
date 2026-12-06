#!/usr/bin/env python3
"""Chapter 5 bag art: finds, the envelope and the table things as UIArt entries (UI/ch5/*.png + ui_ch1.json).
Source: Postman/GameAssets/Chapter5/items (copied from walking-sim chars/items by build_chapter5_art.py).
Idempotent: entries c5_<item id> are replaced. Run after build_ch1_ui_assets.py if that one is ever re-run."""
from __future__ import annotations
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GA = ROOT / "Postman/GameAssets"
SRC = GA / "Chapter5/items"
OUT = GA / "UI/ch5"
UIJ = GA / "UI/ui_ch1.json"
# story item id → source file
ART = {"envelope": "envelope_noaddress", "find_insul": "find_insul", "find_calendar": "find_calendar",
       "find_ribbon": "find_ribbon", "find_lid": "find_lid", "find_tv": "find_tv", "find_log": "find_log",
       "note_duty": "note_duty", "item_nina": "table_nina_letter", "item_list": "table_vera_list",
       "item_pole": "table_kuzma_pole", "item_log": "table_mitya_journal", "item_key": "table_agnia_key"}
LONG_SIDE = 300   # bag art of ch1–4 is ~280–330 px in the 1170 frame

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    ui = json.loads(UIJ.read_text(encoding="utf-8"))
    for iid, src in ART.items():
        im = Image.open(SRC / f"{src}.png").convert("RGBA")
        bbox = im.getbbox()
        if bbox: im = im.crop(bbox)
        k = LONG_SIDE / max(im.size)
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
        name = f"c5_{iid}"
        im.save(OUT / f"{name}.png", optimize=True)
        w, h = im.size
        ui["art"][name] = {"image": f"UI/ch5/{name}", "width": w, "height": h,
                           "anchors": {"bottom": [w / 2, h], "body": [0, 0, w, h]}}
    UIJ.write_text(json.dumps(ui, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("chapter 5 bag art:", len(ART), "entries")
    return ART

if __name__ == "__main__":
    main()
