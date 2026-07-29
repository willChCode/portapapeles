# Guía de Integración y Permisos de macOS

Esta guía detalla los pasos críticos en Xcode y macOS para que el **Administrador de Portapapeles** funcione correctamente, especialmente la simulación de pegado automático y el registro de atajos globales.

---

## 🛠️ 1. Configuración del Proyecto en Xcode

### Requisitos del Target:
- **Deployment Target**: macOS 14.0 o superior (necesario para `SwiftData` y `@Observable`).
- **Lenguaje**: Swift 5.9+ (Xcode 15.0+).

### Ocultar el ícono del Dock (Ejecutar como Agente de Fondo):
Para asegurar que la aplicación viva exclusivamente en la barra de menús (sin mostrarse en el Dock ni al presionar `Cmd + Tab`):
1. Abre tu proyecto en Xcode.
2. Selecciona el archivo `Info.plist` (o ve a la pestaña **Info** del Target).
3. Añade la siguiente clave:
   - **Key**: `Application is agent (UIElement)`
   - **Type**: `Boolean`
   - **Value**: `YES` (esto se guarda internamente en el XML como `<key>LSUIElement</key><true/>`).

*Nota: En el código de `ClipboardApp.swift` ya incluimos `NSApp.setActivationPolicy(.accessory)` como un sistema de respaldo programático.*

---

## 🔒 2. Configuración de Capacidades (Entitlements)

Dado que la aplicación debe simular pulsaciones de teclas globales (`Cmd + V`) e inyectarlas en otras aplicaciones externas enfocadas, **el entorno Sandbox de Apple bloquea esta acción**.

Debes realizar el siguiente ajuste:
1. En Xcode, selecciona el archivo de proyecto en el navegador izquierdo.
2. Selecciona el **Target** de la aplicación y ve a la pestaña **Signing & Capabilities**.
3. Busca la sección **App Sandbox**.
4. **Elimina la capacidad App Sandbox** haciendo clic en la "X" en su esquina superior derecha, o configúrala como `NO`.
   - *Razón*: Las aplicaciones en Sandbox no tienen permitido enviar eventos sintéticos de teclado (`CGEvent`) a otras aplicaciones del sistema por motivos de seguridad.

---

## 👤 3. Permisos de Accesibilidad (Paso Crítico)

macOS exige que el usuario conceda explícitamente permisos de **Accesibilidad** a cualquier aplicación que intente controlar el teclado de manera sintética.

### Comprobación Automática en el Inicio
Para guiar al usuario a habilitar esta opción de forma amigable, puedes agregar una comprobación al arrancar. macOS mostrará automáticamente un diálogo del sistema pidiendo permiso si ejecutas este código:

```swift
// Puedes colocar esto en ClipboardApp.swift init()
let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
let isAccessibilityEnabled = AXIsProcessTrustedWithOptions(options)

if isAccessibilityEnabled {
    print("✅ Permisos de accesibilidad activos.")
} else {
    print("⚠️ Permisos de accesibilidad denegados. El pegado automático no funcionará hasta que se habiliten.")
}
```

### Habilitación Manual del Usuario:
Si el diálogo no se abre automáticamente, el usuario final deberá seguir estos pasos:
1. Abrir **Ajustes del Sistema (System Settings)**.
2. Navegar a **Privacidad y seguridad (Privacy & Security)** > **Accesibilidad (Accessibility)**.
3. Hacer clic en el botón `+` o activar el interruptor junto al nombre de la aplicación para permitirle controlar el ordenador.
4. Si la app está abierta, es posible que deba reiniciarse para aplicar los cambios de accesibilidad.

---

## ⌨️ 4. Explicación del Atajo Global (Carbon vs. Modern API)

Hemos usado la API nativa de **Carbon** en `GlobalHotkeyManager.swift` porque:
1. Funciona de manera nativa sin ninguna dependencia externa (no requiere instalar librerías de terceros con Swift Package Manager o CocoaPods).
2. Es sumamente ligera y eficiente en consumo de CPU.

### Modificar el Atajo de Teclado:
Si deseas cambiar el atajo predeterminado (`Cmd + Shift + V`), edita la llamada en `ClipboardApp.swift`:

```swift
// Para registrar Cmd + Shift + V
GlobalHotkeyManager.shared.register(keyCode: 9, modifiers: 768) { ... }
```

- **Códigos de Tecla (Virtual Key Codes)**:
  - `9` representa la letra `V`.
  - `0` = `A`, `11` = `B`, `8` = `C`, `2` = `D`, etc. (Disposición de teclado ANSI estándar de macOS).
- **Modificadores Carbon**:
  - `cmdKey` = `256` (`0x0100`)
  - `shiftKey` = `512` (`0x0200`)
  - `optionKey` = `2048` (`0x0800`)
  - `controlKey` = `4096` (`0x1000`)
  - Simplemente suma las constantes que desees usar (ej. `cmdKey + shiftKey` = `768`).
