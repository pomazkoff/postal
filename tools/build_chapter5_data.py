#!/usr/bin/env python3
"""Build world.json chapter 5, chapter5_story.json, chapter5_taps.json, lore, EN overlay and
Localizable strings for «Край карты». Letters verbatim from docs/canon/letters-ch5.md (edited copy).
Idempotent. Finale page / table / three actions / epilogue are part B: here the Edge chain stops
after the envelope is opened and Ksenia's letter is read (see _comment)."""
from __future__ import annotations
import json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "Postman/GameAssets/Data"
EN = ROOT / "Postman/GameAssets/L10n/en.json"
CANON = (ROOT / "docs/canon/letters-ch5.md").read_text(encoding="utf-8")
SRC_TAPS = Path("/workspace/walking-sim/chapter5/chapter5_taps.json")
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_chapter5_world as W

def sec(h):
    m = re.search(r"^## " + re.escape(h) + r".*?$(.*?)(?=^## |\Z)", CANON, re.S | re.M)
    assert m, h
    return m.group(1)

def quotes(h):
    blocks, cur = [], []
    for ln in sec(h).split("\n"):
        if ln.startswith(">"):
            cur.append(ln[2:] if ln.startswith("> ") else ln[1:])
        elif cur:
            blocks.append("\n".join(cur).strip()); cur = []
    if cur:
        blocks.append("\n".join(cur).strip())
    return blocks

def L(text, who="", cond=None):
    d = {"who": who, "text": text}
    if cond: d["if"] = cond
    return d

def item(**kw):
    if "sender" in kw: kw["from"] = kw.pop("sender")
    base = dict(takesSlot=True, art="env_plain", stick="stick_plain", initial="onRoad", road="road_envstake", kind="letter")
    base.update(kw); return base

def form(id, settlement, sender, text, road="road_envstake", place="Личные вещи"):
    return item(id=id, takesSlot=False, kind="form", road=road, to="Почтальону", place=place,
                settlement=settlement, sender=sender, senderSettlement=settlement, text=text)

def ev(id, step, typ, settlement, **kw):
    d = dict(id=id, step=step, type=typ, settlement=settlement); d.update(kw); return d

SETTLEMENTS = [
    dict(id="okraina", name="Окраина", nameGenitive="Окраины", fullName="Окраина", step=0),
    dict(id="dachi", name="Дачи", nameGenitive="Дач", fullName="Дачи", step=8000),
    dict(id="veshki", name="Вешки", nameGenitive="Вешек", fullName="Вешки", step=15000),
    dict(id="kolyuchka", name="Колючка", nameGenitive="Колючки", fullName="Колючка", step=22000),
    dict(id="post", name="Пост", nameGenitive="Поста", fullName="Пост", step=36000),
    dict(id="kray", name="Край", nameGenitive="Края", fullName="Край", step=44000),
]
EN_SETTLEMENTS = {"okraina": ("Outskirts", "the Outskirts", "The Outskirts"), "dachi": ("Dachas", "the Dachas", "The Dachas"),
                  "veshki": ("Markers", "the Markers", "The Markers"), "kolyuchka": ("Wire", "the Wire", "The Wire"),
                  "post": ("Post", "the Post", "The Post"), "kray": ("Edge", "the Edge", "The Edge")}
QUESTS = [(300, "Взять письмо на Окраине"), (9000, "До Дач, ящик оказии"), (17000, "До Вешек, письмо для Веры"),
          (23000, "Оставить письмо Кузьмы на Колючке"), (36200, "Через Поле к Посту"), (44000, "Дойти до столба на Краю"),
          (45000, "Край")]
EN_QUESTS = {300: "Take the letter at the Outskirts", 9000: "To the Dachas, the chance box", 17000: "To the Markers, a letter for Vera",
             23000: "Leave Kuzma's letter at the Wire", 36200: "Across the Field to the Post", 44000: "Walk to the pole at the Edge",
             45000: "The Edge"}

