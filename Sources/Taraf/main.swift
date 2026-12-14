import AppKit

let app = NSApplication.shared

if let i = CommandLine.arguments.firstIndex(of: "--render-previews") {
    let path = CommandLine.arguments.count > i + 1 ? CommandLine.arguments[i + 1] : "previews"
    MainActor.assumeIsolated { PreviewRenderer.run(into: URL(fileURLWithPath: path)) }
    exit(0)
}

let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
