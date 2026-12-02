import SwiftUI

struct ContentView: View {
    @StateObject private var bridge = WebViewControllerBridge()
    private let targetURL = URL(string: "https://tetr.io/")!

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebView(url: targetURL, bridge: bridge)
                .ignoresSafeArea()

            VirtualGamepadView { eventType, keySpec in
                bridge.dispatchKey(
                    eventType: eventType,
                    key: keySpec.key,
                    code: keySpec.code,
                    keyCode: keySpec.keyCode
                )
            }
        }
    }
}
