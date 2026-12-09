import XCTest
import AuthKit

final class IsolatedSessionTests: XCTestCase {
    func testIsolatedConfigurationSharesNoAmbientState() {
        let configuration = URLSessionConfiguration.authKitIsolated()

        XCTAssertNil(configuration.urlCache)
        XCTAssertNil(configuration.urlCredentialStorage)
        XCTAssertNil(configuration.httpCookieStorage)
        XCTAssertFalse(configuration.httpShouldSetCookies)
        XCTAssertEqual(configuration.httpCookieAcceptPolicy, .never)
        XCTAssertEqual(configuration.requestCachePolicy, .reloadIgnoringLocalCacheData)
    }

    func testIsolatedConfigurationIsFreshEachCall() {
        let first = URLSessionConfiguration.authKitIsolated()
        let second = URLSessionConfiguration.authKitIsolated()
        XCTAssertFalse(first === second)

        first.httpAdditionalHeaders = ["X-Leak": "1"]
        XCTAssertNil(second.httpAdditionalHeaders?["X-Leak"])
    }

    func testIsolatedClientCanBeCreated() {
        _ = URLSessionNetworkClient.isolated()
    }
}
