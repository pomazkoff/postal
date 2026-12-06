import Foundation
import UIKit
import Combine
import BackgroundTasks

/// Ядро, живущее без экрана: iOS может запустить приложение в фоне (HealthKit background delivery,
/// BGAppRefresh) без SwiftUI-сцены. Здесь — единственные экземпляры прогресса, шагов и движка сюжета
/// (GameModel берёт их отсюда, чтобы два движка не писали один файл состояния).
///
/// Фоновый цикл: новые шаги → StepService.refresh → engine.update → остановки → onBeat → локальный пуш.
@MainActor
final class AppCore {
    static let shared = AppCore()

    let progress: ProgressStore
    private(set) var world: WorldConfig
    let steps: StepService
    private(set) var engine: ChapterEngine
    /// Активная глава (0-based). Меняется по шагам или DEBUG forceChapterIndex.
    private(set) var chapterIndex: Int = 0
    /// Колбэк после смены сюжета главы (единая WorldScene остаётся прежней).
    var onChapterChanged: ((Int) -> Void)?
    /// Смена языка: тот же прогресс и та же сцена, другие строки.
    var onLocalizationChanged: (() -> Void)?
    let notifier = Notifier()

    /// Совпадает с BGTaskSchedulerPermittedIdentifiers в Postman/Info.plist: $(PRODUCT_BUNDLE_IDENTIFIER).refresh
    static var refreshTaskID: String { (Bundle.main.bundleIdentifier ?? "app.postman") + ".refresh" }

    private var cancellables = Set<AnyCancellable>()
    private var backgroundObservationStarted = false
    private var tasksRegistered = false
    /// Биты, которые пришли, пока игра была на экране: карточка уже видна, пуш не дублировали.
    /// При уходе в фон досылаем только неотвеченные выборы (кнопки на локскрине).
    private var deferredBeats: [String: ChapterEngine.Beat] = [:]
    private var postedBeatIDs = Set<String>()
    private var inBackgroundWake = false
    private var wakePosts = 0
    private var wakeScheduled = 0
    private var noticeTask: Task<Void, Never>?

    private init() {
        let progress = ProgressStore()
        self.progress = progress
        let world = WorldConfigLoader.load()
        self.world = world
        self.steps = StepService(store: progress)
        // В продакшен-релизе App Store прыжок из консоли не держим. В TestFlight / DEBUG оставляем.
        if !DeveloperAccess.isAvailable {
            progress.forceChapterIndex = nil
            progress.forceChapterBaseSteps = nil
        }
        let startIndex = Self.resolveChapterIndex(world: world, progress: progress, totalSteps: 0)
        self.chapterIndex = startIndex
        let chapter = world.chapters[startIndex]
        ResidentLibrary.chapterAssetsFolder = chapter.assetsFolder
        self.engine = Self.makeEngine(world: world, chapterIndex: startIndex, progress: progress, total: 0, deferAnchor: false)

        bindEngineNotifications()
        notifier.registerCategories(for: engine.story)
        NotificationCenter.default.addObserver(
            forName: UIApplication.protectedDataDidBecomeAvailableNotification,
            object: nil, queue: .main) { _ in
            Task { @MainActor in
                guard ProtectedCatchUp.pending else { return }
                await AppCore.shared.backgroundRefresh()
            }
        }
        steps.$totalSteps
            .sink { [weak self] total in self?.syncEngine(total: total) }
            .store(in: &cancellables)
    }

    private var engineCancellables = Set<AnyCancellable>()

    private func bindEngineNotifications() {
        engineCancellables.removeAll()
        engine.onBeat = { [weak self] beat in self?.deliver(beat) }
        // Выбор сделан — убрать устаревший пуш с кнопками.
        engine.$state
            .map { Set($0.choices.keys) }
            .removeDuplicates()
            .sink { [weak self] ids in ids.forEach { self?.notifier.withdraw(id: $0) } }
            .store(in: &engineCancellables)
    }

    var chapter: ChapterConfig { world.chapters[chapterIndex] }

