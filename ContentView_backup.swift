import SwiftUI
import SwiftData

/// Vista contenedora visual con efecto translúcido nativo de macOS (Glassmorphism).
class GlobalState {
    static var hoveredItemId: PersistentIdentifier? = nil
}
class HoverState: ObservableObject {
    @Published var previewItemId: PersistentIdentifier? = nil
    @Published var favoritesPopoverItemId: PersistentIdentifier? = nil
}
struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

public struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("maxHistoryItems") private var maxHistoryItems: Int = 50
    @AppStorage("appTheme") private var appTheme: String = "dark"
    
    // Consulta reactiva a la base de datos de SwiftData (ordenada por fecha descendente)
    @Query(sort: \ClipboardItem.timestamp, order: .reverse)
    private var allItems: [ClipboardItem]
    
    @State private var viewModel = ClipboardViewModel()
    
    // Timer para refrescar los textos relativos de tiempo cada 30 segundos
    @State private var timeRefresher = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    @State private var refreshTrigger: Bool = false
    
    // Estado para alerta de creación de carpetas
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var itemForFolderAssignment: ClipboardItem? = nil
    @State private var itemForFavoritesModal: ClipboardItem? = nil
    
    @StateObject private var hoverState = HoverState()
    
    public init() {}
    
    public var body: some View {
        VStack(spacing: 0) {
            SearchBarView(text: $viewModel.searchText, selectedTab: $viewModel.selectedTab)
            
            // 1. Selector de Carpetas (Chips) sólo cuando estamos en Favoritos
            if viewModel.selectedTab == .favorites {
                let folders = viewModel.availableFolders(allItems)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        // Botón para crear nueva carpeta (Icono + solo)
                        Button(action: {
                            itemForFolderAssignment = nil
                            newFolderName = ""
                            withAnimation(.easeInOut(duration: 0.15)) {
                                showNewFolderAlert = true
                            }
                        }) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .contentShape(Capsule())
                                .background(Capsule().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                        .help("Crear nueva carpeta")
                        
                        // Chip "Todas"
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.15)) { viewModel.selectedFolder = nil }
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 10))
                                Text("Todas")
                                    .font(.system(size: 11, weight: viewModel.selectedFolder == nil ? .bold : .medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(viewModel.selectedFolder == nil ? Color.accentColor : Color.primary.opacity(0.08))
                            )
                            .foregroundStyle(viewModel.selectedFolder == nil ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        
                        // Chips de carpetas existentes
                        ForEach(folders, id: \.self) { folder in
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.15)) { viewModel.selectedFolder = folder }
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: folder == "WhatsApp" ? "message.fill" : (folder == "Ventas" ? "dollarsign.circle.fill" : "folder.fill"))
                                        .font(.system(size: 10))
                                    Text(folder)
                                        .font(.system(size: 11, weight: viewModel.selectedFolder == folder ? .bold : .medium))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(viewModel.selectedFolder == folder ? Color.accentColor : Color.primary.opacity(0.08))
                                )
                                .foregroundStyle(viewModel.selectedFolder == folder ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear.onChange(of: geo.frame(in: .global).minY) { _ in
                                if hoverState.previewItemId != nil { hoverState.previewItemId = nil }
                                if hoverState.favoritesPopoverItemId != nil { hoverState.favoritesPopoverItemId = nil }
                            }
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }

            }
            
            Divider()
                .opacity(0.3)
            
            // 2. Historial o Favoritos de elementos filtrado
            let filteredItems = viewModel.filteredItems(allItems)
            
            if filteredItems.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: viewModel.selectedTab == .favorites ? "star.slash.fill" : (viewModel.searchText.isEmpty ? "paperclip.circle.fill" : "magnifyingglass.circle.fill"))
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    
                    Text(viewModel.selectedTab == .favorites ? "No tienes favoritos guardados" : (viewModel.searchText.isEmpty ? "El historial está vacío" : "No se encontraron coincidencias"))
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    
                    Text(viewModel.selectedTab == .favorites ? "Haz clic en la estrella ⭐ de cualquier elemento del historial para guardarlo." : (viewModel.searchText.isEmpty ? "Copia texto en cualquier app para comenzar." : "Intenta con otra palabra clave."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredItems) { item in
                            ClipboardRowView(
                                item: item,
                                refreshTrigger: refreshTrigger,
                                availableFolders: viewModel.availableFolders(allItems),
                                onToggleFavorite: {
                                    viewModel.toggleFavorite(item)
                                },
                                onSetFolder: { folder in
                                    viewModel.setFolder(item: item, folderName: folder)
                                },
                                onRequestNewFolder: {
                                    itemForFolderAssignment = item
                                    newFolderName = ""
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        showNewFolderAlert = true
                                    }
                                },
                                action: {
                                    viewModel.selectItem(item)
                                },
                                hoverState: hoverState
                            )
                        }
                    }
                }
            }
            
            // 3. Footer Minimalista (Estilo Header)
            HStack(spacing: 20) {
                // Indicador de capacidad
                if viewModel.selectedTab == .history {
                    Text("\(allItems.filter { !$0.isFavorite }.count) de \(maxHistoryItems) elementos")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.tertiary)
                } else {
                    Text("\(filteredItems.count) favorito(s)")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.tertiary)
                }
                
                Spacer()
                
                // Botón Limpiar
                Button(action: {
                    withAnimation { viewModel.clearHistory() }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .medium))
                        Text("Limpiar")
                            .font(.system(size: 12, weight: .regular))
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Vaciar historial no favorito")
                .onHover { isHovering in
                    if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                }
                
                // Botón Ajustes ⚙️
                Button(action: {
                    AppDelegate.shared?.openSettingsWindow()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12, weight: .medium))
                        Text("Ajustes")
                            .font(.system(size: 12, weight: .regular))
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Abrir configuración de la aplicación")
                .onHover { isHovering in
                    if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                }
                
                // Botón Salir
                Button(action: {
                    viewModel.quitApp()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "power")
                            .font(.system(size: 12, weight: .medium))
                        Text("Salir")
                            .font(.system(size: 12, weight: .regular))
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Cerrar la aplicación")
                .onHover { isHovering in
                    if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .frame(width: 450, height: 550)
        .background(
            Group {
                if appTheme == "light" {
                    Color.clear
                } else {
                    VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .preferredColorScheme(appTheme == "light" ? .light : .dark)
        
        .background(
            GlobalShortcutHandlers(hoverState: hoverState)
        )
        .onReceive(timeRefresher) { _ in
            refreshTrigger.toggle()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ClearHistory"))) { _ in
            Task {
                await ClipboardMonitorService.shared.clearHistory(preserveFavorites: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DeleteItem"))) { notification in
            if let itemId = notification.object as? PersistentIdentifier {
                if let item = allItems.first(where: { $0.id == itemId }) {
                    modelContext.delete(item)
                    try? modelContext.save()
                }
            }
        }
    }
}

// MARK: - Barra de Búsqueda Estilizada
struct SearchBarView: View {
    @Binding var text: String
    @Binding var selectedTab: ClipboardViewModel.ViewTab
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.primary.opacity(0.5))
            
            TextField(selectedTab == .history ? "Buscar en el historial..." : "Buscar en favoritos...", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.primary)
            
            if !text.isEmpty {
                Button(action: { 
                    withAnimation(.easeInOut(duration: 0.2)) {
                        text = "" 
                    }
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 2)
            }
            
            // Toggle Segmentado (Icono blanco y fondo azul como 'Todas')
            HStack(spacing: 2) {
                // Opción Historial 🕒
                ZStack {
                    if selectedTab == .history {
                        Capsule()
                            .fill(Color.accentColor)
                            .shadow(color: Color.accentColor.opacity(0.3), radius: 2, x: 0, y: 1)
                    }
                    
                    Image(systemName: "clock.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selectedTab == .history ? Color.white : Color.primary.opacity(0.4))
                }
                .frame(width: 32, height: 26)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                        selectedTab = .history
                    }
                }
                
                // Opción Favoritos ⭐
                ZStack {
                    if selectedTab == .favorites {
                        Capsule()
                            .fill(Color.accentColor)
                            .shadow(color: Color.accentColor.opacity(0.3), radius: 2, x: 0, y: 1)
                    }
                    
                    Image(systemName: "star.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selectedTab == .favorites ? Color.white : Color.primary.opacity(0.4))
                }
                .frame(width: 32, height: 26)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                        selectedTab = .favorites
                    }
                }
            }
            .padding(3)
            .background(Color.primary.opacity(0.08))
            .clipShape(Capsule())
            .contentShape(Capsule())
            .onTapGesture {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                    selectedTab = (selectedTab == .history) ? .favorites : .history
                }
            }
            .help(selectedTab == .history ? "Ver Favoritos" : "Ver Historial")
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}

// MARK: - Celda de Portapapeles (Fila)
struct ClipboardRowView: View {
    @AppStorage("appTheme") private var appTheme: String = "dark"
    let item: ClipboardItem
    let refreshTrigger: Bool
    var availableFolders: [String] = []
    var onToggleFavorite: (() -> Void)? = nil
    var onSetFolder: ((String?) -> Void)? = nil
    var onRequestNewFolder: (() -> Void)? = nil
    let action: () -> Void
    
    @ObservedObject var hoverState: HoverState
    
    @State private var isHovered: Bool = false
    
    var body: some View {
        ZStack(alignment: .trailing) {
            // Contenido principal de la fila
            HStack(spacing: 12) {
                if item.type == .image, let data = item.imageData, let nsImage = NSImage(data: data) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 50)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .cornerRadius(4)
                } else {
                    Text(item.content)
                        .font(.system(size: 13, design: item.type == .code ? .monospaced : .default))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer()
            }
            .padding(.leading, 16)
            .padding(.trailing, 65) // Espacio reservado para los botones de estrella y ojito
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .background(
                Rectangle()
                    .fill(isHovered ? Color.primary.opacity(0.12) : Color.clear)
            )
            .onTapGesture {
                action()
            }
            .contextMenu {
                Button(action: { action() }) {
                    Label("Copiar y Pegar", systemImage: "doc.on.doc")
                }
                
                Divider()
                
                Button(action: { 
                    if hoverState.favoritesPopoverItemId == item.id { hoverState.favoritesPopoverItemId = nil } else { hoverState.favoritesPopoverItemId = item.id } 
                }) {
                    Label("Organizar Favoritos / Carpeta", systemImage: "star.fill")
                }
            }
            
            // Iconos sobrepuestos (Ojo y Estrella limpios sin fondo)
            HStack(spacing: 7) {
                // Icono del ojo (Outline blanco sin fondo)
                if isHovered {
                    Button(action: { hoverState.previewItemId = item.id }) {
                        Image(systemName: "eye")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .help("Previsualizar")
                }
                
                // Botón de Estrella / Favorito (Abre Popover adjunto a la fila como Imagen 2/3)
                if isHovered || item.isFavorite {
                    Button(action: {
                        if hoverState.favoritesPopoverItemId == item.id { hoverState.favoritesPopoverItemId = nil } else { hoverState.favoritesPopoverItemId = item.id }
                    }) {
                        Image(systemName: item.isFavorite ? "star.fill" : "star")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(item.isFavorite ? Color.primary.opacity(0.75) : (isHovered ? Color.primary : Color.primary.opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                    .help(item.isFavorite ? "Favorito (\(item.folderName ?? "General"))" : "Guardar en Favoritos")
                }
            }
            .padding(.trailing, 16)
            
            // Ancla transparente en el borde derecho exterior de la fila (después del recuadro azul)
            Color.clear
                .frame(width: 1, height: 1)
                .popover(isPresented: Binding(
                    get: { hoverState.favoritesPopoverItemId == item.id },
                    set: { if !$0 && hoverState.favoritesPopoverItemId == item.id { hoverState.favoritesPopoverItemId = nil } else if $0 { hoverState.favoritesPopoverItemId = item.id } }
                ), arrowEdge: .trailing) {
                    VStack(alignment: .leading, spacing: 12) {
                        // Acción principal de Favorito
                        Button(action: {
                            onToggleFavorite?()
                            hoverState.favoritesPopoverItemId = nil
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: item.isFavorite ? "star.slash.fill" : "star.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text(item.isFavorite ? "Quitar de Favoritos" : "Marcar como Favorito")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundStyle(item.isFavorite ? Color.red : Color.primary)
                        }
                        .buttonStyle(.plain)
                        
                        Divider()
                            .opacity(0.6)
                        
                        Text("Mover a Carpeta")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        
                        // Lista de carpetas estilo píldoras suaves
                        VStack(spacing: 5) {
                            let available = ["WhatsApp", "Ventas", "General"] + availableFolders.filter { $0 != "WhatsApp" && $0 != "Ventas" && $0 != "General" }
                            
                            ForEach(available, id: \.self) { folderName in
                                Button(action: {
                                    if !item.isFavorite {
                                        onToggleFavorite?()
                                    }
                                    onSetFolder?(folderName)
                                    hoverState.favoritesPopoverItemId = nil
                                }) {
                                    HStack(spacing: 8) {
                                        Image(systemName: folderName == "WhatsApp" ? "message.fill" : (folderName == "Ventas" ? "dollarsign.circle.fill" : "folder.fill"))
                                            .font(.system(size: 13))
                                            .foregroundStyle(item.folderName == folderName ? Color.accentColor : Color.primary.opacity(0.6))
                                        
                                        Text(folderName)
                                            .font(.system(size: 12, weight: item.folderName == folderName ? .bold : .medium))
                                            .foregroundStyle(.primary)
                                        
                                        Spacer()
                                        
                                        if item.folderName == folderName {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(item.folderName == folderName ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        
                        Divider()
                            .opacity(0.6)
                        
                        // Botón para crear nueva carpeta
                        Button(action: {
                            hoverState.favoritesPopoverItemId = nil
                            onRequestNewFolder?()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color.accentColor)
                                Text("Nueva Carpeta...")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .frame(width: 280)
                    .background(
                        GlobalShortcutHandlers(hoverState: hoverState)
                    )
                    .preferredColorScheme(appTheme == "light" ? .light : .dark)
                    .presentationBackground {
                        Group {
                            if appTheme == "light" {
                                Color.clear
                            } else {
                                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
        }
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                GlobalState.hoveredItemId = item.id
            } else if GlobalState.hoveredItemId == item.id {
                GlobalState.hoveredItemId = nil
            }
        }
        .onDisappear {
            if hoverState.previewItemId == item.id {
                hoverState.previewItemId = nil
            }
            if hoverState.favoritesPopoverItemId == item.id {
                hoverState.favoritesPopoverItemId = nil
            }
        }
        .popover(isPresented: Binding(
            get: { hoverState.previewItemId == item.id },
            set: { if !$0 && hoverState.previewItemId == item.id { hoverState.previewItemId = nil } else if $0 { hoverState.previewItemId = item.id } }
        ), arrowEdge: .leading) {
            ZStack(alignment: .topTrailing) {
                VStack {
                    if item.type == .image, let data = item.imageData, let nsImage = NSImage(data: data) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(minWidth: 350, maxWidth: 600, minHeight: 250, maxHeight: 600)
                            .cornerRadius(10)
                    } else {
                        ScrollView {
                            Text(item.content)
                                .font(.system(.body, design: item.type == .code ? .monospaced : .default))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minWidth: 350, maxWidth: 500, minHeight: 200, maxHeight: 500)
                    }
                }
                .padding(16)
                
                Button(action: { hoverState.previewItemId = nil }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Circle().fill(Color.black.opacity(0.65)))
                        .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
                        .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)
                }
                .buttonStyle(.plain)
                .padding(.top, 18)
                .padding(.trailing, 18)
            }
            .background(
                GlobalShortcutHandlers(hoverState: hoverState)
            )
            .preferredColorScheme(appTheme == "light" ? .light : .dark)
            .presentationBackground {
                Group {
                    if appTheme == "light" {
                        Color.clear
                    } else {
                        VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

// MARK: - Paleta de Colores Exclusiva
extension ContentView {
    private func typeColor(for type: ClipboardItem.ClipboardType) -> Color {
        switch type {
        case .text:
            return Color(.systemGray)
        case .link:
            return Color(.systemPink)
        case .code:
            return Color(.systemPurple)
        case .image:
            return Color(.systemOrange)
        }
    }
    
    private func typeGradient(for type: ClipboardItem.ClipboardType) -> LinearGradient {
        switch type {
        case .text:
            return LinearGradient(
                colors: [Color.gray, Color(.darkGray)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .link:
            return LinearGradient(
                colors: [Color.pink, Color.orange],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .code:
            return LinearGradient(
                colors: [Color.purple, Color.blue],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .image:
            return LinearGradient(
                colors: [Color.yellow, Color.orange],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
    }
    
    private func relativeTimeString(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.locale = Locale(identifier: "es_ES")
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Gestor Global de Atajos para Popovers
struct GlobalShortcutHandlers: View {
    @ObservedObject var hoverState: HoverState
    
    @AppStorage("customFavoriteShortcut") private var customFavoriteShortcutData: Data = Data()
    @AppStorage("customPreviewShortcut") private var customPreviewShortcutData: Data = Data()
    
    var body: some View {
        Group {
            Color.clear
        }
        .onAppear {
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                var favoriteShortcut = Shortcut(keyCode: 3, modifiers: 1048576) // Cmd+F
                if let decoded = try? JSONDecoder().decode(Shortcut.self, from: customFavoriteShortcutData) {
                    favoriteShortcut = decoded
                }
                
                var previewShortcut = Shortcut(keyCode: 14, modifiers: 1048576) // Cmd+E
                if let decoded = try? JSONDecoder().decode(Shortcut.self, from: customPreviewShortcutData) {
                    previewShortcut = decoded
                }
                
                var clearShortcut = Shortcut(keyCode: 51, modifiers: 1048576) // Cmd+Backspace
                if let decoded = try? JSONDecoder().decode(Shortcut.self, from: UserDefaults.standard.data(forKey: "customClearShortcut") ?? Data()) {
                    clearShortcut = decoded
                }
                
                let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                let keyCode = event.keyCode
                
                // Borrar (Vaciar / Eliminar)
                if keyCode == clearShortcut.keyCode && modifiers.rawValue == clearShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        NotificationCenter.default.post(name: NSNotification.Name("DeleteItem"), object: hovered)
                        hoverState.previewItemId = nil
                        hoverState.favoritesPopoverItemId = nil
                    } else {
                        NotificationCenter.default.post(name: NSNotification.Name("ClearHistory"), object: nil)
                    }
                    return nil
                }
                
                // Favorito
                if keyCode == favoriteShortcut.keyCode && modifiers.rawValue == favoriteShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        let wasAnythingOpen = (hoverState.previewItemId != nil || hoverState.favoritesPopoverItemId != nil)
                        
                        if hoverState.favoritesPopoverItemId == hovered {
                            hoverState.previewItemId = nil
                            hoverState.favoritesPopoverItemId = nil
                        } else {
                            hoverState.previewItemId = nil
                            hoverState.favoritesPopoverItemId = nil
                            
                            if wasAnythingOpen {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    hoverState.favoritesPopoverItemId = hovered
                                }
                            } else {
                                hoverState.favoritesPopoverItemId = hovered
                            }
                        }
                    } else {
                        hoverState.previewItemId = nil
                        hoverState.favoritesPopoverItemId = nil
                    }
                    return nil // Consume event
                }
                
                if keyCode == previewShortcut.keyCode && modifiers.rawValue == previewShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        let wasAnythingOpen = (hoverState.previewItemId != nil || hoverState.favoritesPopoverItemId != nil)
                        
                        if hoverState.previewItemId == hovered {
                            hoverState.previewItemId = nil
                            hoverState.favoritesPopoverItemId = nil
                        } else {
                            hoverState.previewItemId = nil
                            hoverState.favoritesPopoverItemId = nil
                            
                            if wasAnythingOpen {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    hoverState.previewItemId = hovered
                                }
                            } else {
                                hoverState.previewItemId = hovered
                            }
                        }
                    } else {
                        hoverState.previewItemId = nil
                        hoverState.favoritesPopoverItemId = nil
                    }
                    return nil // Consume event
                }
                
                return event
            }
        }
    }
}