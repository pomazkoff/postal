import Foundation
import Combine

/// Логика главы 1: разбор сумки, события по шагам, состояние писем, доверие, финал.
///
/// История идёт БЕЗ игрока: все шаги засчитываются, маршрут не останавливается.
/// Остановки (прибытие в поселение, вручение, конверт на палке, событие) обрабатываются по порядку шагов —
/// и в приложении, и при фоновом пробуждении (HealthKit / BGAppRefresh, см. AppCore). О каждой остановке
/// движок сообщает через onBeat (локальный пуш). Выбор не блокирует сюжет: см. ChoiceMode.
@MainActor
final class ChapterEngine: ObservableObject {
    let story: StoryConfig
    @Published private(set) var state: ChapterState

    /// Шаги главы, до которых обработаны события (не убывает).
    private(set) var currentStep = 0

    /// Находки прошлых глав, которые почтальон ещё носит (сейвы глав читаются один раз).
    private lazy var keptEarlier: Set<String> = {
        var kept = Set<String>()
        guard self.story.chapter > 1 else { return kept }
        for chapterID in 1..<self.story.chapter {
            guard let saved = ChapterStateStore(fileName: "chapter\(chapterID)_state.json").load() else { continue }
            for (id, s) in saved.items where s == .inBag || s == .inPocket { kept.insert(id) }
        }
        return kept
    }()

    /// Итоги прошлых глав для «legacy:…» (гл.5). Сейвы читаются один раз. Нет сейва — считаем ровную дорогу.
    private lazy var legacy: Set<String> = {
        var out = Set<String>()
        guard self.story.chapter > 1 else { return out }
        var saves: [Int: ChapterState] = [:]
        for id in 1..<self.story.chapter {
            if let s = ChapterStateStore(fileName: "chapter\(id)_state.json").load() { saves[id] = s }
        }
        // Секретные письма Веры по главам: вскрыто хоть одно — Вера в гл.5 пишет коротко и без списка.
        let secrets: [(Int, String)] = [(1, "l5"), (2, "l8"), (3, "l7")]
        let opened = secrets.filter { saves[$0.0]?.opened.contains($0.1) == true }.count
        let niiTrust = saves[1].map { ($0.trust["nii"] ?? 0) > 0 } ?? true
        if opened == 0 && niiTrust { out.insert("vera_list") }
        if opened >= 2 { out.insert("secrets2") }
        // Счёт находок (гл.5): находки всех глав, которые ещё при почтальоне или сданы жителям.
        var found = 0
        for (_, s) in saves {
            for (id, st) in s.items where Self.isFind(id) && (st == .inBag || st == .inPocket || st == .delivered) { found += 1 }
        }
        out.insert("found=\(found)")
        if let ch4 = saves[4] {
            for f in ch4.flags { out.insert("ch4.\(f)") }
            if ch4.flags.contains("believe_kuzma") || ch4.flags.contains("believe_vera") { out.insert("believe_key") }
        }
        return out
    }()

    /// Как решаются выборы без игрока. Источник — story json `choicePolicy` (переключается в DEBUG).
    enum ChoiceMode: String, CaseIterable {
        /// Пуш с кнопками; нет ответа до следующей остановки или timeoutSteps — выбирает почтальон (default).
        case notifyThenAuto
        /// Почтальон сразу выбирает default (пуш сообщает итог).
        case auto
        /// Сюжет ждёт ответа игрока (старое поведение).
        case wait

        var title: String {
            switch self {
            case .notifyThenAuto: return L10n.text("engine.mode.notify")
            case .auto: return L10n.text("engine.mode.auto")
            case .wait: return L10n.text("engine.mode.wait")
            }
        }
    }
    var choiceMode: ChoiceMode
    var choiceTimeoutSteps: Int

    enum Chooser: String { case player, postman }

    /// Остановка для пуша: заголовок — место, тело — одна строка. choiceEventID — пуш с кнопками выбора.
    struct Beat {
        let id: String
        let title: String
        let body: String
        let choiceEventID: String?
    }
    /// Вызывается на каждой остановке (AppCore → Notifier).
    var onBeat: ((Beat) -> Void)?

    /// Игрок сейчас смотрит на мир: новые записи журнала сразу считаются увиденными.
    var liveViewing = false
    /// Холодный движок прошлой главы (тап по жителю с карты): шага главы нет, выборы жителя отдаются все.
    /// У текущей главы false — выбор жителя не раньше его остановки.
    var residentVisit = false

    private struct Stop {
        enum Kind {
            case event(StoryConfig.Event)
            case arrival(id: String, name: String, text: String)
        }
        let step: Int
        let kind: Kind
        var key: String {
            switch kind {
            case .event(let e): return e.id
            case .arrival(let id, _, _): return "arrive:" + id
            }
        }
    }

    private let store: ChapterStateStore
    private let settlementName: (String) -> String
    private let genitiveByID: [String: String]
    private let gameStartDate: () -> Date?
    private let orderedEvents: [StoryConfig.Event]
    private let timeline: [Stop]