    func chapterSteps(total: Int) -> Int {
        if progress.forceChapterIndex == chapterIndex, let base = progress.forceChapterBaseSteps {
            return ChapterAnchor.localSteps(total: total, anchor: base, length: chapter.lengthSteps)
        }
        // nil — файл новой главы ещё не записан (шаги неизвестны). Не подменяем это стартом ленты.
        guard let anchor = engine.state.anchorTotalSteps else { return 0 }
        return ChapterAnchor.localSteps(total: total, anchor: anchor, length: chapter.lengthSteps)
    }

    /// Индекс главы: DEBUG force → иначе первая незавершённая (по якорю), а не порог startStep из world.json.
    static func resolveChapterIndex(world: WorldConfig, progress: ProgressStore, totalSteps: Int) -> Int {
        var anchors: [Int?] = []
        for c in world.chapters {
            if let saved = ChapterStateStore(fileName: "chapter\(c.id)_state.json").load() {
                anchors.append(ChapterAnchor.resolved(saved.anchorTotalSteps, startStep: c.startStep))
            } else {
                anchors.append(nil)
            }
        }
        return ChapterAnchor.resolveIndex(
            startSteps: world.chapters.map(\.startStep),
            lengths: world.chapters.map(\.lengthSteps),
            anchors: anchors,
            total: totalSteps,
            forced: progress.forceChapterIndex)
    }

    /// priorFinished — finished предыдущей главы до `update(length)`. nil: читать сейв как есть
    /// (холодный запуск, глава уже была закончена в прошлом сеансе).
    private static func makeEngine(world: WorldConfig, chapterIndex: Int, progress: ProgressStore,
                                   total: Int?, deferAnchor: Bool,
                                   priorFinished: Bool? = nil, priorSeen: Int? = nil) -> ChapterEngine {
        let chapter = world.chapters[chapterIndex]
        let story = StoryConfig.load(chapter: chapter.id)
        let store = ChapterStateStore(fileName: "chapter\(chapter.id)_state.json")
        let existed = store.load() != nil
        let newAnchor: Int?
        let hold: Bool
        if existed {
            newAnchor = nil
            hold = false
        } else if chapterIndex == 0 {
            newAnchor = 0
            hold = false
        } else if total == nil || deferAnchor {
            newAnchor = nil
            hold = true
        } else {
            hold = false
            var finishedFlag = true
            var seenFlag: Int? = nil
            var prevAnchor: Int? = nil
            var prevLength = 0
            if chapterIndex > 0 {
                let prev = world.chapters[chapterIndex - 1]
                prevLength = prev.lengthSteps
                if let saved = ChapterStateStore(fileName: "chapter\(prev.id)_state.json").load() {
                    if let priorFinished {
                        finishedFlag = priorFinished
                        seenFlag = priorSeen
                    } else {
                        finishedFlag = saved.finished
                        seenFlag = saved.lastSeenSteps
                    }
                    prevAnchor = ChapterAnchor.resolved(saved.anchorTotalSteps, startStep: prev.startStep)
                } else {
                    finishedFlag = false
                    seenFlag = nil
                    prevAnchor = prev.startStep
                }
            }
            newAnchor = ChapterAnchor.anchorForNewChapter(
                chapterIndex: chapterIndex,
                total: total ?? 0,
                priorFinished: finishedFlag,
                priorSeen: seenFlag,
                priorAnchor: prevAnchor,
                priorLength: prevLength)
        }
        return ChapterEngine(
            story: story,
            store: store,
            settlements: chapter.settlements.map { (id: $0.id, name: $0.name, genitive: $0.nameGenitive, step: $0.step) },
            settlementName: { id in chapter.settlements.first { $0.id == id }?.name ?? id },
            gameStartDate: { progress.gameStartDate },
            startStep: chapter.startStep,
            newFileAnchor: newAnchor,
            holdUnanchored: hold)
    }

    /// Перечитать мир и сюжет на выбранном языке. Файл сейва тот же: сделанные события
    /// не проигрываются заново, уже записанный журнал не переписывается.
    func reloadLocalization() {
        let step = engine.currentStep
        let live = engine.liveViewing
        world = WorldConfigLoader.load()
        engine = Self.makeEngine(world: world, chapterIndex: chapterIndex, progress: progress,
                                total: steps.hasLoaded ? steps.totalSteps : nil,
                                deferAnchor: !steps.hasLoaded || steps.deferNewChapterAnchor)
        engine.adoptStep(step)
        engine.liveViewing = live
        bindEngineNotifications()
        notifier.registerCategories(for: engine.story)
        onLocalizationChanged?()
    }

