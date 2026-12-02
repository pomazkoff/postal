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

    /// Локальный прогресс = total − якорь; сверху режет только длина главы.
    /// Не сравниваем с game.totalSteps: якорь первого открытия и «вернуться к началу»
    /// — сырой total, он уже может быть ≥ потолка мира. Иначе шаг не считается.
    static func localSteps(total: Int, anchor: Int, length: Int, worldTotal: Int) -> Int {
        _ = worldTotal
        return max(0, min(length, max(0, total) - anchor))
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

    /// Открытые главы (якорь уже известен или мигрирован) идём до первой незавершённой.
    /// Нет файла — глава ещё не открыта: остаёмся на ней, даже если global total уже далеко.
    static func resolveIndex(startSteps: [Int], lengths: [Int], anchors: [Int?],
                             total: Int, worldTotal: Int, forced: Int?) -> Int {
        let count = min(startSteps.count, lengths.count, anchors.count)
        guard count > 0 else { return 0 }
        if let forced { return max(0, min(count - 1, forced)) }
        var idx = 0
        for i in 0..<count {
            guard let stored = anchors[i] else { return i }
            let anchor = resolved(stored, startStep: startSteps[i])
            let local = localSteps(total: total, anchor: anchor, length: lengths[i], worldTotal: worldTotal)
            if local >= lengths[i], i + 1 < count {
                idx = i + 1
                continue
            }
            return i
        }
        return idx
    }
}
