import XCTest
@testable import PostmanLogic

final class Chapter5FixesTests: XCTestCase {
    private let lengths = [20000, 25000, 30000, 45000, 45000]
    private let starts = [0, 20000, 45000, 75000, 120000]

    private func story(_ chapter: Int) throws -> StoryConfig {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("Postman/GameAssets/Data/chapter\(chapter)_story.json")
        return try JSONDecoder().decode(StoryConfig.self, from: Data(contentsOf: url))
    }

    // MARK: F1

    func testChapter5FinishesPastTheMapCeiling() throws {
        let events = Dictionary(uniqueKeysWithValues: try story(5).events.map { ($0.id, $0.step) })
        let finale = ["e_open", "s_titles", "finale"]
        let cases: [(anchor: Int, total: Int)] = [
            (130000, 175000), // старый сейв, total 130000, потом дошли ногами
            (170000, 215000), // первый запуск уже за концом карты
            (120983, 165983), // новая установка, шаг 337
            (139972, 184972), // шаг 4999
            (120000, 165000),
        ]
        for item in cases {
            let local = ChapterAnchor.localSteps(total: item.total, anchor: item.anchor, length: 45000)
            XCTAssertEqual(local, 45000, "anchor \(item.anchor) total \(item.total)")
            for id in finale {
                XCTAssertLessThanOrEqual(try XCTUnwrap(events[id]), local, id)
            }
        }
        // Потолок карты больше не держит главу на 35000 из 45000.
        XCTAssertEqual(ChapterAnchor.localSteps(total: 165000, anchor: 130000, length: 45000), 35000)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 170000, anchor: 170000, length: 45000), 0)
    }

    func testResolveIndexDoesNotStopAtTheMapEnd() {
        let anchors: [Int?] = [0, 20000, 45000, 75000, 130000]
        let stillWalking = ChapterAnchor.resolveIndex(
            startSteps: starts, lengths: lengths, anchors: anchors, total: 160000, forced: nil)
        XCTAssertEqual(stillWalking, 4)
        let finished = ChapterAnchor.resolveIndex(
            startSteps: starts, lengths: lengths, anchors: anchors, total: 175000, forced: nil)
        XCTAssertEqual(finished, 4)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 175000, anchor: 130000, length: 45000), 45000)
    }

    // MARK: F2

    func testOvershootCarriesAndDoesNotSkipTheNextChapter() throws {
        let anchor = ChapterAnchor.anchorForNewChapter(
            chapterIndex: 4, total: 121500,
            priorFinished: false, priorSeen: 40000,
            priorAnchor: 75000, priorLength: 45000)
        XCTAssertEqual(anchor, 120000)
        let local = ChapterAnchor.localSteps(total: 121500, anchor: anchor, length: 45000)
        XCTAssertEqual(local, 1500)
        let reached = try story(5).events.filter { $0.step <= local }
        XCTAssertFalse(reached.isEmpty)
        XCTAssertTrue(reached.contains { $0.id == "p_env" })
        XCTAssertTrue(reached.contains { $0.id == "p_l1" })
        XCTAssertFalse(reached.contains { $0.id == "e_open" })
        // Если прочитать finished уже после update(length), перенос умирает: якорь = total, локально 0.
        let lost = ChapterAnchor.anchorForNewChapter(
            chapterIndex: 4, total: 121500,
            priorFinished: true, priorSeen: 45000,
            priorAnchor: 75000, priorLength: 45000)
        XCTAssertEqual(lost, 121500)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 121500, anchor: lost, length: 45000), 0)
    }

    func testLegacySaveOpensChapter5AtZero() {
        // Гл.4 закончена в 1.2, якоря не было (мигрирует в startStep 75000), total 130000.
        let finished = ChapterAnchor.anchorForNewChapter(
            chapterIndex: 4, total: 130000,
            priorFinished: true, priorSeen: nil,
            priorAnchor: 75000, priorLength: 45000)
        XCTAssertEqual(finished, 130000)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 130000, anchor: finished, length: 45000), 0)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 130400, anchor: finished, length: 45000), 400)

        // Только что дошли ровно до конца: гл.5 с нуля, следующие 700 шагов уже её.
        let just = ChapterAnchor.anchorForNewChapter(
            chapterIndex: 4, total: 120000,
            priorFinished: false, priorSeen: 44000,
            priorAnchor: 75000, priorLength: 45000)
        XCTAssertEqual(just, 120000)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 120000, anchor: just, length: 45000), 0)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 120700, anchor: just, length: 45000), 700)

        // Конец уже видели и ждали: шаги ожидания не переносятся.
        let waited = ChapterAnchor.anchorForNewChapter(
            chapterIndex: 4, total: 121500,
            priorFinished: false, priorSeen: 45000,
            priorAnchor: 75000, priorLength: 45000)
        XCTAssertEqual(waited, 121500)
        XCTAssertEqual(ChapterAnchor.localSteps(total: 121500, anchor: waited, length: 45000), 0)
    }

    func testUnreadyReadingDoesNotLockTheAnchor() {
        XCTAssertFalse(ChapterAnchor.deferNewChapterAnchor(
            fakeMode: true, healthSteps: nil, ledgerSteps: nil, fallbackPasses: 1))
        XCTAssertFalse(ChapterAnchor.deferNewChapterAnchor(
            fakeMode: false, healthSteps: 180000, ledgerSteps: nil, fallbackPasses: 1))
        XCTAssertFalse(ChapterAnchor.deferNewChapterAnchor(
            fakeMode: false, healthSteps: nil, ledgerSteps: 130000, fallbackPasses: 1))
        // Первое запасное чтение, в том числе «Здоровье» отдало 0.
        XCTAssertTrue(ChapterAnchor.deferNewChapterAnchor(
            fakeMode: false, healthSteps: nil, ledgerSteps: nil, fallbackPasses: 1))
        XCTAssertTrue(ChapterAnchor.deferNewChapterAnchor(
            fakeMode: false, healthSteps: 0, ledgerSteps: 0, fallbackPasses: 1))
        // Второе такое чтение — запасной источник единственный, главу можно открыть.
        XCTAssertFalse(ChapterAnchor.deferNewChapterAnchor(
            fakeMode: false, healthSteps: 0, ledgerSteps: 0, fallbackPasses: 2))
    }

    // MARK: Пороги находок

    func testFindTierThresholds() {
        XCTAssertEqual(FindScore.tier(count: 0, total: 26, secrets2: false), "low")
        XCTAssertEqual(FindScore.tier(count: 8, total: 26, secrets2: false), "low")
        XCTAssertEqual(FindScore.tier(count: 9, total: 26, secrets2: false), "mid")
        XCTAssertEqual(FindScore.tier(count: 17, total: 26, secrets2: false), "mid")
        XCTAssertEqual(FindScore.tier(count: 18, total: 26, secrets2: false), "high")
        XCTAssertEqual(FindScore.tier(count: 26, total: 26, secrets2: false), "high")
        XCTAssertEqual(FindScore.tier(count: 22, total: 26, secrets2: true), "mid")
        XCTAssertEqual(FindScore.tier(count: 9, total: 26, secrets2: true), "low")
        XCTAssertEqual(FindScore.tier(count: 8, total: 26, secrets2: true), "low")
        XCTAssertEqual(FindScore.tier(count: 18, total: 26, secrets2: true), "mid")
    }

    // MARK: F5

    func testResidentSinkDecodesFromEveryChapter() throws {
        let absent = try story(1).residents.first { $0.id == "kuzma" }
        XCTAssertNil(absent?.sink)
        let ch2 = try story(2).residents
        XCTAssertTrue(ch2.allSatisfy { $0.sink == nil })

        let ch3 = try story(3)
        func sink(_ id: String, in story: StoryConfig) -> Double? {
            story.residents.first { $0.id == id }?.sink
        }
        XCTAssertNotNil(ch3.residents.first { $0.id == "fedya" })
        XCTAssertNil(sink("fedya", in: ch3))
        XCTAssertEqual(sink("nyura", in: ch3), 0)
        XCTAssertEqual(sink("semyon", in: ch3), 0)
        XCTAssertEqual(sink("grisha", in: ch3), 13)
        XCTAssertEqual(sink("petka", in: ch3), 0)

        let ch4 = try story(4).residents
        XCTAssertEqual(ch4.map(\.id), ["kolya", "pavel", "nyura_stvor", "agnia_stvor"])
        XCTAssertTrue(ch4.allSatisfy { $0.sink == 0 })

        let ch5 = try story(5)
        XCTAssertEqual(sink("semyon_post", in: ch5), 0)
        XCTAssertEqual(sink("agnia_kray", in: ch5), 0)
    }

    // MARK: F4

    func testTwoAndThreeNailsDoNotMove() {
        let fold = OptionNail.visibleY(screenWidth: 690, screenHeight: 829)
        XCTAssertEqual(OptionNail.point(index: 0, count: 2, visibleMinY: fold.min, visibleMaxY: fold.max).y, 1760)
        XCTAssertEqual(OptionNail.point(index: 1, count: 2).x, 560)
        XCTAssertEqual(OptionNail.point(index: 1, count: 2).y, 1960)
        XCTAssertEqual(OptionNail.point(index: 0, count: 3).y, 1660)
        XCTAssertEqual(OptionNail.point(index: 1, count: 3).y, 1860)
        XCTAssertEqual(OptionNail.point(index: 2, count: 3).y, 2060)
        XCTAssertEqual(OptionNail.point(index: 2, count: 3).x, OptionNail.leftX)
    }

    func testFiveNailsDoNotOverlapOnSmallPhoneOrUnfoldedFold() {
        let screens = [(375.0, 667.0), (320.0, 568.0), (690.0, 829.0), (393.0, 852.0)]
        for screen in screens {
            let band = OptionNail.visibleY(screenWidth: screen.0, screenHeight: screen.1)
            var boxes: [(x: Double, y: Double, w: Double, h: Double)] = []
            for index in 0..<5 {
                let nail = OptionNail.point(index: index, count: 5, visibleMinY: band.min, visibleMaxY: band.max)
                let box = (x: nail.x - OptionNail.bodyLeft, y: nail.y - OptionNail.above,
                           w: OptionNail.bodyLeft + OptionNail.bodyRight, h: OptionNail.above + OptionNail.below)
                XCTAssertGreaterThanOrEqual(box.y, band.min, "screen \(screen)")
                XCTAssertLessThanOrEqual(box.y + box.h, band.max, "screen \(screen)")
                boxes.append(box)
            }
            for i in 0..<boxes.count {
                for j in (i + 1)..<boxes.count {
                    XCTAssertFalse(overlaps(boxes[i], boxes[j]), "overlap \(i) \(j) on \(screen)")
                }
            }
            let left = [0, 2, 4].map { OptionNail.point(index: $0, count: 5, visibleMinY: band.min, visibleMaxY: band.max).y }
            XCTAssertGreaterThanOrEqual(left[1] - left[0], OptionNail.pitch - 0.1)
            XCTAssertGreaterThanOrEqual(left[2] - left[1], OptionNail.above + OptionNail.below + 40)
        }
    }

    private func overlaps(_ a: (x: Double, y: Double, w: Double, h: Double),
                          _ b: (x: Double, y: Double, w: Double, h: Double)) -> Bool {
        a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
    }
}
