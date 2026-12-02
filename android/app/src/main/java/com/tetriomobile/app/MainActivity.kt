package com.tetriomobile.app

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : AppCompatActivity() {

    private lateinit var webView: WebView
    private lateinit var overlay: VirtualKeyOverlay

    companion object {
        private const val TARGET_URL = "https://tetr.io/"

        private val VIRTUAL_360_SHIM_JS = """
            (function() {
                if (window.__virtual360Installed) return;
                window.__virtual360Installed = true;

                const buttons = Array.from({ length: 17 }, () => ({
                    pressed: false,
                    touched: false,
                    value: 0.0
                }));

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
                            if (window.AndroidHaptics) {
                                window.AndroidHaptics.vibrate(duration, strong, weak);
                            } else if (navigator.vibrate) {
                                navigator.vibrate(duration);
                            }
                            return 'complete';
                        },
                        reset: async function() {
                            if (window.AndroidHaptics) {
                                window.AndroidHaptics.cancel();
                            } else if (navigator.vibrate) {
                                navigator.vibrate(0);
                            }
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
                            if (window.AndroidHaptics) {
                                window.AndroidHaptics.vibrate(dur, mag, mag);
                            } else if (navigator.vibrate) {
                                navigator.vibrate(dur);
                            }
                            return true;
                        }
                    }]
                };

                const origGetGamepads = navigator.getGamepads ? navigator.getGamepads.bind(navigator) : (() => []);
                const patchedGetGamepads = function() {
                    let list = [];
                    try { list = Array.from(origGetGamepads() || []); } catch (e) {}
                    list[0] = virtualPad;
                    return list;
                };
                try { Object.defineProperty(Navigator.prototype, 'getGamepads', { configurable: true, writable: true, value: patchedGetGamepads }); } catch (e) {}
                try { Object.defineProperty(navigator, 'getGamepads', { configurable: true, writable: true, value: patchedGetGamepads }); } catch (e) {}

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
        """.trimIndent()
    }

    inner class AndroidHapticsBridge {
        private val vibrator: Vibrator? by lazy {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val mgr = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                mgr?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        }

        @JavascriptInterface
        fun vibrate(durationMs: Double, strongMagnitude: Double, weakMagnitude: Double) {
            val vib = vibrator ?: return
            if (!vib.hasVibrator()) return
            val dur = durationMs.roundToInt().coerceIn(10, 2000).toLong()
            val mag = max(strongMagnitude, weakMagnitude).coerceIn(0.0, 1.0)
            if (mag <= 0.01) return

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val amp = (mag * 255.0).roundToInt().coerceIn(1, 255)
                vib.vibrate(VibrationEffect.createOneShot(dur, amp))
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(dur)
            }
        }

        @JavascriptInterface
        fun cancel() {
            vibrator?.cancel()
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        enableImmersiveFullscreen()

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        webView = WebView(this).apply {
            setBackgroundColor(Color.BLACK)
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                databaseEnabled = true
                mediaPlaybackRequiresUserGesture = false
                useWideViewPort = true
                loadWithOverviewMode = true
                cacheMode = WebSettings.LOAD_DEFAULT
                setSupportZoom(false)
                builtInZoomControls = false
                displayZoomControls = false
            }

            addJavascriptInterface(AndroidHapticsBridge(), "AndroidHaptics")

            webChromeClient = WebChromeClient()
            webViewClient = object : WebViewClient() {
                override fun onPageStarted(view: WebView?, url: String?, favicon: android.graphics.Bitmap?) {
                    super.onPageStarted(view, url, favicon)
                    view?.evaluateJavascript(VIRTUAL_360_SHIM_JS, null)
                }

                override fun onPageFinished(view: WebView?, url: String?) {
                    super.onPageFinished(view, url)
                    view?.evaluateJavascript(VIRTUAL_360_SHIM_JS, null)
                    val prefs = getSharedPreferences("tetrio_virtual_keys", Context.MODE_PRIVATE)
                    val zoom = prefs.getFloat("web_zoom", 0.75f)
                    view?.evaluateJavascript("document.documentElement.style.zoom = '$zoom';", null)
                }

                override fun shouldOverrideUrlLoading(
                    view: WebView?,
                    request: WebResourceRequest?
                ): Boolean {
                    val uri = request?.url ?: return false
                    val host = uri.host ?: return false
                    if (host == "tetr.io" || host.endsWith(".tetr.io")) {
                        return false
                    }
                    startActivity(Intent(Intent.ACTION_VIEW, uri))
                    return true
                }
            }
        }

        overlay = VirtualKeyOverlay(
            context = this,
            onButtonStateChanged = { isPressed, spec ->
                dispatchGamepadButtonToWebView(isPressed, spec)
            },
            onWebZoomChanged = { zoom ->
                webView.evaluateJavascript("document.documentElement.style.zoom = '$zoom';", null)
            }
        )

        root.addView(webView)
        root.addView(
            overlay,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        setContentView(root)
        webView.loadUrl(TARGET_URL)

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (webView.canGoBack()) {
                    webView.goBack()
                } else {
                    isEnabled = false
                    onBackPressedDispatcher.onBackPressed()
                }
            }
        })
    }

    private fun dispatchGamepadButtonToWebView(isPressed: Boolean, spec: VirtualKeySpec) {
        val js = "window.__setVirtual360Button && window.__setVirtual360Button(${spec.gamepadButtonIndex}, $isPressed);"
        webView.evaluateJavascript(js, null)
    }

    private fun enableImmersiveFullscreen() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val controller = WindowInsetsControllerCompat(window, window.decorView)
        controller.hide(WindowInsetsCompat.Type.systemBars())
        controller.systemBarsBehavior =
            WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            enableImmersiveFullscreen()
        }
    }
}
