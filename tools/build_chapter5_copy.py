#!/usr/bin/env python3
"""Chapter 5 copy: Localizable RU/EN (taps, bag captions, handoffs, history frames, map title),
resident lore, EN overlay (world/map/lore/stories["5"]). Idempotent: keys are replaced in place.
Tap texts: chapter5_taps.json after the voice pass (skill-1793958847720), edits listed in EDITS."""
from __future__ import annotations
import json, re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "Postman/GameAssets/Data"
EN = ROOT / "Postman/GameAssets/L10n/en.json"
RU_STR = ROOT / "Postman/Resources/ru.lproj/Localizable.strings"
EN_STR = ROOT / "Postman/Resources/en.lproj/Localizable.strings"
SRC_TAPS = Path("/workspace/walking-sim/chapter5/chapter5_taps.json")
MARK = "/* Глава 5 «Край карты» — tools/build_chapter5_copy.py */"

# voice pass: было → стало
EDITS = {"stolby_crow": ("Ворона смотрит, будто ты ей должен.", "Ворона смотрит. Похоже, ты ей должен."),
         "kray_kettle": ("Котелок остыл. Термос она отдала.", "Котелок ещё тёплый. Термос она отдала дежурному.")}

TAP_EN = {
 "okraina_gate": ("Gate", "The gate creaks. Someone forgot to shut it ten years ago."),
 "okraina_well": ("Well", "A bucket on a chain. One sip of water at the bottom."),
 "okraina_laundry": ("Laundry", "The laundry is dry. No sign of whoever hung it."),
 "okraina_box": ("Box", "The box is empty. Everything here has been handed out."),
 "okraina_hens": ("Hens", "The hens march in step. All but one."),
 "stolby_insul": ("Insulator", "White. Stamped by the plant."),
 "stolby_wire": ("Wire", "The wire hangs. No current, but you'd rather not touch it."),
 "stolby_crow": ("Crow", "The crow stares. Looks like you owe it."),
 "stolby_sign": ("Sign", "“Danger.” No crest. They worked it out themselves."),
 "dachi_scarecrow": ("Scarecrow", "A scarecrow in someone else's hat. Scares no crows. Doesn't even try."),
 "dachi_fencebox": ("Box on the fence", "Five boxes. Not a letter in any of them."),
 "dachi_cat": ("Cat", "Nobody's cat. Acts like the owner."),
 "dachi_birdhouse": ("Birdhouse", "The birdhouse is here. The starlings aren't."),
 "veshki_ribbon": ("Rag", "A red ribbon. Tied in the wrong place."),
 "veshki_stake": ("Marker", "A marker. Follow them, not the path."),
 "veshki_magpie": ("Magpie", "The magpie knows something. Won't say."),
 "veshki_board": ("Board", "“No passage.” We pass."),
 "kolyuchka_wire": ("Barbed wire", "Rusty. Catches your sleeve like an old friend."),
 "kolyuchka_hole": ("Hole", "A hole in the fence. Neat. Not the first time."),
 "kolyuchka_booth": ("Booth", "The booth is empty. The window was wiped from inside."),
 "kolyuchka_lid": ("Lid", "A thermos lid. Foreign make."),
 "kolyuchka_fox": ("Fox", "The fox pretends it isn't here."),
 "pole_wind": ("Wind in the grass", "The grass rustles. Nobody else talks here."),
 "pole_raven": ("Raven", "The same raven. Or a relative."),
 "pole_hare": ("Hare", "The hare sits still. It thinks you're a bush."),
 "post_radio": ("Transistor", "The transistor hisses. Between the hiss, a tone."),
 "post_poster": ("Poster", "A poster about vigilance. It faded before the vigilance did."),
 "post_dog": ("Dog", "A guard dog. Guards in hope of a pat."),
 "post_paper": ("Newspaper", "Thursday's paper. It's always Thursday here."),
 "post_thermos": ("Thermos", "The thermos is warm. Smoky tea."),
 "greben_steps": ("Steps", "Steps cut in the clay. Someone cut them. Upwards."),
 "greben_wind": ("Wind", "Up here the wind is mean. The bag holds on."),
 "greben_rope": ("Barrier rope", "The barrier's rope. Too early to pull it."),
 "greben_raven": ("Raven", "A raven on the last step. It flies no further."),
 "kray_pole": ("Pole", "A pole. A hook on it for the bag."),
 "kray_barrier": ("Barrier", "The barrier is down. Beyond it, milk."),
 "kray_sacks": ("Sacks", "Three sacks. All mail. None delivered."),
 "kray_kettle": ("Kettle", "The kettle is still warm. She gave the thermos to the man on duty."),
}

