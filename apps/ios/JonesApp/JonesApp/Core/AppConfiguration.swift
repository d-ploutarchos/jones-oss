import Foundation

/// Loads runtime configuration from Config.plist or environment variables
struct AppConfiguration {
    let convexURL: String
    let clerkPublishableKey: String

    static let shared = AppConfiguration()

    init(bundle: Bundle = .main, processInfo: ProcessInfo = .processInfo) {
        var convexURLValue: String?
        var clerkKeyValue: String?

        // 1. Prefer environment variables (for CI/testing)
        let environment = processInfo.environment
        convexURLValue = environment["CONVEX_URL"]
        clerkKeyValue = environment["CLERK_PUBLISHABLE_KEY"]

        // 2. Fall back to Config.plist
        if let configURL = bundle.url(forResource: "Config", withExtension: "plist"),
           let data = try? Data(contentsOf: configURL),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            if convexURLValue == nil {
                convexURLValue = plist["CONVEX_URL"] as? String
            }
            if clerkKeyValue == nil {
                clerkKeyValue = plist["CLERK_PUBLISHABLE_KEY"] as? String
            }
        }

        // 3. Set defaults
        self.convexURL = convexURLValue ?? "https://marvelous-lemming-542.convex.cloud"
        self.clerkPublishableKey = clerkKeyValue ?? ""
    }

    var isClerkConfigured: Bool {
        !clerkPublishableKey.isEmpty
    }
}
