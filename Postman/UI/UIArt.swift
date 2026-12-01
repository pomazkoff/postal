import SwiftUI
import UIKit

/// Пластилиновые элементы интерфейса главы 1: GameAssets/UI/ui_ch1.json + UI/ch1/*.png
/// (генерирует tools/build_ch1_ui_assets.py из исходников ui/v4/cut и ui/v3/cut).
/// Размеры и якоря — в пикселях кадра макета 1170×2532: на экран переводятся через FrameMapper.
struct UIArt: Decodable {
    struct Entry: Decodable {
        let image: String
        let width: CGFloat
        let height: CGFloat
        let anchors: [String: [CGFloat]]

        var size: CGSize { CGSize(width: width, height: height) }

        func anchor(_ key: String) -> CGPoint {
            guard let a = anchors[key], a.count >= 2 else { return CGPoint(x: width / 2, y: height / 2) }
            return CGPoint(x: a[0], y: a[1])
        }

        /// Прямоугольник самого предмета без тени: [x, y, w, h].
        var body: CGRect {
            guard let b = anchors["body"], b.count == 4 else { return CGRect(origin: .zero, size: size) }
            return CGRect(x: b[0], y: b[1], width: b[2], height: b[3])
        }

        var bodyCenter: CGPoint { CGPoint(x: body.midX, y: body.midY) }

        func value(_ key: String) -> CGFloat { anchors[key]?.first ?? 0 }
    }

    let art: [String: Entry]

    static let shared: UIArt = {
        let url = WorldConfigLoader.assetsRoot.appendingPathComponent("UI/ui_ch1.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(UIArt.self, from: data) else {
            assertionFailure("Нет UI/ui_ch1.json — запустите tools/build_ch1_ui_assets.py")
            return UIArt(art: [:])
        }
        return decoded
    }()

    static func entry(_ name: String) -> Entry {
        shared.art[name] ?? Entry(image: "UI/ch1/" + name, width: 100, height: 100, anchors: [:])
    }
}

/// Картинка из UI/ch1 в масштабе кадра (k — точки экрана на пиксель кадра, × scale) +
/// живые подписи поверх в координатах картинки.
struct ArtView<Overlay: View>: View {
    let name: String
    let k: CGFloat
    var scale: CGFloat = 1
    var flipX = false
    @ViewBuilder var overlay: (UIArt.Entry, CGFloat) -> Overlay

    var body: some View {
        let e = UIArt.entry(name)
        let f = k * scale
        ZStack(alignment: .topLeading) {
            Image(uiImage: HUDImages.image(e.image))
                .resizable()
                .interpolation(.high)
                .frame(width: e.width * f, height: e.height * f)
                .scaleEffect(x: flipX ? -1 : 1, y: 1)
            overlay(e, f)
        }
        .frame(width: e.width * f, height: e.height * f, alignment: .topLeading)
    }
}

extension ArtView where Overlay == EmptyView {
    init(name: String, k: CGFloat, scale: CGFloat = 1, flipX: Bool = false) {
        self.init(name: name, k: k, scale: scale, flipX: flipX) { _, _ in EmptyView() }
    }
}

extension View {
    /// Ставит вид размера `size` так, чтобы его точка `anchor` (в точках вида) оказалась в `point`,
    /// и поворачивает вокруг этой точки.
    func pinned(size: CGSize, anchor: CGPoint, at point: CGPoint, rotation: Double = 0) -> some View {
        let unit = UnitPoint(x: size.width > 0 ? anchor.x / size.width : 0.5,
                             y: size.height > 0 ? anchor.y / size.height : 0.5)
        return self
            .frame(width: size.width, height: size.height)
            .rotationEffect(.degrees(rotation), anchor: unit)
            .position(x: point.x + size.width / 2 - anchor.x, y: point.y + size.height / 2 - anchor.y)
    }
}

/// Пластилиновый элемент, поставленный якорем в точку кадра макета.
struct PlacedArt<Overlay: View>: View {
    let name: String
    let m: FrameMapper
    /// Якорь картинки: ключ из ui_ch1.json или "center" (центр предмета без тени).
    var anchor: String = "center"
    /// Точка кадра 1170×2532.
    let at: CGPoint
    var scale: CGFloat = 1
    var rotation: Double = 0
    var flipX = false
    var onTap: (() -> Void)? = nil
    @ViewBuilder var overlay: (UIArt.Entry, CGFloat) -> Overlay

