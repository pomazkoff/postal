import Foundation
import CoreGraphics

// MARK: - world.json (GameAssets/Data/world.json)
// Все координаты — px дизайна кадра 1170×2532, ось Y сверху вниз (как в макетах и compose_places.py).
// Перевод в координаты SpriteKit (Y снизу вверх) делает WorldGeometry.

struct WorldConfig: Decodable {
    let game: GameConfig
    let layers: LayersConfig
    let chapters: [ChapterConfig]
}

struct GameConfig: Decodable {
    let totalSteps: Int
    let pixelsPerStep: Double
    let designWidth: Double
    let designHeight: Double
    let roadLineY: Double
    let postman: PostmanConfig
    let camera: CameraConfig
    let walking: WalkingConfig
}

struct PostmanConfig: Decodable {
    /// Высота героя в px дизайна (430 из 2532).
    let height: Double
    /// Насколько стопы ниже линии дороги (style-guide: GY−PH+30).
    let feetBelowRoad: Double
    /// Позиция героя по ширине экрана (0…1) при «следящей» камере.
    let screenX: Double
    /// Кадр цикла, который показывается в покое (0…7).
    let idleFrame: Int
    /// Высота силуэта в px исходника рига (для масштаба).
    let rigSourceHeight: Double
    /// X-координата центра героя в исходнике рига.
    let rigCenterX: Double
    /// "reference" — джиттер как в rig_walk.py (random.seed(4)), "random" — новый на каждом цикле.
    let jitter: String
}

struct CameraConfig: Decodable {
    let snapBackDelay: Double
    let snapBackRate: Double
    let leftMarginSteps: Double
}

struct WalkingConfig: Decodable {
    /// Скорость ходьбы, px дизайна в секунду.
    let speed: Double
    /// Если догонять дольше — скорость увеличивается, чтобы уложиться в это время.
    let maxCatchUpSeconds: Double
    /// Если отставание больше — герой «переносится» ближе к цели.
    let teleportGapSteps: Int
    let teleportLandBeforeSteps: Int
}

struct LayersConfig: Decodable {
    let sky: SkyConfig
    let far: TiledLayerConfig
    let mid: TiledLayerConfig
    let mainParallax: Double
    let undergroundParallax: Double
    let foregroundParallax: Double
}

struct SkyConfig: Decodable {
    let topColor: String
    let bottomColor: String
    /// Optional stops for chapters whose sky shifts over the walk (гл. 4).
    let duskTopColor: String?
    let duskBottomColor: String?
    let nightTopColor: String?
    let nightBottomColor: String?
    /// Небо по шагам главы (гл. 5): цвета между соседними точками смешиваются линейно.
    let stops: [SkyStop]?
}

struct SkyStop: Decodable {
    let step: Int
    let top: String
    let bottom: String
}

struct TiledLayerConfig: Decodable {
    let parallax: Double
    let image: String
    /// Верх слоя (Y сверху) в px дизайна.
    let top: Double
    let height: Double
    let brightness: Double?
    let fadeTopFraction: Double?
    let pixelSize: [Double]
}

enum LayerKind: String, Decodable {
    case far, mid, main, underground, foreground
}

struct ChapterConfig: Decodable {
    let id: Int
    let title: String
    let startStep: Int
    let lengthSteps: Int
    let assetsFolder: String
    let settlements: [Settlement]
    let props: [PropConfig]
    let underground: UndergroundConfig
    let quests: [QuestConfig]
    let rawClayAfterStep: Int?
    /// Дневное небо этой главы. Нет поля — общее небо из layers.sky.
    let sky: SkyConfig?

    var endStep: Int { startStep + lengthSteps }
}

struct Settlement: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let nameGenitive: String
    let fullName: String
    /// Шаг от начала главы.
    let step: Int
}

struct PropConfig: Decodable {
    /// Путь внутри папки главы без .png, напр. "places/place_pochta_main".
    let image: String
    let layer: LayerKind
    /// Шаг-якорь (обычно шаг поселения).
    let step: Int
    /// Смещение левого края от центра почтальона, стоящего на шаге `step`.
    let dx: Double
    /// Высота в px дизайна (ширина — по пропорции pixelSize).
    let height: Double
    /// На сколько px опустить основание ниже линии дороги (style-guide: +40).
    let sink: Double?
    let z: Double?
    let pixelSize: [Double]
}

