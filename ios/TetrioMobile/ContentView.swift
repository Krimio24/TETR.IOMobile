import SwiftUI

struct ContentView: View {
    @StateObject private var bridge = WebViewControllerBridge()
    private let targetURL = URL(string: "https://tetr.io/")!

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WebView(url: targetURL, bridge: bridge)
                .ignoresSafeArea()

            VirtualGamepadView(
                lastWebHapticStatus: bridge.lastWebHapticStatus,
                onButtonStateChanged: { isPressed, keySpec in
                    bridge.dispatchGamepadButton(
                        index: keySpec.gamepadButtonIndex,
                        isPressed: isPressed
                    )
                },
                onTestVibration: {
                    bridge.testVibration()
                }
            )
        }
    }
}
