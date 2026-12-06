import Foundation

/// Карточка, которую игрок должен увидеть (вручение, подбор, сцена, выбор, финал).
/// Реплики вычисляются в момент события и сохраняются — потом состояние писем меняется,
/// а показать нужно то, что было тогда.
struct StoryCard: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case delivery, pickup, scene, choice, finale }
    let id: String          // = id события
    let kind: Kind
    let step: Int
    let settlement: String
    let resident: String?
    let title: String?
    let text: String?
    let lines: [StoryConfig.Line]
    /// Что вручено / подобрано (для картинки в руке).
    let items: [String]
    /// Что не удалось вручить / подобрать.
    let missed: [String]
}

/// Запись журнала «Вот как развивалась история». Новые поля необязательны — старые сохранения читаются.
struct LogEntry: Codable, Hashable {
    let step: Int
    let text: String
    /// sort · arrival · delivery · pickup · scene · choice · finale · opened
    var kind: String? = nil
    var place: String? = nil
    var title: String? = nil
    /// Кто выбрал: player · postman (только для выборов и разбора).
    var by: String? = nil
    /// Когда событие обработано (в фоне — момент пробуждения приложения).
    var date: Date? = nil
}

/// Всё состояние главы 1 (Codable → Application Support/chapter1_state.json).
struct ChapterState: Codable {
    var version = 1
    /// Шаги «всего» на момент открытия главы. Локальный прогресс = total − якорь.
    /// Нет ключа в старом сейве — при чтении подставляется startStep мировой ленты.
    var anchorTotalSteps: Int? = nil
    var sortingDone = false
    var items: [String: ItemStatus] = [:]
    var opened: Set<String> = []
    var carried: Set<String> = []
    var doneEvents: Set<String> = []
    var choices: [String: String] = [:]
    var trust: [String: Int] = [:]
    var flags: Set<String> = []
    /// Очередь непоказанных карточек (по порядку событий).
    var pendingCards: [StoryCard] = []
    var log: [LogEntry] = []
    /// Шаги главы, которые игрок видел в прошлый раз (для экрана «пока вас не было»).
    var lastSeenSteps: Int?
    /// Дата чтения письма 7 (штемпель = дата чтения + 2 дня).
    var kseniaReadDate: Date?
    var finished = false
    var endCardSeen = false
    /// Карточка «путешествие продолжится» уже закрыта.
    /// Нет ключа в старом сохранении — ещё не показывали. На письма и шаги не влияет.
    var journeyCardSeen: Bool? = nil
    /// Кто сделал выбор: id события → "player" | "postman".
    var choiceBy: [String: String]?
    /// Сколько записей журнала игрок уже видел (журнал показывает log[journalSeenCount...]).
    var journalSeenCount: Int?
    /// Точки передачи, на которых почта уже снята с сумки. Повторная миграция ничего не добавляет.
    var settledHandoffs: [String]?
    /// Ответ с пуша, пока остановка ещё впереди. Применяется, когда почтальон до неё доходит.
    var preAnswers: [String: String]?
    /// Шаг главы, на котором пуш выбора уже показан. Нет ключа в старом сохранении.
    var choicePushStep: [String: Int]?
    /// Пуш выбора поставлен и ещё не показан. Пока так, 400 шагов от остановки не идут.
    var choicePushWaiting: [String]?
}

/// Чтение/запись ChapterState на диск. Пишет атомарно; битый файл → чистое состояние.
final class ChapterStateStore {
    private let url: URL

    init(fileName: String = "chapter1_state.json") {
        let fm = FileManager.default
        let dir = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                               appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        url = dir.appendingPathComponent(fileName)
    }

    func load() -> ChapterState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ChapterState.self, from: data)
    }

    func save(_ state: ChapterState) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(state)
            try data.write(to: url, options: .atomic)
        } catch {
            #if DEBUG
            print("ChapterStateStore: не удалось сохранить: \(error)")
            #endif
        }
    }

    func reset() {
        try? FileManager.default.removeItem(at: url)
    }
}


/// Якорь шагов главы: новая глава считается от момента открытия, старый сейв не перематывается.
enum ChapterAnchor {
    /// Старый файл без поля: как раньше, от startStep мировой ленты.
    static func resolved(_ stored: Int?, startStep: Int) -> Int {
        stored ?? startStep
    }

    /// Локальные шаги главы. Длина карты не режет счётчик: иначе якорь выше 120 000
    /// не дотягивает гл.5 до e_open, титров и финала.
    static func localSteps(total: Int, anchor: Int, length: Int) -> Int {
        max(0, min(length, total - anchor))
    }

    /// Предыдущая глава уже была окончена в прошлом сеансе (ждали следующую), а не только что дошли.
    static func previousAlreadyFinished(finished: Bool, lastSeenSteps: Int?, length: Int) -> Bool {
        if finished { return true }
        if let seen = lastSeenSteps, seen >= length { return true }
        return false
    }

    /// Первое создание состояния.
    /// Глава 1: якорь 0 — «всего» уже от gameStartDate.
    /// Если предыдущую уже закончили раньше: якорь = текущий total, без шагов за ожидание.
    /// Если только что дошли и чуть перешагнули: якорь = prevAnchor + prevLength, лишнее переносится.
    static func firstOpenAnchor(chapterIndex: Int, total: Int,
                                previousAlreadyFinished: Bool,
                                previousAnchor: Int?, previousLength: Int) -> Int {
        if chapterIndex <= 0 { return 0 }
        if previousAlreadyFinished { return max(0, total) }
        if let prev = previousAnchor { return prev + previousLength }
        return max(0, total)
    }