    /// settlements — (id, имя, родительный, шаг) из world.json: прибытия стоят перед событиями того же шага.
    /// startStep и newFileAnchor — якорь шагов: старый сейв мигрирует на startStep, новый файл берёт newFileAnchor.
    init(story: StoryConfig, store: ChapterStateStore = ChapterStateStore(),
         settlements: [(id: String, name: String, genitive: String, step: Int)] = [],
         settlementName: @escaping (String) -> String, gameStartDate: @escaping () -> Date?,
         startStep: Int = 0, newFileAnchor: Int? = nil, anchorPending: Bool = false) {
        self.story = story
        self.store = store
        self.settlementName = settlementName
        self.genitiveByID = Dictionary(uniqueKeysWithValues: settlements.map { ($0.id, $0.genitive) })
        self.gameStartDate = gameStartDate
        let ordered = story.events.enumerated()
            .sorted { ($0.element.step, $0.offset) < ($1.element.step, $1.offset) }
            .map(\.element)
        self.orderedEvents = ordered
        var stops: [(Stop, Int)] = []
        for s in settlements where s.step > 0 {
            guard let a = story.arrivals?.first(where: { $0.settlement == s.id }) else { continue }
            stops.append((Stop(step: s.step, kind: .arrival(id: s.id, name: s.name, text: a.text)), 0))
        }
        for (i, e) in ordered.enumerated() { stops.append((Stop(step: e.step, kind: .event(e)), i + 1)) }
        let timeline = stops.sorted { ($0.0.step, $0.1) < ($1.0.step, $1.1) }.map(\.0)
        self.timeline = timeline
        let policy = story.choicePolicy
        self.choiceMode = ChoiceMode(rawValue: policy?.mode ?? "") ?? .notifyThenAuto
        self.choiceTimeoutSteps = max(1, policy?.timeoutSteps ?? 400)

        let existed = store.load() != nil
        var loaded = store.load() ?? ChapterState()
        var anchorChanged = false
        if loaded.anchorTotalSteps == nil, loaded.anchorPending != true {
            if !existed && anchorPending {
                loaded.anchorPending = true
            } else {
                loaded.anchorTotalSteps = existed ? startStep : (newFileAnchor ?? startStep)
            }
            anchorChanged = true
        }
        for item in story.items where loaded.items[item.id] == nil {
            loaded.items[item.id] = item.initial
        }
        let wasSorted = loaded.sortingDone
        let beforeItems = loaded.items
        let beforeSettled = Set(loaded.settledHandoffs ?? [])
        let migrated = BagPolicy.migrate(
            chapter: story.chapter,
            candidates: story.events.first { $0.type == .sort }?.candidates ?? [],
            snap: BagPolicy.Snapshot(
                items: loaded.items.mapValues(\.rawValue),
                done: loaded.doneEvents,
                sortingDone: loaded.sortingDone,
                settled: Set(loaded.settledHandoffs ?? []),
                opened: loaded.opened,
                choices: loaded.choices))
        for (id, raw) in migrated.items {
            if let status = ItemStatus(rawValue: raw) { loaded.items[id] = status }
        }
        loaded.sortingDone = migrated.sortingDone
        loaded.settledHandoffs = Array(migrated.settled).sorted()
        for key in migrated.logs {
            let title = key.hasPrefix("bag.handoff.") ? L10n.text("bag.handoff.title") : L10n.text("bag.title")
            let trigger = key.hasPrefix("bag.handoff.") ? String(key.dropFirst("bag.handoff.".count)) : ""
            let event = story.event(trigger)
            let place = event.map { settlementName($0.settlement) }
            let textKey = key.hasPrefix("bag.handoff.")
                ? BagPolicy.passedNoteTextKey(chapter: story.chapter, trigger: trigger) : key
            loaded.log.append(LogEntry(step: event?.step ?? 0, text: L10n.text(textKey), kind: "handoff",
                                       place: place, title: title))
        }
        if loaded.version < 2 {
            // Сохранение до «истории без игрока»: прошлые прибытия не пушим, старый лог журналом не показываем.
            let reached = ordered.filter { loaded.doneEvents.contains($0.id) }.map(\.step).max() ?? -1
            for stop in timeline where stop.step <= reached {
                if case .arrival = stop.kind { loaded.doneEvents.insert(stop.key) }
            }
            if loaded.journalSeenCount == nil { loaded.journalSeenCount = loaded.log.count }
            loaded.version = 2
        }
        self.state = loaded
        let itemsChanged = loaded.items != beforeItems
        let settledChanged = Set(loaded.settledHandoffs ?? []) != beforeSettled
        if itemsChanged || !wasSorted || settledChanged || !migrated.logs.isEmpty || anchorChanged {
            store.save(loaded)
        }
    }

    func choiceBy(_ eventID: String) -> Chooser? {
        state.choiceBy?[eventID].flatMap(Chooser.init(rawValue:))
    }

    // MARK: - Чтение состояния

    func status(_ id: String) -> ItemStatus {
        state.items[id] ?? story.item(id)?.initial ?? .atPost
    }

    func isOpened(_ id: String) -> Bool { state.opened.contains(id) }

    private var carriedNow: [StoryConfig.Item] {
        story.items.filter { status($0.id) == .inBag || status($0.id) == .inPocket }
    }

    /// Письма и посылки, которые ещё надо передать.
    var mailItems: [StoryConfig.Item] {
        carriedNow.filter { BagPolicy.role(id: $0.id, kind: $0.kind) == .mail }
    }

    /// Находки: их рассматривают, никуда не сдают.
    var personalItems: [StoryConfig.Item] {
        carriedNow.filter { BagPolicy.role(id: $0.id, kind: $0.kind) == .personal }
    }

    /// Совместимость со счётчиком на иконке сумки: всё, что сейчас с собой.
    var bagItems: [StoryConfig.Item] { mailItems }
    var pocketItems: [StoryConfig.Item] { personalItems }

    var needsSorting: Bool { false }

    /// Кандидаты утреннего разбора (письма на полке Почты).
    var sortCandidates: [StoryConfig.Item] {
        let ids = story.events.first { $0.type == .sort }?.candidates ?? []
        return ids.compactMap { story.item($0) }
    }

    var nextCard: StoryCard? { state.pendingCards.first }

    var isFinished: Bool { state.finished }

    /// Текущее задание (телеграмма).
    var questText: String? {
        if state.finished { return nil }
        return story.quests.first { !state.doneEvents.contains($0.event) && check($0.if) }?.telegram
    }

    func trust(_ settlement: String) -> Int { state.trust[settlement] ?? 0 }

    /// Записка к письму с учётом условий (вариант А.Л., если письмо Нины унёс ветер).
    func note(for item: StoryConfig.Item) -> String? {
        if let n = (item.notes ?? []).first(where: { check($0.if) }) { return resolve(n.text) }
        return item.note.map(resolve)
    }

