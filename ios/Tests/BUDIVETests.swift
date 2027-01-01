import Network
import XCTest
@testable import BUDIVE

final class CommandTests: XCTestCase {
    private func action(_ text: String) -> PCAction? {
        if case .act(let action) = CommandParser.parse(text) { return action }
        return nil
    }

    func testOpensSitesAndAppsInThreeLanguages() {
        for text in ["Open YouTube", "YouTube kholo", "BUDIVE, YouTube kholo.", "ਯੂਟਿਊਬ ਖੋਲ੍ਹੋ।", "यूट्यूब खोलो", "please open youtube"] {
            XCTAssertEqual(action(text)?.args["url"] as? String, "https://www.youtube.com", text)
        }
        XCTAssertEqual(action("Calculator kholo")?.args["app"] as? String, "Calculator")
        XCTAssertEqual(action("go to example.com/a")?.args["url"] as? String, "https://example.com/a")
    }

    func testTypingKeepsCapitalsAndEnter() {
        XCTAssertEqual(action("Type Hello World and bye")?.args["text"] as? String, "Hello World and bye")
        let enter = action("type Hi and press enter")
        XCTAssertEqual(enter?.args["text"] as? String, "Hi")
        XCTAssertEqual(enter?.args["press_enter"] as? Bool, true)
    }

    func testSearchIsEncoded() {
        XCTAssertEqual(action("Search AP & Karan on YouTube")?.args["url"] as? String,
                       "https://www.youtube.com/results?search_query=AP%20%26%20Karan")
    }

    func testStopAndMultiStep() {
        for text in ["stop", "Ruko.", "ਰੁਕੋ।"] {
            guard case .stop = CommandParser.parse(text) else { return XCTFail(text) }
        }
        XCTAssertNil(CommandParser.parse("open notepad and type hello"))
        XCTAssertNil(CommandParser.parse("book me a table"))
    }
}

final class AddressTests: XCTestCase {
    private let code = "ABCD-EFGH-2345-6789"

    func testAcceptsHomeAndTailscaleAddresses() throws {
        let pc = try PCAddress(address: " http://192.168.1.20:9000/ ", code: code.lowercased())
        XCTAssertEqual(pc.host, "192.168.1.20")
        XCTAssertEqual(pc.port, 9000)
        XCTAssertEqual(pc.code, "ABCDEFGH23456789")
        XCTAssertEqual(try PCAddress(address: "100.101.2.3", code: code).port, 8787)
    }

    func testRefusesPublicAddressesAndShortCodes() {
        for host in ["8.8.8.8", "example.com", "172.32.0.1", "192.168.1", "192.168.1.999"] {
            XCTAssertThrowsError(try PCAddress(address: host, code: code), host)
        }
        XCTAssertThrowsError(try PCAddress(address: "10.0.0.2", code: "1234"))
    }
}

final class AITests: XCTestCase {
    func testReadsBothReplyShapes() {
        XCTAssertEqual(CloudModel.text(from: ["content": [["type": "text", "text": "hi"]]]), "hi")
        XCTAssertEqual(CloudModel.text(from: ["choices": [["message": ["content": "hi"]]]]), "hi")
    }

    func testModelListKeepsChatModels() {
        XCTAssertEqual(CloudModel.chatModels(["models/gemini-a", "models/gemini-a-tts", "models/text-embedding"], provider: .gemini), ["gemini-a"])
        XCTAssertEqual(CloudModel.chatModels(["gpt-a", "whisper-1", "o9"], provider: .openai), ["gpt-a", "o9"])
    }
}

private final class FakePC: PCControlling {
    var calls: [String] = []
    var fails = false
    func call(_ tool: String, _ arguments: [String: Any]) async throws -> String {
        calls.append(arguments["tool"] as? String ?? tool)
        if tool == "desktop_act", fails { throw PCError.server("not found") }
        return "ok"
    }
}