BAG_ACT = {  # bag.act.5.<id>: RU, EN
 "envelope": ("Вскрыть только на Краю", "Open only at the Edge"),
 "l1": ("До столба на Краю, Тиме", "To the pole at the Edge, for Tima"),
 "l2a": ("Дачи, читается на месте", "The Dachas, read on the spot"),
 "l2b": ("Дачи, читается на месте", "The Dachas, read on the spot"),
 "l3": ("До Колючки, для Веры", "To the Wire, for Vera"),
 "l4": ("Колючка, читается на месте", "The Wire, read on the spot"),
 "l5": ("Пост, читается на месте", "The Post, read on the spot"),
 "l6": ("Пост, читается на месте", "The Post, read on the spot"),
 "ksenia": ("Край, читается на месте", "The Edge, read on the spot"),
 "item_nina": ("Письмо Нины", "Nina's letter"), "item_list": ("Список Веры", "Vera's list"),
 "item_pole": ("Шест Кузьмы", "Kuzma's pole"), "item_log": ("Журнал Мити", "Mitya's log"),
 "item_key": ("Ключ Агнии", "Agnia's key"),
 "find_insul": ("Изолятор", "Insulator"), "find_calendar": ("Календарь", "Calendar"),
 "find_ribbon": ("Лоскут", "Rag"), "find_lid": ("Крышка термоса", "Thermos lid"),
 "find_tv": ("Телепрограмма", "TV listings"), "find_log": ("Строка из журнала", "A line from the log"),
 "note_duty": ("Записка дежурного", "The duty man's note"),
}
MISC = {
 "bag.handed.d_kolyuchka": ("Оставлено на Колючке, «для Веры»", "Left at the Wire, “for Vera”"),
 "bag.handoff.d_kolyuchka": ("Письмо Кузьмы легло в ящик на Колючке, «для Веры».", "Kuzma's letter went into the box at the Wire, “for Vera.”"),
 "bag.handoff.5.finale": ("Письмо Нины донесено до столба на Краю.", "Nina's letter was carried to the pole at the Edge."),
 "map.krai": ("Край карты", "The Edge of the Map"),
}
# History frames (canon «Кадры Истории»). check_history: no «Агния» in history strings → «А.Л.».
HISTORY = {
 "k5_env": ("Конверт", "Envelope", "В подкладке сумки конверт без адреса. Ярлык: «Доставить на Край». Он был там с первого дня.",
            "In the bag's lining, an envelope with no address. The tag: “Deliver to the Edge.” It has been there since the first day."),
 "k5_line": ("Столбы и Дачи", "The Poles and the Dachas", "Линия оборвана. Дачи пустые. Ящики на заборах открыты.",
             "The line is cut. The dachas are empty. The boxes on the fences hang open."),
 "k5_fence": ("Колючка", "The Wire", "Тропа за забором утоптана с той стороны.", "The path beyond the fence is trodden from the other side."),
 "k5_post": ("Пост", "The Post", "На Посту по радио погода. Сорок одно имя прочитано вслух.",
             "At the Post the radio gives the weather. Forty-one names were read aloud."),
 "k5_ridge": ("Гребень", "The Ridge", "С гребня видна вся дорога.", "From the ridge you can see the whole road."),
 "k5_kray": ("Край", "The Edge", "А.Л. с мешками у столба. Конверт вскрыт.", "A.L. with the sacks by the pole. The envelope is open."),
}

def esc(s): return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")