    /// Сменить главу (сюжет + state-файл). GameModel перебиндит сюжет, не заменяя сцену.
    func switchToChapter(_ index: Int, priorFinished: Bool? = nil, priorSeen: Int? = nil) {
        let idx = max(0, min(world.chapters.count - 1, index))
        guard idx != chapterIndex else { return }
        chapterIndex = idx
        let chapter = world.chapters[idx]
        ResidentLibrary.chapterAssetsFolder = chapter.assetsFolder
        engine = Self.makeEngine(world: world, chapterIndex: idx, progress: progress,
                                total: steps.hasLoaded ? steps.totalSteps : nil,
                                deferAnchor: !steps.hasLoaded || steps.deferNewChapterAnchor,
                                priorFinished: priorFinished, priorSeen: priorSeen)
        bindEngineNotifications()
        notifier.registerCategories(for: engine.story)
        postedBeatIDs.removeAll()
        deferredBeats.removeAll()
        onChapterChanged?(idx)
    }

    /// DEBUG: форс главы 2 (Горы) без ожидания 20к шагов.
    /// Отдельная база шага: форс не меняет HealthKit/debug total и не сжигает Долину.
    func debugForceChapter2() {
        progress.forceChapterIndex = 1
        progress.forceChapterBaseSteps = steps.totalSteps
        switchToChapter(1)
        syncEngine(total: steps.totalSteps)
    }

    func debugClearChapterForce() {
        progress.forceChapterIndex = nil
        progress.forceChapterBaseSteps = nil
        let idx = Self.resolveChapterIndex(world: world, progress: progress, totalSteps: steps.totalSteps)
        switchToChapter(idx)
        syncEngine(total: steps.totalSteps)
    }

    /// Догнать сюжет до текущих шагов (идемпотентно). Следующая глава — когда текущая окончена, не по startStep.
    func syncEngine(total: Int) {
        guard steps.hasLoaded, progress.onboardingDone else { return }
        engine.promptsOnScreen = UIApplication.shared.applicationState == .active
        commitHeldAnchorIfReady(total: total)
        if steps.deferNewChapterAnchor {
            // Запасное чтение не открывает новую главу и не дописывает финал:
            // иначе якорь зафиксируется по заниженному total. Уже открытую главу показываем.
            let show = indexToShowWhileDeferring(total: total)
            if show != chapterIndex {
                switchToChapter(show)
            }
            guard engine.state.anchorTotalSteps != nil else { return }
            let cap = max(0, chapter.lengthSteps - 1)
            engine.update(chapterSteps: min(chapterSteps(total: total), cap))
            if UIApplication.shared.applicationState == .active {
                scheduleNoticesSoon()
            }
            return
        }
        let idx = Self.resolveChapterIndex(world: world, progress: progress, totalSteps: total)
        if progress.forceChapterIndex == nil, idx > chapterIndex {
            // Догоняем каждую пройденную главу до конца; лента при этом не меняется.
            while chapterIndex < idx {
                let priorFinished = engine.state.finished
                let priorSeen = engine.state.lastSeenSteps
                engine.update(chapterSteps: chapter.lengthSteps)
                switchToChapter(chapterIndex + 1, priorFinished: priorFinished, priorSeen: priorSeen)
            }
        } else if idx != chapterIndex {
            switchToChapter(idx)
        }
        engine.update(chapterSteps: chapterSteps(total: total))
        if UIApplication.shared.applicationState == .active {
            scheduleNoticesSoon()
        }
    }

    /// Куда встать, пока чтение шагов ещё запасное: последняя глава, у которой уже есть сейв.
    private func indexToShowWhileDeferring(total: Int) -> Int {
        let idx = Self.resolveChapterIndex(world: world, progress: progress, totalSteps: total)
        let target = world.chapters[idx]
        let exists = ChapterStateStore(fileName: "chapter\(target.id)_state.json").load() != nil
        return exists ? idx : max(0, idx - 1)
    }

