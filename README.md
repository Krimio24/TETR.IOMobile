# TETR.IO Mobile WebView Wrapper (Android & iOS)

Contenedor nativo basado en **WebView** para **Android (Kotlin)** e **iOS (Swift / SwiftUI + WKWebView)** con un **emulador de teclas táctil personalizable**.

> **Aviso:** Este proyecto es un contenedor WebView genérico y no incluye código propietario de TETR.IO. El uso de superposiciones o eventos sintéticos sobre servicios de terceros queda bajo responsabilidad del usuario.

## Características
- **WebView nativo a pantalla completa** apuntando a `https://tetr.io/` (configurable).
- **Emulador de teclas multitáctil** (`KeyboardEvent` `keydown` / `keyup` con `key`, `code` y `keyCode`).
- **Panel flotante personalizable (`⚙`)**:
  - Activar/desactivar el overlay completo.
  - **Modo Edición**: arrastra cada botón a cualquier posición de la pantalla.
  - **Visibilidad individual**: muestra u oculta botones (Izq, Der, Soft Drop, Hard Drop, Rotar CW/CCW/180°, Hold, Retry, Esc).
  - **Opacidad y tamaño** ajustables.
  - Guardado automático de preferencias (`SharedPreferences` en Android / `UserDefaults` en iOS).

## Compilar Android (Windows / macOS / Linux)
1. Abre `android/` en **Android Studio**, o desde terminal con Gradle y JDK 21:
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
   .\gradlew assembleDebug
   ```
2. El APK generado quedará en `android/app/build/outputs/apk/debug/app-debug.apk`.

## Compilar iOS (requiere macOS + Xcode)
1. Instala [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
2. Entra a `ios/` y genera el proyecto de Xcode:
   ```bash
   cd ios
   xcodegen generate
   open TetrioMobile.xcodeproj
   ```
3. Selecciona tu equipo de firma en Xcode y ejecuta en simulador o dispositivo físico.
