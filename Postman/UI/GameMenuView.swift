import SwiftUI
import UIKit
import UserNotifications

struct MenuPerson: Identifiable {
    let id: String
    let name: String
    let text: String
    let image: UIImage?
}

/// Меню как почтовый стол: табличка, бумажные бирки разделов и один лист.
/// Мир остаётся под затемнением. Сумка и карта — те же экраны, что на HUD.
struct GameMenuView: View {
    @EnvironmentObject private var game: GameModel
    @EnvironmentObject private var engine: ChapterEngine
    @Environment(\.scenePhase) private var scenePhase

    let onClose: () -> Void
    let onMap: () -> Void
    let onBag: () -> Void

    @State private var people: [MenuPerson] = []
    @State private var auth: UNAuthorizationStatus = .notDetermined
    @State private var page: Page = .quest
    @State private var confirmChapterRestart = false
    @ObservedObject private var textScale = TextScale.shared

    private enum Page: CaseIterable {
        case quest, people, about, settings
        var titleKey: String {
            switch self {
            case .quest: return "menu.quest.title"
            case .people: return "menu.people.title"
            case .about: return "menu.about.title"
            case .settings: return "menu.settings"
            }
        }
    }

    private var castToken: String {
        "\(AppLanguage.code)|\(game.chapterIndex)|\(game.chapterSteps)|\(engine.state.doneEvents.count)|\(engine.isFinished)"
    }

    private var remindersOn: Bool {
        ReminderSwitch.appearsOn(preferenceOn: ReminderPreference.isOn, auth: reminderAuth(auth))
    }