    /// Спутник (Рамка) на этом шаге главы: id фигуры или nil.
    func companion(atStep step: Double) -> String? {
        for e in story.events {
            guard let c = e.companion, Double(c.from) <= step, step <= Double(c.to), check(c.if) else { continue }
            return c.id
        }
        return nil
    }

    /// Судьбы писем для итоговой карточки.
    var fates: [StoryConfig.Fate] { story.fates.filter { check($0.if) } }

    // MARK: - Условия

    /// "inBag:l3,!flag:ramka" — все атомы через запятую должны выполняться.
    func check(_ condition: String?) -> Bool {
        guard let condition, !condition.trimmingCharacters(in: .whitespaces).isEmpty else { return true }
        for raw in condition.split(separator: ",") {
            var atom = raw.trimmingCharacters(in: .whitespaces)
            var negate = false
            if atom.hasPrefix("!") { negate = true; atom.removeFirst() }
            let parts = atom.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let value = evaluate(kind: parts[0], id: parts[1])
            if value == negate { return false }
        }
        return true
    }

    private func evaluate(kind: String, id: String) -> Bool {
        let s = status(id)
        switch kind {
        case "inBag": return s == .inBag
        case "inPocket": return s == .inPocket
        case "delivered": return s == .delivered
        case "missed": return s != .delivered
        case "opened": return state.opened.contains(id)
        // "done:s_history" — событие уже отработано (цепочка финала гл.5 идёт по порядку).
        case "done": return state.doneEvents.contains(id)
        case "sealed": return s == .delivered && !state.opened.contains(id)
        case "sent": return s == .sent
        case "read": return s == .read
        case "lost": return s == .lostWind
        case "atPost": return s == .atPost
        case "left": return s == .leftBehind
        case "flag": return state.flags.contains(id)
        case "carried": return state.carried.contains(id)
        // "kept:find_wet" — находка прошлой главы ещё в сумке или в кармане (мокрый конверт гл.3 у Агнии).
        case "kept": return keptEarlier.contains(id)
        // "choice:e_wind=chase" — в событии выбран этот вариант (игроком или почтальоном).
        case "choice":
            let p = id.split(separator: "=", maxSplits: 1).map(String.init)
            return p.count == 2 && state.choices[p[0]] == p[1]
        // "trust:kadushki" — доверие поселения > 0, "distrust:kadushki" — < 0.
        case "trust": return (state.trust[id] ?? 0) > 0
        case "distrust": return (state.trust[id] ?? 0) < 0
        // "legacy:vera_list" — итог прошлых глав (см. legacy).
        case "legacy": return legacy.contains(id)
        // "tier:low|mid|high" — ступень Счёта находок (гл.5).
        case "tier": return findTier == id
        default: return false
        }
    }

    /// Находки по id: find_/note_/animal_/frame. Во всех пяти главах их 26 (в библии — 25, см. pipeline-log).
    static func isFind(_ id: String) -> Bool {
        id.hasPrefix("find_") || id.hasPrefix("note_") || id.hasPrefix("animal_") || id == "frame"
    }

    /// Всего находок в игре (сверяет tools/check_chapter5.py по story json глав 1–5).
    static let totalFinds = 26

    /// Находки прошлых глав плюс текущей главы.
    var findCount: Int {
        let earlier = legacy.compactMap { $0.hasPrefix("found=") ? Int($0.dropFirst(6)) : nil }.first ?? 0
        let here = state.items.filter { Self.isFind($0.key) && [.inBag, .inPocket, .delivered].contains($0.value) }.count
        return earlier + here
    }

    /// Пороги по реальному разбросу: обязательных находок 19, по выборам добавляется 0–7 (19–26).
    /// 19–21 мало (минимальный проход), 22–23 средне, 24–26 много. Расчёт — tools/check_chapter5.py.
    /// Два вскрытых секретных письма — на ступень ниже.
    static let findTierLowMax = 21
    static let findTierMidMax = 23

    var findTier: String {
        let n = findCount
        var level = n <= Self.findTierLowMax ? 0 : (n <= Self.findTierMidMax ? 1 : 2)
        if legacy.contains("secrets2") { level = max(0, level - 1) }
        return ["low", "mid", "high"][level]
    }

    /// Варианты выбора, которые видны сейчас (условие if).
    func visibleOptions(_ event: StoryConfig.Event) -> [StoryConfig.Option] {
        (event.options ?? []).filter { check($0.if) }
    }

    /// Причина, по которой вариант серый. nil — вариант доступен.
    func lockReason(_ option: StoryConfig.Option) -> String? {
        (option.locked ?? []).first { check($0.if) }.map { resolve($0.text) }
    }

    // MARK: - Подстановки в тексты ({postmark}, {labelDate})

    func resolve(_ text: String) -> String {
        guard text.contains("{") else { return text }
        return text
            .replacingOccurrences(of: "{postmark}", with: Self.dateFormatter.string(from: postmarkDate))
            .replacingOccurrences(of: "{labelDate}", with: Self.dateFormatter.string(from: labelDate))
            .replacingOccurrences(of: "{findsTotal}", with: String(Self.totalFinds))
            .replacingOccurrences(of: "{finds}", with: String(findCount))
    }

    /// Подделки Агнии: штемпель = дата чтения + 2 дня (story-bible §1.3).
    private var postmarkDate: Date {
        let base = state.kseniaReadDate ?? Date()
        return Calendar.current.date(byAdding: .day, value: 2, to: base) ?? base
    }

    /// Этикетка в письме 7 = дата Тишины − ~20 дней; Тишина = начало игры − ~6 месяцев (предв.).
    private var labelDate: Date {
        let start = gameStartDate() ?? Date()
        let cal = Calendar.current
        let silence = cal.date(byAdding: .month, value: -6, to: start) ?? start
        return cal.date(byAdding: .day, value: -20, to: silence) ?? silence
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        // Штемпель почты Долины: день.месяц.год и на русском, и на английском.
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd.MM.yy"
        return f
    }()

