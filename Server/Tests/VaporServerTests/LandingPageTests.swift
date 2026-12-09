@testable import VaporServer
import XCTVapor

final class LandingPageTests: XCTestCase {
    private var app: Application!

    override func setUp() async throws {
        try await super.setUp()
        app = try await TestHelpers.configureTestApp()
    }

    override func tearDown() async throws {
        try await TestHelpers.shutdownApp(app)
        try await super.tearDown()
    }

    func testRootReturnsBotsworthLandingPageWithoutServiceDetails() async throws {
        try await app.test(.GET, "/", afterResponse: { response async throws in
            XCTAssertEqual(response.status, .ok)
            XCTAssertEqual(response.headers.contentType?.type, "text")
            XCTAssertEqual(response.headers.contentType?.subType, "html")

            let html = response.body.getString(
                at: response.body.readerIndex,
                length: response.body.readableBytes
            )
            XCTAssertNotNil(html)
            XCTAssertTrue(html?.contains("<title>botsworth.ai</title>") == true)
            XCTAssertTrue(html?.contains("<main>botsworth.ai</main>") == true)

            let normalizedHTML = html?.lowercased() ?? ""
            for excludedTerm in ["auth", "endpoint", "docs", "health", "login"] {
                XCTAssertFalse(
                    normalizedHTML.contains(excludedTerm),
                    "Landing page should not mention \(excludedTerm)"
                )
            }
            for excludedElement in ["<a ", "<article", "<section", "<meta name=\"description\""] {
                XCTAssertFalse(
                    normalizedHTML.contains(excludedElement),
                    "Landing page should stay nearly blank"
                )
            }
        })
    }
}