    var body: some View {
        let e = UIArt.entry(name)
        let f = m.scale * scale
        let a = Self.anchorPoint(anchor, in: e)
        ArtView(name: name, k: m.scale, scale: scale, flipX: flipX, overlay: overlay)
            .contentShape(Rectangle())
            .onTapGesture { onTap?() }
            .allowsHitTesting(onTap != nil)
            .pinned(size: CGSize(width: e.width * f, height: e.height * f),
                    anchor: CGPoint(x: a.x * f, y: a.y * f),
                    at: m.point(at.x, at.y), rotation: rotation)
    }

    /// "center" — центр предмета, "bottom" — середина низа предмета, "origin" — левый верх картинки,
    /// иначе — именованный якорь из ui_ch1.json.
    static func anchorPoint(_ key: String, in e: UIArt.Entry) -> CGPoint {
        switch key {
        case "center": return e.bodyCenter
        case "bottom": return CGPoint(x: e.body.midX, y: e.body.maxY)
        case "top": return CGPoint(x: e.body.midX, y: e.body.minY)
        case "origin": return .zero
        default: return e.anchor(key)
        }
    }
}

extension PlacedArt where Overlay == EmptyView {
    init(name: String, m: FrameMapper, anchor: String = "center", at: CGPoint,
         scale: CGFloat = 1, rotation: Double = 0, flipX: Bool = false, onTap: (() -> Void)? = nil) {
        self.init(name: name, m: m, anchor: anchor, at: at, scale: scale, rotation: rotation, flipX: flipX,
                  onTap: onTap) { _, _ in
            EmptyView()
        }
    }
}

/// Размер текста из Настроек: множитель поверх шкалы TypeRole.
enum TextSize: String, CaseIterable {
    case normal, large, huge

    var factor: CGFloat {
        switch self {
        case .normal: return 1.0
        case .large: return 1.18
        case .huge: return 1.35
        }
    }

    var titleKey: String { "menu.textSize." + rawValue }
}

/// Выбранный размер текста. Хранится в UserDefaults; экраны, которые живут долго (HUD, меню),
/// подписаны на shared и пересобирают текст при смене.
final class TextScale: ObservableObject {
    static let shared = TextScale()
    static let key = "postman.textSize"

    @Published private(set) var size: TextSize

    init() {
        size = TextSize(rawValue: UserDefaults.standard.string(forKey: Self.key) ?? "") ?? .normal
    }

    func set(_ new: TextSize) {
        UserDefaults.standard.set(new.rawValue, forKey: Self.key)
        size = new
    }

    /// Читается прямо из UserDefaults: шрифты строятся вне главного актора тоже.
    static var factor: CGFloat {
        (TextSize(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .normal).factor
    }
}

/// Шкала текста интерфейса в pt (не в пикселях кадра 1170×2532). Множится на «Размер текста».
/// Минимум для любого читаемого текста — 16 pt, служебного — 15 pt.
enum TypeRole: CaseIterable {
    case display        // заголовок экрана
    case cardTitle      // заголовок карточки
    case heading        // раздел, имя
    case button         // кнопки и стрелки
    case reading        // текст письма и Истории (почерк)
    case readingPrint   // печатный текст письма, события, реплики
    case body           // описания, судьбы, строки журнала
    case note           // пояснения и подписи — минимум
    case service        // номер страницы, штемпель, дата, телеграфный заголовок
    case tagMain        // первая строка бирки
    case tagSub         // вторая строка бирки
    case numeral        // крупные цифры (шаги на бирке)
    case telegram       // текст телеграммы

    var base: CGFloat {
        switch self {
        case .display: return 28
        case .cardTitle: return 24
        case .heading: return 20
        case .button: return 18
        case .reading: return 21
        case .readingPrint: return 19
        case .body: return 18
        case .note: return 16
        case .service: return 15
        case .tagMain: return 18
        case .tagSub: return 16
        case .numeral: return 26
        case .telegram: return 16
        }
    }

