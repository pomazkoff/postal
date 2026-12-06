"""EN texts for chapter 5 (overlay en.json stories["5"]). Lines are matched by index with chapter5_story.json."""

def T(*xs): return [{"text": x} for x in xs]

LETTERS = {
 "l1": "Timosha hello, I'm writing to you at the Edge, Mitya says letters lie there till the right person comes, I'll wait, I'm in no hurry. The cucumbers are small this year but crunchy, I won't put in a jar, nobody to carry it, the postman's gone far and you meet him there, he's skinny, in a cap. Sit down first, eat, then read what's going on here. My regards to Lida, I was wrong about the skirt back then. The socks are double at the heel, don't wash them hot or they'll shrink. Come, don't hurry.\n(she said “come, don't hurry,” so I wrote it. M.)\nX N.",
 "l2a": "To the postman.\n1. Received the mark 86. The pole is marked to 90, there are no notches above.\n2. From here the water decides. My calculations end at this line.\n3. List attached. Forty-one. Keep it on you. If asked, do not hide it.\n4. The seals on my letters are intact. This has been noted.\nV.I. Pasechnik\nP.S. Ramka sleeps in the antenna. Don't chase her off.",
 "l2b": "To the postman.\n1. The seals on V.I. Pasechnik's letters have been broken. The breach is noted.\n2. I ask you not to bring your bag to me any more.\n3. The rest is not discussed by post.\nV.I. Pasechnik\nP.S. Do not feed Ramka. She is full.",
 "l3": "Vera Ignatyevna. Eighty-six on the pole now. No notches above, the pole has run out. Broke off the top, sending it as is.\nCome and see.\nK. Us",
 "l4": "HELLO POSTMAN.\nIt's Mitya (Us). Sending the log, ALL the 7.3 readings from the start are here, nights and Thursdays. I checked three times: the hum comes from the Institute, not from the Stvor and not from the transformer. I'm not telling Vera, she knows anyway. WHAT she knows I don't know.\nIf you get to a radio, listen and write down how it sounds. Over.\nMitya (Us)",
 "l5": "FOUR NAMES ATTACHED STOP TIMOFEY STOP LIDA STOP TWO NAMES COVERED WITH WAX STOP IN THEIR PLACE READ A PAUSE STOP FORTY ONE IN ALL STOP READ ALOUD AT THE POST STOP THERE IS SOMEONE TO LISTEN THERE STOP PIMEN",
 "l6": "Dear postman!\nSince you've come this far, go on to the pole. The sacks are with me. I left the thermos with the man on duty. Take it, it's hot.\nI wrote the tag on the envelope by the branch's rule. It is not an order.\nMind your feet.\nA.L.",
 "ksenia": "Sava\nI'm alive\nThat night I was at Zoyka's on the Upper, that's why\nTima and Lida were on shift\nTell Aunt Nina yourself, not by letter, you hear, yourself\nThey're taking us to Olkhovka, school No. 2, the gym, on TV there they keep showing our Stvor\nThey said they'll take yours too this week\nI'm waiting for you\nKsyukha\n\nIf Mitka's mum hasn't turned up, tell them too. I didn't see her",
}

def O(label, result, auto=None):
    d = {"label": label, "result": result}
    if auto: d["auto"] = auto
    return d

