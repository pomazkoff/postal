import SwiftUI

/// Телеграмма-задание в правом столбе (ui/v3). Текст по шкале TypeRole (.telegram) в пластилин
/// бланка card_telegram не влезает, поэтому бланк — тянущаяся бумага на том же месте:
/// правый край и верх как в макете, ширина — до часов, высота — по тексту.
struct TelegramView: View {
    let text: String
    let rect: HUDLayout.RightAnchored
    let m: FrameMapper

    /// Правый край корпуса свёрнутых часов в кадре + зазор: бумага левее не заходит.
    static let watchRightEdge: Double = 780

    var body: some View {
        let right = m.point(rect.right, rect.y)
        let leftLimit = m.point(Self.watchRightEdge, 0).x
        let width = max(m.length(rect.width), min(170, right.x - leftLimit))
        PaperBox(radius: 6, padH: 8, padV: 8) {
            VStack(spacing: 4) {
                Text(L10n.text("telegram.title"))
                    .font(Ink.telegraph(.service, weight: 600))
                    .kerning(1.5)
                    .foregroundStyle(Ink.stampRed)
                    .lineLimit(1).minimumScaleFactor(TextFit.minScale)
                Text(text.uppercased())
                    .font(Ink.telegraph(.telegram))
                    .foregroundStyle(Ink.brown)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1)
                    .minimumScaleFactor(TextFit.minScale)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: width - 16)
        }
        .rotationEffect(.degrees(-4))
        .offset(x: right.x - width, y: right.y)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.format("telegram.a11y", text))
    }
}

/// Бирка «1 760 / до Звонарни» (левый верх, ui/v3) — пластилиновая бирка tag на гвоздике.
struct DistanceTagView: View {
    let settlement: Settlement?
    let stepsLeft: Int?
    /// Последнее место текущей главы, когда дальше идти некуда. Не Седло первой главы.
    var donePlace: String = ""
    let rect: HUDLayout.Rect
    let m: FrameMapper

    var body: some View {
        let e = UIArt.entry("tag")
        let scale = CGFloat(rect.width) / e.body.width
        let k = m.scale
        let center = CGPoint(x: rect.x + rect.width / 2, y: rect.y + rect.height / 2)
        let line1: String
        let line2: String
        if let settlement, let stepsLeft {
            line1 = Format.steps(stepsLeft)
            line2 = L10n.format("distance.to", settlement.nameGenitive)
        } else {
            line1 = donePlace.isEmpty ? L10n.text("distance.done.place") : donePlace
            line2 = "\(Format.chapters(1)) \(L10n.text("distance.done.tail"))"
        }
        let numeric = settlement != nil && stepsLeft != nil
        return TagArt(line1: line1, line2: line2, k: k, scale: scale,
                      role1: numeric ? .numeral : .heading, role2: .tagSub, maxPaperWidth: 150)
            .pinned(size: CGSize(width: e.width * k * scale, height: e.height * k * scale),
                    anchor: CGPoint(x: e.bodyCenter.x * k * scale, y: e.bodyCenter.y * k * scale),
                    at: m.point(center.x, center.y), rotation: 7)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(line2): \(line1)")
    }
}
