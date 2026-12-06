#!/usr/bin/env python3
"""Chapter 5 «Край карты»: world, taps, story, copy and map stay consistent (python only, no simulator)."""
from __future__ import annotations
import json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
A = ROOT / "Postman/GameAssets"
errors: list[str] = []
def fail(m): errors.append(m)

world = json.loads((A / "Data/world.json").read_text(encoding="utf-8"))
story = json.loads((A / "Data/chapter5_story.json").read_text(encoding="utf-8"))
taps = json.loads((A / "Data/chapter5_taps.json").read_text(encoding="utf-8"))
en = json.loads((A / "L10n/en.json").read_text(encoding="utf-8"))
def strings(lang):
    t = (ROOT / f"Postman/Resources/{lang}.lproj/Localizable.strings").read_text(encoding="utf-8")
    return dict(re.findall(r'^"([^"]+)" = "((?:[^"\\]|\\.)*)";$', t, re.M))
ru, enS = strings("ru"), strings("en")

if world["game"]["totalSteps"] != 165000: fail("totalSteps is not 165000")
ch = {c["id"]: c for c in world["chapters"]}
c5 = ch.get(5)
if not c5: fail("chapter 5 missing in world.json"); c5 = {"props": [], "underground": {"modules": []}, "settlements": []}
else:
    if c5["startStep"] != 120000 or c5["lengthSteps"] != 45000: fail("chapter 5 span")
    if c5.get("rawClayAfterStep") != 45000: fail("chapter 5 must end in raw clay at 45000")
    if ch[4].get("rawClayAfterStep") is not None: fail("chapter 4 still covers chapter 5 with raw clay")
for p in c5["props"]:
    if not (A / "Chapter5" / f"{p['image']}.png").exists(): fail(f"prop art missing: {p['image']}")
for m in c5["underground"]["modules"]:
    if not (A / "Chapter5" / f"{m['image']}.png").exists(): fail(f"ug module missing: {m['image']}")
places = [p for p in c5["props"] if p["image"].startswith("places/place_")]
if len(places) != 9: fail(f"expected 9 places, got {len(places)}")
anim = json.loads((A / "Chapter5/ambient/anim.json").read_text(encoding="utf-8"))
for p in c5["props"]:
    if p["image"].startswith("ambient/"):
        n = p["image"].split("/")[1]
        if n not in anim or not (A / f"Chapter5/ambient/{n}_sheet.png").exists(): fail(f"animal without sheet: {n}")

if len(taps) != 38: fail(f"38 taps expected, got {len(taps)}")
for t in taps:
    if not 0 <= t["step"] <= 45000: fail(f"tap {t['id']} outside the chapter: {t['step']}")
    if not (A / f"{t['sprite']}.png").exists(): fail(f"tap sprite missing: {t['sprite']}")
    for k in (f"tap.ch5.{t['id']}", f"tap.ch5.{t['id']}.title"):
        if k not in ru or k not in enS: fail(f"tap string missing: {k}")
    if "будто" in ru.get(f"tap.ch5.{t['id']}", ""): fail(f"«будто» in tap {t['id']}")
    if t.get("target") and not any(f"{p['image']}|{p['step']}" == t["target"] for p in c5["props"]):
        fail(f"tap target not in world: {t['target']}")

items = {i["id"]: i for i in story["items"]}
events = {e["id"]: e for e in story["events"]}
for e in story["events"]:
    if e.get("item") and e["item"] not in items: fail(f"{e['id']} takes unknown item {e['item']}")
    for o in e.get("options", []):
        for ef in o.get("effects", []):
            if ef["item"] not in items: fail(f"{e['id']}.{o['id']} effect on unknown item")
    if not 0 <= e["step"] <= 45000: fail(f"event {e['id']} outside the chapter")
for need in ("p_env", "e_dacha", "e_fence", "e_names", "e_nina", "s_agnia_kray", "e_open", "p_ksenia", "finale"):
    if need not in events: fail(f"event {need} missing")
if events.get("e_open", {}).get("manual") is not True: fail("e_open must be manual (no auto choice)")
if len(events.get("e_nina", {}).get("options", [])) != 3: fail("e_nina must keep three options")
canon = (ROOT / "docs/canon/letters-ch5.md").read_text(encoding="utf-8")
for lid in ("l1", "l2a", "l2b", "l3", "l4", "l5", "l6", "ksenia"):
    first = items[lid]["text"].split("\n")[0]
    if first not in canon: fail(f"letter {lid} is not verbatim from the canon")