    /// Якорь держали, пока шаги были неизвестны. Настоящий total уже есть — записываем его.
    private func commitHeldAnchorIfReady(total: Int) {
        guard chapterIndex > 0, engine.state.anchorTotalSteps == nil, !steps.deferNewChapterAnchor else { return }
        let step = engine.currentStep
        let live = engine.liveViewing
        engine = Self.makeEngine(world: world, chapterIndex: chapterIndex, progress: progress,
                                total: total, deferAnchor: false)
        engine.adoptStep(step)
        engine.liveViewing = live
        bindEngineNotifications()
        notifier.registerCategories(for: engine.story)
        onChapterChanged?(chapterIndex)
    }

    // MARK: Пуши

    private func deliver(_ beat: ChapterEngine.Beat) {
        // Приложение открыто — остановку видно карточкой; запомним выбор, чтобы дослать пуш в фоне.
        if UIApplication.shared.applicationState == .active {
            if beat.choiceEventID != nil {
                deferredBeats[beat.id] = beat
            }
            return
        }
        postBeat(beat)
    }

    private func postBeat(_ beat: ChapterEngine.Beat) {
        Task { await commitBeat(beat) }
    }

    /// Статус читается до отметки «уже отправлено». Непрочитанный явный «вкл» не выбрасывается,
    /// а отказ iOS не помечает остановку, чтобы её можно было поставить позже.
    private func commitBeat(_ beat: ChapterEngine.Beat) async {
        if notifier.knownAuth == nil {
            await notifier.refreshAuthorizationStatus()
        }
        guard ReminderPreference.allowsPosting(known: notifier.knownAuth) else { return }
        guard !postedBeatIDs.contains(beat.id) else { return }
        if beat.choiceEventID != nil {
            let aheadID = NoticePlan.aheadPrefix + beat.id
            let beatID = NoticePlan.immediatePrefix + beat.id
            let pending = await notifier.pendingIdentifiers()
            let delivered = await notifier.deliveredIdentifiers()
            let alreadyOut = pending.contains(aheadID) || delivered.contains(aheadID) || delivered.contains(beatID)
            if engine.hasPreAnswer(beat.id) || engine.state.choices[beat.id] != nil {
                notifier.cancelAhead(id: beat.id)
                rememberPosted(beat.id)
                return
            }
            if alreadyOut {
                rememberPosted(beat.id)
                if delivered.contains(aheadID) || delivered.contains(beatID) {
                    engine.noteChoicePushesFired(identifiers: [aheadID, beatID], at: engine.currentStep)
                }
                return
            }
        }
        postedBeatIDs.insert(beat.id)
        deferredBeats.removeValue(forKey: beat.id)
        if inBackgroundWake { wakePosts += 1 }
        notifier.cancelAhead(id: beat.id)
        notifier.post(title: beat.title, body: beat.body, id: beat.id, choiceEventID: beat.choiceEventID)
        if beat.choiceEventID != nil {
            engine.noteChoicePushesFired(identifiers: [NoticePlan.immediatePrefix + beat.id], at: engine.currentStep)
        }
    }

    private func rememberPosted(_ id: String) {
        postedBeatIDs.insert(id)
        deferredBeats.removeValue(forKey: id)
    }

    /// DEBUG: баннер прямо сейчас, даже если игра открыта.
    func postTestNotification() {
        notifier.postTest()
    }

    func clearNotificationState() {
        deferredBeats.removeAll()
        postedBeatIDs.removeAll()
        notifier.removeAll()
    }

    /// Кнопка в пуше выбора. Если почтальон уже решил сам — ответ игнорируется.
    func answerChoice(_ eventID: String, option: String) {
        engine.resolveChoice(eventID, option: option, by: .player)
    }

    // MARK: Фон

