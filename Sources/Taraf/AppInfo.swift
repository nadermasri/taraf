import Foundation

enum AppInfo {
    static let developer = "Nader Al Masri"
    static let githubURL = URL(string: "https://github.com/nadermasri/taraf")!
    static let githubLabel = "github.com/nadermasri/taraf"
    static let license = "GPL-3.0"

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