    // MARK: - Шаги

    func update(chapterSteps: Int) {
        currentStep = max(currentStep, chapterSteps)
        process()
    }

    /// После смены языка: помнить, докуда дошли, но не разбирать остановки ещё раз.
    func adoptStep(_ step: Int) {
        currentStep = max(currentStep, step)
    }

    private func isDone(_ stop: Stop) -> Bool { state.doneEvents.contains(stop.key) }

    /// Ближайшие ещё не пройденные остановки этой главы. Шаг — местный, мир считает AppCore.
    struct RoadStop {
        var id: String
        var step: Int
        var place: String
        /// Родительный для «До …». Пусто, если формы нет: тогда зовём без названия.
        var genitive: String
        var isChoice: Bool
        /// Заголовок и тело пуша выбора — те же, что поставились бы в момент остановки.
        var title: String
        var body: String
    }

    func upcomingStops(limit: Int) -> [RoadStop] {
        var found: [RoadStop] = []
        for stop in timeline where stop.step > currentStep && !isDone(stop) {
            let place: String
            let genitive: String
            let choice: Bool
            let title: String
            let body: String
            switch stop.kind {
            case .arrival(let id, let name, _):
                place = name
                genitive = genitiveByID[id] ?? ""
                choice = false
                title = ""
                body = ""
            case .event(let event):
                place = settlementName(event.settlement)
                genitive = genitiveByID[event.settlement] ?? ""
                choice = event.type == .choice
                title = choice ? (event.title ?? place) : ""
                body = choice ? (pushLine(event) ?? event.text ?? "") : ""
            }
            found.append(RoadStop(id: stop.key, step: stop.step, place: place, genitive: genitive,
                                  isChoice: choice, title: title, body: body))
            if found.count >= limit { break }
        }
        return found
    }

    /// Игра на экране: выбор виден карточкой, и 400 шагов идут от остановки, не от пуша.
    var promptsOnScreen = false

    func hasPreAnswer(_ id: String) -> Bool { state.preAnswers?[id] != nil }

    /// Выбор ещё на экране или в очереди карточек и ответа нет.
    func unansweredChoiceIDs() -> [String] {
        state.pendingCards.filter { $0.kind == .choice && state.choices[$0.id] == nil }.map(\.id)
    }

    /// Заранее поставленный пуш выбора. Пока он не показан, таймаут от шага остановки не идёт.
    func noteChoicePushScheduled(_ id: String) {
        guard state.choicePushStep?[id] == nil else { return }
        var waiting = state.choicePushWaiting ?? []
        guard !waiting.contains(id) else { return }
        waiting.append(id)
        state.choicePushWaiting = waiting
        commit()
    }

    /// Пуш уже в центре уведомлений. Первый замеченный шаг не сдвигается вперёд.
    func noteChoicePushesFired(identifiers: Set<String>, at step: Int) {
        var fired = state.choicePushStep ?? [:]
        var waiting = state.choicePushWaiting ?? []
        var changed = false
        for raw in identifiers {
            let id: String
            if raw.hasPrefix(NoticePlan.aheadPrefix) {
                id = String(raw.dropFirst(NoticePlan.aheadPrefix.count))
            } else if raw.hasPrefix(NoticePlan.immediatePrefix) {
                id = String(raw.dropFirst(NoticePlan.immediatePrefix.count))
            } else {
                continue
            }
            guard story.event(id)?.type == .choice else { continue }
            if fired[id] == nil {
                fired[id] = step
                changed = true
            }
            if let index = waiting.firstIndex(of: id) {
                waiting.remove(at: index)
                changed = true
            }
        }
        guard changed else { return }
        state.choicePushStep = fired
        state.choicePushWaiting = waiting
        commit()
    }

    /// Пора ли почтальону решить самому: следующая остановка уже наступила или прошло timeoutSteps.
    /// 400 шагов считаются от более позднего из шага остановки и шага, когда пуш уже показан.
    /// Пока заранее поставленный пуш ещё не показан и игра не на экране, эти 400 шагов не идут.
    private func shouldAutoResolve(after index: Int, step: Int) -> Bool {
        // Ручной выбор (вскрыть конверт на Краю) почтальон за игрока не делает.
        if case .event(let event) = timeline[index].kind, event.manual == true { return false }
        switch choiceMode {
        case .wait: return false
        case .auto: return true
        case .notifyThenAuto:
            let eventID: String? = {
                if case .event(let event) = timeline[index].kind { return event.id }
                return nil
            }()
            let fired = eventID.flatMap { state.choicePushStep?[$0] }
            let waiting = eventID.map { (state.choicePushWaiting ?? []).contains($0) } ?? false
            let clockOpen = promptsOnScreen || fired != nil || !waiting
            let armed = max(step, fired ?? step)
            if clockOpen, currentStep >= armed + choiceTimeoutSteps { return true }
            let next = timeline[(index + 1)...].first { !isDone($0) }
            return (next?.step ?? Int.max) <= currentStep
        }
    }