def patch_strings(path, pairs):
    txt = path.read_text(encoding="utf-8")
    missing = []
    for k, v in pairs.items():
        line = f'"{k}" = "{esc(v)}";'
        pat = re.compile(r'^"' + re.escape(k) + r'" = ".*";$', re.M)
        if pat.search(txt): txt = pat.sub(lambda m: line, txt, count=1)
        else: missing.append(line)
    if missing:
        if MARK not in txt: txt = txt.rstrip("\n") + "\n\n" + MARK + "\n"
        txt = txt.rstrip("\n") + "\n" + "\n".join(missing) + "\n"
    path.write_text(txt, encoding="utf-8")

def strings():
    src = json.loads(SRC_TAPS.read_text(encoding="utf-8"))["taps"]
    ru, en = {}, {}
    for t in src:
        text = t["text_ru"]
        if t["id"] in EDITS:
            assert text == EDITS[t["id"]][0], t["id"]; text = EDITS[t["id"]][1]
        ru[f"tap.ch5.{t['id']}.title"] = t["title_ru"]; ru[f"tap.ch5.{t['id']}"] = text
        et, ex = TAP_EN[t["id"]]
        en[f"tap.ch5.{t['id']}.title"] = et; en[f"tap.ch5.{t['id']}"] = ex
    for k, (r, e) in BAG_ACT.items(): ru[f"bag.act.5.{k}"] = r; en[f"bag.act.5.{k}"] = e
    for k, (r, e) in MISC.items(): ru[k] = r; en[k] = e
    for k, (rt, et, rb, eb) in HISTORY.items():
        ru[f"history.main.{k}.title"] = rt; en[f"history.main.{k}.title"] = et
        ru[f"history.main.{k}.body"] = rb; en[f"history.main.{k}.body"] = eb
    patch_strings(RU_STR, ru); patch_strings(EN_STR, en)
    return len(ru)

LORE = {"semyon_post": ("Семён", ["Дежурный на Посту. Рабочее имя.", "Шлагбаум держит, как велели. Вопросов не задаёт. Чай наливает."]),
        "agnia_kray": ("Агния Львовна", ["Начальница отделения Нижнего Створа.", "Сидит у столба на трёх мешках. Задержанное при ней."])}
EN_LORE = {"semyon_post": ("Semyon", ["On duty at the Post. A working name.", "Holds the barrier as told. Asks no questions. Pours the tea."]),
           "agnia_kray": ("Agnia Lvovna", ["Head of the Lower Stvor branch.", "Sits by the pole on three sacks. The held-back mail is with her."])}

# ---------------- EN story overlay (lines replaced by index: counts must match RU)
EN_ITEMS = {
 "envelope": dict(to="To the Edge", place="The bag's lining · open only at the Edge", **{"from": "no address"},
                  text="A grey envelope with no address. Sealed. A tag on a thread: “Do not open. Deliver to the Edge. A.L.”"),
 "item_nina": dict(to="To Tima", place="For the table", **{"from": "Nina"}, text="“To Tima, poste restante, to the Edge.” Tied with thread."),
 "item_list": dict(to="To the postman", place="For the table", **{"from": "Vera"}, text="Forty-one lines in drafting script. One hand."),
 "item_pole": dict(to="To the postman", place="For the table", **{"from": "Kuzma"}, text="A broken pole. The last notch: 86."),
 "item_log": dict(to="To the postman", place="For the table", **{"from": "Mitya"}, text="A squared notebook. Readings of 7.3, diagrams with arrows."),
 "item_key": dict(to="To the postman", place="For the table", **{"from": "A.L."}, text="A key on a cord. For the sacks."),
 "find_insul": dict(to="To the postman", place="Personal things", **{"from": "The Poles"}, text="A white insulator stamped by the plant. The wire on it is cut."),
 "find_calendar": dict(to="To the postman", place="Personal things", **{"from": "The Dachas"}, text="A tear-off calendar. Torn up to the day the owners left. The pages after are whole."),
 "find_ribbon": dict(to="To the postman", place="Personal things", **{"from": "The Markers"}, text="A red ribbon, tied to the wire under the marker."),
 "find_lid": dict(to="To the postman", place="Personal things", **{"from": "The Wire"}, text="A thermos lid. Not our make, the lettering in another script."),
 "find_tv": dict(to="To the postman", place="Personal things", **{"from": "The Field"}, text="TV listings for the week. Ordinary programmes, one after another."),
 "find_log": dict(to="To the postman", place="Personal things", **{"from": "The Post"}, text="“Valley — refusal, 214. Accepted.” Someone else's hand, neat."),
 "note_duty": dict(to="To the postman", place="Personal things", **{"from": "Semyon"}, text="No smoking at the barrier. S."),
}
# letters: EN translations
EN_LETTERS = {
 "l1": ("To Tima, poste restante", "The Outskirts · carry to the pole at the Edge", "Nina", ["TO TIMA, POSTE RESTANTE", "TO THE EDGE"]),
 "l2a": ("To the postman", "The Dachas · read on the spot", "Vera", ["TO THE POSTMAN"]),
 "l2b": ("To the postman", "The Dachas · read on the spot", "Vera", ["TO THE POSTMAN"]),
 "l3": ("To Vera", "The Markers · leave at the Wire, “for Vera”", "Kuzma", ["V.I. PASECHNIK", "IN PERSON"]),
 "l4": ("To the postman", "The Wire · read on the spot", "Mitya", ["TO THE POSTMAN"]),
 "l5": ("To the postman", "The Post · read on the spot", "Pimen", ["TO THE POSTMAN"]),
 "l6": ("To the postman", "The Post · read on the spot", "A.L.", ["TO THE POSTMAN", "A.L."]),
 "ksenia": ("To Sava", "The Edge · from the envelope with no address", "Ksyukha", ["TO SAVA"]),
}

