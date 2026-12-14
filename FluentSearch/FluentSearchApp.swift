import SwiftUI

@main
struct FluentSearchApp: App {
    var body: some Scene {
        Window("Fluent Search", id: "main") {
            ContentView()
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 720, height: 480)
    }
}