    private func process() {
        var changed = false
        // Старые сохранения: выбор, который стал сценой (гроза), не должен висеть карточкой с кнопками.
        let staleChoices = state.pendingCards.filter { $0.kind == .choice && story.event($0.id)?.type != .choice }
        if !staleChoices.isEmpty {
            state.pendingCards.removeAll { c in staleChoices.contains { $0.id == c.id } }
            changed = true
        }
        loop: for (index, stop) in timeline.enumerated() where !isDone(stop) {
            guard stop.step <= currentStep else { break }
            switch stop.kind {
            case .arrival(_, let name, let text):
                state.doneEvents.insert(stop.key)
                log(LogEntry(step: stop.step, text: text, kind: "arrival", place: name))
                beat(id: stop.key, title: name, body: text)
                changed = true
            case .event(let event):
                if event.type == .sort {
                    if !state.sortingDone {
                        performSort(selected: event.candidates ?? [], by: .postman)
                    }
                    state.doneEvents.insert(event.id)
                    changed = true
                    continue loop
                }
                if event.type == .choice {
                    let place = settlementName(event.settlement)
                    let nothingToPick = !(event.options ?? []).isEmpty && visibleOptions(event).isEmpty
                    if nothingToPick || !check(event.requires) {
                        // Условие не выполнено (например, ветру нечего уносить) — короткая сцена без выбора.
                        state.doneEvents.insert(event.id)
                        state.pendingCards.removeAll { $0.id == event.id }
                        if let fallback = event.fallback {
                            enqueue(StoryCard(id: event.id, kind: .scene, step: event.step, settlement: event.settlement,
                                              resident: nil, title: event.title, text: fallback,
                                              lines: [], items: [], missed: []))
                            log(LogEntry(step: event.step, text: fallback, kind: "scene", place: place, title: event.title))
                            beat(id: event.id, title: place, body: pushLine(event) ?? fallback)
                        }
                        changed = true
                        continue loop
                    }
                    if let picked = state.preAnswers?[event.id],
                       let option = event.options?.first(where: { $0.id == picked }) {
                        applyChoice(event, option, by: .player)
                        changed = true
                        continue loop
                    }
                    if !state.pendingCards.contains(where: { $0.id == event.id }) {
                        enqueue(StoryCard(id: event.id, kind: .choice, step: event.step, settlement: event.settlement,
                                          resident: event.resident, title: event.title, text: event.text,
                                          lines: [], items: [], missed: []))
                        changed = true
                        if choiceMode != .auto {
                            beat(id: event.id, title: event.title ?? place,
                                 body: pushLine(event) ?? event.text ?? "", choiceEventID: event.id)
                        }
                    }
                    guard shouldAutoResolve(after: index, step: event.step),
                          let option = defaultOption(event) else { break loop }
                    applyChoice(event, option, by: .postman)
                    changed = true
                    continue loop
                }
                // Событие с условием (вариант письма, вещь для стола): не выполнено — молча пропускаем.
                if let req = event.requires, !check(req) {
                    state.doneEvents.insert(event.id)
                    changed = true
                    continue loop
                }
                apply(event)
                changed = true
            }
        }
        let beforeGrant = state.items
        grantPassedFinds()
        if state.items != beforeGrant { changed = true }
        let beforeSweep = state.items
        sweepPassedMail()
        if state.items != beforeSweep { changed = true }
        if changed { commit() }
    }

    private func defaultOption(_ event: StoryConfig.Event) -> StoryConfig.Option? {
        let options = visibleOptions(event).filter { lockReason($0) == nil }
        return options.first { $0.id == event.default } ?? options.first
    }

    /// Первая строка пуша, чьё условие выполняется сейчас.
    private func pushLine(_ event: StoryConfig.Event) -> String? {
        (event.push ?? []).first { check($0.if) }.map { resolve($0.text) }
    }

    private func beat(id: String, title: String, body: String, choiceEventID: String? = nil) {
        guard !body.isEmpty else { return }
        onBeat?(Beat(id: id, title: title, body: body, choiceEventID: choiceEventID))
    }

    private func apply(_ event: StoryConfig.Event) {
        state.doneEvents.insert(event.id)
        let place = settlementName(event.settlement)
        switch event.type {
        case .deliver:
            var given: [String] = [], missed: [String] = []
            for id in event.items ?? [] {
                let s = status(id)
                if s == .inBag || s == .inPocket {
                    state.items[id] = .delivered
                    addTrust(event.settlement, 1)
                    given.append(id)
                } else {
                    // Нести было нечего (осталось на Почте / не влезло) — житель ждал зря.
                    addTrust(event.settlement, -1)
                    missed.append(id)
                }
            }
            let names = given.compactMap { story.item($0) }.map(describe)
            let text = names.isEmpty
                ? L10n.text("engine.deliver.none")
                : L10n.format("engine.deliver.some", names.joined(separator: ", "))
            log(LogEntry(step: event.step, text: text, kind: "delivery", place: place,
                         title: story.resident(event.resident)?.name))
            enqueue(card(for: event, kind: .delivery, items: given, missed: missed))
            beat(id: event.id, title: place, body: pushLine(event) ?? "\(place). \(text)")
            settleCarried(trigger: event.id)

        case .pickup:
            guard let id = event.item, let item = story.item(id) else { break }
            var got: [String] = []
            if status(id) == .onRoad || status(id) == .leftBehind {
                state.items[id] = item.takesSlot ? .inBag : .inPocket
                state.carried.insert(id)
                got.append(id)
                log(LogEntry(step: event.step, text: L10n.format("engine.pickup.took", describe(item)), kind: "pickup", place: place))
            }
            enqueue(card(for: event, kind: .pickup, items: got, missed: []))
            beat(id: event.id, title: place, body: pushLine(event) ?? L10n.format("engine.pickup.push", place))
            settleCarried(trigger: event.id)

        case .scene:
            for flag in event.flags ?? [] { state.flags.insert(flag) }
            var said: String?
            if let first = (event.lines ?? []).first(where: { check($0.if) }) {
                said = first.who.isEmpty ? first.text : "\(first.who): «\(first.text)»"
                log(LogEntry(step: event.step, text: said ?? "", kind: "scene", place: place,
                             title: story.resident(event.resident)?.name))
            } else if let text = event.text {
                log(LogEntry(step: event.step, text: text, kind: "scene", place: place, title: event.title))
            }
            enqueue(card(for: event, kind: .scene, items: [], missed: []))
            beat(id: event.id, title: place, body: pushLine(event) ?? said.map { "\(place). \($0)" } ?? place)
            settleCarried(trigger: event.id)

        case .finale:
            var sent: [String] = []
            if let id = event.send {
                if status(id) == .inBag {
                    state.items[id] = .sent
                    sent.append(id)
                } else if status(id) == .atPost {
                    addTrust(story.item(id)?.senderSettlement ?? "", -1)
                }
            }
            if let id = event.receive {
                state.items[id] = .read
                state.kseniaReadDate = Date()
            }
            state.finished = true
            log(LogEntry(step: event.step, text: L10n.text("engine.finale.log"), kind: "finale", place: place))
            enqueue(card(for: event, kind: .finale, items: sent, missed: []))
            beat(id: event.id, title: place, body: pushLine(event) ?? L10n.format("engine.finale.push", place))
            settleCarried(trigger: event.id)

        case .sort, .choice:
            break
        }
    }

