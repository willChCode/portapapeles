import SwiftUI

public struct SettingsView: View {
    // Teclas / Atajos
    @AppStorage("customOpenShortcut") private var customOpenShortcutData: Data = Data()
    @AppStorage("customFavoriteShortcut") private var customFavoriteShortcutData: Data = Data()
    @AppStorage("customPreviewShortcut") private var customPreviewShortcutData: Data = Data()
    @AppStorage("customClearShortcut") private var customClearShortcutData: Data = Data()
    
    @State private var openShortcut: Shortcut?
    @State private var favoriteShortcut: Shortcut?
    @State private var previewShortcut: Shortcut?
    @State private var clearShortcut: Shortcut?
    
    // Configuración General
    @AppStorage("launchAtLogin") private var launchAtLogin: Bool = false
    @AppStorage("autoCheckUpdates") private var autoCheckUpdates: Bool = true
    @AppStorage("searchType") private var searchType: String = "Aproximada"
    
    // Comportamiento
    @AppStorage("autoPaste") private var autoPaste: Bool = false
    @AppStorage("pastePlain") private var pastePlain: Bool = false
    @AppStorage("multiSelectionEnabled") private var multiSelectionEnabled: Bool = false
    
    @State private var showHelperModal: Bool = false
    @State private var featureToEnable: String? = nil
    
    // Almacenamiento
    @AppStorage("maxHistoryItems") private var maxHistoryItems: Int = 50
    @AppStorage("appTheme") private var appTheme: String = "dark"
    
    @State private var selectedTab: SettingsTab = .general
    
    public enum SettingsTab: String, CaseIterable, Identifiable {
        case general = "General"
        case storage = "Almacenamiento"
        case appearance = "Apariencia"
        case hotkeys = "Comandos"
        
        public var id: String { rawValue }
        
        var iconName: String {
            switch self {
            case .general: return "gearshape"
            case .storage: return "internaldrive"
            case .appearance: return "paintpalette"
            case .hotkeys: return "keyboard"
            }
        }
    }
    
    public init() {}
    