    /// Размер с учётом выбранного «Размера текста».
    var pt: CGFloat { base * TextScale.factor }
}

/// Сжатие и тап-зоны быстрого варианта крупного текста.
enum TextFit {
    /// Ниже 85% строку не ужимаем: переносим или берём тянущуюся бумагу.
    static let minScale: CGFloat = 0.85
    /// Минимальная сторона зоны нажатия.
    static let minTap: CGFloat = 48

    /// Ширина строки шрифтом игры (key — файл шрифта: YesevaOne, Kurale, Neucha, Oswald).
    static func width(_ text: String, key: String, size: CGFloat, weight: Double? = nil) -> CGFloat {
        guard !text.isEmpty, let font = HUDFonts.ctFont(key, size: size, weight: weight) else { return 0 }
        let attr = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(attr)
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// Строка влезает в width хотя бы при сжатии до minScale.
    static func fits(_ text: String, key: String, size: CGFloat, width: CGFloat, weight: Double? = nil) -> Bool {
        Self.width(text, key: key, size: size * minScale, weight: weight) <= width
    }
}

/// Шрифты и цвета чернил писем.
enum Ink {
    static let pencil = Color(red: 0.23, green: 0.22, blue: 0.24)
    static let graphite = Color(red: 0.30, green: 0.29, blue: 0.31)
    static let violet = Color(red: 0.36, green: 0.22, blue: 0.55)
    static let brown = Color(red: 0.27, green: 0.18, blue: 0.11)
    static let chalk = Color(red: 0.95, green: 0.92, blue: 0.84)
    static let stampRed = Color(red: 0.62, green: 0.20, blue: 0.14)

    /// Почерк Мити (Neucha), машинка/бланк (Oswald), лента (Oswald), фиолетовый химкарандаш (Kurale).
    static func font(_ style: String, size: CGFloat) -> Font {
        let spec = fontKey(style)
        return HUDFonts.font(spec.key, size: size, weight: spec.weight)
    }

    static func font(_ style: String, _ role: TypeRole) -> Font { font(style, size: role.pt) }

    /// Файл шрифта и вес для стиля письма — для замера строк.
    static func fontKey(_ style: String) -> (key: String, weight: Double?) {
        switch style {
        case "hand": return ("Neucha", nil)
        case "draft", "tape": return ("Oswald", 420)
        default: return ("Kurale", nil)
        }
    }

    static func color(_ style: String) -> Color {
        switch style {
        case "violet": return violet
        case "draft", "tape": return brown
        default: return pencil
        }
    }

    static func label(_ size: CGFloat) -> Font { HUDFonts.font("Kurale", size: size) }
    static func title(_ size: CGFloat) -> Font { HUDFonts.font("YesevaOne", size: size) }
    static func label(_ role: TypeRole) -> Font { label(role.pt) }
    static func title(_ role: TypeRole) -> Font { title(role.pt) }
    static func telegraph(_ role: TypeRole, weight: Double = 420) -> Font { HUDFonts.font("Oswald", size: role.pt, weight: weight) }
}

/// Тянущаяся бумага (как лист Истории): фон Theme.paper, край paperEdge, тень.
struct PaperBox<Content: View>: View {
    var radius: CGFloat = 8
    var padH: CGFloat = 10
    var padV: CGFloat = 6
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, padH)
            .padding(.vertical, padV)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.paper)
                    .shadow(color: .black.opacity(0.45), radius: 3, x: 1, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.paperEdge, lineWidth: 1.5)
            )
    }
}

/// Бумажная бирка (tag / tag_small) с двумя живыми строками.
/// Текст — по шкале TypeRole. Если он не влезает в пластилин даже при сжатии до 85%,
/// бирка рисуется тянущейся бумагой того же места: строки переносятся, рамка не меньше бирки.
struct TagArt: View {
    let line1: String
    let line2: String
    let k: CGFloat
    var small = false
    var scale: CGFloat = 1
    var role1: TypeRole = .tagMain
    var role2: TypeRole = .tagSub
    /// Самая широкая бумага, если пластилин мал (pt).
    var maxPaperWidth: CGFloat = 230
    /// Отражённая бумага: буквы остаются прямыми и садятся в зеркальный якорь.
    var flipX = false

    private var name: String { small ? "tag_small" : "tag" }