private final class FakeModel: TextModel {
    var replies: [String]
    var prompts: [String] = []
    init(_ replies: [String]) { self.replies = replies }
    var screenLimit: Int { 1000 }
    func reply(system: String, turns: [ChatTurn]) async throws -> String {
        prompts.append(turns.last!.text)
        return replies.count > 1 ? replies.removeFirst() : replies[0]
    }
}

final class PlannerTests: XCTestCase {
    func testFindsJSONInsideProse() {
        let reply = "Sure!\n```json\n{\"tool\":\"type_text\",\"args\":{\"text\":\"a } \\\" {\"}}\n```"
        guard case .act(let action) = Planner.decide(reply) else { return XCTFail() }
        XCTAssertEqual(action.args["text"] as? String, "a } \" {")
        XCTAssertNil(Planner.decide("no json"))
    }

    func testBlocksToolsOutsideTheList() {
        XCTAssertNil(Planner.decide(#"{"tool":"read_file","args":{"path":"x"}}"#))
        XCTAssertNil(Planner.decide(#"{"tool":"clipboard_read"}"#))
    }

    func testRunsStepsThenFinishes() async throws {
        let pc = FakePC()
        let model = FakeModel([#"{"tool":"open_app","args":{"app":"Notepad"},"say":"Opening Notepad"}"#, #"{"done":"Notepad is open"}"#])
        var steps: [String] = []
        let answer = try await Planner(pc: pc, model: model).run(task: "x") { steps.append($0) }
        XCTAssertEqual(answer, "Notepad is open")
        XCTAssertEqual(steps, ["Opening Notepad"])
        XCTAssertEqual(pc.calls, ["desktop_observe", "open_app", "desktop_observe"])
    }

    func testReportsFailuresAndStopsAtTheLimit() async throws {
        let pc = FakePC()
        pc.fails = true
        let model = FakeModel([#"{"tool":"click","args":{"name":"A"}}"#])
        let answer = try await Planner(pc: pc, model: model).run(task: "x") { _ in }
        XCTAssertTrue(answer.contains("15 steps"))
        XCTAssertTrue(model.prompts[1].contains("That action failed: not found"))
    }
}

/// Runs the real client against a real socket that answers the way the PC server does.
final class WireTests: XCTestCase {
    private func serve(_ status: String, _ body: String) async throws -> (NWListener, UInt16, () -> String) {
        let listener = try NWListener(using: .tcp, on: .any)
        let box = Box()
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                box.text = String(data: data ?? Data(), encoding: .utf8) ?? ""
                let reply = "HTTP/1.1 \(status)\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
                connection.send(content: Data(reply.utf8), contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
            }
        }
        let ready = expectation(description: "listening")
        listener.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        listener.start(queue: .global())
        await fulfillment(of: [ready], timeout: 5)
        return (listener, listener.port!.rawValue, { box.text })
    }
    private final class Box: @unchecked Sendable { var text = "" }

    func testSendsTokenAndReadsReply() async throws {
        let (listener, port, seen) = try await serve("200 OK", #"{"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"Opened"}],"isError":false}}"#)
        defer { listener.cancel() }
        let pc = PCClient(address: try PCAddress(address: "127.0.0.1:\(port)", code: "ABCDEFGH23456789"))
        let text = try await pc.act(PCAction("open_app", ["app": "Calc"], label: ""))
        XCTAssertEqual(text, "Opened")
        XCTAssertTrue(seen().contains("Authorization: Bearer ABCDEFGH23456789"))
        XCTAssertTrue(seen().hasPrefix("POST /mcp HTTP/1.1"))
    }

    func testWrongCodeAndClosedPort() async throws {
        let (listener, port, _) = try await serve("401 Unauthorized", "{}")
        let pc = PCClient(address: try PCAddress(address: "127.0.0.1:\(port)", code: "ABCDEFGH23456789"))
        do { try await pc.stop(); XCTFail() } catch { XCTAssertEqual(error as? PCError, .wrongCode) }
        listener.cancel()
        let closed = PCClient(address: try PCAddress(address: "127.0.0.1:1", code: "ABCDEFGH23456789"))
        do { try await closed.stop(); XCTFail() } catch { XCTAssertEqual(error as? PCError, .unreachable) }
    }
}