    /// Регистрировать до конца запуска (AppDelegate).
    func registerBackgroundTasks() {
        guard !tasksRegistered else { return }
        tasksRegistered = true
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTaskID, using: .main) { @Sendable task in
            // Задачу iOS закрываем ровно один раз: либо по истечении времени, либо по готовности.
            let done = BackgroundTaskOnce(task)
            task.expirationHandler = { done.complete(success: false) }
            Task { @MainActor in
                let core = AppCore.shared
                core.scheduleRefresh()
                await core.backgroundRefresh()
                done.complete(success: true)
            }
        }
    }

    /// Запасной путь к HealthKit-доставке: iOS сама решает, когда запустить (обычно раз в 15–60+ мин).
    func scheduleRefresh() {
        guard progress.onboardingDone, !engine.state.finished else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            #if DEBUG
            print("BGTaskScheduler: \(error.localizedDescription)")
            #endif
        }
    }

    /// HKObserverQuery + enableBackgroundDelivery(.immediate). Вызывать при каждом запуске после онбординга.
    func startBackgroundObservation() {
        guard progress.onboardingDone, !backgroundObservationStarted else { return }
        backgroundObservationStarted = true
        steps.startBackgroundDelivery { @Sendable completion in
            // completion() обязателен: иначе iOS перестаёт будить приложение новыми шагами.
            // beginBackgroundTask — до прыжка на main, чтобы свёрнутый процесс успел дочитать шаги и поставить баннер.
            let wake = BackgroundWake(completion: completion)
            wake.begin(name: "postman.hk-wake")
            Task { @MainActor in
                await AppCore.shared.backgroundRefresh()
                wake.finish()
            }
        }
    }

    /// Прочитать шаги и обработать все наступившие остановки (пуши ставятся из engine.onBeat).
    /// Разрешение читается до сюжета: иначе явный «вкл» при ещё не прочитанном статусе
    /// молча теряет остановку, и повторно она уже не ставится.
    func backgroundRefresh() async {
        guard progress.onboardingDone else { return }
        await notifier.refreshAuthorizationStatus()
        wakePosts = 0
        inBackgroundWake = true
        await steps.refresh()
        let delivered = await notifier.deliveredIdentifiers()
        engine.noteChoicePushesFired(identifiers: delivered, at: chapterSteps(total: steps.totalSteps))
        syncEngine(total: steps.totalSteps)
        inBackgroundWake = false
        await refreshNotices()
        BackgroundWakeNote.record(steps: steps.totalSteps, posted: wakePosts, scheduled: wakeScheduled,
                                  protected: ProtectedCatchUp.pending, at: Date())
    }

    func noteBecameActive() {
        ForegroundDay.noteOpened()
        if ProtectedCatchUp.pending {
            Task { await backgroundRefresh() }
        } else {
            scheduleNoticesSoon()
        }
    }

    func appDidEnterBackground() {
        scheduleRefresh()
        // Шаги, которые уже есть на момент сворачивания. Без background task
        // iOS обрывает этот запрос, и остановка не ставится.
        let wake = BackgroundWake(completion: nil)
        wake.begin(name: "postman.step-catchup")
        Task {
            await notifier.refreshAuthorizationStatus()
            flushDeferredChoicePushes()
            await backgroundRefresh()
            wake.finish()
        }
    }

    func scheduleNoticesSoon() {
        noticeTask?.cancel()
        noticeTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            await refreshNotices()
        }
    }

    /// Заранее поставить одну ближайшую остановку и, если сегодня ещё тихо, вечернее напоминание.
    private func refreshNotices() async {
        if notifier.knownAuth == nil {
            await notifier.refreshAuthorizationStatus()
        }
        guard progress.onboardingDone else { return }
        guard ReminderPreference.allowsPosting(known: notifier.knownAuth) else {
            wakeScheduled = 0
            notifier.cancelAheadAndDaily()
            return
        }
        let worldNow = chapter.startStep + engine.currentStep
        let stops = engine.upcomingStops(limit: 24).map {
            NoticePlan.Stop(id: $0.id, worldStep: chapter.startStep + $0.step, place: $0.genitive,
                            isChoice: $0.isChoice, title: $0.title, body: $0.body)
        }
        let planned = NoticePlan.items(stops: stops, currentWorldStep: worldNow, posted: postedBeatIDs,
                                       ratePerHour: steps.stepsPerHour)
        for item in planned where item.choice != nil {
            engine.noteChoicePushScheduled(item.id)
        }
        let delivered = await notifier.deliveredIdentifiers()
        engine.noteChoicePushesFired(identifiers: delivered, at: engine.currentStep)
        wakeScheduled = planned.count
        let retain = Set(engine.unansweredChoiceIDs().map { NoticePlan.aheadPrefix + $0 })
        notifier.replaceAhead(planned, retain: retain)
        let now = Date()
        let hour = Calendar.current.component(.hour, from: now)
        let minute = Calendar.current.component(.minute, from: now)
        let daily = NoticePlan.dailyShouldSchedule(remindersOn: true, walkedToday: steps.todaySteps > 0,
                                                   openedToday: ForegroundDay.openedToday(now), hour: hour, minute: minute)
        notifier.setDailyReminder(enabled: daily, chapterID: chapter.id)
    }

    /// Неотвеченные выборы, которые игрок видел в приложении и ушёл — пуш с кнопками на локскрин.
    private func flushDeferredChoicePushes() {
        for beat in deferredBeats.values where beat.choiceEventID != nil {
            if engine.state.choices[beat.id] == nil && !engine.hasPreAnswer(beat.id) {
                postBeat(beat)
            } else {
                notifier.cancelAhead(id: beat.id)
            }
        }
        deferredBeats.removeAll()
        for card in engine.state.pendingCards where card.kind == .choice {
            guard engine.state.choices[card.id] == nil, !postedBeatIDs.contains(card.id) else { continue }
            let place = chapter.settlements.first { $0.id == card.settlement }?.name ?? card.settlement
            let title = card.title ?? place
            let body = card.text ?? title
            postBeat(ChapterEngine.Beat(id: card.id, title: title, body: body, choiceEventID: card.id))
        }
    }
}

