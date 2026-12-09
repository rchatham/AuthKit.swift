import XCTest
import AuthKit
import AuthKitTesting

final class AuthLogRedactorTests: XCTestCase {
    func testSensitiveNamesIgnoreCaseAndPunctuation() {
        for name in [
            "Authorization", "authorization", "Proxy-Authorization", "Cookie", "Set-Cookie", "X-API-Key",
            "password", "newPassword", "new_password", "current_password", "token", "access_token",
            "accessToken", "refresh_token", "X-Refresh-Token", "client_secret", "code", "jwt",
        ] {
            XCTAssertTrue(AuthLogRedactor.isSensitive(name: name), name)
        }
        for name in ["Content-Type", "Accept", "email", "username", "name", "expires_in", "id"] {
            XCTAssertFalse(AuthLogRedactor.isSensitive(name: name), name)
        }
    }

    func testHeadersRedactOnlySensitiveValues() {
        let redacted = AuthLogRedactor.headers([
            "Authorization": "Bearer header-marker",
            "cookie": "session=cookie-marker",
            "Content-Type": "application/json",
        ])

        XCTAssertEqual(redacted["Authorization"], AuthLogRedactor.placeholder)
        XCTAssertEqual(redacted["cookie"], AuthLogRedactor.placeholder)
        XCTAssertEqual(redacted["Content-Type"], "application/json")
    }

    func testURLRedactsUserInfoAndSensitiveQueryValues() throws {
        let url = try XCTUnwrap(URL(
            string: "https://user-marker:pass-marker@example.invalid/reset?token=query-marker&page=2#frag-marker"))

        let text = AuthLogRedactor.url(url)

        XCTAssertFalse(text.contains("user-marker"))
        XCTAssertFalse(text.contains("pass-marker"))
        XCTAssertFalse(text.contains("query-marker"))
        XCTAssertFalse(text.contains("frag-marker"))
        XCTAssertTrue(text.contains("example.invalid/reset"))
        XCTAssertTrue(text.contains("page=2"))
        XCTAssertEqual(AuthLogRedactor.url(nil), "<no url>")
    }

    func testBodyRedactsSensitiveJSONKeysAtAnyDepth() {
        let body = Data(#"""
        {"email":"kept@example.com","password":"password-marker",
         "data":{"access_token":"access-marker","items":[{"refreshToken":"refresh-marker","n":1}]}}
        """#.utf8)

        let text = AuthLogRedactor.body(body)

        for marker in ["password-marker", "access-marker", "refresh-marker"] {
            XCTAssertFalse(text.contains(marker), marker)
        }
        XCTAssertTrue(text.contains("kept@example.com"))
        XCTAssertTrue(text.contains(AuthLogRedactor.placeholder))
    }

    func testBodyNeverPrintsNonJSONOrFragments() {
        let form = Data("username=u&password=form-marker".utf8)
        let fragment = Data(#""fragment-marker""#.utf8)

        XCTAssertEqual(AuthLogRedactor.body(form), "<\(form.count) bytes, not JSON>")
        XCTAssertEqual(AuthLogRedactor.body(fragment), "<\(fragment.count) bytes, JSON fragment>")
        XCTAssertEqual(AuthLogRedactor.body(nil), "<empty>")
        XCTAssertEqual(AuthLogRedactor.body(Data()), "<empty>")
    }

    func testBodyIsCutToLimit() {
        let long = Data(#"{"note":"\#(String(repeating: "x", count: 900))"}"#.utf8)

        let text = AuthLogRedactor.body(long, limit: 50)

        XCTAssertTrue(text.hasSuffix("... (\(long.count) bytes total)"))
        XCTAssertLessThan(text.count, 100)
    }

    func testDebugNetworkLoggerRedactsRequestAndResponse() throws {
        let recorder = RecordingAuthLogger()
        let logger = DebugNetworkLogger(logger: recorder)
        let url = try XCTUnwrap(URL(string: "https://example.invalid/auth/login?code=query-marker"))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer header-marker", forHTTPHeaderField: "Authorization")
        request.httpBody = Data(#"{"username":"u","password":"password-marker"}"#.utf8)
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))

        logger.logRequest(request)
        logger.logResponse(response, data: Data(#"{"access_token":"access-marker"}"#.utf8), error: nil)

        let transcript = recorder.transcript
        for marker in ["query-marker", "header-marker", "password-marker", "access-marker"] {
            XCTAssertFalse(transcript.contains(marker), marker)
        }
        #if DEBUG
        XCTAssertTrue(transcript.contains("POST https://example.invalid/auth/login"))
        XCTAssertEqual(recorder.entries.map(\.category), ["network", "network"])
        #endif
    }

    func testLoggingInspectorRedactsVerboseOutput() async throws {
        let lines = LockedLines()
        let inspector = LoggingInspector(level: .verbose) { lines.append($0) }
        let url = try XCTUnwrap(URL(string: "https://example.invalid/me?token=query-marker"))
        var request = URLRequest(url: url)
        request.setValue("Bearer header-marker", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(#"{"password":"password-marker"}"#.utf8)
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))

        _ = await inspector.willSend(request)
        await inspector.didReceive(
            response: response, data: Data(#"{"refresh_token":"refresh-marker","ok":true}"#.utf8),
            for: request, duration: 0.1)

        let transcript = lines.joined
        for marker in ["query-marker", "header-marker", "password-marker", "refresh-marker"] {
            XCTAssertFalse(transcript.contains(marker), marker)
        }
        XCTAssertTrue(transcript.contains("application/json"))
        XCTAssertTrue(transcript.contains("\"ok\":true"))
    }
}

private final class LockedLines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func append(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        lines.append(line)
    }

    var joined: String {
        lock.lock()
        defer { lock.unlock() }
        return lines.joined(separator: "\n")
    }
}