ui = json.loads((A / "UI/ui_ch1.json").read_text(encoding="utf-8"))["art"]
for i, it in items.items():
    if (re.match(r"(find_|note_|item_)", i) or i == "envelope"):
        if it["art"] == "env_plain" or it["art"] not in ui or not (A / f"{ui[it['art']]['image']}.png").exists():
            fail(f"bag art for {i} is a stub or missing: {it['art']}")
finds = [i for i in items if re.match(r"(find_|note_)", i)]
if len(finds) != 7: fail(f"chapter 5 has 7 finds, got {len(finds)}")

s5 = en["stories"].get("5")
if not s5: fail("EN stories[5] missing")
else:
    for e in story["events"]:
        x = s5["events"].get(e["id"])
        if not x: fail(f"EN event missing: {e['id']}"); continue
        for key in ("lines", "push"):
            if len(x.get(key, [])) != len(e.get(key, [])): fail(f"EN {e['id']}.{key} count")
    for i in items:
        if i not in s5["items"]: fail(f"EN item missing: {i}")
for k in ("map.krai", "bag.handoff.d_kolyuchka", "bag.handoff.5.finale", "bag.handed.d_kolyuchka"):
    if k not in ru or k not in enS: fail(f"string missing: {k}")
for i in items:
    if f"bag.act.5.{i}" not in ru: fail(f"bag caption missing: {i}")
for k in ("k5_env", "k5_line", "k5_fence", "k5_post", "k5_ridge", "k5_kray"):
    for suf in ("title", "body"):
        if f"history.main.{k}.{suf}" not in ru or f"history.main.{k}.{suf}" not in enS: fail(f"history {k}.{suf}")

krai = json.loads((A / "UI/map/krai.json").read_text(encoding="utf-8"))
if krai["globalStart"] != 120000 or krai["join"] != [574.2, 2211.7]: fail("krai sheet join")
for s in krai["settlements"]:
    if not (A / f"UI/map/icon_{s['id']}.png").exists(): fail(f"map icon missing: {s['id']}")
src = (ROOT / "Postman/Model/MapAtlas.swift").read_text(encoding="utf-8")
if "loadKrai" not in src or "KraiJoin" not in src: fail("MapAtlas has no Edge sheet")
bag = (ROOT / "Postman/App/BagPolicy.swift").read_text(encoding="utf-8")
for frag in ('(5, "l3"): return [Drop(event: "d_kolyuchka"', '(5, "l1"): return [Drop(event: "finale"'):
    if frag not in bag: fail(f"BagPolicy: {frag}")
eng = (ROOT / "Postman/App/ChapterEngine.swift").read_text(encoding="utf-8")
if 'case "legacy"' not in eng or "event.manual == true" not in eng: fail("engine lacks legacy:/manual")

# part B: finds total in the engine equals the story files; the Edge chain has no auto choice
total = 0
for n in range(1, 6):
    st = json.loads((A / f"Data/chapter{n}_story.json").read_text(encoding="utf-8"))
    total += sum(1 for i in st["items"] if re.match(r"(find_|note_|animal_)", i["id"]) or i["id"] == "frame")
if f"static let totalFinds = {total}" not in eng: fail(f"engine totalFinds is not {total}")
for eid in ("e_open", "e_table1", "e_table2", "e_final"):
    if events.get(eid, {}).get("manual") is not True: fail(f"{eid} must be manual")
fin = {o["id"]: o for o in events.get("e_final", {}).get("options", [])}
if set(fin) != {"air", "free", "kray"} or fin["kray"].get("locked"): fail("three actions: air/free locked by reason, kray always")
for o in fin.values():
    for l in o.get("locked", []):
        if len(l["text"]) > 22: fail(f"grey reason too long for one tag line: {l['text']}")