    /// Почта, чья точка передачи — это событие, уходит из сумки. Уже закрытое не возвращается.
    private func settleCarried(trigger: String) {
        var settled = state.settledHandoffs ?? []
        guard !settled.contains(trigger) else { return }
        var moved: [String] = []
        for item in story.items where BagPolicy.drops(chapter: story.chapter, id: item.id).contains(where: { $0.event == trigger }) {
            if story.chapter == 3, item.id == "find_card", state.flags.contains("somov_keep") { continue }
            let s = status(item.id)
            guard s == .inBag || s == .inPocket else { continue }
            state.items[item.id] = ItemStatus(rawValue: BagPolicy.closeStatus(chapter: story.chapter, id: item.id)) ?? .delivered
            moved.append(item.id)
        }
        settled.append(trigger)
        state.settledHandoffs = settled
        guard !moved.isEmpty else { return }
        let event = story.event(trigger)
        let place = settlementName(event?.settlement ?? "")
        log(LogEntry(step: event?.step ?? currentStep,
                     text: L10n.text(BagPolicy.passedNoteTextKey(chapter: story.chapter, trigger: trigger)),
                     kind: "handoff", place: place, title: L10n.text("bag.handoff.title")))
    }

    /// Прыжок консоли проходит пачку остановок одним вызовом. Подбор находки,
    /// который из‑за выбора выше по ленте не успел сработать, всё равно кладёт вещь в карман.
    /// Почту не трогает. Отказ игрока (выбрал вариант без вещи) не переигрывается.
    private func grantPassedFinds() {
        for item in story.items where BagPolicy.role(id: item.id, kind: item.kind) == .personal {
            let now = status(item.id)
            guard now == .onRoad || now == .leftBehind || now == .atPost else { continue }
            guard let step = personalDiscoveryStep(item.id), currentStep >= step else { continue }
            state.items[item.id] = item.takesSlot ? .inBag : .inPocket
            state.carried.insert(item.id)
        }
    }

    /// Шаг, на котором находка уже должна быть в кармане. Подбор — по своему шагу.
    /// Награда за выбор — только если почтальон уже решил бы сам (следующая остановка позади
    /// или вышли 400 шагов) и игрок не отказался.
    private func personalDiscoveryStep(_ id: String) -> Int? {
        let pickups = orderedEvents.compactMap { event -> Int? in
            guard event.type == .pickup, event.item == id, check(event.requires) else { return nil }
            return event.step
        }
        if let step = pickups.min() { return step }
        for event in orderedEvents where event.type == .choice {
            guard event.options?.contains(where: { grantsFind($0, id) }) == true else { continue }
            if let chosen = state.choices[event.id] {
                let option = event.options?.first { $0.id == chosen }
                return option.map { grantsFind($0, id) } == true ? event.step : nil
            }
            let fallback = event.options?.first { $0.id == event.default } ?? event.options?.first
            guard fallback.map({ grantsFind($0, id) }) == true else { continue }
            let laterReached = timeline.contains { $0.step > event.step && $0.step <= currentStep }
            if laterReached || currentStep >= event.step + choiceTimeoutSteps { return event.step }
        }
        return nil
    }

    private func grantsFind(_ option: StoryConfig.Option, _ id: String) -> Bool {
        option.effects?.contains {
            $0.item == id && ($0.status == .inBag || $0.status == .inPocket)
        } == true
    }

    /// Письмо, у которого не осталось точки впереди, не лежит в сумке. Сдача пишется один раз.
    private func sweepPassedMail() {
        for item in story.items {
            let list = BagPolicy.drops(chapter: story.chapter, id: item.id)
            guard let last = list.last else { continue }
            guard BagPolicy.ahead(chapter: story.chapter, id: item.id, playerStep: currentStep) == nil else { continue }
            let s = status(item.id)
            guard s == .inBag || s == .inPocket else { continue }
            if state.settledHandoffs?.contains(last.event) == true {
                state.items[item.id] = ItemStatus(rawValue: BagPolicy.closeStatus(chapter: story.chapter, id: item.id)) ?? .delivered
            } else {
                settleCarried(trigger: last.event)
            }
        }
    }

    private func card(for event: StoryConfig.Event, kind: StoryCard.Kind, items: [String], missed: [String]) -> StoryCard {
        StoryCard(id: event.id, kind: kind, step: event.step, settlement: event.settlement,
                  resident: event.resident, title: event.title, text: event.text.map(resolve),
                  lines: (event.lines ?? []).filter { check($0.if) }
                    .map { StoryConfig.Line(who: $0.who, text: resolve($0.text), if: $0.if) },
                  items: items, missed: missed)
    }

    private func describe(_ item: StoryConfig.Item) -> String {
        switch item.kind {
        case "parcel": return L10n.format("engine.item.parcel", item.place)
        case "form": return L10n.text("engine.item.form")
        default: return L10n.format("engine.item.letter", item.to)
        }
    }

    private func addTrust(_ settlement: String, _ delta: Int) {
        guard !settlement.isEmpty else { return }
        state.trust[settlement, default: 0] += delta
    }

    private func enqueue(_ card: StoryCard) {
        state.pendingCards.removeAll { $0.id == card.id }
        state.pendingCards.append(card)
    }

    private func log(_ entry: LogEntry) {
        var e = entry
        if e.date == nil { e.date = Date() }
        state.log.append(e)
        if liveViewing { state.journalSeenCount = state.log.count }
    }

