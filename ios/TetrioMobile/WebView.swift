import SwiftUI
import WebKit
import CoreHaptics
import UIKit
import AudioToolbox

final class HapticsManager {
    private var engine: CHHapticEngine?

    init() {
        setupEngine()
    }

    private func setupEngine() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let hapticEngine = try CHHapticEngine()
            hapticEngine.playsHapticsOnly = true
            hapticEngine.isAutoShutdownEnabled = false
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
        let clampedDuration = min(max(durationMs / 1000.0, 0.025), 2.0)
        let intensityValue = Float(min(max(max(strongMagnitude, weakMagnitude), 0.0), 1.0))
        guard intensityValue > 0.01 else { return }

        let sharpnessValue: Float = weakMagnitude > strongMagnitude ? 0.85 : 0.4

        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            if engine == nil {
                setupEngine()
            }
            if let engine = engine {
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
        }

        let style: UIImpactFeedbackGenerator.FeedbackStyle = intensityValue > 0.6 ? .heavy : (intensityValue > 0.3 ? .medium : .light)
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred(intensity: CGFloat(intensityValue))

        if durationMs >= 180 && intensityValue >= 0.7 {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }

    func stop() {
        engine?.stop(completionHandler: nil)
    }
}

final class WebViewControllerBridge: ObservableObject {
    weak var webView: WKWebView?
    let haptics = HapticsManager()
    @Published var lastWebHapticStatus: String = "Esperando señal de la web..."

    func dispatchGamepadButton(index: Int, isPressed: Bool) {
        let js = "window.__setVirtual360Button && window.__setVirtual360Button(\(index), \(isPressed ? "true" : "false"));"
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    func applyWebZoom(_ zoom: Double) {
        DispatchQueue.main.async {
            if #available(iOS 14.0, *) {
                self.webView?.pageZoom = CGFloat(zoom)
            }
        }
    }

    func testVibration() {
        DispatchQueue.main.async {
            self.haptics.playRumble(durationMs: 180, strongMagnitude: 0.9, weakMagnitude: 0.9)
        }
    }
}

struct WebView: UIViewRepresentable {
    let url: URL
    @ObservedObject var bridge: WebViewControllerBridge
    var initialZoom: Double = 0.75

    private static let virtual360ShimJS = """
    (function() {
        if (window.__virtual360Installed) return;
        window.__virtual360Installed = true;

        const buttons = Array.from({ length: 17 }, () => ({
            pressed: false,
            touched: false,
            value: 0.0
        }));

        function sendHaptics(duration, strong, weak, source) {
            try {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.haptics) {
                    window.webkit.messageHandlers.haptics.postMessage({
                        action: 'play',
                        duration: duration,
                        strongMagnitude: strong,
                        weakMagnitude: weak,
                        source: source || 'unknown'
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
                effects: ['dual-rumble'],
                canPlayEffectType: function(effectType) {
                    return effectType === 'dual-rumble';
                },
                playEffect: async function(type, params) {
                    const p = params || {};
                    const duration = Math.max(0, Math.min(2000, Number(p.duration) || 80));
                    const strong = Math.max(0, Math.min(1, Number(p.strongMagnitude) || 0));
                    const weak = Math.max(0, Math.min(1, Number(p.weakMagnitude) || 0));
                    sendHaptics(duration, strong, weak, 'playEffect:' + type);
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
            },
            hapticActuators: [{
                type: 'dual-rumble',
                effects: ['dual-rumble'],
                canPlayEffectType: function(effectType) {
                    return effectType === 'dual-rumble';
                },
                pulse: async function(value, duration) {
                    const mag = Math.max(0, Math.min(1, Number(value) || 0.7));
                    const dur = Math.max(0, Math.min(2000, Number(duration) || 80));
                    sendHaptics(dur, mag, mag, 'pulse');
                    return true;
                },
                playEffect: async function(type, params) {
                    const p = params || {};
                    const duration = Math.max(0, Math.min(2000, Number(p.duration) || 80));
                    const strong = Math.max(0, Math.min(1, Number(p.strongMagnitude) || 0));
                    const weak = Math.max(0, Math.min(1, Number(p.weakMagnitude) || 0));
                    sendHaptics(duration, strong, weak, 'hapticActuator.playEffect');
                    return 'complete';
                }
            }]
        };

        try {
            Object.defineProperty(navigator, 'vibrate', {
                configurable: true,
                writable: true,
                value: function(pattern) {
                    const dur = Array.isArray(pattern) ? (Number(pattern[0]) || 60) : (Number(pattern) || 60);
                    if (dur > 0) {
                        sendHaptics(dur, 0.85, 0.85, 'navigator.vibrate');
                    }
                    return true;
                }
            });
        } catch (e) {}

        const origGetGamepads = navigator.getGamepads ? navigator.getGamepads.bind(navigator) : (() => []);
        const patchedGetGamepads = function() {
            let list = [];
            try { list = Array.from(origGetGamepads() || []); } catch (e) {}
            list[0] = virtualPad;
            return list;
        };

        try {
            Object.defineProperty(Navigator.prototype, 'getGamepads', {
                configurable: true,
                writable: true,
                value: patchedGetGamepads
            });
        } catch (e) {}
        try {
            Object.defineProperty(navigator, 'getGamepads', {
                configurable: true,
                writable: true,
                value: patchedGetGamepads
            });
        } catch (e) {}

        let announced = false;
        function announceGamepad(force) {
            if (announced && !force) return;
            announced = true;
            try {
                const evt = new Event('gamepadconnected');
                Object.defineProperty(evt, 'gamepad', { value: virtualPad });
                window.dispatchEvent(evt);
            } catch (e) {}
        }

        window.__setVirtual360Button = function(btnIndex, isPressed) {
            announceGamepad(false);
            const b = buttons[btnIndex];
            if (!b) return;
            b.pressed = !!isPressed;
            b.touched = !!isPressed;
            b.value = isPressed ? 1.0 : 0.0;
            virtualPad.timestamp = performance.now();
        };

        window.addEventListener('load', function() {
            announceGamepad(true);
            setTimeout(function() { announceGamepad(true); }, 1000);
        });
        setTimeout(function() { announceGamepad(false); }, 800);
    })();
    """

    func makeCoordinator() -> Coordinator {
        Coordinator(bridge: bridge)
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
        if #available(iOS 14.0, *) {
            webView.pageZoom = CGFloat(initialZoom)
        }
        webView.navigationDelegate = context.coordinator

        bridge.webView = webView
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        private let bridge: WebViewControllerBridge

        init(bridge: WebViewControllerBridge) {
            self.bridge = bridge
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "haptics",
                  let body = message.body as? [String: Any],
                  let action = body["action"] as? String else { return }

            if action == "stop" {
                bridge.haptics.stop()
                return
            }

            if action == "play" {
                let duration = (body["duration"] as? NSNumber)?.doubleValue ?? 80.0
                let strong = (body["strongMagnitude"] as? NSNumber)?.doubleValue ?? 0.5
                let weak = (body["weakMagnitude"] as? NSNumber)?.doubleValue ?? 0.5
                let source = body["source"] as? String ?? "web"
                DispatchQueue.main.async {
                    self.bridge.lastWebHapticStatus = "\(source) (\(Int(duration))ms, s:\(String(format: "%.2f", strong)), w:\(String(format: "%.2f", weak)))"
                    self.bridge.haptics.playRumble(durationMs: duration, strongMagnitude: strong, weakMagnitude: weak)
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