if [l["if"] for l in fin.get("air", {}).get("locked", [])][:2] != ["tier:low", "tier:mid"]: fail("air: tier:low then tier:mid before item locks")
if [l["if"] for l in fin.get("free", {}).get("locked", [])] != ["tier:low"]: fail("free: locked only on tier:low")
_dk = events.get("d_kolyuchka", {})
if _dk.get("type") != "scene" or "item" in _dk: fail("d_kolyuchka: scene without item (l3 is settled by BagPolicy drop)")
if 'case (5, "l3"): return [Drop(event: "d_kolyuchka", step: 23000)]' not in (ROOT / "Postman/App/BagPolicy.swift").read_text(): fail("l3 drop at d_kolyuchka missing")
if "settleCarried(trigger: event.id)" not in eng.split("case .scene:", 1)[1].split("case .finale:", 1)[0]: fail("scene must settle carried mail")
if not any(f.get("settlement") == "kray" and f.get("if") == "delivered:l1,!flag:nina_duty" for f in story.get("fates", [])): fail("kray fate: delivered:l1,!flag:nina_duty")
for _eid, _req in (("e_table1", "done:s_history"), ("e_table2", "done:e_table1"), ("e_final", "done:e_table2")):
    if events.get(_eid, {}).get("requires") != _req: fail(f"{_eid} must require {_req} (Agnia tap cannot open the table before the envelope)")
if 'case "done": return state.doneEvents.contains(id)' not in eng: fail("engine has no done: condition")
if "(residentVisit || $0.step <= currentStep)" not in eng: fail("interactWithResident step gate")
titles = events.get("s_titles", {}).get("lines", [])
if len(titles) != 42 or [l["text"] for l in titles[:3]] != ["Тимофей.", "Лида.", "Галя."]: fail("titles: 41 names + last line")
if "\n\n" not in next(o for o in events["e_nina"]["options"] if o["id"] == "open")["result"]: fail("e_nina open must show the letter")

# Счёт находок: реальный разброс по всем выборам гл.1–5 (подбор на дороге всегда удаётся,
# leftBehind без подбора берётся только эффектом выбора). Три ступени должны достигаться.
import itertools, collections
def _isf(i): return re.match(r"(find_|note_|animal_)", i) or i == "frame"
_stories = {n: json.loads((A / f"Data/chapter{n}_story.json").read_text(encoding="utf-8")) for n in range(1, 6)}
_choices = [(n, e["id"], [o["id"] for o in e["options"]]) for n, st in _stories.items() for e in st["events"]
            if e["type"] == "choice" and any(_isf(ef.get("item", "")) for o in e.get("options", []) for ef in (o.get("effects") or []))]
def _count(n, picks):
    st = _stories[n]; status = {i["id"]: i.get("initial") for i in st["items"] if _isf(i["id"])}
    for e in sorted(st["events"], key=lambda e: e["step"]):
        if e["type"] == "pickup" and status.get(e.get("item")) in ("onRoad", "leftBehind"): status[e["item"]] = "inBag"
        if e["type"] == "choice" and e["id"] in picks:
            for o in e["options"]:
                if o["id"] == picks[e["id"]]:
                    for ef in o.get("effects") or []:
                        if ef.get("item") in status: status[ef["item"]] = ef["status"]
    return sum(1 for v in status.values() if v in ("inBag", "inPocket", "delivered"))
FIND_DIST = collections.Counter()
for combo in itertools.product(*[c[2] for c in _choices]):
    picks = collections.defaultdict(dict)
    for (n, eid, _), o in zip(_choices, combo): picks[n][eid] = o
    FIND_DIST[sum(_count(n, picks[n]) for n in range(1, 6))] += 1
_low = int(re.search(r"static let findTierLowMax = (\d+)", eng).group(1))
_mid = int(re.search(r"static let findTierMidMax = (\d+)", eng).group(1))
_lo, _hi = min(FIND_DIST), max(FIND_DIST)
if not (_lo <= _low < _mid < _hi): fail(f"find tiers {_low}/{_mid} vs range {_lo}..{_hi}")
if not any(_low < k <= _mid for k in FIND_DIST): fail("find tier mid unreachable")

if errors:
    print(f"{len(errors)} chapter 5 check(s) failed:")
    for e in errors: print(" -", e)
    sys.exit(1)
print(f"finds {_lo}..{_hi}, tiers ≤{_low} / ≤{_mid} / more: " + ", ".join(f"{k}:{v}" for k, v in sorted(FIND_DIST.items())))
print("chapter 5 checks ok (world 165000, 9 places, 38 taps, story, EN, map sheet, engine hooks)")