    private func commit() {
        store.save(state)
    }

    // MARK: - Действия игрока

    /// Разбор на Почте (игрок): выбранное — в сумку, остальное остаётся на полке.
    func confirmSort(selected: [String]) {
        guard !state.sortingDone else { return }
        performSort(selected: selected, by: .player)
        commit()
        process()
    }

    private func performSort(selected: [String], by chooser: Chooser) {
        for item in sortCandidates where item.takesSlot && selected.contains(item.id) {
            state.items[item.id] = .inBag
            state.carried.insert(item.id)
        }
        state.sortingDone = true
        setChooser("sort", chooser)
        let taken = bagItems.map(describe)
        let text = taken.isEmpty
            ? L10n.text("engine.sort.empty")
            : L10n.format("engine.sort.some", taken.joined(separator: ", "))
        let place = settlementName("pochta")
        log(LogEntry(step: 0, text: text, kind: "sort", place: place, title: L10n.text("engine.sort.title"), by: chooser.rawValue))
        if chooser == .postman {
            beat(id: "sort", title: place, body: story.sortAuto ?? L10n.text("engine.sort.auto"))
        }
    }

    private func setChooser(_ id: String, _ chooser: Chooser) {
        var map = state.choiceBy ?? [:]
        map[id] = chooser.rawValue
        state.choiceBy = map
    }

    /// Тап всегда начинает с безопасного досье; доступный choice даёт свои обычные опции.
    /// Только ответ меняет сюжет. Повторный визит показывает тот же лор, не будущую реплику.
    @discardableResult
    func interactWithResident(_ residentID: String) -> StoryCard? {
        let resident = story.resident(residentID)
        // Рамка может быть только спутником из rig/parts: не добавляем стоящую фигуру в residents.
        guard resident != nil || orderedEvents.contains(where: { $0.companion?.id == residentID }) else { return nil }
        let lore = ResidentLore.entry(for: residentID, fallbackTitle: resident?.name ?? residentID)
        let events = orderedEvents.filter { $0.resident == residentID }
        let choices = events.filter { $0.type == .choice }
        for event in choices where state.doneEvents.contains(event.id) || !check(event.requires) {
            state.pendingCards.removeAll { $0.id == event.id && $0.kind == .choice }
        }
        let interaction: StoryCard
        if let event = choices.first(where: {
            !state.doneEvents.contains($0.id) && check($0.requires) && !($0.options ?? []).isEmpty
                // Выбор жителя — не раньше его остановки (тап по Агнии/Семёну издалека не отдаёт выбор).
                && (residentVisit || $0.step <= currentStep)
        }) {
            // Лор идёт первым на той же бумаге, ниже — исходная ситуация и опции события.
            let text = [lore.text, event.text.map(resolve)].compactMap { $0 }.joined(separator: "\n\n")
            interaction = StoryCard(id: event.id, kind: .choice, step: event.step,
                                    settlement: event.settlement, resident: residentID,
                                    title: lore.title, text: text,
                                    lines: (event.lines ?? []).filter { check($0.if) },
                                    items: [], missed: [])
        } else {
            interaction = StoryCard(id: "resident:" + residentID, kind: .scene, step: currentStep,
                                    settlement: events.first?.settlement ?? "", resident: residentID,
                                    title: lore.title, text: lore.text, lines: [], items: [], missed: [])
        }
        // Поднимаем уже ожидающий выбор, а не создаём второй. Остальная очередь остаётся на месте.
        state.pendingCards.removeAll { $0.id == interaction.id }
        state.pendingCards.insert(interaction, at: 0)
        commit()
        return interaction
    }

    /// Ответ на выбор (кнопка в карточке или в пуше). Возвращает текст результата;
    /// nil — выбор уже сделан (например, почтальон решил сам, пока игрок думал).
    @discardableResult
    func resolveChoice(_ eventID: String, option optionID: String, by chooser: Chooser = .player) -> String? {
        guard let event = story.event(eventID), event.type == .choice,
              !state.doneEvents.contains(eventID),
              let option = event.options?.first(where: { $0.id == optionID }),
              check(option.if), lockReason(option) == nil else { return nil }
        // Ещё не дошли: запоминаем ответ и применяем на остановке, вместо автовыбора.
        if !(event.step <= currentStep || state.pendingCards.contains { $0.id == eventID && $0.kind == .choice }) {
            var answers = state.preAnswers ?? [:]
            answers[eventID] = option.id
            state.preAnswers = answers
            commit()
            return nil
        }
        guard event.step <= currentStep || state.pendingCards.contains(where: { $0.id == eventID && $0.kind == .choice }) else { return nil }
        guard check(event.requires) else {
            state.pendingCards.removeAll { $0.id == eventID }
            commit()
            process()
            return nil
        }
        applyChoice(event, option, by: chooser)
        commit()
        process()
        return option.result
    }

    private func applyChoice(_ event: StoryConfig.Event, _ option: StoryConfig.Option, by chooser: Chooser) {
        for (settlement, delta) in option.trust ?? [:] { addTrust(settlement, delta) }
        for flag in option.flags ?? [] { state.flags.insert(flag) }
        for effect in option.effects ?? [] { state.items[effect.item] = effect.status }
        state.choices[event.id] = option.id
        setChooser(event.id, chooser)
        state.doneEvents.insert(event.id)
        state.pendingCards.removeAll { $0.id == event.id }
        var answers = state.preAnswers ?? [:]
        answers.removeValue(forKey: event.id)
        state.preAnswers = answers
        var waiting = state.choicePushWaiting ?? []
        waiting.removeAll { $0 == event.id }
        state.choicePushWaiting = waiting
        let place = settlementName(event.settlement)
        log(LogEntry(step: event.step, text: option.result, kind: "choice", place: place,
                     title: event.title, by: chooser.rawValue))
        settleCarried(trigger: event.id)
        if chooser == .postman {
            // Игрок не ответил: показываем, как решил почтальон (карточка-сцена) и сообщаем пушем.
            let line = option.auto ?? L10n.format("engine.choice.auto", option.label.lowercased())
            enqueue(StoryCard(id: event.id, kind: .scene, step: event.step, settlement: event.settlement,
                              resident: event.resident, title: event.title,
                              text: line + " " + option.result, lines: [], items: [], missed: []))
            beat(id: event.id + ".auto", title: event.title ?? place, body: line)
        }
    }

