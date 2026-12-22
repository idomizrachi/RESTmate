import XCTest

@testable import RESTmate

final class BuilderTests: XCTestCase {
  func testEncodedURLAndBody() throws {
    var d = Draft()
    d.origin = "https://example.com:8443"
    d.path = "/v1/items?tag=a%2Fb"
    d.method = "POST"
    d.mode = "JSON"
    d.text = "{\"hello\":\"שלום\"}"
    let p = try Builder.prepare(d)
    XCTAssertEqual(p.request.url?.absoluteString, "https://example.com:8443/v1/items?tag=a%2Fb")
    XCTAssertEqual(p.request.httpBody, Data(d.text.utf8))
  }
  func testValidationAndGETBody() throws {
    var d = Draft()
    d.path = "//evil.test/"
    XCTAssertThrowsError(try Builder.prepare(d))
    d.path = "/"
    d.mode = "JSON"
    d.text = "bad"
    d.method = "POST"
    XCTAssertThrowsError(try Builder.prepare(d))
    d.method = "GET"
    XCTAssertNil(try Builder.prepare(d).request.httpBody)
    d.headers = [Header(name: "Bad\nName", value: "value")]
    XCTAssertThrowsError(try Builder.prepare(d))
  }
  func testContentTypeAndRedaction() throws {
    var d = Draft()
    d.method = "POST"
    d.mode = "Text"
    d.headers = [
      Header(name: "content-type", value: "custom"), Header(name: "Authorization", value: "secret"),
    ]
    let p = try Builder.prepare(d)
    XCTAssertEqual(p.request.value(forHTTPHeaderField: "Content-Type"), "custom")
    XCTAssertFalse(p.snapshot.contains("secret"))
  }
}
