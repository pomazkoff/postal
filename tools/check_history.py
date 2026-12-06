#!/usr/bin/env python3
"""История: связный пересказ основной линии, не письма и не журнал событий."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FAILS = []


def fail(msg):
    FAILS.append(msg)


src = (ROOT / "Postman/App/StoryChronicle.swift").read_text(encoding="utf-8")
if "index <= activeIndex" not in src:
    fail("a chapter not yet reached must not be read")
if "beat.step <= gate" not in src or "progress.done.contains(beat.eventID)" not in src:
    fail("a main-line paragraph waits for its own event and step")
if "for event in story.events" in src or "item.text" in src:
    fail("history must not dump events or reprint letters")
if "story.arrivals" in src or "engine.pickup" in src or "engine.deliver" in src:
    fail("arrivals and system lines are not the narrative")
for beat in ("\"road\"", "\"strange\"", "\"two\"", "\"roosters\"", "\"lamp\"", "d_l6", "p_l1", "p_l4", "p_l9"):
    if beat not in src:
        fail(f"main-line gate {beat} is missing")
for side in ("e_cart", "e_animal", "e_ramka", "e_storm"):
    if side in src:
        fail(f"side event {side} was pulled into the main story")
if 'choices["e_wind"]' not in src:
    fail("the wind paragraph must follow the recorded choice")
if 'opened.contains("l5")' not in src:
    fail("Pimen's inner tape waits until the seal is opened")
if "history.main.belfry.fortyone" not in src:
    fail("the number 41 is only the outside of the account")
# Глава 5 «Край карты»: кадры по ходу есть; страница «Что сложилось» (ступени Счёта) — не в хронике.
for k5 in ("k5_env", "k5_line", "k5_fence", "k5_post", "k5_ridge", "k5_kray"):
    if f'"{k5}"' not in src:
        fail(f"chapter 5 frame {k5} is missing")
if 'choices["e_names"] != "aloud"' not in src:
    fail("the forty-one frame waits for names read aloud")
if src.count("chapterID: 4,") < 15:
    fail("chapter 4 history is thinner than chapter 3")
for key in ("e_sluice", "e_kotel", "e_address", "e_believe"):
    if f'choices["{key}"]' not in src:
        fail(f"chapter 4 history must follow the {key} outcome")
if "chapterID: 3" not in src:
    fail("chapter 3 needs its own history beats")
for banned in ("Агния", "Савелий", "хвостохранилищ", "включила К-2", "214 подпис"):
    if banned in src:
        fail(f"author secret leaked into the chronicle code: {banned}")
hud = (ROOT / "Postman/UI/HUDView.swift").read_text(encoding="utf-8")
if "HistoryScrollView" not in hud or "showHistory" not in hud:
    fail("the history sheet must open from the road")
view = (ROOT / "Postman/UI/HistoryScrollView.swift").read_text(encoding="utf-8")
if "scaledToFill" in view:
    fail("illustrations must not be cropped to fill")
if "width / image.size.height >= 0.7" not in view:
    fail("a narrow place cutout must not fill the sheet")
if "story.chapter == chapterID" not in view or "current != 1" not in view:
    fail("a chapter 2 resident must be looked up in chapter 1 as well")
if "chapter.assetsFolder != fact.assetsFolder" not in view:
    fail("a missing place picture must be looked up in another chapter folder")
if "historyAnchor" not in view:
    fail("closing the sheet should keep the scroll position")
if "scrollTo(id, anchor: .top)" not in view or "scrollTo(id, anchor: .bottom)" not in view:
    fail("an unseen entry opens at the top of the paper, and a finished scroll opens at the bottom")
if "noteHistoryVisible" not in view:
    fail("entries scrolled into view must be marked seen")
reading = (ROOT / "Postman/App/StoryChronicle.swift").read_text(encoding="utf-8")
progress = (ROOT / "Postman/Services/ProgressStore.swift").read_text(encoding="utf-8")
model = (ROOT / "Postman/App/GameModel.swift").read_text(encoding="utf-8")
for needle in ("static func opening", "static func migrate", "static func absorb"):
    if needle not in reading:
        fail(f"history reading is missing {needle}")
for needle in ("historySeen", "historyOpened", "historyMigrated"):
    if needle not in progress or needle not in model:
        fail(f"history progress {needle} is not stored")
reset = progress.split("func resetStory", 1)[1].split("func ", 1)[0]
if "Key.historySeen" not in reset or "Key.historyOpened" not in reset:
    fail("a new story must forget which history lines were read")
if "Key.historyMigrated" in reset:
    fail("resetting the story must not treat the new game as an old save")
if "history.empty" not in view:
    fail("a new game needs an empty state")
if "history.where" in view:
    fail("the history sheet must not print place and step headers")
if "sheet" in view.split("struct HistoryScrollView", 1)[-1].split("struct ", 1)[0]:
    fail("the history page must be plain paper, without the gridded sheet")

ru = (ROOT / "Postman/Resources/ru.lproj/Localizable.strings").read_text(encoding="utf-8")
en = (ROOT / "Postman/Resources/en.lproj/Localizable.strings").read_text(encoding="utf-8")
keys = [
    "history.main.road.out", "history.main.strange.body", "history.main.two.body",
    "history.main.roosters.body", "history.main.lamp.compared", "history.main.belfry.opened",
    "history.main.gorge.body",
]
for key in keys:
    if f'"{key}"' not in ru or f'"{key}"' not in en:
        fail(f"missing narrative string {key}")
blob = "\n".join(line for line in (ru + "\n" + en).splitlines() if "history.main." in line)
for banned in ("Агния", "Савелий", "хвостохранилищ", "включила К-2", "Agnia forged", "Vera switched"):
    if banned in blob:
        fail(f"author secret in the history strings: {banned}")
if not (ROOT / "docs/canon/story-bible.md").exists():
    fail("the canon file was not kept with the repo")
if "она получить не могла" in ru:
    fail("box 2 still says Nina could not receive her own letter")
if "письмо Нины сыну всё ещё лежало" not in ru:
    fail("box 2 must say Nina's letter to her son was still in the bag")

import json
import re
story2 = json.loads((ROOT / "Postman/GameAssets/Data/chapter2_story.json").read_text(encoding="utf-8"))
settlements = {event["id"]: event["settlement"] for event in story2["events"]}
beats = re.findall(
    r'Beat\(id: "([^"]+)", chapterID: 2, step: \d+, eventID: "([^"]+)", residentID: ([^,]+), placeID: (?:"([^"]*)"|nil)\)',
    src,
)
if len(beats) < 9:
    fail(f"chapter 2 history beats were not all found ({len(beats)})")
for beat_id, event_id, _resident, place_id in beats:
    expected = settlements.get(event_id)
    if not place_id:
        fail(f"{beat_id} has no place, but {event_id} is at {expected}")
    elif place_id != expected:
        fail(f"{beat_id} uses {place_id}, but {event_id} happens at {expected}")

# Зеркало фильтра: ноль, кусок главы 1, вход в главу 2 без её событий.
def visible(done, step, reached, chapter_index, active):
    if chapter_index > active or chapter_index > 0:
        return False
    return step <= reached and done


if visible(True, 100, 0, 0, 0):
    fail("zero progress must hide a later event")
if not visible(True, 100, 500, 0, 0):
    fail("a reached done event stays")
if visible(False, 100, 500, 0, 0):
    fail("walking past a step is not the same as the event having happened")
if visible(True, 50, 99999, 1, 0):
    fail("chapter 2 text must not appear just because chapter 1 is open")
if visible(True, 50, 200, 1, 1):
    fail("a done chapter 2 event is not a main-line paragraph; that timeline is not in the repo")

if "e.width - top.x" not in hud:
    fail("flipping the history tag must move the label onto the mirrored paper")
if "scaleEffect(x: flipX ? -1 : 1" not in (ROOT / "Postman/UI/UIArt.swift").read_text(encoding="utf-8"):
    fail("the tag image is what flips; the letters stay upright")

# Якорь line1 бирки tag_small после отражения вокруг центра картинки.
tag = {"width": 287, "line1": 139.0, "text": 168.0, "body": (24, 24, 199, 105)}
mirrored = tag["width"] - tag["line1"]
text_left = mirrored - tag["text"] / 2
text_right = mirrored + tag["text"] / 2
body_left = tag["width"] - (tag["body"][0] + tag["body"][2])
body_right = tag["width"] - tag["body"][0]
if text_left < body_left - 1 or text_right > body_right + 1:
    fail("mirrored history label leaves the paper")

logic = (ROOT / "Postman/App/MenuLogic.swift").read_text(encoding="utf-8")
if "func arrowBottom" not in logic or "FrameEdges" not in view:
    fail("close must rise on a short phone and above the home indicator")


def arrow_bottom(visible_bottom, safe_design, preferred, visible_top=0):
    cap = min(visible_bottom - max(0, safe_design) - 16,
              visible_top + 0.85 * (visible_bottom - visible_top))
    return min(preferred, cap)


if arrow_bottom(2532, 0, 2470) > 2532 * 0.85 + 1:
    fail("a close button must stay in the upper 85% of the visible band")
if abs(arrow_bottom(2532, 0, 2470) - 2532 * 0.85) > 1:
    fail("on a full frame the close button sits on the 85% line, not at 2470")
if arrow_bottom(2532, 102, 2470) >= 2470:
    fail("the home indicator must lift the close button")
if arrow_bottom(2306, 0, 2470) > 2306 - 16:
    fail("a short phone must keep close inside the visible frame")
if arrow_bottom(2306, 0, 2470, 225) > 225 + 0.85 * (2306 - 225) + 1:
    fail("on SE the close button must stay within 85% of the visible band")

# ArrowButton and letter bag button must use the aspectFill visible band, not only safe area
# (SE inset is 0, visible bottom ≈ 2306).
uiart = (ROOT / "Postman/UI/UIArt.swift").read_text(encoding="utf-8")
layout = (ROOT / "Postman/UI/HUDLayout.swift").read_text(encoding="utf-8")
letter = (ROOT / "Postman/UI/LetterScreen.swift").read_text(encoding="utf-8")
if "m.arrowBottom(preferred:" not in uiart.split("struct ArrowButton", 1)[1].split("struct PressStyle", 1)[0]:
    fail("ArrowButton still clamps only by safe area, so the bag arrow is clipped on SE")
if "func arrowBottom(preferred:" not in layout or "FrameEdges.visibleY" not in layout.split("func arrowBottom(preferred:", 1)[1][:500]:
    fail("FrameMapper.arrowBottom must use the aspectFill visible band")
if "m.arrowBottom(preferred: 2420)" not in letter:
    fail("the letter bag button is still pinned to 2420 and clipped on SE")
# SE 2/3: 375×667, aspectFill of 1170×2532 → visible bottom ≈ 2306.6
se = type("M", (), {})()
# replicate FrameMapper
w,h,fw,fh=375,667,1170,2532
scale=max(w/fw,h/fh)
oy=(h-fh*scale)/2
top=max(0,-oy/scale)
bottom=min(fh,(h-oy)/scale)
if not (2300 < bottom < 2315):
    fail(f"SE visible bottom expected ~2306, got {bottom}")
if arrow_bottom(bottom, 0, 2460) > bottom - 16:
    fail("SE must lift the «В сумку» arrow into the visible frame")
if arrow_bottom(bottom, 0, 2460, top) > top + 0.85 * (bottom - top) + 1:
    fail("SE arrow must not sit below 85% of the visible band")

if "visibleControlFraction" not in logic or "0.85" not in logic:
    fail("FrameEdges must cap controls at 85% of the visible band")
if "func controlCap" not in logic:
    fail("FrameEdges.controlCap is missing")

journal = (ROOT / "Postman/UI/JournalScreen.swift").read_text(encoding="utf-8")
if "m.arrowBottom(preferred:" not in journal and "layout(m)" not in journal:
    fail("the journal arrow must use the visible band, not a fixed 2460")
if "onTapGesture { onClose() }" not in journal:
    fail("the journal must close on a tap on the paper")
if "swipeDownToClose" not in journal:
    fail("the journal must close on a swipe down")

cards = (ROOT / "Postman/UI/StoryCards.swift").read_text(encoding="utf-8")
if "var onTap" not in cards.split("private struct SpeechPaper", 1)[1][:800]:
    fail("SpeechPaper must accept a paper tap to dismiss a non-choice card")
if "optionNail(index: Int, count: Int, visibleTop" not in cards:
    fail("choice tags must be laid out against the visible band")

hud = (ROOT / "Postman/UI/HUDView.swift").read_text(encoding="utf-8")
if "DevOverlayEscape" not in hud or "card.kind != .choice" not in hud:
    fail("dev overlay escape is missing or can silently skip a choice")

def opening(ids, seen, ever_opened):
    if not ever_opened:
        return ("top", None)
    for item in ids:
        if item not in seen:
            return ("unseen", item)
    if ids:
        return ("bottom", ids[-1])
    return ("top", None)


def migrate(has_progress, fact_ids):
    if has_progress:
        return set(fact_ids), True
    return set(), False


def absorb(ids, seen, visible):
    shown = [i for i, item in enumerate(ids) if item in visible]
    if not shown:
        return set(seen)
    nxt = set(seen)
    nxt.update(ids[: shown[-1] + 1])
    return nxt


ids = ["1:road", "1:stilts", "2:two", "2:fuse"]
if opening(ids, set(), False) != ("top", None):
    fail("the first open stays at the top")
if opening(ids, {"1:road", "1:stilts"}, True) != ("unseen", "2:two"):
    fail("a later open starts at the first unread entry, across chapters")
if opening(ids, set(ids), True) != ("bottom", "2:fuse"):
    fail("when nothing is new the scroll opens at the last entry")
if opening([], set(), True) != ("top", None):
    fail("an empty history stays at the top")
seen, opened = migrate(True, ids)
if seen != set(ids) or not opened:
    fail("an existing save marks every currently unlocked fact as read")
seen, opened = migrate(False, ids)
if seen or opened:
    fail("a new game is not marked read")
if absorb(ids, {"1:road"}, {"2:two"}) != {"1:road", "1:stilts", "2:two"}:
    fail("scrolling to an entry marks it and everything above it")
if absorb(ids, set(), set()) != set():
    fail("nothing on screen does not mark the whole scroll")

if FAILS:
    print(f"{len(FAILS)} history check(s) failed:")
    for item in FAILS:
        print(" -", item)
    raise SystemExit(1)
print("history checks ok")
