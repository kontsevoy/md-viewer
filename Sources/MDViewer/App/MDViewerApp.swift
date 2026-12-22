import AppKit
import Foundation

@main
enum MDViewerApp {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            let ok = SelfTest.run()
            exit(ok ? 0 : 1)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
