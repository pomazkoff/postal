import SwiftUI

/// Бумага с репликами + житель + рука с письмом. Общая основа для карточек событий.
private struct SpeechPaper: View {
    let m: FrameMapper
    let title: String
    var subtitle: String?
    let lines: [StoryConfig.Line]
    var body_: String?
    var onTap: (() -> Void)? = nil

    let scale: CGFloat = 0.95
    let top: CGFloat = 120

    var body: some View {
        let e = UIArt.entry("sheet_form")
        let k = m.scale
        let center = CGPoint(x: 585, y: top + e.body.height * scale / 2)
        PaperArt(name: "sheet_form", k: k, scale: scale) { size in
            VStack(alignment: .leading, spacing: m.length(22)) {
                VStack(alignment: .leading, spacing: m.length(4)) {
                    Text(title)
                        .font(Ink.title(m.length(56)))
                        .foregroundStyle(Ink.brown)
                        .lineLimit(2).minimumScaleFactor(0.6)
                    if let subtitle {
                        Text(subtitle)
                            .font(Ink.label(m.length(32)))
                            .foregroundStyle(Ink.brown.opacity(0.6))
                    }
                }
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: m.length(20)) {
                        if let body_ {
                            Text(body_)
                                .font(Ink.label(m.length(42)))
                                .foregroundStyle(Ink.pencil)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            VStack(alignment: .leading, spacing: m.length(2)) {
                                if !line.who.isEmpty {
                                    Text(line.who)
                                        .font(Ink.title(m.length(30)))
                                        .foregroundStyle(Ink.stampRed.opacity(0.85))
                                }
                                Text(line.who.isEmpty ? line.text : "— " + line.text)
                                    .font(Ink.label(m.length(42)))
                                    .italic(line.who.isEmpty)
                                    .foregroundStyle(Ink.pencil)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(width: size.width, alignment: .leading)
                }
            }
        }
        .pinned(size: CGSize(width: e.width * k * scale, height: e.height * k * scale),
                anchor: CGPoint(x: e.bodyCenter.x * k * scale, y: e.bodyCenter.y * k * scale),
                at: m.point(center.x, center.y))
        .simultaneousGesture(TapGesture().onEnded { onTap?() })
    }
}

/// Житель: фигура из residents (если уже нарисован) + табличка с именем.
private struct ResidentFigure: View {
    let resident: StoryConfig.Resident?
    let m: FrameMapper
    var assetsFolder: String? = nil
    var cx: Double = 330
    var bottom: Double = 2050
    var height: Double = 640