struct UndergroundConfig: Decodable {
    let neutralTile: String
    /// Верх полосы разреза (Y сверху).
    let top: Double
    let scale: Double
    let tilePixelSize: [Double]
    /// Промежуток меньше этой доли тайла не заполняется — модуль придвигается вплотную.
    let minGapFraction: Double
    let modules: [UndergroundModule]
}

struct UndergroundModule: Decodable {
    let image: String
    let step: Int
    /// Смещение ЦЕНТРА модуля от центра почтальона на шаге `step`.
    let dx: Double
}

struct QuestConfig: Decodable {
    /// Квест активен, пока пройдено меньше этого числа шагов (в рамках главы).
    let untilStep: Int
    let telegram: String
    let lettersInBag: Int
}

// MARK: - Loading

enum WorldConfigLoader {
    static let assetsFolder = "GameAssets"

    static var assetsRoot: URL {
        (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent(assetsFolder, isDirectory: true)
    }

    static func load() -> WorldConfig {
        let url = assetsRoot.appendingPathComponent("Data/world.json")
        do {
            return try JSONDecoder().decode(WorldConfig.self, from: ContentLocalizer.data(at: url, kind: .world))
        } catch {
            fatalError("Не удалось загрузить \(url.lastPathComponent): \(error)")
        }
    }
}

// MARK: - Geometry helpers

/// Перевод шагов и координат дизайна в координаты сцены SpriteKit.
struct WorldGeometry {
    let game: GameConfig

    var sceneSize: CGSize { CGSize(width: game.designWidth, height: game.designHeight) }

    /// Y сверху (дизайн) → Y снизу (SpriteKit).
    func sceneY(fromTop y: Double) -> CGFloat { CGFloat(game.designHeight - y) }

    var roadY: CGFloat { sceneY(fromTop: game.roadLineY) }

    /// Центр почтальона по X для шага главы.
    func x(forStep step: Double) -> CGFloat { CGFloat(step * game.pixelsPerStep) }

    func step(forX x: CGFloat) -> Double { Double(x) / game.pixelsPerStep }

    /// Смещение камеры относительно героя, чтобы герой стоял на screenX ширины экрана.
    var cameraLead: CGFloat { CGFloat((0.5 - game.postman.screenX) * game.designWidth) }

    func cameraX(forStep step: Double) -> CGFloat { x(forStep: step) + cameraLead }
}

extension StoryConfig {
    static func load() -> StoryConfig { load(chapter: 1) }

    /// chapter 1 → chapter1_story.json, 2 → chapter2_story.json. Нет файла — fatal для 1, для >1 пробуем 1.
    static func load(chapter: Int) -> StoryConfig {
        let name = "chapter\(chapter)_story.json"
        let url = WorldConfigLoader.assetsRoot.appendingPathComponent("Data/\(name)")
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                return try JSONDecoder().decode(StoryConfig.self, from: ContentLocalizer.data(at: url, kind: .story))
            } catch {
                fatalError("Не удалось загрузить \(name): \(error)")
            }
        }
        if chapter != 1 {
            return load(chapter: 1)
        }
        fatalError("Нет Data/chapter1_story.json")
    }
}

/// Только открытые бытовые сведения: без авторских тайн и будущих сюжетных реплик.
/// Отдельный JSON копируется в бандл вместе с папкой GameAssets.
struct ResidentLore: Decodable {
    let title: String
    let lines: [String]

    var text: String { lines.joined(separator: "\n") }

    private static var cached: [String: ResidentLore]?

    private static func loadEntries() -> [String: ResidentLore] {
        let url = WorldConfigLoader.assetsRoot.appendingPathComponent("Data/resident_lore.json")
        do {
            return try JSONDecoder().decode([String: ResidentLore].self, from: ContentLocalizer.data(at: url, kind: .lore))
        } catch {
            #if DEBUG
            print("ResidentLore: не удалось загрузить resident_lore.json: \(error)")
            #endif
            return [:]
        }
    }

    static func invalidate() { cached = nil }

    static func entry(for id: String, fallbackTitle: String) -> ResidentLore {
        if cached == nil { cached = loadEntries() }
        return cached?[id] ?? ResidentLore(title: fallbackTitle, lines: [L10n.text("lore.empty")])
    }
}