    /// Якорь новой главы. `priorFinished` и `priorSeen` — предыдущая глава ДО догонки до конца:
    /// `update(length)` сам ставит finished, и после него ветка переноса уже мертва.
    static func anchorForNewChapter(chapterIndex: Int, total: Int,
                                    priorFinished: Bool, priorSeen: Int?,
                                    priorAnchor: Int?, priorLength: Int) -> Int {
        let already = previousAlreadyFinished(finished: priorFinished, lastSeenSteps: priorSeen, length: priorLength)
        return firstOpenAnchor(chapterIndex: chapterIndex, total: total,
                               previousAlreadyFinished: already,
                               previousAnchor: priorAnchor,
                               previousLength: priorLength)
    }

    /// Первое чтение без суммы «Здоровья» и без сохранённой базы занижает total
    /// (педометр видит короткое окно). По нему новую главу не открываем.
    /// Со второго такого чтения запасной источник — единственный: отказ «Здоровья» отдаёт 0, не ошибку.
    static func deferNewChapterAnchor(fakeMode: Bool, healthSteps: Int?, ledgerSteps: Int?, fallbackPasses: Int) -> Bool {
        if fakeMode { return false }
        if let health = healthSteps, health > 0 { return false }
        if let ledger = ledgerSteps, ledger > 0 { return false }
        return fallbackPasses < 2
    }

    /// Открытые главы (якорь уже известен или мигрирован) идём до первой незавершённой.
    /// Нет файла — глава ещё не открыта: остаёмся на ней, даже если global total уже далеко.
    static func resolveIndex(startSteps: [Int], lengths: [Int], anchors: [Int?],
                             total: Int, forced: Int?) -> Int {
        let count = min(startSteps.count, lengths.count, anchors.count)
        guard count > 0 else { return 0 }
        if let forced { return max(0, min(count - 1, forced)) }
        var idx = 0
        for i in 0..<count {
            guard let stored = anchors[i] else { return i }
            let anchor = resolved(stored, startStep: startSteps[i])
            let local = localSteps(total: total, anchor: anchor, length: lengths[i])
            if local >= lengths[i], i + 1 < count {
                idx = i + 1
                continue
            }
            return i
        }
        return idx
    }
}

/// Ступень Счёта находок. Пороги — трети от фактического числа (26): 0–8 мало, 9–17 средне, 18–26 много.
/// Два вскрытых секретных письма опускают на ступень.
enum FindScore {
    static func tier(count: Int, total: Int, secrets2: Bool) -> String {
        let third = Double(total) / 3
        var level = Double(count) < third ? 0 : (Double(count) < third * 2 ? 1 : 2)
        if secrets2 { level = max(0, level - 1) }
        return ["low", "mid", "high"][level]
    }
}

/// Гвозди бирок выбора в координатах кадра 1170×2532.
/// Два и три варианта остаются на прежних местах. Пять — отдельный шаг колонки:
/// тело бирки с наклоном ~5° выше 200 px, и прежний шаг 200 их накладывает.
enum OptionNail {
    static let leftX = 120.0
    static let rightX = 560.0
    /// Два варианта: слева выше, справа ниже.
    static let pairY = (1760.0, 1960.0)
    /// Три варианта: лесенка.
    static let tripleY = [1660.0, 1860.0, 2060.0]
    /// Шаг одной колонки. Тело с наклоном занимает около 250 px по вертикали.
    static let pitch = 320.0
    static let above = 130.0
    static let below = 130.0
    /// Насколько тело уходит влево и вправо от гвоздя (масштаб 1.1, наклон ±5°).
    static let bodyLeft = 70.0
    static let bodyRight = 350.0
    /// Низ листа реплики. На высоком экране бирки предпочитают место под ним.
    static let speechBottom = 1420.0
    static let edge = 24.0

    static func point(index: Int, count: Int, visibleMinY: Double = 0, visibleMaxY: Double = 2532) -> (x: Double, y: Double) {
        if count <= 2 {
            return (index == 0 ? leftX : rightX, index == 0 ? pairY.0 : pairY.1)
        }
        if count == 3 {
            return (index % 2 == 0 ? leftX : rightX, tripleY[min(index, tripleY.count - 1)])
        }
        let leftRows = (count + 1) / 2
        let gaps = max(0, leftRows - 1)
        let block = above + Double(gaps) * pitch + below
        let roomTop = visibleMinY + edge
        let roomBottom = visibleMaxY - edge
        var visualTop = speechBottom + 16
        if visualTop + block > roomBottom { visualTop = roomBottom - block }
        if visualTop < roomTop { visualTop = roomTop }
        let first = visualTop + above
        let row = index / 2
        let left = index % 2 == 0
        let y = first + Double(row) * pitch + (left ? 0 : pitch * 0.5)
        return (left ? leftX : rightX, y)
    }

    /// Видимая полоса кадра при aspectFill, как у FrameMapper.
    static func visibleY(screenWidth: Double, screenHeight: Double,
                         frameWidth: Double = 1170, frameHeight: Double = 2532) -> (min: Double, max: Double) {
        let s = max(screenWidth / frameWidth, screenHeight / frameHeight)
        let originY = (screenHeight - frameHeight * s) / 2
        let minY = -originY / s
        return (minY, minY + screenHeight / s)
    }
}