    var body: some View {
        ZStack {
            if let resident {
                if let fig = ResidentLibrary.figure(for: resident, assetsFolder: assetsFolder) {
                    let h = m.length(height / Double(max(0.5, fig.groundFraction)))
                    let w = h * fig.image.size.width / max(1, fig.image.size.height)
                    Image(uiImage: fig.image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: w, height: h)
                        .shadow(color: .black.opacity(0.45), radius: m.length(14), x: m.length(10), y: m.length(14))
                        .position(x: m.point(cx, 0).x, y: m.point(0, bottom).y - m.length(height) + h / 2)
                    plaque(resident.name, y: bottom + 70)
                } else {
                    plaque(resident.name, y: bottom - 160)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func plaque(_ name: String, y: Double) -> some View {
        PlacedArt(name: "plaque", m: m, at: CGPoint(x: cx, y: y), scale: 0.62, rotation: -3) { e, f in
            let t = e.anchor("text")
            Text(name)
                .font(Ink.title(64 * f))
                .foregroundStyle(Ink.chalk)
                .shadow(color: .black.opacity(0.4), radius: 0, x: 0, y: 2 * f)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: e.body.width * 0.8 * f)
                .position(x: t.x * f, y: t.y * f)
        }
    }
}

/// Карточка события: вручение, подбор, сцена, выбор, финальная выемка.
struct StoryCardView: View {
    @EnvironmentObject var engine: ChapterEngine
    @EnvironmentObject var game: GameModel
    let card: StoryCard
    /// Визит к жителю другой главы: её подписи и арт, без смены активной главы.
    var chapter: ChapterConfig? = nil
    /// Закрыть (для выбора — после ответа; для финала — перейти к письму 7).
    let onDone: () -> Void

    @State var chosen: StoryConfig.Option? = nil

    var event: StoryConfig.Event? { engine.story.event(card.id) }
    private var storyChapter: ChapterConfig { chapter ?? game.chapter }
    private var placeName: String {
        storyChapter.settlements.first { $0.id == card.settlement }?.fullName ?? card.settlement
    }

    var body: some View {
        FrameScreen(dim: 0.6, onBackgroundTap: card.kind == .choice ? nil : onDone) { m in
            ZStack {
                switch card.kind {
                case .delivery: delivery(m)
                case .pickup: pickup(m)
                case .scene: scene(m)
                case .choice: choice(m)
                case .finale: finale(m)
                }
            }
        }
        .transition(.opacity)
        .onAppear {
            SoundPlayback.shared.story(eventID: card.id, kind: card.kind.rawValue,
                                       residentID: card.resident, live: engine.liveViewing)
        }
    }

    // MARK: Вручение

    @ViewBuilder
    private func delivery(_ m: FrameMapper) -> some View {
        let resident = engine.story.resident(card.resident)
        SpeechPaper(m: m, title: placeName, subtitle: card.items.isEmpty ? L10n.text("card.nothing") : L10n.text("card.delivery"),
                    lines: card.lines, onTap: onDone)
        ResidentFigure(resident: resident, m: m, assetsFolder: storyChapter.assetsFolder)
        if let first = card.items.first, let item = engine.story.item(first) {
            PlacedArt(name: "hand", m: m, anchor: "bottom", at: CGPoint(x: 900, y: 2190), rotation: -8)
                .allowsHitTesting(false)
            PlacedArt(name: engine.isOpened(item.id) ? (item.artOpened ?? item.art) : item.art, m: m,
                      at: CGPoint(x: 800, y: 1690), scale: 1.25, rotation: -14)
                .allowsHitTesting(false)
            if card.items.count > 1 {
                Text(L10n.format("card.more", card.items.count - 1))
                    .font(Ink.label(m.length(36)))
                    .foregroundStyle(Ink.chalk)
                    .position(m.point(800, 1900))
            }
        }
        ArrowButton(title: L10n.text("card.next"), m: m, bottom: 2460, action: onDone)
    }

    // MARK: Подбор

    @ViewBuilder
    private func pickup(_ m: FrameMapper) -> some View {
        let got = card.items.first
        let left = card.missed.first
        SpeechPaper(m: m, title: placeName, subtitle: got != nil ? L10n.text("card.newLetter") : (left != nil ? L10n.text("card.bagFull") : nil),
                    lines: card.lines, onTap: onDone)
        if let resident = engine.story.resident(card.resident) {
            ResidentFigure(resident: resident, m: m, assetsFolder: storyChapter.assetsFolder, cx: 280)
        }
        if let id = got ?? left, let item = engine.story.item(id) {
            PlacedArt(name: item.art, m: m, at: CGPoint(x: card.resident == nil ? 585 : 820, y: 1720),
                      scale: 1.5, rotation: got != nil ? -6 : 4)
                .opacity(got != nil ? 1 : 0.55)
                .allowsHitTesting(false)
            TagArt(line1: item.to, line2: got != nil ? item.place : L10n.text("card.leftHere"), k: m.scale, scale: 0.9)
                .pinned(size: CGSize(width: UIArt.entry("tag").width * m.scale * 0.9,
                                     height: UIArt.entry("tag").height * m.scale * 0.9),
                        anchor: CGPoint(x: UIArt.entry("tag").anchor("hole").x * m.scale * 0.9,
                                        y: UIArt.entry("tag").anchor("hole").y * m.scale * 0.9),
                        at: m.point(card.resident == nil ? 420 : 660, 1990), rotation: 5)
                .allowsHitTesting(false)
        }
        ArrowButton(title: got != nil ? L10n.text("card.toBag") : L10n.text("card.next"), m: m, bottom: 2460, action: onDone)
    }

    // MARK: Сцена

    @ViewBuilder
    private func scene(_ m: FrameMapper) -> some View {
        SpeechPaper(m: m, title: card.title ?? placeName, lines: card.lines, body_: card.text, onTap: onDone)
        ResidentFigure(resident: engine.story.resident(card.resident), m: m, assetsFolder: storyChapter.assetsFolder)
        ArrowButton(title: card.id.hasPrefix("resident:") ? L10n.text("card.ok") : L10n.text("card.next"),
                    m: m, bottom: 2460, action: onDone)
    }

    // MARK: Выбор

    @ViewBuilder
    private func choice(_ m: FrameMapper) -> some View {
        SpeechPaper(m: m, title: card.title ?? placeName, subtitle: placeName,
                    lines: chosen.map { [StoryConfig.Line(who: "", text: $0.result, if: nil)] } ?? [],
                    body_: card.text,
                    onTap: chosen == nil ? nil : {
                        if let chosen { engine.resolveChoice(card.id, option: chosen.id); onDone() }
                    })
        if let chosen {
            ArrowButton(title: L10n.text("card.next"), m: m, bottom: 2460) {
                engine.resolveChoice(card.id, option: chosen.id)
                onDone()
            }
        } else {
            let options = event.map { engine.visibleOptions($0) } ?? []
            ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                optionTag(option, index: i, count: options.count, m: m)
            }
        }
    }

    /// Вариант «в характере» почтальона (его выберет он сам, если игрок промолчит).
    /// Ручной выбор (конверт на Краю) — без «если промолчишь»: почтальон за игрока его не делает.
    private var defaultOptionID: String? {
        guard event?.manual != true else { return nil }
        return event?.default ?? event?.options?.first?.id
    }

    /// Гвозди бирок: два варианта — слева выше и справа ниже; три — лесенкой слева, справа, слева.
    /// Пять (стол на Краю): шаг 165, гвозди 1500…2140. Бирка вместе с наклоном занимает от гвоздя −127 до +108.
    /// Если низ бирки уходит ниже 85% видимой полосы, вся лесенка поднимается, чтобы кнопки остались на экране.
    /// Колонки по x не пересекаются, на одной стороне шаг 330 больше высоты 235.
    static func optionNail(index: Int, count: Int, visibleTop: CGFloat, visibleBottom: CGFloat) -> CGPoint {
        let ys: [CGFloat]
        if count <= 2 { ys = [1760, 1960] }
        else if count >= 5 { ys = [1500, 1665, 1830, 1995, 2140] }
        else { ys = [1660, 1860, 2060, 2260] }
        let used = Array(ys.prefix(max(count, 1)))
        let cap = FrameEdges.controlCap(visibleTop: visibleTop, visibleBottom: visibleBottom) - 108
        let lift = max(0, (used.max() ?? 0) - cap)
        return CGPoint(x: index % 2 == 0 ? 120 : 560, y: used[min(index, used.count - 1)] - lift)
    }

    private func optionTag(_ option: StoryConfig.Option, index: Int, count: Int, m: FrameMapper) -> some View {
        let e = UIArt.entry("tag")
        let hole = e.anchor("hole")
        let k = m.scale
        let band = FrameEdges.visibleY(viewHeight: m.size.height, originY: m.origin.y, scale: m.scale)
        let at = Self.optionNail(index: index, count: count, visibleTop: band.top, visibleBottom: band.bottom)
        let left = index % 2 == 0
        let rot = left ? -5.0 : 4.0
        // Серый вариант (гл.5, три действия): виден, причина во второй строке, не нажимается.
        let reason = engine.lockReason(option)
        return ZStack {
            TagArt(line1: left ? "← \(option.label)" : "\(option.label) →",
                   line2: reason ?? (option.id == defaultOptionID ? L10n.text("card.ifQuiet") : ""), k: k, scale: 1.1)
                .saturation(reason == nil ? 1 : 0)
                .opacity(reason == nil ? 1 : 0.55)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard reason == nil else { return }
                    withAnimation(.easeInOut(duration: 0.25)) { chosen = option }
                }
                .pinned(size: CGSize(width: e.width * k * 1.1, height: e.height * k * 1.1),
                        anchor: CGPoint(x: hole.x * k * 1.1, y: hole.y * k * 1.1),
                        at: m.point(at.x, at.y), rotation: rot)
            PlacedArt(name: "nail", m: m, at: at)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(reason ?? "")
        .accessibilityAction { if reason == nil { withAnimation { chosen = option } } }
    }

    // MARK: Финал (выемка на Седле)

    @ViewBuilder
    private func finale(_ m: FrameMapper) -> some View {
        SpeechPaper(m: m, title: placeName,
                    subtitle: L10n.format("card.finale.steps", Format.steps(storyChapter.lengthSteps),
                                       Format.stepsWord(storyChapter.lengthSteps)),
                    lines: card.lines, onTap: onDone)
        if let l7 = engine.story.item(event?.receive ?? "l7") {
            PlacedArt(name: l7.art, m: m, at: CGPoint(x: 585, y: 1800), scale: 1.5, rotation: -4)
                .allowsHitTesting(false)
        }
        ArrowButton(title: L10n.text("card.read"), m: m, bottom: 2460, action: onDone)
    }
}

/// Итоговая карточка главы: судьбы писем и доверие поселений.
struct EndCardView: View {
    @EnvironmentObject var engine: ChapterEngine
    @EnvironmentObject var game: GameModel
    let onClose: () -> Void

    var body: some View {
        FrameScreen(dim: 0.72, onBackgroundTap: onClose) { m in
            ZStack {
                let e = UIArt.entry("sheet")
                let k = m.scale
                PaperArt(name: "sheet", k: k) { size in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: m.length(18)) {
                            ForEach(engine.story.trustSettlements + ["sedlo"], id: \.self) { sid in
                                let fates = engine.fates.filter { $0.settlement == sid }
                                if !fates.isEmpty || engine.story.trustSettlements.contains(sid) {
                                    settlementBlock(sid, fates: fates, m: m)
                                }
                            }
                            if engine.story.chapter == 1 {
                                Text(L10n.text("bag.chapter.kept"))
                                    .font(Ink.label(m.length(34)))
                                    .foregroundStyle(Ink.pencil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, m.length(8))
                            }
                            Text(engine.story.nextChapter)
                                .font(Ink.label(m.length(34)))
                                .foregroundStyle(Ink.brown.opacity(0.6))
                                .padding(.top, m.length(10))
                        }
                        .frame(width: size.width, alignment: .leading)
                    }
                }
                .pinned(size: CGSize(width: e.width * k, height: e.height * k),
                        anchor: CGPoint(x: e.bodyCenter.x * k, y: e.bodyCenter.y * k),
                        at: m.point(585, 1120))
                .simultaneousGesture(TapGesture().onEnded { onClose() })

                PlacedArt(name: "plaque", m: m, at: CGPoint(x: 585, y: 330), rotation: -2) { e, f in
                    let t = e.anchor("text")
                    VStack(spacing: 0) {
                        Text(engine.story.finaleTitle)
                            .font(Ink.title(58 * f))
                        Text(engine.story.finaleSubtitle)
                            .font(Ink.label(40 * f))
                    }
                    .foregroundStyle(Ink.chalk)
                    .shadow(color: .black.opacity(0.4), radius: 0, x: 0, y: 2 * f)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: e.body.width * 0.86 * f)
                    .position(x: t.x * f, y: t.y * f)
                }
                .allowsHitTesting(false)

                ArrowButton(title: L10n.text("card.close"), m: m, bottom: 2460, action: onClose)
            }
        }
    }

