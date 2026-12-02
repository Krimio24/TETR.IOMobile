import SwiftUI
import WebKit
import CoreHaptics
import UIKit

final class HapticsManager {
    private var engine: CHHapticEngine?

    init() {
        setupEngine()
    }

    private func setupEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let hapticEngine = try CHHapticEngine()
            hapticEngine.resetHandler = { [weak self] in
                try? self?.engine?.start()
            }
            hapticEngine.stoppedHandler = { [weak self] _ in
                try? self?.engine?.start()
            }
            try hapticEngine.start()
            self.engine = hapticEngine
        } catch {
            self.engine = nil
        }
    }

    func playRumble(durationMs: Double, strongMagnitude: Double, weakMagnitude: Double) {
        let clampedDuration = min(max(durationMs / 1000.0, 0.015), 2.0)
        let intensityValue = Float(min(max(max(strongMagnitude, weakMagnitude), 0.0), 1.0))
        guard intensityValue > 0.01 else { return }

        let sharpnessValue: Float = weakMagnitude > strongMagnitude ? 0.85 : 0.35

        if let engine = engine, CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            do {
                try engine.start()
                let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: intensityValue)
                let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpnessValue)
                let event = CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [intensity, sharpness],
                    relativeTime: 0,
                    duration: clampedDuration
                )
                let pattern = try CHHapticPattern(events: [event], parameters: [])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
                return
            } catch {
                // Fallback below
            }
        }

        let style: UIImpactFeedbackGenerator.FeedbackStyle = intensityValue > 0.6 ? .heavy : (intensityValue > 0.3 ? .medium : .light)
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred(intensity: CGFloat(intensityValue))
    }

    func stop() {
        engine?.stop(completionHandler: nil)
    }
}

final class WebViewControllerBridge: ObservableObject {
    weak var webView: WKWebView?

    func dispatchGamepadButton(index: Int, isPressed: Bool) {
        let js = "window.__setVirtual360Button && window.__setVirtual360Button(\(index), \(isPressed ? "true" : "false"));"
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}

struct WebView: UIViewRepresentable {
    let url: URL
    @ObservedObject var bridge: WebViewControllerBridge

    private static let virtual360ShimJS = """
    (function() {
        if (window.__virtual360Installed) return;
        window.__virtual360Installed = true;

        const buttons = Array.from({ length: 17 }, () => ({
            pressed: false,
            touched: false,
            value: 0.0
        }));

        function sendHaptics(duration, strong, weak) {
            try {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.haptics) {
                    window.webkit.messageHandlers.haptics.postMessage({
                        action: 'play',
                        duration: duration,
                        strongMagnitude: strong,
                        weakMagnitude: weak
                    });
                }
            } catch (e) {}
        }

        const virtualPad = {
            id: 'Xbox 360 Controller (XInput STANDARD GAMEPAD)',
            index: 0,
            connected: true,
            timestamp: performance.now(),
            mapping: 'standard',
            axes: [0.0, 0.0, 0.0, 0.0],
            buttons: buttons,
            vibrationActuator: {
                type: 'dual-rumble',
                playEffect: async function(type, params) {
                    const p = params || {};
                    const duration = Math.max(0, Math.min(2000, Number(p.duration) || 80));
                    const strong = Math.max(0, Math.min(1, Number(p.strongMagnitude) || 0));
                    const weak = Math.max(0, Math.min(1, Number(p.weakMagnitude) || 0));
                    sendHaptics(duration, strong, weak);
                    return 'complete';
                },
                reset: async function() {
                    try {
                        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.haptics) {
                            window.webkit.messageHandlers.haptics.postMessage({ action: 'stop' });
                        }
                    } catch (e) {}
                    return 'complete';
                }
            }
        };

        navigator.vibrate = function(pattern) {
            const dur = Array.isArray(pattern) ? (Number(pattern[0]) || 60) : (Number(pattern) || 60);
            if (dur > 0) {
                sendHaptics(dur, 0.8, 0.8);
            }
            return true;
        };

        const origGetGamepads = navigator.getGamepads ? navigator.getGamepads.bind(navigator) : (() => []);
        navigator.getGamepads = function() {
            const list = Array.from(origGetGamepads() || []);
            list[0] = virtualPad;
            return list;
        };

        let announced = false;
        function announceGamepad() {
            if (announced) return;
            announced = true;
            try {
                const evt = new Event('gamepadconnected');
                Object.defineProperty(evt, 'gamepad', { value: virtualPad });
                window.dispatchEvent(evt);
            } catch (e) {}
        }

        window.__setVirtual360Button = function(btnIndex, isPressed) {
            announceGamepad();
            const b = buttons[btnIndex];
            if (!b) return;
            b.pressed = !!isPressed;
            b.touched = !!isPressed;
            b.value = isPressed ? 1.0 : 0.0;
            virtualPad.timestamp = performance.now();
        };

        setTimeout(announceGamepad, 800);
    })();
    """

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: "haptics")
        let userScript = WKUserScript(
            source: Self.virtual360ShimJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(userScript)

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.bounces = false
        webView.navigationDelegate = context.coordinator

        bridge.webView = webView
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        private let haptics = HapticsManager()

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "haptics",
                  let body = message.body as? [String: Any],
                  let action = body["action"] as? String else { return }

            if action == "stop" {
                haptics.stop()
                return
            }

            if action == "play" {
                let duration = body["duration"] as? Double ?? 80.0
                let strong = body["strongMagnitude"] as? Double ?? 0.5
                let weak = body["weakMagnitude"] as? Double ?? 0.5
                DispatchQueue.main.async {
                    self.haptics.playRumble(durationMs: duration, strongMagnitude: strong, weakMagnitude: weak)
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if let url = navigationAction.request.url,
               let host = url.host,
               host != "tetr.io",
               !host.hasSuffix(".tetr.io"),
               navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