/// Что фоновое чтение реально сделало. Не обещает, когда iOS разбудит приложение.
enum BackgroundWakeNote {
    static let stepsKey = "postman.backgroundWake.steps"
    static let postedKey = "postman.backgroundWake.posted"
    static let dateKey = "postman.backgroundWake.date"

    static let scheduledKey = "postman.backgroundWake.scheduled"
    static let protectedKey = "postman.backgroundWake.protected"
    static let logKey = "postman.backgroundWake.log"

    static func record(steps: Int, posted: Int, scheduled: Int = 0, protected: Bool = false, at date: Date) {
        let defaults = UserDefaults.standard
        defaults.set(steps, forKey: stepsKey)
        defaults.set(posted, forKey: postedKey)
        defaults.set(scheduled, forKey: scheduledKey)
        defaults.set(protected, forKey: protectedKey)
        defaults.set(date, forKey: dateKey)
        #if DEBUG
        var log = defaults.array(forKey: logKey) as? [[String: Any]] ?? []
        log.append([
            "at": date.timeIntervalSince1970,
            "steps": steps,
            "posted": posted,
            "scheduled": scheduled,
            "protected": protected
        ])
        if log.count > 20 { log.removeFirst(log.count - 20) }
        defaults.set(log, forKey: logKey)
        #endif
    }

    static var summary: (steps: Int, posted: Int, date: Date)? {
        let defaults = UserDefaults.standard
        guard let date = defaults.object(forKey: dateKey) as? Date else { return nil }
        return (defaults.integer(forKey: stepsKey), defaults.integer(forKey: postedKey), date)
    }
}

/// Дожить до конца фонового чтения шагов и ровно один раз закрыть задачу iOS.
private final class BackgroundWake: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private var task = UIBackgroundTaskIdentifier.invalid
    private let completion: (() -> Void)?

    init(completion: (() -> Void)?) {
        self.completion = completion
    }

    func begin(name: String) {
        let app = UIApplication.shared
        let id = app.beginBackgroundTask(withName: name) { [weak self] in
            self?.finish()
        }
        lock.lock()
        if finished {
            lock.unlock()
            if id != .invalid { app.endBackgroundTask(id) }
            return
        }
        task = id
        lock.unlock()
    }

    func finish() {
        let app = UIApplication.shared
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let id = task
        task = .invalid
        let completion = self.completion
        lock.unlock()
        completion?()
        if id != .invalid { app.endBackgroundTask(id) }
    }
}

/// BGTask.setTaskCompleted — один раз, даже если expirationHandler и обычный финиш сошлись.
private final class BackgroundTaskOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    private let task: BGTask

    init(_ task: BGTask) { self.task = task }

    func complete(success: Bool) {
        lock.lock()
        guard !done else { lock.unlock(); return }
        done = true
        lock.unlock()
        task.setTaskCompleted(success: success)
    }
}
