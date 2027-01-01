import XCTest
@testable import BUDIVE

final class GeminiTests: XCTestCase {
    func testReadsAnswers() {
        XCTAssertEqual(Gemini.text(from: ["choices": [["message": ["content": " hi\n"]]]]), "hi")
        XCTAssertNil(Gemini.text(from: ["choices": [["message": ["content": ""]]]]))
        XCTAssertNil(Gemini.text(from: [:]))
    }

    func testKeepsOnlyFreeModelsInOrder() {
        XCTAssertEqual(Gemini.free(in: ["models/gemini-4-argon", "models/gemini-3.5-flash-lite", "gemini-3.8-flash", "models/gemini-3.8-flash-tts"]),
                       ["gemini-3.8-flash", "gemini-3.5-flash-lite"])
    }

    func testExplainsErrors() {
        let wrongKey = Data(#"[{"error":{"code":400,"message":"API key not valid. Please pass a valid API key."}}]"#.utf8)
        XCTAssertEqual(Gemini.error(status: 400, body: wrongKey), .badKey)
        XCTAssertEqual(Gemini.error(status: 429, body: Data()), .limit)
        XCTAssertEqual(Gemini.error(status: 400, body: Data(#"{"error":{"message":"Too long"}}"#.utf8)), .http(400, "Too long"))
    }

    func testTriesAnotherModelOnlyWhenItHelps() {
        for error in [AIError.limit, .empty, .http(404, ""), .http(503, "")] { XCTAssertTrue(Gemini.canTryAnother(after: error)) }
        for error in [AIError.badKey, .offline, .http(400, "")] { XCTAssertFalse(Gemini.canTryAnother(after: error)) }
    }

    @MainActor func testChosenModelGoesFirst() {
        XCTAssertEqual(AppModel.order(chosen: "b", available: ["a", "b", "c"]), ["b", "a", "c"])
        XCTAssertEqual(AppModel.order(chosen: "gone", available: ["a", "b"]), ["a", "b"])
        XCTAssertEqual(AppModel.opening([ChatTurn(.assistant, "x"), ChatTurn(.user, "y")]), [ChatTurn(.user, "y")])
    }

    /// Talks to Google for real: a made-up key has to come back as a wrong key, for both requests the app makes.
    func testGoogleRefusesAMadeUpKey() async {
        let gemini = Gemini(key: "not-a-real-key")
        do { _ = try await gemini.models(); XCTFail("accepted") } catch { XCTAssertEqual(error as? AIError, .badKey) }
        do {
            _ = try await gemini.reply(system: "x", turns: [ChatTurn(.user, "hi")], models: Gemini.freeModels)
            XCTFail("accepted")
        } catch { XCTAssertEqual(error as? AIError, .badKey) }
    }
}