    private func settlementBlock(_ sid: String, fates: [StoryConfig.Fate], m: FrameMapper) -> some View {
        let name = game.chapter.settlements.first { $0.id == sid }?.name ?? sid
        let trust = engine.trust(sid)
        return VStack(alignment: .leading, spacing: m.length(4)) {
            HStack(spacing: m.length(10)) {
                Text(name)
                    .font(Ink.title(m.length(40)))
                    .foregroundStyle(Ink.brown)
                if engine.story.trustSettlements.contains(sid) {
                    HStack(spacing: m.length(2)) {
                        ForEach(0..<min(5, abs(trust)), id: \.self) { _ in
                            Image(uiImage: HUDImages.image(UIArt.entry(trust > 0 ? "pin" : "pin_red").image))
                                .resizable()
                                .frame(width: m.length(trust > 0 ? 40 : 46), height: m.length(trust > 0 ? 46 : 52))
                        }
                    }
                    Text(trust == 0 ? L10n.text("card.trust.even") : (trust > 0 ? L10n.format("card.trust.plus", trust) : L10n.format("card.trust.signed", trust)))
                        .font(Ink.label(m.length(28)))
                        .foregroundStyle(Ink.brown.opacity(0.6))
                }
            }
            ForEach(Array(fates.enumerated()), id: \.offset) { _, fate in
                Text(fate.text)
                    .font(Ink.label(m.length(36)))
                    .foregroundStyle(Ink.pencil)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Полноэкранный конец главы 2: тот же почтальон с карты, бумага и стрелка назад в мир.
/// Картинка не отдельный герой — файл UI/map/postman.png, уже с красным шарфом.
struct JourneyCardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onClose: () -> Void

    var body: some View {
        FrameScreen(dim: 0.58, onBackgroundTap: onClose) { m in
            let arrowBottom = m.arrowBottom(preferred: 2460)
            ZStack {
                Image(uiImage: HUDImages.image("UI/map/postman"))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: m.length(1240))
                    .position(m.point(585, 860))
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)

                PaperArt(name: "sheet", k: m.scale, scale: 0.6) { size in
                    VStack(spacing: m.length(22)) {
                        Text(L10n.text("journey.continue"))
                            .font(Ink.title(m.length(56)))
                            .foregroundStyle(Ink.brown)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .minimumScaleFactor(0.65)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(L10n.text("journey.soon"))
                            .font(Ink.label(m.length(40)))
                            .foregroundStyle(Ink.pencil)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(width: size.width, height: size.height, alignment: .center)
                }
                .position(m.point(585, 1880))
                .onTapGesture { onClose() }

                ArrowButton(title: L10n.text("menu.close"), m: m, bottom: Double(arrowBottom), action: onClose)
            }
        }
        .accessibilityElement(children: .contain)
        .transaction { if reduceMotion { $0.animation = nil } }
    }
}
