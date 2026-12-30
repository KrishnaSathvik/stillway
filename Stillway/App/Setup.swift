import Foundation
import StillwayKit
import UIKit

/// Starts the app. While testing it can also start in a certain state; none of that is in the app people get.
@MainActor enum Setup {
    static var offline = false
    static func studio() -> Studio {
        #if DEBUG
        let d = UserDefaults.standard
        func s(_ k: String) -> String? { d.string(forKey: k) }
        let root = s("swRoot").map { FileManager.default.temporaryDirectory.appendingPathComponent($0) } ?? Studio.home
        if d.bool(forKey: "swReset") { try? FileManager.default.removeItem(at: root) }
        if d.bool(forKey: "swStill") { UIView.setAnimationsEnabled(false) }
        Author.pretendHere = d.bool(forKey: "swWriter")
        Author.pretendMissing = d.bool(forKey: "swNoWriter")
        let keys = Keys(group: s("swRoot") == nil && s("swStandIn") == nil ? "com.krishnasathvik.stillway.keys" : "stillway.testing")
        if d.bool(forKey: "swReset") { for x in ServiceID.allCases { keys[x] = nil } }
        var services = Services()
        if let u = s("swStandIn") { services = Services(at: Addresses(standIn: u), wait: 0.3) }
        let studio = Studio(root: root, keys: keys, services: services)
        if d.bool(forKey: "swOffline") { offline = true; studio.online = false }
        Demo.prepare(studio, s("swDemo") ?? "", open: s("swOpen"))
        return studio
        #else
        return Studio(root: Studio.home)
        #endif
    }
}
