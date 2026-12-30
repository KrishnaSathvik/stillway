import Foundation
import Testing
@testable import StillwayKit
@Test func empty() { #expect(Timing(Film(title: "a", origin: .idea)).length == 0) }