def build_world():
    world = json.loads((DATA / "world.json").read_text(encoding="utf-8"))
    world["game"]["totalSteps"] = 165000
    world["chapters"] = [c for c in world["chapters"] if c["id"] != 5]
    ch4 = next(c for c in world["chapters"] if c["id"] == 4)
    ch4.pop("rawClayAfterStep", None)
    props, anchors = W.build_props()
    ambient = W.ambient_props()
    W.anim_meta()
    ch5 = {"id": 5, "title": "Край карты", "startStep": 120000, "lengthSteps": 45000, "assetsFolder": "Chapter5",
           "settlements": SETTLEMENTS, "props": props + ambient, "underground": W.build_underground(),
           "quests": [{"untilStep": s, "telegram": t, "lettersInBag": 1 if s < 45000 else 0} for s, t in QUESTS],
           "sky": W.SKY, "rawClayAfterStep": 45000}
    world["chapters"].append(ch5)
    (DATA / "world.json").write_text(json.dumps(world, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    src = json.loads(SRC_TAPS.read_text(encoding="utf-8"))["taps"]
    taps = W.taps(anchors, ambient, src)
    (DATA / "chapter5_taps.json").write_text(json.dumps(taps, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("world.json ch5:", len(props), "art,", len(ambient), "ambient; taps", len(taps))
    return src

# ---------------------------------------------------------------- finale (part B), canon «Цепочка Края»
HISTORY_PAGE = [
    L("Счёт находок: {finds} из {findsTotal}."),
    L("Письмо настоящее. Всё, что приходило «от Ксении», писал кто-то другой.", "", "tier:low"),
    L("Тимофей и Лида не вернутся. Снаружи идёт обычная жизнь: телевизор, автобусы, погода на завтра.", "", "tier:low"),
    L("Кто держит Тишину, понять нечем. Собрано мало.", "", "tier:low"),
    L("Письмо настоящее. «Ксения» из писем чужая рука.", "", "tier:mid"),
    L("Тишину держат с двух сторон. Внизу задерживают и подделывают почту. Наверху, в Долине, гудит то, что гудит на 7,3.", "", "tier:mid"),
    L("Имён у этого нет. Хватает, чтобы увидеть две руки, и мало, чтобы назвать.", "", "tier:mid"),
    L("Письмо настоящее. Все остальные писала Агния Львовна Ворсина и те, кто ей помогал.", "", "tier:high"),
    L("В ту ночь было две вещи. В 02:40 сошёл сель, и погас свет. В 04:12 Вера Игнатьевна Пасечник включила стенд К-2, и радио в Долине замолчало. Её дочь Лида работала в ночной смене в лаборатории комбината.", "", "tier:high"),
    L("Почту держала Агния: мешок из семнадцати писем, подделки, подписи в отказе, тридцать одно письмо Ксении.", "", "tier:high"),
    L("Собрано много.", "", "tier:high"),
]
# пять вещей для стола; item_nina — это само письмо Нины l1 (в сумке, не отдано дежурному)
TABLE_ITEMS = [("nina", "Письмо Нины", "inBag:l1"), ("list", "Список Веры", "inPocket:item_list"),
               ("pole", "Шест Кузьмы", "inPocket:item_pole"), ("log", "Журнал Мити", "inPocket:item_log"),
               ("key", "Ключ Агнии", "inPocket:item_key")]
def TABLE(n):
    out = []
    for tid, label, have in TABLE_ITEMS:
        cond = have if n == "1" else f"{have},!flag:table_{tid}"
        out.append({"id": tid, "label": label, "if": cond, "flags": [f"table_{tid}"],
                    "result": "Предмет на столе." if n == "1" else "Два предмета на столе. Остальные остаются в сумке."})
    return out
FINAL = [
    {"id": "air", "label": "Отправить всё вверх", "flags": ["end_air"],
     "result": "Агния берёт список и журнал. «Выемка в четверг», — говорит она и завязывает мешок.",
     # Эфир (timeline §5.3): только на «много» и со списком и журналом. Первая подходящая строка — причина.
     "locked": [L("Собрано мало", "", "tier:low"),
                L("Не хватает понимания", "", "tier:mid"),
                L("Нужны список и журнал", "", "!flag:table_list"),
                L("Нужны список и журнал", "", "!flag:table_log")]},
    {"id": "free", "label": "Взять штемпель", "flags": ["end_free"],
     "result": "Агния кладёт на столб штемпель Нижнего Створа и химический карандаш. «Теперь сами. Береги ноги.»",
     "locked": [L("Собрано мало", "", "tier:low")]},
    {"id": "kray", "label": "Пройти за пост", "flags": ["end_kray"],
     "result": "Почтальон оставляет сумку на столбе. Агния поднимает шлагбаум и молчит."},
]
AIR, FREE, KRAY = "choice:e_final=air", "choice:e_final=free", "choice:e_final=kray"
KEY = "flag:table_key"   # ключ на столе (или в сумке — ниже второй строкой)
EPILOGUE = [
    L("Мешки ушли вверх по оказии: список, журнал и письма снаружи.", "", AIR),
    L("Вера читает список. Печать целая. Стенд она выключает.", "", AIR),
    L("Митя дописывает в журнал: гул кончился. Ниже одно слово: «Радио».", "", AIR),
    L("В шесть утра радио звучит в каждой кухне Долины. Кузьма сколачивает плоты. Пимен читает все сорок один вслух, не звоном.", "", AIR),
    L("Долину вывозят до прорыва пробки. Створ предупреждён.", "", AIR),
    L("Кузьма получил свой шест обратно. Новых зарубок не делает.", "", AIR + ",flag:table_pole"),
    L("На Посту их уже прочли. Пимен читает второй раз.", "", AIR + ",flag:names_aloud"),
    L("Дежурный положил письмо Нины в коробку «до востребования». Оно лежит там.", "", AIR + ",flag:nina_duty"),
    L("Нина диктует Мите письмо. «Пиши: Тимоша, здравствуй. Знаю я, знаю. Ты пиши всё равно, Мить. По четвергам».", "", AIR),
    L("Штемпель Нижнего Створа теперь у него. Карандаш химический, фиолетовый.", "", FREE),
    L("Вера и Кузьма роют водосброс через пробку в Горле. «Для рыбы», говорят.", "", FREE),
    L("Вода идёт. На шесте у Кузьмы она опускается, зарубка за зарубкой.", "", FREE),
    L("Кузьма получил обломок и положил на место.", "", FREE + ",flag:table_pole"),
    L("На стойке Почты среди конвертов лежат чистые.", "", FREE),
    L("Дежурный положил письмо Нины в коробку «до востребования». Оно лежит там.", "", FREE + ",flag:nina_duty"),
    L("Письмо, которое он пишет сам. «Ксюха. Я живой. Пока не приходи. Сава».", "", FREE),
    L("Сумка осталась на столбе. На ней два предмета со стола.", "", KRAY),
    L("Письмо Нины легло сверху: «Тиме, до востребования».", "", KRAY + ",flag:table_nina"),
    L("Агния подняла шлагбаум. Дальше дорога вниз, в дымку.", "", KRAY),
    L("Почта на Развилке, утро. На стойке гора неразобранных конвертов. Дверь открывает Митя в форменной фуражке не по размеру. Ремень сумки волочится по полу.", "", KRAY),
    L("Мешки открыты. Задержанные письма идут по адресам. Стопка «от Ксении, брату» — ему в руки.", "", KEY),
    L("Мешки открыты. Задержанные письма идут по адресам. Стопка «от Ксении, брату» — ему в руки.", "", "!" + KEY + ",inPocket:item_key"),
]
# Титры: лента из 41 имени. Три вслух, две залиты воском, остальные строки без букв (имён за Илью не придумываем).
TITLES = [L("Тимофей."), L("Лида."), L("Галя.")] + [L("▬▬▬ (воск)") for _ in range(2)] + \
         [L("· · · · · · ·") for _ in range(36)] + [L("Шаги продолжаются. Почта открыта.")]

# ---------------------------------------------------------------- story
def build_story():
    env = quotes("Конверт без адреса")[0]
    t1 = quotes("Письмо 1.")[0]
    t2a, t2b = quotes("Письмо 2.")
    t3, t4, t5, t6 = (quotes(h)[0] for h in ("Письмо 3.", "Письмо 4.", "Письмо 5.", "Письмо 6."))
    tk = quotes("Письмо Ксении")[0]
    R = lambda env, addr, att=None: {"paper": "sheet", "font": "hand", "envelope": env, "address": addr,
                                     "stamp": None, "attachment": None, "attachmentCaption": att}
    items = [
        item(id="envelope", takesSlot=False, kind="form", road=None, to="На Край", place="Подкладка сумки · вскрыть только на Краю",
             settlement="okraina", sender="без адреса", senderSettlement="okraina",
             text="Серый конверт без адреса. Заклеен. Ярлык на нитке: «Не вскрывать. Доставить на Край. А.Л.»"),
        item(id="l1", to="Тиме, до востребования", place="Окраина · нести до столба на Краю", settlement="okraina",
             sender="Нина", senderSettlement="svai", reader=R("renv_closed", ["ТИМЕ, ДО ВОСТРЕБОВАНИЯ", "НА КРАЙ"]), text=t1),
        item(id="l2a", to="Почтальону", place="Дачи · читается на месте", settlement="dachi", sender="Вера", senderSettlement="nii",
             reader=R("renv_open", ["ПОЧТАЛЬОНУ"], "список сорока одного — отдельного арта нет, заглушка"), text=t2a),
        item(id="l2b", to="Почтальону", place="Дачи · читается на месте", settlement="dachi", sender="Вера", senderSettlement="nii",
             reader=R("renv_open", ["ПОЧТАЛЬОНУ"]), text=t2b),
        item(id="l3", to="Вере", place="Вешки · оставить на Колючке, «для Веры»", settlement="veshki", sender="Кузьма",
             senderSettlement="svai", reader=R("renv_closed", ["В.И. ПАСЕЧНИК", "ЛИЧНО"]), text=t3),
        item(id="l4", to="Почтальону", place="Колючка · читается на месте", settlement="kolyuchka", sender="Митя",
             senderSettlement="svai", reader=R("renv_open", ["ПОЧТАЛЬОНУ"]), text=t4),
        item(id="l5", to="Почтальону", place="Пост · читается на месте", settlement="post", sender="Пимен",
             senderSettlement="zvonarnya", reader={**R("renv_open", ["ПОЧТАЛЬОНУ"]), "font": "tape"}, text=t5),
        item(id="l6", to="Почтальону", place="Пост · читается на месте", settlement="post", sender="А.Л.",
             senderSettlement="otdelenie", reader={**R("renv_open", ["ПОЧТАЛЬОНУ", "А.Л."]), "font": "violet"}, text=t6),
        item(id="ksenia", takesSlot=False, road=None, to="Саве", place="Край · из конверта без адреса", settlement="kray",
             sender="Ксюха", senderSettlement="kray", reader=R("renv_open", ["САВЕ"]), text=tk),
        # five things for the table (not finds; they do not count)
        # Письмо Нины на столе — это сам конверт l1 (часть B свяжет со статусом l1); на полке не лежит.
        item(id="item_nina", takesSlot=False, kind="form", road=None, initial="leftBehind", to="Тиме", place="Для стола",
             settlement="okraina", sender="Нина", senderSettlement="svai", text="«Тиме, до востребования, на Край». Закрыто ниткой."),
        form("item_list", "dachi", "Вера", "Сорок одна строка чертёжным шрифтом. Одним почерком.", road=None, place="Для стола"),
        form("item_pole", "veshki", "Кузьма", "Обломок шеста. Последняя зарубка: 86.", road=None, place="Для стола"),
        form("item_log", "kolyuchka", "Митя", "Тетрадь в клетку. Замеры 7,3, схемы со стрелочками.", road=None, place="Для стола"),
        form("item_key", "kray", "А.Л.", "Ключ на шнурке. От мешков.", road=None, place="Для стола"),
        # seven finds (they count)
        form("find_insul", "okraina", "Столбы", "Белый изолятор с клеймом комбината. Провод на нём обрывается."),
        form("find_calendar", "dachi", "Дачи", "Отрывной календарь. Оторван по день, когда ушли хозяева. Дальше листы целые.", road=None),
        form("find_ribbon", "veshki", "Вешки", "Красная лента, завязанная на проволоке под вешкой."),
        form("find_lid", "kolyuchka", "Колючка", "Крышка от термоса. Марка не наша, надпись другим шрифтом."),
        form("find_tv", "kolyuchka", "Поле", "Телепрограмма на неделю. Обычные передачи, одна за другой."),
        form("find_log", "post", "Пост", "«Долина — отказ, 214. Принято.» Чужой почерк, аккуратный."),
        form("note_duty", "post", "Семён", "Не курить у шлагбаума. С."),
    ]
    for it in items:
        if it["id"] == "find_calendar": it["initial"] = "leftBehind"   # выдаётся ответом «Зайти в дом»
    import build_chapter5_ui_art as UA   # свой арт в сумке: UI/ch5/c5_<id> (вместо env_plain)
    for it in items:
        if it["id"] in UA.ART: it["art"] = f"c5_{it['id']}"

    duty = "Дежурный"
    events = [
        ev("p_env", 40, "pickup", "okraina", item="envelope", title="Конверт в подкладке",
           lines=[L(x) for x in env.split("\n")], push=[L("В подкладке сумки конверт. С первого дня.")]),
        ev("p_l1", 300, "pickup", "okraina", item="l1", title="Тиме, на Край",
           lines=[L("В ящике оказии на столбе конверт. Рука Мити: «Тиме, до востребования, на Край». Сдавать некуда, только нести.")],
           push=[L("Окраина. Конверт Тиме, на Край.")]),
        ev("p_insul", 4000, "pickup", "okraina", item="find_insul", title="Изолятор",
           lines=[L("Под опорой белый изолятор с клеймом комбината. Провод на нём обрывается.")],
           push=[L("Столбы. Изолятор с клеймом.")]),
        ev("p_l2a", 9000, "pickup", "dachi", item="l2a", requires="legacy:vera_list", title="Отметка 86",
           lines=[L("В ящике оказии бланк НИИ, сургуч целый. Вера: «Дальше решает вода». Список прилагается. Читается здесь.")],
           push=[L("Дачи. Бланк Веры, отметка 86.")]),
        ev("p_l2b", 9000, "pickup", "dachi", item="l2b", requires="!legacy:vera_list", title="Отметка 86",
           lines=[L("В ящике оказии бланк НИИ. Вера пишет коротко: сумку к ней больше не носить. Читается здесь.")],
           push=[L("Дачи. Бланк Веры, коротко.")]),
        ev("p_list", 9010, "pickup", "dachi", item="item_list", requires="legacy:vera_list", title="Список Веры",
           lines=[L("Во вложении лист: сорок одна строка чертёжным шрифтом. Хранить при себе.")],
           push=[L("Дачи. Список Веры при себе.")]),
        ev("e_dacha", 11000, "choice", "dachi", title="Калитка не заперта", text="Дом открыт. Внутри сухо. Длина пути одна.",
           default="in", options=[
               {"id": "in", "label": "Зайти в дом", "result": "Пыль, чайник, на гвозде календарь. Оторван по день, когда ушли хозяева. Дальше листы целые.",
                "flags": ["dacha_in"], "effects": [{"item": "find_calendar", "status": "inPocket"}], "auto": "Почтальон зашёл в дом."},
               {"id": "out", "label": "Идти дальше", "result": "Калитка скрипит вслед. Не обиделась, она всегда так.", "flags": ["dacha_out"]}],
           push=[L("Калитка не заперта. Зайдёшь?")]),
        ev("p_l3", 17000, "pickup", "veshki", item="l3", title="Шест кончился",
           lines=[L("В железном ящике на вешке полоска рыбацкой бумаги, смола. Кузьма — Вере. Оставить на Колючке, «для Веры».")],
           push=[L("Вешки. Письмо Кузьмы Вере.")]),
        ev("p_pole", 17010, "pickup", "veshki", item="item_pole", title="Шест Кузьмы",
           lines=[L("К письму примотан обломок шеста. Последняя зарубка: 86. Смола на зарубке.")],
           push=[L("Вешки. Обломок шеста, 86.")]),
        ev("p_ribbon", 19000, "pickup", "veshki", item="find_ribbon", title="Лоскут",
           lines=[L("Красная лента завязана не на вешке, а на проволоке под ней.")], push=[L("Вешки. Лоскут не на месте.")]),
        # Сдача l3: сцена, письмо снимает settleCarried по BagPolicy.drops (5, l3) → d_kolyuchka.
        ev("d_kolyuchka", 23000, "scene", "kolyuchka", title="Для Веры",
           lines=[L("Письмо Кузьмы можно оставить в ящике «для Веры» на столбе забора.")], push=[L("Колючка. Ящик «для Веры».")]),
        ev("p_l4", 24000, "pickup", "kolyuchka", item="l4", title="Замеры 7,3",
           lines=[L("В ящике тетрадный лист заглавными. Митя. Читается здесь.")], push=[L("Колючка. Лист Мити, «Приём».")]),
        ev("p_log", 24010, "pickup", "kolyuchka", item="item_log", title="Журнал Мити",
           lines=[L("Во вложении журнал замеров: столбики чисел, стрелочки, фантик-ёлочка в странице.")],
           push=[L("Колючка. Журнал Мити при себе.")]),
        ev("e_fence", 26000, "choice", "kolyuchka", title="Дыра в заборе", text="Проход в проволоке. Тропа за ним утоптана. Длина пути одна.",
           default="hole", options=[
               {"id": "hole", "label": "Пролезть в дыру", "result": "Рукав цепляется за проволоку. Тропа за ней утоптана чужими сапогами.",
                "flags": ["fence_hole"], "auto": "Почтальон пролез в дыру."},
               {"id": "path", "label": "Идти по тропе", "result": "Обход выходит на то же место. Дыра остаётся дырой.", "flags": ["fence_path"]}],
           push=[L("В заборе дыра. Пролезешь?")]),
        ev("p_lid", 26500, "pickup", "kolyuchka", item="find_lid", title="Крышка термоса",
           lines=[L("У забора крышка от термоса. Марка не наша, надпись другим шрифтом.")], push=[L("Колючка. Чужая крышка.")]),
        ev("p_tv", 31000, "pickup", "kolyuchka", item="find_tv", title="Телепрограмма",
           lines=[L("Ветер принёс телепрограмму на неделю. Обычные передачи, одна за другой.")], push=[L("Поле. Телепрограмма.")]),
        ev("s_car", 35000, "scene", "kolyuchka", title="Дорога", text="Вдалеке слышна дорога. Машина. Потом тихо.",
           push=[L("Поле. Вдалеке машина.")]),
        ev("s_duty", 36200, "scene", "post", resident="semyon_post", title="Дежурный",
           lines=[L("У будки мужчина в куртке и шапке. Рядом пёс. На ящике транзистор и термос."),
                  L("Стоять. Шучу, стоять можно. Документов у нас никто не спрашивает.", duty),
                  L("Чай? Термос не мой. Женщина оставила, сказала тебе. Налить?", duty),
                  L("Шлагбаум не открывается. Ни туда, ни сюда. Велели держать, держу. Вопросов не задавал.", duty),
                  L("Транзистор шипит и вдруг говорит человеческим голосом: «На завтра дождь»."),
                  L("Слышал? Дождь. А вы тут сидите.", duty),
                  L("Журнал смотреть будешь? Ничего интересного. Из вашей Долины одна бумага: двести четырнадцать подписей, одна красивее другой.", duty),
                  # обмен находками (канон: «что рассказывают жителю», один раз — в этой сцене)
                  L("Изолятор? Такие на всех столбах. Провода после ночи не меняли.", duty, "inPocket:find_insul"),
                  L("Лоскут? Это не наша. Нашу вяжут на вешку.", duty, "inPocket:find_ribbon"),
                  L("Крышка? С той стороны. Ходят, не пускаем. Они всё равно ходят.", duty, "inPocket:find_lid"),
                  L("Телепрограмма? Старая. Сегодня четверг.", duty, "inPocket:find_tv")],
           push=[L("Пост. Дежурный, термос, транзистор.")]),
        ev("p_l5", 36250, "pickup", "post", item="l5", title="Четыре имени",
           lines=[L("В ящике поста телеграфная лента, подклеена к листу. Пимен. Читается здесь.")], push=[L("Пост. Лента Пимена.")]),
        ev("p_findlog", 36800, "pickup", "post", item="find_log", title="Строка из журнала",
           lines=[L("На ящике лист из журнала дежурств: «Долина — отказ, 214. Принято.»")], push=[L("Пост. Строка из журнала.")]),
        ev("p_note_duty", 37000, "pickup", "post", item="note_duty", title="Записка дежурного",
           lines=[L("Рядом записка: «Не курить у шлагбаума. С.»")], push=[L("Пост. Записка «С.».")]),
        ev("e_names", 37500, "choice", "post", resident="semyon_post", title="Сорок один",
           text="Дежурный присел на ступеньку: «Читай. Я не тороплюсь».", default="aloud", options=[
               {"id": "aloud", "label": "Прочесть вслух", "result": "Почтальон читает все сорок один. На двух паузы. Дежурный снимает фуражку и не говорит, зачем.",
                "flags": ["names_aloud"], "auto": "Почтальон прочёл имена вслух."},
               {"id": "later", "label": "Оставить на потом", "result": "Лента в сумке. Дежурный кивает: «Успеется».", "flags": ["names_kept"]}],
           push=[L("Лента Пимена. Прочтёшь вслух?")]),
        ev("e_nina", 38000, "choice", "post", resident="semyon_post", title="Письмо Нины",
           text="«Тиме, до востребования, на Край». Конец дороги близко.", default="kept", options=[
               {"id": "kept", "label": "Оставить при себе", "result": "Конверт в сумке. До столба недалеко.", "flags": ["nina_kept"],
                "auto": "Почтальон оставил письмо Нины при себе."},
               {"id": "duty", "label": "Отдать дежурному", "result": "Дежурный кладёт письмо в коробку «до востребования». «Придёт — отдам», — говорит он и не спрашивает кто.",
                "flags": ["nina_duty"], "effects": [{"item": "l1", "status": "delivered"}]},
               {"id": "open", "label": "Вскрыть письмо", "result": "На конверте нитка, печати нет. Почтальон развязывает и читает стоя.\n\n" + t1,
                "flags": ["nina_opened"]}],
           push=[L("Письмо Нины. Что с ним делать?")]),
        ev("p_l6", 39000, "pickup", "post", item="l6", title="Дойдите до столба",
           lines=[L("На столе у дежурного бланк отделения, фиолетовый карандаш. А.Л. Читается здесь.")], push=[L("Пост. Записка А.Л.")]),
        ev("s_ridge", 42500, "scene", "post", title="Оглядка",
           lines=[L("Почтальон оборачивается. Отсюда видно всё: Долину, Горы, Болота, Створ внизу. Дорога тонкая, как нитка на карте."),
                  L("Озера отсюда не видно. Далеко.")], push=[L("Гребень. Видно всю дорогу.")]),
        ev("p_kettle", 43500, "scene", "kray", title="Котелок", lines=[L("На крючке у столба котелок. Тёплый.")], push=[L("Гребень. Котелок ещё тёплый.")]),
        ev("s_agnia_kray", 44000, "scene", "kray", resident="agnia_kray", title="У столба",
           lines=[L("У столба на трёх мешках сидит Агния. Вязаная кофта, фиолетовый карандаш за ухом."),
                  L("Уважаемый почтальон. Дошли. Поешь сначала, потом читай. Задержанное при мне. Теперь выемка здесь.", "Агния"),
                  L("Ярлык мой, правило отделения. Не приказ. Вскрывать вам.", "Агния"),
                  L("Агния снимает с шнурка ключ: «Ключ берите. Мне он больше не нужен».", "", "legacy:believe_key"),
                  L("Агния хлопает по карману: «Ключ при мне».", "", "!legacy:believe_key"),
                  L("Календарь у нас хранят до весны. Положи, посмотрю.", "Агния", "inPocket:find_calendar"),
                  L("Агния читает строку из журнала и молчит дольше обычного. Потом: «Подшито. К работе».", "", "inPocket:find_log")],
           push=[L("Край. Агния у столба, три мешка.")]),
        ev("p_key", 44010, "pickup", "kray", item="item_key", requires="legacy:believe_key", title="Ключ Агнии",
           lines=[L("Ключ на шнурке. От мешков.")], push=[L("Край. Ключ Агнии.")]),
        ev("e_open", 44300, "choice", "kray", title="Конверт", text="Серый конверт без адреса. Ярлык на нитке. Дальше нести некуда.",
           default="open", manual=True, options=[
               {"id": "open", "label": "Вскрыть конверт", "result": "Нитка рвётся легко. Внутри лист в клетку.", "flags": ["envelope_opened"],
                "effects": [{"item": "envelope", "status": "delivered"}]}]),
        ev("p_ksenia", 44400, "pickup", "kray", item="ksenia", requires="flag:envelope_opened", title="Сава",
           lines=[L("Лист в клетку, шариковая ручка. Нажим другой. Читается здесь.")], push=[L("Край. Письмо без адреса.")]),
        ev("s_history", 44500, "scene", "kray", title="Что сложилось", lines=HISTORY_PAGE, push=[L("Край. Что сложилось.")]),
        ev("e_table1", 44600, "choice", "kray", resident="agnia_kray", title="Что положить на стол",
           text="Конверт уже на столе. Мест ещё два.", manual=True, options=TABLE("1"),
           fallback="Класть на стол нечего. Конверт лежит один."),
        ev("e_table2", 44650, "choice", "kray", resident="agnia_kray", title="Что положить на стол",
           text="Одно место ещё свободно.", manual=True, options=TABLE("2"),
           fallback="Больше класть нечего. Остальное остаётся в сумке."),
        ev("e_final", 44700, "choice", "kray", resident="agnia_kray", title="Три дороги", text="Три дороги. Выбирай.",
           manual=True, options=FINAL),
        ev("s_epilogue", 44800, "scene", "kray", title="Эпилог", lines=EPILOGUE, push=[L("Край. Эпилог.")]),
        ev("s_titles", 44900, "scene", "kray", title="Сорок один", lines=TITLES),
        ev("finale", 45000, "finale", "kray", title="Край",
           lines=[L("Шаги продолжаются. Почта открыта.")], push=[L("Край. Дорога кончилась.")]),
    ]
    story = {
        "_comment": "Глава 5 «Край карты». Письма дословно из docs/canon/letters-ch5.md (правка слога). Цепочка Края без автовыбора: конверт → письмо Ксении → «Что сложилось» (ступень Счёта находок, tier:) → стол (два места, e_table1/2) → три действия (серые с причиной, locked) → эпилог → титры (41 строка) → финал.",
        "chapter": 5, "slots": 99,
        "days": [{"day": d + 1, "from": d * 7500, "to": (d + 1) * 7500} for d in range(6)],
        "items": items, "events": events,
        "quests": [{"telegram": "Взять письмо на Окраине", "event": "p_l1"}, {"telegram": "До Дач", "event": "p_l2a", "if": "legacy:vera_list"},
                   {"telegram": "До Дач", "event": "p_l2b", "if": "!legacy:vera_list"}, {"telegram": "До Вешек", "event": "p_l3"},
                   {"telegram": "Оставить письмо Кузьмы на Колючке", "event": "d_kolyuchka"}, {"telegram": "Через Поле к Посту", "event": "s_duty"},
                   {"telegram": "Дойти до столба", "event": "s_agnia_kray"}, {"telegram": "Вскрыть конверт", "event": "e_open"},
                   {"telegram": "Край", "event": "finale"}],
        "residents": [
            {"id": "semyon_post", "name": "Семён", "aliases": ["semyon_post", "семён", "дежурный"], "step": 36200, "dx": 300, "height": 430, "sink": 0},
            {"id": "agnia_kray", "name": "Агния", "aliases": ["agnia_kray", "агния", "а.л."], "step": 44000, "dx": 240, "height": 360, "sink": 0},
        ],
        "fates": [
            {"settlement": "kolyuchka", "if": "delivered:l3", "text": "Письмо Кузьмы оставлено на Колючке, «для Веры»."},
            {"settlement": "post", "if": "flag:nina_duty", "text": "Письмо Нины лежит у дежурного «до востребования»."},
            {"settlement": "kray", "if": "delivered:l1,!flag:nina_duty", "text": "Письмо Нины донесено до столба."},
        ],
        "finaleTitle": "Глава 5 · Край карты", "finaleSubtitle": "пройдена",
        "nextChapter": "Шаги продолжаются. Почта открыта.",
        "trustSettlements": [],
        "choicePolicy": {"mode": "notifyThenAuto", "timeoutSteps": 400},
        "arrivals": [
            {"settlement": "dachi", "text": "Дачи. Домики за низкими оградами, пугала. На заборе пять пустых ящиков."},
            {"settlement": "veshki", "text": "Вешки. Колышки через сорок шагов, красные лоскуты. «Проход запрещён», подписи нет."},
            {"settlement": "kolyuchka", "text": "Колючка. Заборы в несколько рядов. Тропа протоптана с той стороны."},
            {"settlement": "post", "text": "Пост. Будка у подножия, плакат, пёс. Шлагбаум выше, на гребне."},
            {"settlement": "kray", "text": "Край. Столб у шлагбаума. Вниз уходит дорога в дымку."},
        ],
    }
    (DATA / "chapter5_story.json").write_text(json.dumps(story, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    p = DATA / "chapter4_story.json"
    s4 = json.loads(p.read_text(encoding="utf-8")); s4["nextChapter"] = "Глава 5 «Край карты»"
    p.write_text(json.dumps(s4, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("chapter5_story.json:", len(items), "items,", len(events), "events")
    return story

if __name__ == "__main__":
    build_world()
    build_story()
    import build_chapter5_copy
    build_chapter5_copy.main()
