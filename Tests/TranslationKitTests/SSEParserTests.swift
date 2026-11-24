import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("SSE parser")
struct SSEParserTests {
    @Test("parses text, usage and DONE")
    func parsesTextUsageAndDone() throws {
        var parser = SSEParser()
        let usageJSON = #"{"choices":[],"usage":{"prompt_tokens":7,"completion_tokens":2}}"#
        let payload = Data("""
        data: {"choices":[{"delta":{"content":"Hel"}}]}

        data: {"choices":[{"delta":{"content":"lo"}}]}

        data: \(usageJSON)

        data: [DONE]

        """.utf8)

        var events = try parser.consume(payload)
        events += try parser.finish()

        #expect(events == [
            .text("Hel"),
            .text("lo"),
            .usage(Usage(inputTokens: 7, outputTokens: 2)),
            .done
        ])
    }

    @Test("handles UTF-8 split across every byte boundary")
    func handlesSplitUTF8() throws {
        let data = Fixtures.sseData(chunks: ["你好", "，世界"])
        var parser = SSEParser()
        var events: [SSEEvent] = []
        for byte in data {
            events += try parser.consume(Data([byte]))
        }
        events += try parser.finish()
        let text = events.compactMap { event -> String? in
            if case let .text(value) = event { return value }
            return nil
        }.joined()
        #expect(text == "你好，世界")
        #expect(events.contains(.done))
    }

    @Test("handles CRLF")
    func handlesCRLF() throws {
        var parser = SSEParser()
        let events = try parser.consume(Fixtures.sseData(chunks: ["A", "B"], crlf: true))
            + parser.finish()
        #expect(events.contains(.text("A")))
        #expect(events.contains(.text("B")))
        #expect(events.contains(.done))
    }

    @Test("handles multiline data fields")
    func handlesMultilineData() throws {
        let raw = """
        data: {"choices":[{"delta":
        data: {"content":"A"}}]}

        data: [DONE]

        """
        var parser = SSEParser()
        let events = try parser.consume(Data(raw.utf8)) + parser.finish()
        #expect(events.contains(.text("A")))
        #expect(events.contains(.done))
    }

    @Test("malformed events are ignored safely")
    func malformedEvent() throws {
        var parser = SSEParser()
        let events = try parser.consume(Data("data: not-json\n\ndata: [DONE]\n\n".utf8))
            + parser.finish()
        #expect(events.contains(.malformed))
        #expect(events.contains(.done))
    }

    @Test("finishes buffered data without a trailing blank line")
    func finishesBufferedData() throws {
        let raw = #"data: {"choices":[{"delta":{"content":"tail"}}]}"#
        var parser = SSEParser()
        let first = try parser.consume(Data(raw.utf8))
        let final = try parser.finish()
        #expect(first.isEmpty)
        #expect(final.contains(.text("tail")))
    }
}