    /// Влезает ли текст в пластилиновую бирку при сжатии не ниже 85%.
    static func fitsArt(line1: String, line2: String, entry e: UIArt.Entry, f: CGFloat,
                        s1: CGFloat, s2: CGFloat) -> Bool {
        let w = e.value("textWidth") * f
        let l1 = e.anchor("line1"), l2 = e.anchor("line2")
        let gap = (l2.y - l1.y) * f
        let hasSecond = !line2.trimmingCharacters(in: .whitespaces).isEmpty || line2 == "·"
        let needH = hasSecond ? (s1 + s2) / 2 * 1.12 : 0
        guard needH <= gap else { return false }
        if !TextFit.fits(line1, key: "YesevaOne", size: s1, width: w) { return false }
        if hasSecond && !TextFit.fits(line2, key: "Kurale", size: s2, width: w) { return false }
        if !hasSecond {
            // Одна строка садится посередине: высота — почти всё тело бирки.
            return s1 * 1.2 <= e.body.height * f * 0.8
        }
        return true
    }

    var body: some View {
        let e = UIArt.entry(name)
        let f = k * scale
        let s1 = role1.pt, s2 = role2.pt
        if Self.fitsArt(line1: line1, line2: line2, entry: e, f: f, s1: s1, s2: s2) {
            ArtView(name: name, k: k, scale: scale, flipX: flipX) { e, f in
                let w = e.value("textWidth") * f
                let a1 = e.anchor("line1"), a2 = e.anchor("line2")
                let l1 = CGPoint(x: flipX ? e.width - a1.x : a1.x, y: a1.y)
                let l2 = CGPoint(x: flipX ? e.width - a2.x : a2.x, y: a2.y)
                let single = line2.trimmingCharacters(in: .whitespaces).isEmpty
                Text(line1)
                    .font(Ink.title(s1))
                    .foregroundStyle(Ink.brown)
                    .lineLimit(1).minimumScaleFactor(TextFit.minScale)
                    .frame(width: w)
                    .position(x: l1.x * f, y: (single ? (l1.y + l2.y) / 2 : l1.y) * f)
                if !single {
                    Text(line2)
                        .font(Ink.label(s2))
                        .foregroundStyle(Ink.brown.opacity(0.85))
                        .lineLimit(1).minimumScaleFactor(TextFit.minScale)
                        .frame(width: w)
                        .position(x: l2.x * f, y: l2.y * f)
                }
            }
        } else {
            TagPaper(line1: line1, line2: line2, s1: s1, s2: s2,
                     minSize: CGSize(width: e.body.width * f, height: e.body.height * f),
                     maxWidth: maxPaperWidth)
                .frame(minWidth: e.width * f, minHeight: e.height * f)
        }
    }
}

extension TagArt {
    /// Самая широкая бумага для бирки на гвозде hole (точка экрана): бумага встаёт по центру бирки
    /// и не должна вылезать за края экрана (8 pt поля).
    static func maxPaper(hole: CGPoint, tag: String, scale f: CGFloat, screenWidth: CGFloat, cap: CGFloat = 230) -> CGFloat {
        let e = UIArt.entry(tag)
        let h = e.anchor("hole")
        let cx = hole.x + (e.width / 2 - h.x) * f
        let room = 2 * min(cx - 8, screenWidth - cx - 8)
        return max(e.body.width * f, min(cap, room))
    }
}

/// Табличка (plaque) с живой надписью: растёт, если надпись по шкале не влезает даже при 85%.
enum Plaque {
    /// base — масштаб таблички по макету; share — доля ширины тела под надпись.
    static func scale(for lines: [String], role: TypeRole, base: CGFloat, k: CGFloat,
                      share: CGFloat = 0.8, cap: CGFloat = 1.6) -> CGFloat {
        let body = UIArt.entry("plaque").body.width * share * k
        let need = lines.map { TextFit.width($0, key: "YesevaOne", size: role.pt * TextFit.minScale) }.max() ?? 0
        return min(max(base, base * need / max(body * base, 1)), max(base, cap))
    }
}

/// Бирка из тянущейся бумаги: две строки по шкале, перенос до двух строк каждая.
struct TagPaper: View {
    let line1: String
    let line2: String
    let s1: CGFloat
    let s2: CGFloat
    let minSize: CGSize
    var maxWidth: CGFloat = 230