def main():
    n = strings()
    lp = DATA / "resident_lore.json"
    lore = json.loads(lp.read_text(encoding="utf-8"))
    for rid, (t, lines) in LORE.items(): lore[rid] = {"title": t, "lines": lines}
    lp.write_text(json.dumps(lore, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    import build_chapter5_en as E   # long EN letter/event texts
    story = json.loads((DATA / "chapter5_story.json").read_text(encoding="utf-8"))
    en = json.loads(EN.read_text(encoding="utf-8"))
    import build_chapter5_data as D
    en["world"]["chapters"]["5"] = {
        "title": "The Edge of the Map",
        "settlements": {k: {"name": a, "nameGenitive": b, "fullName": c} for k, (a, b, c) in D.EN_SETTLEMENTS.items()},
        "quests": {str(k): v for k, v in D.EN_QUESTS.items()}}
    for k, (a, _, _) in D.EN_SETTLEMENTS.items(): en["map"]["settlements"][k] = a
    for rid, (t, lines) in EN_LORE.items(): en["lore"][rid] = {"title": t, "lines": lines}
    items = dict(EN_ITEMS)
    for k, (to, place, frm, addr) in EN_LETTERS.items():
        items[k] = {"to": to, "place": place, "from": frm, "text": E.LETTERS[k], "address": addr}
    events = E.EVENTS
    for ev in story["events"]:
        e = events.get(ev["id"]); assert e, ev["id"]
        for key in ("lines", "push"):
            assert len(e.get(key, [])) == len(ev.get(key, [])), (ev["id"], key)
        if ev.get("options"):
            assert set(e["options"]) == {o["id"] for o in ev["options"]}, ev["id"]
    en["stories"]["5"] = {
        "_comment": "Chapter 5 «The Edge of the Map». EN overlay for chapter5_story.json (tools/build_chapter5_copy.py).",
        "finaleTitle": "Chapter 5 · The Edge of the Map", "finaleSubtitle": "complete",
        "nextChapter": "The steps go on. The post office is open.",
        "items": items, "events": events,
        "quests": {f"{q['event']}|{q.get('if', '')}": E.QUESTS[q["event"]] for q in story["quests"]},
        "residents": {"semyon_post": "Semyon", "agnia_kray": "Agnia"},
        "fates": {f"{f['settlement']}|{f['if']}": E.FATES[f["if"]] for f in story["fates"]},
        "arrivals": E.ARRIVALS}
    en["stories"]["4"]["nextChapter"] = "Chapter 5, “The Edge of the Map”"
    EN.write_text(json.dumps(en, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("chapter 5 copy:", n, "RU keys; EN stories[5]:", len(items), "items,", len(events), "events")

if __name__ == "__main__":
    main()