    /// Телеграмму читают из сумки. После закрытия листа она уходит: это чтение, не вручение жителю.
    func finishReading(_ id: String) {
        guard story.chapter == 2, id == "l9" else { return }
        let s = status(id)
        guard s == .inBag || s == .inPocket else { return }
        state.items[id] = .read
        log(LogEntry(step: currentStep, text: L10n.text("bag.handoff.p_l9"),
                     kind: "handoff", title: L10n.text("bag.handoff.title")))
        commit()
    }

    func dismissCard(_ id: String) {
        guard let index = state.pendingCards.firstIndex(where: { $0.id == id }) else { return }
        // Выбор убирается только через resolveChoice.
        guard state.pendingCards[index].kind != .choice else { return }
        state.pendingCards.remove(at: index)
        commit()
    }

    /// Вскрыть секретное письмо (Пимен → Вера). Вера заметит второй отпечаток.
    func open(_ id: String) {
        guard let item = story.item(id), item.kind == "secret", !state.opened.contains(id),
              status(id) == .inBag else { return }
        state.opened.insert(id)
        addTrust(item.settlement, -1)
        log(LogEntry(step: currentStep, text: L10n.format("engine.opened", describe(item)),
                     kind: "opened", by: Chooser.player.rawValue))
        commit()
    }

    func markEndCardSeen() {
        state.endCardSeen = true
        commit()
    }

    var hasSeenJourneyCard: Bool { state.journeyCardSeen == true }

    /// Закрытие полноэкранной карточки главы 2. Прогресс, письма и шаги не трогает.
    /// Тап по вещи, который ставит флаг до остановки. Выбор с тем же флагом тогда не дублируется.
    func noteWorldFlag(_ flag: String) {
        guard !state.flags.contains(flag) else { return }
        state.flags.insert(flag)
        commit()
    }

    func markJourneyCardSeen() {
        guard state.journeyCardSeen != true else { return }
        state.journeyCardSeen = true
        commit()
    }

    // MARK: - «Вот как развивалась история»

    struct Journal: Identifiable {
        let id = UUID()
        let fromStep: Int
        let toStep: Int
        let entries: [LogEntry]
        /// state.log.count на момент сборки: всё, что случится позже, попадёт в следующий журнал.
        let logEnd: Int
        var walked: Int { max(0, toStep - fromStep) }
    }

    /// Журнал событий с прошлого визита (nil — нового нет).
    func journal(chapterSteps: Int) -> Journal? {
        let seen = min(state.journalSeenCount ?? 0, state.log.count)
        guard state.log.count > seen else { return nil }
        let entries = state.log[seen...].enumerated()
            .sorted { ($0.element.step, $0.offset) < ($1.element.step, $1.offset) }
            .map(\.element)
        let from = state.lastSeenSteps ?? entries.first?.step ?? 0
        return Journal(fromStep: min(from, chapterSteps), toStep: chapterSteps, entries: entries,
                       logEnd: state.log.count)
    }

    /// Журнал прочитан: пассивные карточки (вручение, подбор, сцены) до его конца уже рассказаны
    /// в нём — убираем; открытый выбор и финал остаются.
    func markJournalSeen(_ journal: Journal) {
        state.journalSeenCount = max(state.journalSeenCount ?? 0, min(journal.logEnd, state.log.count))
        state.pendingCards.removeAll { $0.kind != .choice && $0.kind != .finale && $0.step <= journal.toStep }
        state.lastSeenSteps = journal.toStep
        commit()
    }

    func markSeen(_ chapterSteps: Int) {
        guard state.lastSeenSteps != chapterSteps else { return }
        state.lastSeenSteps = chapterSteps
        commit()
    }

    /// «Сбросить историю» (DEBUG-панель и скрытый жест в Release): письма, выборы, события, журнал — с нуля.
    /// Новое состояние сразу текущей версии, поэтому миграция старых сохранений его не трогает.
    func resetStory() {
        resetToChapterStart(anchor: 0)
        liveViewing = false
    }

    /// Якорь отложен до загрузки шагов: ставим его один раз по первому настоящему total.
    /// Повторно не вызывается: уже стоящий якорь не двигаем, иначе новые шаги «съедаются».
    func settlePendingAnchor(total: Int) {
        guard state.anchorPending == true else { return }
        state.anchorTotalSteps = max(0, total)
        state.anchorPending = nil
        commit()
    }

    /// Консольный прыжок: якорь = начало главы на мировой ленте, как если бы до неё дошли ногами.
    /// Снимает pending, чтобы следующая синхронизация не переписала якорь текущим total.
    func pinChapterAnchor(_ anchor: Int) {
        state.anchorTotalSteps = max(0, anchor)
        state.anchorPending = nil
        commit()
    }

    /// Только эта глава: новый якорь = текущий total, сюжет и выборы с нуля.
    func resetToChapterStart(anchor: Int) {
        store.reset()
        var fresh = ChapterState()
        fresh.version = 2
        fresh.anchorTotalSteps = max(0, anchor)
        for item in story.items { fresh.items[item.id] = item.initial }
        state = fresh
        currentStep = 0
        liveViewing = true
        commit()
    }
}

/// Полноэкранная карточка конца главы 3. Не раньше финала и не на каждом запуске.
enum JourneyCard {
    static func shouldShow(chapterID: Int, finished: Bool, hasPendingCard: Bool, seen: Bool) -> Bool {
        chapterID == 3 && finished && !hasPendingCard && !seen
    }
}