    var body: some View {
        let single = line2.trimmingCharacters(in: .whitespaces).isEmpty
        let need = max(TextFit.width(line1, key: "YesevaOne", size: s1),
                       single ? 0 : TextFit.width(line2, key: "Kurale", size: s2)) + 22
        let width = min(max(minSize.width, need), max(minSize.width, maxWidth))
        PaperBox {
            VStack(spacing: 0) {
                Text(line1)
                    .font(Ink.title(s1))
                    .foregroundStyle(Ink.brown)
                    .lineLimit(2).minimumScaleFactor(TextFit.minScale)
                    .fixedSize(horizontal: false, vertical: true)
                if !single {
                    Text(line2)
                        .font(Ink.label(s2))
                        .foregroundStyle(Ink.brown.opacity(0.85))
                        .lineLimit(2).minimumScaleFactor(TextFit.minScale)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.center)
            .frame(width: width - 20)
            .frame(minHeight: max(0, minSize.height - 12))
        }
        .fixedSize()
    }
}

/// Полноэкранный слой в координатах кадра макета (как сцена: aspectFill).
struct FrameScreen<Content: View>: View {
    var dim: Double = 0.62
    @ViewBuilder var content: (FrameMapper) -> Content

    var body: some View {
        GeometryReader { geo in
            let m = FrameMapper(size: geo.size)
            ZStack {
                // Мир приглушён: тёмная бирюза из палитры (style-guide §3).
                Color(red: 0.03, green: 0.09, blue: 0.10).opacity(dim)
                    .contentShape(Rectangle())
                content(m)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
    }
}

/// Деревянная стрелка-указатель с надписью («В путь», «Дальше») — кнопка.
/// Надпись по шкале .button; если не влезает даже при 85%, стрелка растёт от правого нижнего угла.
struct ArrowButton: View {
    let title: String
    let m: FrameMapper
    var right: Double = 1136
    var bottom: Double = 2420
    var flip = false
    let action: () -> Void

    var body: some View {
        let e = UIArt.entry("arrow")
        let b = e.body
        let size = TypeRole.button.pt
        let room = b.width * 0.62 * m.scale
        let need = TextFit.width(title, key: "YesevaOne", size: size * TextFit.minScale) + 4
        let grow = min(1.6, max(1, need / max(room, 1)))
        let k = m.scale * grow
        // Правый нижний угол предмета (без тени) — в (right, bottom) кадра.
        let corner = m.point(right, bottom)
        let center = CGPoint(x: corner.x - b.width * k / 2, y: corner.y - b.height * k / 2)
        Button(action: action) {
            ArtView(name: "arrow", k: k, flipX: flip) { e, f in
                let t = e.anchor("text")
                Text(title)
                    .font(Ink.title(size))
                    .foregroundStyle(Ink.chalk)
                    .shadow(color: .black.opacity(0.35), radius: 0, x: 0, y: 1.5)
                    .lineLimit(1).minimumScaleFactor(TextFit.minScale)
                    .frame(width: b.width * 0.62 * f)
                    .position(x: (flip ? e.width - t.x : t.x) * f, y: t.y * f)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .pinned(size: CGSize(width: e.width * k, height: e.height * k),
                anchor: CGPoint(x: e.bodyCenter.x * k, y: e.bodyCenter.y * k),
                at: center)
        .accessibilityLabel(title)
    }
}

/// Нажатие пластилина: чуть вдавить.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in
                if down { SoundPlayback.shared.effect("ui_wood_tap") }
            }
    }
}

/// Бумага (sheet / sheet_form / sheet_telegram / card_telegram) с текстом в области textTL…textBR.
struct PaperArt<Content: View>: View {
    let name: String
    let k: CGFloat
    var scale: CGFloat = 1
    @ViewBuilder var content: (CGSize) -> Content

    var body: some View {
        ArtView(name: name, k: k, scale: scale) { e, f in
            let tl = e.anchor("textTL"), br = e.anchor("textBR")
            let size = CGSize(width: (br.x - tl.x) * f, height: (br.y - tl.y) * f)
            content(size)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .position(x: (tl.x + br.x) / 2 * f, y: (tl.y + br.y) / 2 * f)
        }
    }
}
