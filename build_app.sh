#!/bin/bash

# Detener cualquier instancia previa para evitar conflictos
killall wcliply 2>/dev/null
killall ClipboardManager 2>/dev/null

echo "🧹 Limpiando base de datos antigua (por cambio de esquema para soportar imágenes)..."
rm -rf ~/Library/Application\ Support/wcliply
rm -rf ~/Library/Containers/com.solutiai.wcliply
rm -rf ~/Library/Application\ Support/ClipboardManager
rm -rf ~/Library/Containers/com.solutiai.ClipboardManager

echo "🔨 Compilando la aplicación en modo Release..."
swift build -c release

# Crear la estructura de directorios de un .app oficial de macOS
echo "📁 Creando el bundle wcliply.app..."
rm -rf wcliply.app
mkdir -p wcliply.app/Contents/MacOS
mkdir -p wcliply.app/Contents/Resources

# Copiar el binario y el icono
cp .build/release/wcliply wcliply.app/Contents/MacOS/wcliply
cp AppIcon.icns wcliply.app/Contents/Resources/ 2>/dev/null || true

# Crear el archivo Info.plist necesario para que macOS reconozca la interfaz
cat <<EOF > wcliply.app/Contents/Info.plist
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleExecutable</key>
    <string>wcliply</string>
    <key>CFBundleIdentifier</key>
    <string>com.solutiai.wcliply</string>
    <key>CFBundleName</key>
    <string>wcliply</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "🚀 Abriendo wcliply.app..."
open wcliply.app
echo "✅ ¡Listo! La aplicación ya está corriendo y debería verse en tu menú superior."
