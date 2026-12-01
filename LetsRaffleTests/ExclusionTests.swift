import XCTest
@testable import Lets_Raffle

final class ExclusionMathTests: XCTestCase {
    func testThreePeopleWithAPairIsImpossible() {
        XCTAssertTrue(ExclusionMath.isPossible(count: 3, pairs: []))
        XCTAssertFalse(ExclusionMath.isPossible(count: 3, pairs: [(0, 1)]))
    }

    func testTwoCouplesAmongFourIsPossible() {
        XCTAssertTrue(ExclusionMath.isPossible(count: 4, pairs: [(0, 1), (2, 3)]))
    }

    func testSomeoneKeptApartFromEveryoneIsImpossible() {
        XCTAssertFalse(ExclusionMath.isPossible(count: 4, pairs: [(0, 1), (0, 2), (0, 3)]))
    }
}

@MainActor
final class ManualDrawExclusionTests: XCTestCase {
    private func model(_ names: [String]) -> ManualDrawModel {
        let model = ManualDrawModel()
        for name in names { model.upsert(ParticipantInput(firstName: name, lastName: "X", email: "\(name.lowercased())@test.com")) }
        return model
    }

    func testPairsAreSentAsIndexes() {
        let model = model(["Ali", "Bora", "Cem", "Deniz"])
        let p = model.participants
        model.addExclusion(p[3].id, p[2].id)
        model.addExclusion(p[2].id, p[3].id) // same pair, ignored
        model.addExclusion(p[0].id, p[1].id)
        let request = model.makeRequest(language: .tr)
        XCTAssertEqual(Set(request.exclusions.map { Set($0) }), [Set([2, 3]), Set([0, 1])])
        XCTAssertTrue(model.canRun)
    }

    func testImpossiblePairsBlockTheDraw() {
        let model = model(["Ali", "Bora", "Cem"])
        model.addExclusion(model.participants[0].id, model.participants[1].id)
        XCTAssertFalse(model.exclusionsFeasible)
        XCTAssertFalse(model.canRun)
    }

    func testRemovingSomeoneDropsTheirPairs() {
        let model = model(["Ali", "Bora", "Cem", "Deniz"])
        model.addExclusion(model.participants[0].id, model.participants[1].id)
        model.remove(model.participants[1].id)
        XCTAssertTrue(model.activeExclusions.isEmpty)
        XCTAssertTrue(model.makeRequest(language: .tr).exclusions.isEmpty)
    }

    func testDetailDecodesWithAndWithoutPairs() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let base = #""id":1,"drawType":"dynamic","status":"active","inviteCode":"x","requireAddress":false,"requirePhone":false,"drawDate":null,"createdAt":"2026-12-01T10:00:00Z","language":"TR","participants":[]"#
        let old = try decoder.decode(DrawDetail.self, from: Data("{\(base)}".utf8))
        XCTAssertNil(old.exclusions)
        let new = try decoder.decode(DrawDetail.self, from: Data("{\(base),\"exclusions\":[{\"id\":4,\"participantIds\":[1,2]}],\"exclusionsFeasible\":false}".utf8))
        XCTAssertEqual(new.exclusions, [DrawExclusion(id: 4, participantIds: [1, 2])])
        XCTAssertEqual(new.exclusionsFeasible, false)
    }
}