    var body: some View {
        FrameScreen(dim: 0.16) { m in
            let desk = deskLayout(m)
            ZStack {
                PlacedArt(name: "plaque", m: m, at: CGPoint(x: 585, y: 292),
                          scale: Plaque.scale(for: [L10n.text("menu.title")], role: .cardTitle, base: 0.5, k: m.scale,
                                              share: 420 / 548)) { e, f in
                    Text(L10n.text("menu.title"))
                        .font(Ink.title(.cardTitle))
                        .foregroundStyle(Ink.brown)
                        .lineLimit(1)
                        .minimumScaleFactor(TextFit.minScale)
                        .frame(width: 420 * f)
                        .position(x: e.anchor("text").x * f, y: e.anchor("text").y * f)
                        .accessibilityAddTraits(.isHeader)
                }

                sectionTabs(m, centers: desk.centers, scale: desk.tagScale)

                paperSheet(m, scale: desk.sheetScale)
                    .position(m.point(585, Double(desk.sheetCenterY)))

                tagButton(L10n.text("menu.map"), at: CGPoint(x: 250, y: 2036), rotation: -6, m: m, action: onMap)
                tagButton(L10n.text("menu.bag"), at: CGPoint(x: 920, y: 2036), rotation: 5, m: m, action: onBag)
                ArrowButton(title: L10n.text("menu.close"), m: m, bottom: closeBottom(m), action: onClose)
            }
            // Смена «Размера текста» пересобирает стол; выбранный раздел живёт в GameMenuView и не сбрасывается.
            .id(textScale.size)
        }
        .onAppear { SoundPlayback.shared.effect("ui_paper_open") }
        .onDisappear { SoundPlayback.shared.effect("ui_paper_close") }
        .task(id: castToken) { people = game.menuPeople() }
        .task { await refreshAuth() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshAuth() } }
        }
        .alert(L10n.text("menu.chapterRestart.title"), isPresented: $confirmChapterRestart) {
            Button(L10n.text("menu.chapterRestart.confirm"), role: .destructive) {
                game.resetCurrentChapter()
                onClose()
            }
            Button(L10n.text("menu.chapterRestart.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.text("menu.chapterRestart.message"))
        }
    }

    /// На кадре 1170×2532 низ остаётся 2460. Короткий экран и домашний индикатор поднимают стрелку.
    private func closeBottom(_ m: FrameMapper) -> Double {
        let band = FrameEdges.visibleY(viewHeight: m.size.height, originY: m.origin.y, scale: m.scale)
        let safeDesign = ScreenInsets.bottom / max(m.scale, 0.01)
        return Double(FrameEdges.arrowBottom(visibleBottom: band.bottom, safeDesign: safeDesign, preferred: 2460))
    }

    /// Бирки ниже таблички. Лист начинается под ними и не залезает на карту с сумкой.
    private func deskLayout(_ m: FrameMapper) -> (centers: [CGPoint], sheetCenterY: CGFloat, sheetScale: CGFloat, tagScale: CGFloat) {
        let tag = UIArt.entry("tag")
        let visible = min(MenuTabLayout.canvasWidth, m.size.width / max(m.scale, 0.01))
        var scale = MenuTabLayout.tagScale
        var tagSize = CGSize(width: tag.width * scale, height: tag.height * scale)
        let pair = 2 * tagSize.width + MenuTabLayout.gap + 2 * MenuTabLayout.margin
        if pair > visible, tagSize.width > 0 {
            scale *= (visible - MenuTabLayout.gap - 2 * MenuTabLayout.margin) / (2 * tagSize.width)
            tagSize = CGSize(width: tag.width * scale, height: tag.height * scale)
        }
        let columns = MenuTabLayout.columns(viewWidth: visible, itemWidth: tagSize.width,
                                            gap: MenuTabLayout.gap, margin: MenuTabLayout.margin)
        let plaqueBottom: CGFloat = 420
        let firstY = plaqueBottom + 16 + tagSize.height / 2
        let centers = MenuTabLayout.centers(columns: columns, tagSize: tagSize,
                                            visibleWidth: visible, firstCenterY: firstY)
        let tabsBottom = (centers.map(\.y).max() ?? firstY) + tagSize.height / 2
        let sheetArt = UIArt.entry("sheet")
        let top = tabsBottom + 8
        let bottomLimit: CGFloat = 1960
        let fitH = max(0.72, (bottomLimit - top) / sheetArt.height)
        let fitW = max(0.72, (visible - 28) / sheetArt.width)
        let sheetScale = min(fitH, fitW, 1.02)
        let sheetH = sheetArt.height * sheetScale
        let sheetY = top + sheetH / 2
        return (centers, sheetY, sheetScale, scale)
    }

    private func sectionTabs(_ m: FrameMapper, centers: [CGPoint], scale: CGFloat) -> some View {
        let pages = Page.allCases
        return ZStack {
            ForEach(Array(pages.enumerated()), id: \.offset) { i, item in
                let on = page == item
                Button { page = item } label: {
                    tabTag(L10n.text(item.titleKey), m: m, scale: scale)
                        .saturation(on ? 1 : 0.35)
                        .opacity(on ? 1 : 0.82)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .position(m.point(Double(centers[i].x), Double(centers[i].y)))
                .accessibilityLabel(L10n.text(item.titleKey))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Крупная бирка: подпись может занять две строки, зона нажатия — вся бумага.
    /// Если подпись по шкале не влезает в пластилин (слово шире строки или две строки выше бирки),
    /// бирка рисуется тянущейся бумагой на том же месте.
    @ViewBuilder
    private func tabTag(_ title: String, m: FrameMapper, scale: CGFloat) -> some View {
        let e = UIArt.entry("tag")
        let f = m.scale * scale
        let w = e.value("textWidth") * f
        let top = e.anchor("line1")
        let bottom = e.anchor("line2")
        let boxH = max(bottom.y - top.y + 80, 90) * f
        let size = TypeRole.button.pt
        let words = title.split(separator: " ").map(String.init)
        let wordFits = words.allSatisfy { TextFit.fits($0, key: "YesevaOne", size: size, width: w) }
        let lines = TextFit.fits(title, key: "YesevaOne", size: size, width: w) ? 1 : 2
        if wordFits && CGFloat(lines) * size * TextFit.minScale * 1.2 <= boxH {
            ArtView(name: "tag", k: m.scale, scale: scale) { e, f in
                Text(title)
                    .font(Ink.title(size))
                    .foregroundStyle(Ink.brown)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(TextFit.minScale)
                    .frame(width: w, height: boxH)
                    .position(x: top.x * f, y: (top.y + bottom.y) / 2 * f)
            }
        } else {
            TagPaper(line1: title, line2: "", s1: size, s2: size,
                     minSize: CGSize(width: e.body.width * f, height: e.body.height * f),
                     maxWidth: e.width * f)
                .frame(width: e.width * f, height: e.height * f)
        }
    }

    /// Ширина колонки листа (pt): бумажные бирки внутри не шире её.
    private func columnWidth(_ m: FrameMapper) -> CGFloat {
        let e = UIArt.entry("sheet")
        let tl = e.anchor("textTL"), br = e.anchor("textBR")
        return (br.x - tl.x) * deskLayout(m).sheetScale * m.scale
    }

    private func paperSheet(_ m: FrameMapper, scale: CGFloat) -> some View {
        return PaperArt(name: "sheet", k: m.scale, scale: scale) { size in
            ScrollView {
                pageBody(m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 8)
            }
            .frame(width: size.width, height: size.height)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func pageBody(_ m: FrameMapper) -> some View {
        switch page {
        case .quest: quest(m)
        case .people: peopleSection(m)
        case .about: about(m)
        case .settings: settings(m)
        }
    }

    private func quest(_ m: FrameMapper) -> some View {
        let kind = QuestLine.kind(finished: engine.isFinished, telegram: engine.questText)
        let body: String = {
            switch kind {
            case .active: return engine.questText ?? ""
            case .empty: return L10n.text("menu.quest.empty")
            case .finished: return L10n.text("menu.quest.done")
            }
        }()
        return VStack(alignment: .leading, spacing: m.length(18)) {
            Text(L10n.text("menu.quest.title"))
                .font(Ink.title(.cardTitle))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            Text(body)
                .font(Ink.font("hand", .reading))
                .foregroundStyle(Ink.pencil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func peopleSection(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(28)) {
            Text(L10n.text("menu.people.title"))
                .font(Ink.title(.cardTitle))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            if people.isEmpty {
                Text(L10n.text("menu.people.empty"))
                    .font(Ink.font("hand", .reading))
                    .foregroundStyle(Ink.pencil)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(people) { person in
                    personRow(person, m)
                }
            }
        }
    }

    private func personRow(_ person: MenuPerson, _ m: FrameMapper) -> some View {
        HStack(alignment: .top, spacing: m.length(18)) {
            if let image = person.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: m.length(160), height: m.length(220))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: m.length(8)) {
                Text(person.name)
                    .font(Ink.title(.heading))
                    .foregroundStyle(Ink.brown)
                if !person.text.isEmpty {
                    Text(person.text)
                        .font(Ink.font("hand", .body))
                        .foregroundStyle(Ink.pencil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(person.text.isEmpty
                            ? person.name
                            : L10n.format("menu.people.a11y", person.name, person.text))
    }

    private func about(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(16)) {
            Text(L10n.text("menu.about.title"))
                .font(Ink.title(.cardTitle))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            Text(L10n.text("menu.about.body"))
                .font(Ink.font("hand", .reading))
                .foregroundStyle(Ink.pencil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func settings(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(28)) {
            Text(L10n.text("menu.settings"))
                .font(Ink.title(.cardTitle))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            textSize(m)
            language(m)
            reminders(m)
            sound(m)
            chapterRestart(m)
        }
    }

    @State private var effectsLevel = SoundPrefs.effects
    @State private var ambienceLevel = SoundPrefs.ambience

    private func sound(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(14)) {
            Text(L10n.text("menu.sound"))
                .font(Ink.label(.heading))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            Text(L10n.text("menu.sound.effects"))
                .font(Ink.label(.button))
                .foregroundStyle(Ink.brown)
            soundRow(level: effectsLevel, m: m) { pick in
                effectsLevel = pick
                SoundPrefs.effects = pick
                SoundPlayback.shared.applyLevels()
            }
            Text(L10n.text("menu.sound.ambience"))
                .font(Ink.label(.button))
                .foregroundStyle(Ink.brown)
            soundRow(level: ambienceLevel, m: m) { pick in
                ambienceLevel = pick
                SoundPrefs.ambience = pick
                SoundPlayback.shared.applyLevels()
            }
            Text(L10n.text("menu.sound.note"))
                .font(Ink.font("hand", .note))
                .foregroundStyle(Ink.graphite)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
    }

    private func chapterRestart(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(14)) {
            Text(L10n.text("menu.chapterRestart"))
                .font(Ink.label(.heading))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            Text(L10n.text("menu.chapterRestart.note"))
                .font(Ink.font("hand", .note))
                .foregroundStyle(Ink.graphite)
                .fixedSize(horizontal: false, vertical: true)
            Button { confirmChapterRestart = true } label: {
                Text(L10n.text("menu.chapterRestart"))
                    .font(Ink.title(.button))
                    .foregroundStyle(Ink.stampRed)
                    .underline()
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: TextFit.minTap, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(L10n.text("menu.chapterRestart"))
        }
        .accessibilityElement(children: .contain)
    }

    private func soundTitle(_ level: SoundLevel) -> String {
        switch level {
        case .silent: return L10n.text("menu.sound.silent")
        case .quiet: return L10n.text("menu.sound.quiet")
        case .mid: return L10n.text("menu.sound.mid")
        case .full: return L10n.text("menu.sound.full")
        }
    }

    private func soundRow(level: SoundLevel, m: FrameMapper, set: @escaping (SoundLevel) -> Void) -> some View {
        VStack(alignment: .leading, spacing: m.length(8)) {
            ForEach(SoundLevel.allCases, id: \.self) { item in
                let selected = level == item
                Button { set(item) } label: {
                    TagArt(line1: soundTitle(item),
                           line2: selected ? "·" : " ",
                           k: m.scale, small: true, scale: 0.92, role1: .button, role2: .tagSub,
                           maxPaperWidth: columnWidth(m))
                        .saturation(selected ? 1 : 0.3)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(soundTitle(item))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func language(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(14)) {
            Text(L10n.text("menu.language"))
                .font(Ink.label(.heading))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            languageTag(.system, title: L10n.text("menu.language.system"), m)
            languageTag(.ru, title: L10n.text("menu.language.ru"), m)
            languageTag(.en, title: L10n.text("menu.language.en"), m)
            Text(L10n.text("menu.language.note"))
                .font(Ink.font("hand", .note))
                .foregroundStyle(Ink.graphite)
                .fixedSize(horizontal: false, vertical: true)
            if AppLanguage.choice == .system {
                Text(L10n.text("menu.language.system.note"))
                    .font(Ink.font("hand", .note))
                    .foregroundStyle(Ink.graphite)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// «Размер текста»: множитель шкалы TypeRole для всей игры. Образец — строка письма почерком.
    private func textSize(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(14)) {
            Text(L10n.text("menu.textSize"))
                .font(Ink.label(.heading))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            ForEach(TextSize.allCases, id: \.self) { item in
                let selected = textScale.size == item
                Button { textScale.set(item) } label: {
                    TagArt(line1: L10n.text(item.titleKey), line2: selected ? "·" : " ", k: m.scale, small: true,
                           scale: 0.92, role1: .button, role2: .tagSub, maxPaperWidth: columnWidth(m))
                        .saturation(selected ? 1 : 0.25)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(L10n.text(item.titleKey))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Text(L10n.text("menu.textSize.sample"))
                .font(Ink.font("hand", .reading))
                .foregroundStyle(Ink.pencil)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.text("menu.textSize.note"))
                .font(Ink.font("hand", .note))
                .foregroundStyle(Ink.graphite)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
    }

    private func languageTag(_ choice: LanguageChoice, title: String, _ m: FrameMapper) -> some View {
        let selected = AppLanguage.choice == choice
        return Button { game.setLanguage(choice) } label: {
            TagArt(line1: title, line2: selected ? "·" : " ", k: m.scale, small: true, scale: 0.92,
                   role1: .button, role2: .tagSub, maxPaperWidth: columnWidth(m))
                .saturation(selected ? 1 : 0.25)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func reminders(_ m: FrameMapper) -> some View {
        VStack(alignment: .leading, spacing: m.length(14)) {
            Text(L10n.text("menu.reminders"))
                .font(Ink.label(.heading))
                .foregroundStyle(Ink.brown)
                .accessibilityAddTraits(.isHeader)
            Text(L10n.text("menu.reminders.note"))
                .font(Ink.font("hand", .note))
                .foregroundStyle(Ink.graphite)
                .fixedSize(horizontal: false, vertical: true)
            Text(wakeLine)
                .font(Ink.font("hand", .note))
                .foregroundStyle(Ink.graphite)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.text(phoneStatusKey))
                .font(Ink.font("hand", .body))
                .foregroundStyle(Ink.pencil)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(L10n.text(phoneStatusKey))
            reminderTag(on: true, title: L10n.text("menu.reminders.game.on"), m: m)
            reminderTag(on: false, title: L10n.text("menu.reminders.game.off"), m: m)
            if auth == .denied {
                Button { openSettings() } label: {
                    Text(L10n.text("menu.reminders.openSettings"))
                        .font(Ink.title(.button))
                        .foregroundStyle(Ink.stampRed)
                        .underline()
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: TextFit.minTap, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(L10n.text("menu.reminders.openSettings"))
            }
        }
    }

    private func reminderTag(on wantOn: Bool, title: String, m: FrameMapper) -> some View {
        let selected = remindersOn == wantOn
        return Button { Task { await setReminders(wantOn) } } label: {
            TagArt(line1: title, line2: selected ? "·" : " ", k: m.scale, small: true, scale: 0.96,
                   role1: .button, role2: .tagSub, maxPaperWidth: columnWidth(m))
                .saturation(selected ? 1 : 0.3)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func tagButton(_ title: String, at: CGPoint, rotation: Double, m: FrameMapper, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TagArt(line1: title, line2: " ", k: m.scale, small: true, scale: 0.92, role1: .button,
                   maxPaperWidth: TagArt.maxPaper(hole: m.point(at.x, at.y), tag: "tag_small", scale: m.scale * 0.92,
                                                  screenWidth: m.size.width))
                .rotationEffect(.degrees(rotation))
        }
        .buttonStyle(PressStyle())
        .position(m.point(at.x, at.y))
        .accessibilityLabel(title)
    }

    private var wakeLine: String {
        guard let note = BackgroundWakeNote.summary else { return L10n.text("menu.reminders.wake.none") }
        let time = DateFormatter.localizedString(from: note.date, dateStyle: .none, timeStyle: .short)
        return L10n.format("menu.reminders.wake.last", time, note.posted)
    }

    private var phoneStatusKey: String {
        switch auth {
        case .authorized, .ephemeral: return "menu.reminders.phone.allowed"
        case .provisional: return "menu.reminders.phone.quiet"
        case .denied: return "menu.reminders.phone.denied"
        case .notDetermined: return "menu.reminders.phone.unknown"
        @unknown default: return "menu.reminders.phone.unknown"
        }
    }

    private func reminderAuth(_ status: UNAuthorizationStatus) -> ReminderSwitch.Auth {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized, .provisional, .ephemeral: return .allowed
        @unknown default: return .denied
        }
    }

    private func refreshAuth() async {
        auth = await AppCore.shared.notifier.authorizationStatus()
    }

    /// Включение просит разрешение только пока система его не спрашивала.
    /// Отказ открывает настройки iOS и не рисует тумблер включённым.
    /// Выключение снимает ожидающие уведомления игры и ничего не пишет в разрешение.
    private func setReminders(_ wantOn: Bool) async {
        let effect = ReminderSwitch.apply(wantOn: wantOn, auth: reminderAuth(auth))
        switch effect {
        case .setOffCancelPending:
            ReminderPreference.setOn(false)
            AppCore.shared.notifier.cancelPending()
        case .setOn:
            ReminderPreference.setOn(true)
            AppCore.shared.scheduleNoticesSoon()
        case .request:
            let granted = await AppCore.shared.notifier.requestAuthorization()
            ReminderPreference.setOn(granted)
            await refreshAuth()
            if granted { AppCore.shared.scheduleNoticesSoon() }
        case .openSettings:
            openSettings()
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