    public var body: some View {
        VStack(spacing: 0) {
            Divider()
                .opacity(0.5)
            
            // 1. Barra de Pestañas Superior (Limpia y con botones interactivos)
            HStack(spacing: 8) {
                ForEach(SettingsTab.allCases) { tab in
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedTab = tab
                        }
                    }) {
                        VStack(spacing: 2) {
                            Image(systemName: selectedTab == tab ? "\(tab.iconName).fill" : tab.iconName)
                                .font(.system(size: 20))
                                .foregroundStyle(selectedTab == tab ? Color.accentColor : Color.primary.opacity(0.6))
                                .frame(height: 28)
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: selectedTab == tab ? .bold : .medium))
                                .foregroundStyle(selectedTab == tab ? Color.accentColor : Color.primary.opacity(0.85))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(width: 98)
                }
            }
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            
            Divider()
                .opacity(0.5)
            
            // 2. Contenido según Pestaña
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case .general:
                        generalSettingsTab
                    case .storage:
                        storageSettingsTab
                    case .appearance:
                        appearanceSettingsTab
                    case .hotkeys:
                        hotkeysSettingsTab
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 500, height: 460)
        .background(Color(white: 0.92))
        .sheet(isPresented: $showHelperModal) {
            HelperDownloadModalView {
                if featureToEnable == "autoPaste" {
                    autoPaste = true
                } else if featureToEnable == "multiSelection" {
                    multiSelectionEnabled = true
                }
            }
        }
    }
    
    // MARK: - Pestaña General
    @ViewBuilder
    private var generalSettingsTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Sección 1: Inicio y Actualizaciones
            HStack(alignment: .top) {
                Text("Inicio:")
                    .font(.system(size: 13, weight: .regular))
                    .frame(width: 110, alignment: .trailing)
                
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Abrir al iniciar sesión", isOn: $launchAtLogin)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                    
                    Toggle("Buscar actualizaciones automáticamente", isOn: $autoCheckUpdates)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                    
                    Button("Comprobar ahora") {
                        // Comprobar actualización
                    }
                    .font(.system(size: 12))
                    .padding(.top, 2)
                }
            }
            
            Divider()
                .opacity(0.4)
            
            // Sección 2: Búsqueda
            HStack {
                Text("Buscar:")
                    .font(.system(size: 13, weight: .regular))
                    .frame(width: 110, alignment: .trailing)
                
                Picker("", selection: $searchType) {
                    Text("Aproximada").tag("Aproximada")
                    Text("Exacta").tag("Exacta")
                    Text("Sensible a Mayúsculas").tag("Sensible a Mayúsculas")
                }
                .labelsHidden()
                .frame(width: 160)
            }
            
            Divider()
                .opacity(0.4)
            
            // Sección 3: Comportamiento
            HStack(alignment: .top) {
                Text("Comportamiento:")
                    .font(.system(size: 13, weight: .regular))
                    .frame(width: 110, alignment: .trailing)
                
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Pegar automáticamente", isOn: Binding(
                        get: { autoPaste },
                        set: { newValue in
                            if newValue {
                                featureToEnable = "autoPaste"
                                showHelperModal = true
                            } else {
                                autoPaste = false
                            }
                        }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    
                    Toggle("Selección Múltiple (Cmd/Shift + Clic)", isOn: Binding(
                        get: { multiSelectionEnabled },
                        set: { newValue in
                            if newValue {
                                featureToEnable = "multiSelection"
                                showHelperModal = true
                            } else {
                                multiSelectionEnabled = false
                            }
                        }
                    ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    
                    Toggle("Pegar sin formato", isOn: $pastePlain)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Personalizar el comportamiento al seleccionar un elemento:")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        
                        Text("• Un clic para copiar y pegar en la app anterior.\n• Presiona ⌘ + E (Ojo 👁️) al pasar el cursor para previsualizar.\n• Presiona ⌘ + F al pasar el cursor para mover a carpetas.")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineSpacing(2)
                    }
                    .padding(.top, 4)
                }
            }
        }
    }
    
    // MARK: - Pestaña Almacenamiento (Texto en 1 sola línea)
    @ViewBuilder
    private var storageSettingsTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Gestión de Almacenamiento")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
            
            HStack {
                Text("Límite de historial:")
                    .font(.system(size: 13))
                    .frame(width: 130, alignment: .trailing)
                
                Picker("", selection: $maxHistoryItems) {
                    Text("25 elementos").tag(25)
                    Text("50 elementos (Recomendado)").tag(50)
                    Text("100 elementos").tag(100)
                }
                .labelsHidden()
                .frame(width: 200)
            }
            
            Divider()
                .opacity(0.4)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Memoria Caché del Portapapeles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                
                Text("Los favoritos y carpetas se conservan de forma permanente. Puedes borrar el historial no marcado en cualquier momento.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    // MARK: - Pestaña Apariencia
    @ViewBuilder
    private var appearanceSettingsTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Personalización Visual")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
            
            HStack {
                Text("Tema de la aplicación:")
                    .font(.system(size: 13))
                    .frame(width: 130, alignment: .trailing)
                
                Picker("", selection: $appTheme) {
                    Text("Modo Oscuro").tag("dark")
                    Text("Modo Claro").tag("light")
                }
                .labelsHidden()
                .frame(width: 150)
            }
            
            Text("El Modo Oscuro es el diseño original. El Modo Claro utiliza un efecto de cristal blanco translúcido como pediste.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineSpacing(3)
                .padding(.top, 10)
        }
    }
    
    // MARK: - Pestaña Comandos (Atajos)
    @ViewBuilder
    private var hotkeysSettingsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Configurar Comandos de Teclado")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.secondary)
            
            VStack(spacing: 12) {
                // Abrir
                HStack {
                    Text("Abrir Portapapeles:")
                        .font(.system(size: 13, weight: .regular))
                        .frame(width: 140, alignment: .trailing)
                        .foregroundStyle(.primary)
                    
                    ShortcutRecorderView(shortcut: $openShortcut, defaultShortcut: Shortcut(keyCode: 9, modifiers: 1179648))
                        .onChange(of: openShortcut) { _, newValue in
                            if let newValue = newValue, let data = try? JSONEncoder().encode(newValue) {
                                customOpenShortcutData = data
                            } else {
                                customOpenShortcutData = Data()
                            }
                        }
                    Spacer()
                }
                
                // Organizar Favoritos / Carpetas
                HStack {
                    Text("Organizar Favorito:")
                        .font(.system(size: 13, weight: .regular))
                        .frame(width: 140, alignment: .trailing)
                        .foregroundStyle(.primary)
                    
                    ShortcutRecorderView(shortcut: $favoriteShortcut, defaultShortcut: Shortcut(keyCode: 3, modifiers: 1048576))
                        .onChange(of: favoriteShortcut) { _, newValue in
                            if let newValue = newValue, let data = try? JSONEncoder().encode(newValue) {
                                customFavoriteShortcutData = data
                            } else {
                                customFavoriteShortcutData = Data()
                            }
                        }
                    Spacer()
                }
                
                // Previsualizar
                HStack {
                    Text("Previsualizar:")
                        .font(.system(size: 13, weight: .regular))
                        .frame(width: 140, alignment: .trailing)
                        .foregroundStyle(.primary)
                    
                    ShortcutRecorderView(shortcut: $previewShortcut, defaultShortcut: Shortcut(keyCode: 14, modifiers: 1048576))
                        .onChange(of: previewShortcut) { _, newValue in
                            if let newValue = newValue, let data = try? JSONEncoder().encode(newValue) {
                                customPreviewShortcutData = data
                            } else {
                                customPreviewShortcutData = Data()
                            }
                        }
                    Spacer()
                }
                
                // Borrar
                HStack {
                    Text("Vaciar Historial / Borrar:")
                        .font(.system(size: 13, weight: .regular))
                        .frame(width: 140, alignment: .trailing)
                        .foregroundStyle(.primary)
                    
                    ShortcutRecorderView(shortcut: $clearShortcut, defaultShortcut: Shortcut(keyCode: 51, modifiers: 1048576))
                        .onChange(of: clearShortcut) { _, newValue in
                            if let newValue = newValue, let data = try? JSONEncoder().encode(newValue) {
                                customClearShortcutData = data
                            } else {
                                customClearShortcutData = Data()
                            }
                        }
                    Spacer()
                }
            }
            .padding(.leading, 20)
            
            Text("Tip: Pasa el cursor sobre un elemento y usa el atajo para previsualizar o anclar.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineSpacing(3)
                .padding(.top, 10)
        }
        .onAppear {
            if let decoded = try? JSONDecoder().decode(Shortcut.self, from: customOpenShortcutData) { openShortcut = decoded }
            else { openShortcut = Shortcut(keyCode: 9, modifiers: 1179648) } // Shift+Cmd+V
            
            if let decoded = try? JSONDecoder().decode(Shortcut.self, from: customFavoriteShortcutData) { favoriteShortcut = decoded }
            else { favoriteShortcut = Shortcut(keyCode: 3, modifiers: 1048576) } // Cmd+F
            
            if let decoded = try? JSONDecoder().decode(Shortcut.self, from: customPreviewShortcutData) { previewShortcut = decoded }
            else { previewShortcut = Shortcut(keyCode: 14, modifiers: 1048576) } // Cmd+E
            
            if let decoded = try? JSONDecoder().decode(Shortcut.self, from: customClearShortcutData) { clearShortcut = decoded }
            else { clearShortcut = Shortcut(keyCode: 51, modifiers: 1048576) } // Cmd+Backspace
        }
    }
}

struct HelperDownloadModalView: View {
    @Environment(\.dismiss) private var dismiss
    
    var onConfirm: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundColor(.yellow)
            
            Text("Se requiere wCliply Helper")
                .font(.headline)
            
            Text("Por las reglas de seguridad de la Mac App Store, el Auto-Pegado y la Selección Múltiple requieren una pequeña aplicación complementaria (Helper) para funcionar correctamente.")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
            
            HStack(spacing: 16) {
                Button("Cancelar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .onHover { isHovered in
                    if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                
                Button("Descargar Helper") {
                    if let url = URL(string: "https://wcliply.com") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .onHover { isHovered in
                    if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
            .padding(.top, 8)
            
            if let onConfirm = onConfirm {
                Button("Ya tengo el Helper activo, habilitar función") {
                    onConfirm()
                    dismiss()
                }
                .font(.system(size: 11))
                .foregroundColor(.accentColor)
                .buttonStyle(.plain)
                .padding(.top, 2)
                .onHover { isHovered in
                    if isHovered { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
        }
        .padding(25)
        .frame(width: 360)
    }
}
