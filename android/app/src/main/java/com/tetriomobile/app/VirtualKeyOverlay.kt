package com.tetriomobile.app

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.Button
import android.widget.CheckBox
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView
import kotlin.math.roundToInt

data class VirtualKeySpec(
    val id: String,
    val label: String,
    val gamepadName: String,
    val gamepadButtonIndex: Int,
    val defaultXRatio: Float,
    val defaultYRatio: Float,
    val defaultVisible: Boolean = true
)

class VirtualKeyOverlay(
    context: Context,
    private val onButtonStateChanged: (isPressed: Boolean, spec: VirtualKeySpec) -> Unit,
    private val onWebZoomChanged: ((Float) -> Unit)? = null
) : FrameLayout(context) {

    private val prefs = context.getSharedPreferences("tetrio_virtual_keys", Context.MODE_PRIVATE)

    private val defaultKeys = listOf(
        VirtualKeySpec("left", "◀", "D-Pad Left", 14, 0.06f, 0.72f, true),
        VirtualKeySpec("right", "▶", "D-Pad Right", 15, 0.20f, 0.72f, true),
        VirtualKeySpec("down", "▼", "D-Pad Down", 13, 0.13f, 0.84f, true),
        VirtualKeySpec("hard_drop", "⤓", "D-Pad Up", 12, 0.13f, 0.60f, true),
        VirtualKeySpec("rot_ccw", "↺", "Xbox B", 1, 0.72f, 0.78f, true),
        VirtualKeySpec("rot_cw", "↻", "Xbox A", 0, 0.85f, 0.72f, true),
        VirtualKeySpec("hold", "HOLD", "Xbox LB", 4, 0.78f, 0.58f, true),
        VirtualKeySpec("rot_180", "180°", "Xbox X", 2, 0.62f, 0.84f, false),
        VirtualKeySpec("retry", "↻R", "Xbox Back", 8, 0.06f, 0.14f, false),
        VirtualKeySpec("esc", "ESC", "Xbox Start", 9, 0.06f, 0.04f, true)
    )

    private var overlayEnabled: Boolean = prefs.getBoolean("overlay_enabled", true)
    private var editMode: Boolean = false
    private var buttonAlpha: Float = prefs.getFloat("button_alpha", 0.65f)
    private var buttonScale: Float = prefs.getFloat("button_scale", 1.0f)
    private var webZoom: Float = prefs.getFloat("web_zoom", 0.75f)

    private val keyViews = mutableMapOf<String, TextView>()
    private val settingsButton: TextView
    private val settingsPanel: ScrollView

    init {
        isClickable = false
        isFocusable = false

        defaultKeys.forEach { spec ->
            val btn = createKeyView(spec)
            keyViews[spec.id] = btn
            addView(btn)
        }

        settingsButton = createSettingsToggleButton()
        addView(settingsButton)

        settingsPanel = createSettingsPanel()
        settingsPanel.visibility = View.GONE
        addView(settingsPanel)

        addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            applyAllButtonStates()
        }
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).roundToInt()

    private fun makeButtonBg(pressed: Boolean, editing: Boolean): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(14).toFloat()
            val fill = when {
                pressed -> Color.argb(210, 70, 140, 255)
                editing -> Color.argb(170, 220, 140, 30)
                else -> Color.argb(150, 22, 26, 36)
            }
            setColor(fill)
            val strokeColor = if (editing) Color.rgb(255, 195, 70) else Color.argb(180, 255, 255, 255)
            setStroke(dp(1), strokeColor)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun createKeyView(spec: VirtualKeySpec): TextView {
        val baseSize = dp(46)
        return TextView(context).apply {
            text = spec.label
            setTextColor(Color.WHITE)
            textSize = if (spec.label.length > 2) 10f else 16f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = makeButtonBg(pressed = false, editing = false)
            layoutParams = LayoutParams(baseSize, baseSize)

            var dragStartRawX = 0f
            var dragStartRawY = 0f
            var startX = 0f
            var startY = 0f

            setOnTouchListener { v, event ->
                if (editMode) {
                    when (event.actionMasked) {
                        MotionEvent.ACTION_DOWN -> {
                            dragStartRawX = event.rawX
                            dragStartRawY = event.rawY
                            startX = v.x
                            startY = v.y
                            true
                        }
                        MotionEvent.ACTION_MOVE -> {
                            val maxX = (this@VirtualKeyOverlay.width - v.width).coerceAtLeast(1)
                            val maxY = (this@VirtualKeyOverlay.height - v.height).coerceAtLeast(1)
                            val nx = (startX + (event.rawX - dragStartRawX)).coerceIn(0f, maxX.toFloat())
                            val ny = (startY + (event.rawY - dragStartRawY)).coerceIn(0f, maxY.toFloat())
                            v.x = nx
                            v.y = ny
                            true
                        }
                        MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                            val w = (this@VirtualKeyOverlay.width - v.width).coerceAtLeast(1)
                            val h = (this@VirtualKeyOverlay.height - v.height).coerceAtLeast(1)
                            prefs.edit()
                                .putFloat("x_${spec.id}", v.x / w)
                                .putFloat("y_${spec.id}", v.y / h)
                                .apply()
                            true
                        }
                        else -> false
                    }
                } else {
                    when (event.actionMasked) {
                        MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                            v.background = makeButtonBg(pressed = true, editing = false)
                            onButtonStateChanged(true, spec)
                            true
                        }
                        MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_CANCEL -> {
                            v.background = makeButtonBg(pressed = false, editing = false)
                            onButtonStateChanged(false, spec)
                            true
                        }
                        else -> true
                    }
                }
            }
        }
    }

    private fun createSettingsToggleButton(): TextView {
        val size = dp(42)
        return TextView(context).apply {
            text = "⚙"
            setTextColor(Color.WHITE)
            textSize = 18f
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.argb(170, 25, 30, 40))
                setStroke(dp(1), Color.argb(180, 255, 255, 255))
            }
            layoutParams = LayoutParams(size, size).apply {
                gravity = Gravity.TOP or Gravity.END
                topMargin = dp(14)
                marginEnd = dp(14)
            }
            setOnClickListener {
                settingsPanel.visibility =
                    if (settingsPanel.visibility == View.VISIBLE) View.GONE else View.VISIBLE
            }
        }
    }

    private fun createSettingsPanel(): ScrollView {
        val container = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(16), dp(16), dp(16))
            background = GradientDrawable().apply {
                cornerRadius = dp(16).toFloat()
                setColor(Color.argb(235, 18, 22, 30))
                setStroke(dp(1), Color.argb(150, 120, 140, 180))
            }
        }

        val title = TextView(context).apply {
            text = "Controles Táctiles"
            setTextColor(Color.WHITE)
            textSize = 17f
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, 0, 0, dp(10))
        }
        container.addView(title)

        val enableSwitch = Switch(context).apply {
            text = "Mostrar botones"
            setTextColor(Color.WHITE)
            isChecked = overlayEnabled
            setOnCheckedChangeListener { _, checked ->
                overlayEnabled = checked
                prefs.edit().putBoolean("overlay_enabled", checked).apply()
                applyAllButtonStates()
            }
        }
        container.addView(enableSwitch)

        val editSwitch = Switch(context).apply {
            text = "Modo edición (arrastrar)"
            setTextColor(Color.rgb(255, 210, 110))
            isChecked = editMode
            setOnCheckedChangeListener { _, checked ->
                editMode = checked
                applyAllButtonStates()
            }
        }
        container.addView(editSwitch)

        container.addView(TextView(context).apply {
            text = "Opacidad"
            setTextColor(Color.LTGRAY)
            setPadding(0, dp(10), 0, dp(2))
        })
        container.addView(SeekBar(context).apply {
            max = 80
            progress = ((buttonAlpha - 0.2f) * 100f).roundToInt().coerceIn(0, 80)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) {
                    buttonAlpha = 0.2f + (p / 100f)
                    prefs.edit().putFloat("button_alpha", buttonAlpha).apply()
                    applyAllButtonStates()
                }
                override fun onStartTrackingTouch(sb: SeekBar?) {}
                override fun onStopTrackingTouch(sb: SeekBar?) {}
            })
        })

        container.addView(TextView(context).apply {
            text = "Tamaño"
            setTextColor(Color.LTGRAY)
            setPadding(0, dp(8), 0, dp(2))
        })
        container.addView(SeekBar(context).apply {
            max = 100
            progress = ((buttonScale - 0.5f) * 100f).roundToInt().coerceIn(0, 100)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) {
                    buttonScale = 0.5f + (p / 100f)
                    prefs.edit().putFloat("button_scale", buttonScale).apply()
                    applyAllButtonStates()
                }
                override fun onStartTrackingTouch(sb: SeekBar?) {}
                override fun onStopTrackingTouch(sb: SeekBar?) {}
            })
        })

        container.addView(TextView(context).apply {
            text = "Zoom web"
            setTextColor(Color.LTGRAY)
            setPadding(0, dp(8), 0, dp(2))
        })
        container.addView(SeekBar(context).apply {
            max = 70
            progress = ((webZoom - 0.5f) * 100f).roundToInt().coerceIn(0, 70)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) {
                    webZoom = 0.5f + (p / 100f)
                    prefs.edit().putFloat("web_zoom", webZoom).apply()
                    onWebZoomChanged?.invoke(webZoom)
                }
                override fun onStartTrackingTouch(sb: SeekBar?) {}
                override fun onStopTrackingTouch(sb: SeekBar?) {}
            })
        })

        container.addView(TextView(context).apply {
            text = "Botones visibles"
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(12), 0, dp(4))
        })

        val checkBoxes = mutableListOf<Pair<VirtualKeySpec, CheckBox>>()
        defaultKeys.forEach { spec ->
            val cb = CheckBox(context).apply {
                text = "${spec.label} (${spec.gamepadName})"
                setTextColor(Color.LTGRAY)
                isChecked = prefs.getBoolean("vis_${spec.id}", spec.defaultVisible)
                setOnCheckedChangeListener { _, checked ->
                    prefs.edit().putBoolean("vis_${spec.id}", checked).apply()
                    applyAllButtonStates()
                }
            }
            checkBoxes.add(spec to cb)
            container.addView(cb)
        }

        val resetBtn = Button(context).apply {
            text = "Restaurar posiciones"
            setOnClickListener {
                val editor = prefs.edit()
                defaultKeys.forEach { spec ->
                    editor.remove("x_${spec.id}")
                    editor.remove("y_${spec.id}")
                    editor.putBoolean("vis_${spec.id}", spec.defaultVisible)
                }
                editor.apply()
                checkBoxes.forEach { (spec, cb) -> cb.isChecked = spec.defaultVisible }
                applyAllButtonStates()
            }
        }
        container.addView(resetBtn)

        val closeBtn = Button(context).apply {
            text = "Cerrar"
            setOnClickListener { settingsPanel.visibility = View.GONE }
        }
        container.addView(closeBtn)

        return ScrollView(context).apply {
            layoutParams = LayoutParams(dp(290), LayoutParams.WRAP_CONTENT).apply {
                gravity = Gravity.CENTER
            }
            addView(container)
        }
    }

    private fun applyAllButtonStates() {
        val parentW = width
        val parentH = height
        if (parentW <= 0 || parentH <= 0) return

        val sizePx = dp((46 * buttonScale).roundToInt())

        defaultKeys.forEach { spec ->
            val view = keyViews[spec.id] ?: return@forEach
            val visible = overlayEnabled && prefs.getBoolean("vis_${spec.id}", spec.defaultVisible)
            view.visibility = if (visible) View.VISIBLE else View.GONE
            view.alpha = if (editMode) 0.92f else buttonAlpha
            view.background = makeButtonBg(pressed = false, editing = editMode)

            val lp = view.layoutParams as LayoutParams
            if (lp.width != sizePx || lp.height != sizePx) {
                lp.width = sizePx
                lp.height = sizePx
                view.layoutParams = lp
            }

            val xr = prefs.getFloat("x_${spec.id}", spec.defaultXRatio)
            val yr = prefs.getFloat("y_${spec.id}", spec.defaultYRatio)
            val maxX = (parentW - sizePx).coerceAtLeast(1)
            val maxY = (parentH - sizePx).coerceAtLeast(1)
            view.x = (xr * maxX).coerceIn(0f, maxX.toFloat())
            view.y = (yr * maxY).coerceIn(0f, maxY.toFloat())
        }
    }
}