EVENTS = {
 "p_env": {"title": "The envelope in the lining", "lines": T(
    "The postman checks the bag. They did ask not to overload it. Under the flap, in the lining, lies a grey envelope with no address. Sealed. A tag is tied to it with thread.",
    "The tag, violet indelible pencil: “Do not open. Deliver to the Edge. A.L.”",
    "The envelope has been here since the first day. He got used to it, like a strap. A dead letter: they don't burn those, they take them to the Edge."),
    "push": T("An envelope in the bag's lining. Since the first day.")},
 "p_l1": {"title": "To Tima, at the Edge", "lines": T("In the chance box on the pole, an envelope. Mitya's hand: “To Tima, poste restante, to the Edge.” Nowhere to hand it in, only to carry it."),
          "push": T("The Outskirts. An envelope for Tima, to the Edge.")},
 "p_insul": {"title": "Insulator", "lines": T("Under the pylon, a white insulator stamped by the plant. The wire on it is cut."), "push": T("The Poles. A stamped insulator.")},
 "p_l2a": {"title": "Mark 86", "lines": T("In the chance box, an Institute form, the wax seal intact. Vera: “From here the water decides.” A list is attached. Read here."),
           "push": T("The Dachas. Vera's form, mark 86.")},
 "p_l2b": {"title": "Mark 86", "lines": T("In the chance box, an Institute form. Vera writes briefly: don't bring the bag to her any more. Read here."),
           "push": T("The Dachas. Vera's form, brief.")},
 "p_list": {"title": "Vera's list", "lines": T("Enclosed, a sheet: forty-one lines in drafting script. Keep it on you."), "push": T("The Dachas. Vera's list is with you.")},
 "e_dacha": {"title": "The gate is unlocked", "text": "The house is open. Dry inside. The road is the same length.", "push": T("The gate is unlocked. Going in?"),
             "options": {"in": O("Go into the house", "Dust, a kettle, a calendar on a nail. Torn up to the day the owners left. The pages after are whole.", "The postman went into the house."),
                         "out": O("Walk on", "The gate creaks after him. Not offended, it always does that.")}},
 "p_l3": {"title": "The pole ran out", "lines": T("In the iron box on the marker, a strip of fish paper, resin. Kuzma to Vera. Leave at the Wire, “for Vera.”"), "push": T("The Markers. Kuzma's letter to Vera.")},
 "p_pole": {"title": "Kuzma's pole", "lines": T("A broken pole is tied to the letter. The last notch: 86. Resin on the notch."), "push": T("The Markers. A broken pole, 86.")},
 "p_ribbon": {"title": "Rag", "lines": T("The red ribbon is tied not to the marker but to the wire under it."), "push": T("The Markers. The rag is out of place.")},
 "d_kolyuchka": {"title": "For Vera", "lines": T("Kuzma's letter can be left in the box “for Vera” on the fence post."), "push": T("The Wire. The box “for Vera.”")},
 "p_l4": {"title": "Readings 7.3", "lines": T("In the box, a notebook page in capitals. Mitya. Read here."), "push": T("The Wire. Mitya's page, “Over.”")},
 "p_log": {"title": "Mitya's log", "lines": T("Enclosed, the log of readings: columns of numbers, arrows, a fir-tree sweet wrapper between the pages."), "push": T("The Wire. Mitya's log is with you.")},
 "e_fence": {"title": "A hole in the fence", "text": "A gap in the wire. The path beyond is trodden. The road is the same length.", "push": T("A hole in the fence. Climbing through?"),
             "options": {"hole": O("Climb through the hole", "The sleeve catches on the wire. The path beyond is trodden by other boots.", "The postman climbed through the hole."),
                         "path": O("Take the path", "The detour comes out at the same spot. The hole stays a hole.")}},
 "p_lid": {"title": "Thermos lid", "lines": T("By the fence, a thermos lid. Not our make, the lettering in another script."), "push": T("The Wire. A stranger's lid.")},
 "p_tv": {"title": "TV listings", "lines": T("The wind brought TV listings for the week. Ordinary programmes, one after another."), "push": T("The Field. TV listings.")},
 "s_car": {"title": "The road", "text": "In the distance, a road can be heard. A car. Then quiet.", "push": T("The Field. A car in the distance.")},
 "s_duty": {"title": "The man on duty", "lines": T(
    "By the booth, a man in a jacket and hat. A dog beside him. On a crate, a transistor and a thermos.",
    "Halt. Joking, you can stand. Nobody here asks for papers.",
    "Tea? The thermos isn't mine. A woman left it, said it's for you. Pour some?",
    "The barrier doesn't open. Neither way. Told to hold it, I hold it. Didn't ask questions.",
    "The transistor hisses and suddenly says in a human voice: “Rain tomorrow.”",
    "Hear that? Rain. And you lot sit there.",
    "Want to see the log? Nothing interesting. From your Valley there's one paper: two hundred and fourteen signatures, each prettier than the last."),
    "push": T("The Post. The man on duty, a thermos, a transistor.")},
 "p_l5": {"title": "Four names", "lines": T("In the post box, telegraph tape glued to a sheet. Pimen. Read here."), "push": T("The Post. Pimen's tape.")},
 "p_findlog": {"title": "A line from the log", "lines": T("On the crate, a sheet from the duty log: “Valley — refusal, 214. Accepted.”"), "push": T("The Post. A line from the log.")},
 "p_note_duty": {"title": "The duty man's note", "lines": T("Beside it, a note: “No smoking at the barrier. S.”"), "push": T("The Post. A note from “S.”")},
 "e_names": {"title": "Forty-one", "text": "The man on duty sits down on the step: “Read. I'm in no hurry.”", "push": T("Pimen's tape. Read it aloud?"),
             "options": {"aloud": O("Read aloud", "The postman reads all forty-one. Two are pauses. The man on duty takes off his cap and doesn't say why.", "The postman read the names aloud."),
                         "later": O("Leave it for later", "The tape is in the bag. The man on duty nods: “There's time.”")}},
 "e_nina": {"title": "Nina's letter", "text": "“To Tima, poste restante, to the Edge.” The end of the road is near.", "push": T("Nina's letter. What to do with it?"),
            "options": {"kept": O("Keep it", "The envelope is in the bag. Not far to the pole.", "The postman kept Nina's letter."),
                        "duty": O("Give it to the man on duty", "The man on duty puts the letter in the “poste restante” box. “If he comes, I'll give it,” he says, and doesn't ask who."),
                        "open": O("Open the letter", "Thread on the envelope, no seal. The postman unties it and reads standing.")}},
 "p_l6": {"title": "Go on to the pole", "lines": T("On the duty man's table, a branch form, violet pencil. A.L. Read here."), "push": T("The Post. A.L.'s note.")},
 "s_ridge": {"title": "Looking back", "lines": T("The postman turns round. From here you can see everything: the Valley, the Mountains, the Marshes, the Stvor below. The road is thin, like a thread on a map.",
                                          "The Lake can't be seen from here. Too far."), "push": T("The Ridge. The whole road in view.")},
 "p_kettle": {"title": "Kettle", "lines": T("A kettle on a hook by the pole. Warm."), "push": T("The Ridge. The kettle is still warm.")},
 "s_agnia_kray": {"title": "By the pole", "lines": T(
    "By the pole, on three sacks, sits Agnia. A knitted cardigan, a violet pencil behind her ear.",
    "Dear postman. You made it. Eat first, then read. The held-back mail is with me. The collection is here now.",
    "The tag is mine, the branch's rule. Not an order. It's yours to open.",
    "Agnia takes a key off a cord: “Take the key. I don't need it any more.”",
    "Agnia pats her pocket: “The key stays with me.”"), "push": T("The Edge. Agnia by the pole, three sacks.")},
 "p_key": {"title": "Agnia's key", "lines": T("A key on a cord. For the sacks."), "push": T("The Edge. Agnia's key.")},
 "e_open": {"title": "The envelope", "text": "A grey envelope with no address. A tag on a thread. Nowhere further to carry it.",
            "options": {"open": O("Open the envelope", "The thread breaks easily. Inside, a squared sheet.")}},
 "p_ksenia": {"title": "Sava", "lines": T("A squared sheet, ballpoint pen. A different pressure. Read here."), "push": T("The Edge. A letter with no address.")},
 "finale": {"title": "The Edge", "lines": T("The letter is read. Agnia waits by the pole. The sacks are with her."), "push": T("The Edge. The road has ended.")},
}

QUESTS = {"p_l1": "Take the letter at the Outskirts", "p_l2a": "To the Dachas", "p_l2b": "To the Dachas", "p_l3": "To the Markers",
          "d_kolyuchka": "Leave Kuzma's letter at the Wire", "s_duty": "Across the Field to the Post", "s_agnia_kray": "Walk to the pole",
          "e_open": "Open the envelope", "finale": "The Edge"}
FATES = {"delivered:l3": "Kuzma's letter was left at the Wire, “for Vera.”",
         "flag:nina_duty": "Nina's letter lies with the man on duty, “poste restante.”",
         "inBag:l1": "Nina's letter was carried to the pole."}
ARRIVALS = {"dachi": "The Dachas. Cottages behind low fences, scarecrows. Five empty boxes on a fence.",
            "veshki": "The Markers. Stakes every forty steps, red rags. “No passage,” unsigned.",
            "kolyuchka": "The Wire. Fences in several rows. A path trodden from the other side.",
            "post": "The Post. A booth at the foot, a poster, a dog. The barrier is higher, on the ridge.",
            "kray": "The Edge. A pole by the barrier. Down below, the road goes into the haze."}
