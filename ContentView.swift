import SwiftUI
import SwiftData
import Combine

/// Vista contenedora visual con efecto translúcido nativo de macOS (Glassmorphism).
class GlobalState {
    static var hoveredItemId: PersistentIdentifier? = nil
}
class HoverState: ObservableObject {
    @Published var previewItemId: PersistentIdentifier? = nil
    @Published var favoritesPopoverItemId: PersistentIdentifier? = nil
}


public struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("maxHistoryItems") private var maxHistoryItems: Int = 50
    @AppStorage("appTheme") private var appTheme: String = "dark"
    @AppStorage("multiSelectionEnabled") private var multiSelectionEnabled: Bool = false
    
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
        ZStack {
            VisualEffectView(material: .popover, blendingMode: .behindWindow, state: .active)
                .ignoresSafeArea()
                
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
                            Color.clear.onChange(of: geo.frame(in: .global).minY) { _, _ in
                                if hoverState.previewItemId != nil { CustomFloatingPanelManager.shared.hideAll() }
                                if hoverState.favoritesPopoverItemId != nil { CustomFloatingPanelManager.shared.hideAll() }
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
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: true) {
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
                                    isMultiSelected: viewModel.multiSelectedItems.contains(item.id),
                                    action: {
                                        if multiSelectionEnabled && (NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift)) {
                                            viewModel.toggleMultiSelection(for: item)
                                        } else {
                                            if !viewModel.multiSelectedItems.isEmpty {
                                                viewModel.multiSelectedItems.removeAll()
                                            }
                                            viewModel.selectItem(item)
                                        }
                                    },
                                    hoverState: hoverState
                                )
                                .id(item.id)
                            }
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .clipboardWindowOpened)) { _ in
                        if let first = filteredItems.first {
                            proxy.scrollTo(first.id, anchor: .top)
                        }
                    }
                }
            }
            
            // Barra flotante de pegado múltiple
            if !viewModel.multiSelectedItems.isEmpty {
                HStack {
                    Text("\(viewModel.multiSelectedItems.count) elementos seleccionados")
                        .font(.system(size: 13, weight: .medium))
                    
                    Spacer()
                    
                    Button(action: {
                        withAnimation {
                            viewModel.multiSelectedItems.removeAll()
                        }
                    }) {
                        Text("Cancelar")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.borderless)
                    .onHover { isHovering in
                        if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                    }
                    
                    Button(action: {
                        viewModel.pasteMultiSelectedItems(allItems: allItems)
                    }) {
                        Text("Pegar")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.accentColor)
                            .foregroundStyle(.white)
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .onHover { isHovering in
                        if isHovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                    }
                }
                .padding(12)
                .background(Color(NSColor.controlBackgroundColor))
                .cornerRadius(8)
                .shadow(color: Color.black.opacity(0.1), radius: 3, x: 0, y: -1)
                .padding(.horizontal, 16)
                .padding(.top, 12) // Espaciado del ScrollView
                .padding(.bottom, 0) // No hay espacio con el footer
                .transition(.move(edge: .bottom).combined(with: .opacity))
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
            }
            .padding(.horizontal, 16)
            .padding(.top, viewModel.multiSelectedItems.isEmpty ? 12 : 8)
            .padding(.bottom, 16)
        }
        .frame(width: 450, height: 550)
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        
        // --- CUSTOM MODAL NUEVA CARPETA ---
        if showNewFolderAlert {
            Color.black.opacity(0.4)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showNewFolderAlert = false
                    }
                }
            
            VStack(spacing: 0) {
                // Cabecera: Título y texto de ayuda (estilo iOS)
                VStack(spacing: 4) {
                    Text("Nueva Carpeta")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.primary)
                    
                    Text("Introduce un nombre para la carpeta.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 20)
                .padding(.horizontal, 16)
                
                // Input de texto (estilo iOS)
                TextField("Nombre", text: $newFolderName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.1))
                    .cornerRadius(5)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(Color.primary.opacity(0.15), lineWidth: 0.5)
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                
                Divider()
                    .opacity(0.5)
                
                // Botones de acción (estilo iOS)
                HStack(spacing: 0) {
                    Button(action: {
                        newFolderName = ""
                        itemForFolderAssignment = nil
                        withAnimation(.easeInOut(duration: 0.15)) { showNewFolderAlert = false }
                    }) {
                        Text("Cancelar")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(Color.accentColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    
                    Divider()
                        .opacity(0.5)
                    
                    Button(action: {
                        let trimmed = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            viewModel.createOrAssignFolder(name: trimmed, for: itemForFolderAssignment)
                            if itemForFolderAssignment != nil {
                                try? modelContext.save()
                            }
                        }
                        newFolderName = ""
                        itemForFolderAssignment = nil
                        withAnimation(.easeInOut(duration: 0.15)) { showNewFolderAlert = false }
                    }) {
                        Text("Crear")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.accentColor.opacity(0.4) : Color.accentColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .frame(height: 44)
            }
            .background(
                Rectangle()
                    .fill(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: Color.black.opacity(0.15), radius: 20, x: 0, y: 10)
            .frame(width: 300)
            .transition(.scale(scale: 0.95).combined(with: .opacity))
        }
        } // Fin de ZStack principal
        .onReceive(NotificationCenter.default.publisher(for: .clipboardWindowOpened)) { _ in
            DispatchQueue.main.async {
                viewModel.resetState()
            }
        }
        .preferredColorScheme(appTheme == "light" ? .light : .dark)
        
        .background(
            GlobalShortcutHandlers(hoverState: hoverState)
        )
        .onAppear {
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 36 { // Enter
                    if !viewModel.multiSelectedItems.isEmpty {
                        viewModel.pasteMultiSelectedItems(allItems: allItems)
                        return nil // Consumir
                    } else if let hoveredId = GlobalState.hoveredItemId, let item = allItems.first(where: { $0.id == hoveredId }) {
                        viewModel.selectItem(item)
                        return nil // Consumir
                    }
                }
                return event
            }
        }
        .onReceive(timeRefresher) { _ in
            refreshTrigger.toggle()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ClearHistory"))) { _ in
            Task {
                await ClipboardMonitorService.shared.clearHistory(preserveFavorites: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .clipboardWindowClosed)) { _ in
            CustomFloatingPanelManager.shared.hideAllImmediately()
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
    @FocusState private var isFocused: Bool
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.primary.opacity(0.5))
            
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(selectedTab == .history ? "Buscar en el historial..." : "Buscar en favoritos...")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(Color.primary.opacity(0.4))
                }
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.primary)
                    .focused($isFocused)
            }
            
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
        .onReceive(NotificationCenter.default.publisher(for: .clipboardWindowOpened)) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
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
    var isMultiSelected: Bool = false
    let action: () -> Void
    
    @ObservedObject var hoverState: HoverState
    
    @State private var isHovered: Bool = false
    
    var body: some View {
        ZStack(alignment: .trailing) {
            // Contenido principal de la fila
            HStack(spacing: 12) {
                if item.type == .image, let data = item.imageData, let nsImage = NSImage(data: data) {
                    let imgW = nsImage.size.width
                    let imgH = nsImage.size.height
                    let maxW: CGFloat = 250
                    let maxH: CGFloat = 60
                    
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            maxWidth: imgW > maxW ? maxW : imgW,
                            maxHeight: imgH > maxH ? maxH : imgH,
                            alignment: .leading
                        )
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
                    .fill(isMultiSelected ? Color.accentColor.opacity(0.25) : (isHovered ? Color.primary.opacity(0.12) : Color.clear))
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
                    if CustomFloatingPanelManager.shared.activeFavoritesItemId == item.id { CustomFloatingPanelManager.shared.hideAll() } else { CustomFloatingPanelManager.shared.showFavorites(for: item, appTheme: appTheme, onToggleFavorite: { onToggleFavorite?() }, onSetFolder: { f in onSetFolder?(f) }, onRequestNewFolder: { onRequestNewFolder?() }, availableFolders: availableFolders) } 
                }) {
                    Label("Organizar Favoritos / Carpeta", systemImage: "star.fill")
                }
            }
            
            // Iconos sobrepuestos (Ojo y Estrella limpios sin fondo)
            HStack(spacing: 7) {
                // Icono del ojo (Outline blanco sin fondo)
                if isHovered {
                    Button(action: {
                        if CustomFloatingPanelManager.shared.activePreviewItemId == item.id {
                            CustomFloatingPanelManager.shared.hideAll()
                        } else {
                            CustomFloatingPanelManager.shared.showPreview(for: item, appTheme: appTheme)
                        }
                    }) {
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
                        if CustomFloatingPanelManager.shared.activeFavoritesItemId == item.id { CustomFloatingPanelManager.shared.hideAll() } else { CustomFloatingPanelManager.shared.showFavorites(for: item, appTheme: appTheme, onToggleFavorite: { onToggleFavorite?() }, onSetFolder: { f in onSetFolder?(f) }, onRequestNewFolder: { onRequestNewFolder?() }, availableFolders: availableFolders) }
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
            if CustomFloatingPanelManager.shared.activePreviewItemId == item.id {
                CustomFloatingPanelManager.shared.hideAll()
            }
            if CustomFloatingPanelManager.shared.activeFavoritesItemId == item.id {
                CustomFloatingPanelManager.shared.hideAll()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TogglePreview"))) { notification in
            if let targetId = notification.object as? SwiftData.PersistentIdentifier, targetId == item.id {
                if CustomFloatingPanelManager.shared.activePreviewItemId == item.id {
                    CustomFloatingPanelManager.shared.hideAll()
                } else {
                    CustomFloatingPanelManager.shared.showPreview(for: item, appTheme: appTheme)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ToggleFavorites"))) { notification in
            if let targetId = notification.object as? SwiftData.PersistentIdentifier, targetId == item.id {
                if CustomFloatingPanelManager.shared.activeFavoritesItemId == item.id {
                    CustomFloatingPanelManager.shared.hideAll()
                } else {
                    CustomFloatingPanelManager.shared.showFavorites(for: item, appTheme: appTheme, onToggleFavorite: { onToggleFavorite?() }, onSetFolder: { f in onSetFolder?(f) }, onRequestNewFolder: { onRequestNewFolder?() }, availableFolders: availableFolders)
                }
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
    
    // (Las propiedades AppStorage fueron removidas porque se leen estáticamente en la clausura)
    @State private var scrollMonitor: Any? = nil
    
    var body: some View {
        Group {
            Color.clear
        }
        .onAppear {
            scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                if let window = event.window {
                    if window == CustomFloatingPanelManager.shared.previewPanel || window == CustomFloatingPanelManager.shared.favoritesPanel {
                        return event
                    }
                }
                if CustomFloatingPanelManager.shared.previewPanel != nil || CustomFloatingPanelManager.shared.favoritesPanel != nil {
                    CustomFloatingPanelManager.shared.hideAll()
                }
                return event
            }
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                // ONLY intercept if the main popover is active (not Settings)
                if let keyWindow = NSApp.keyWindow, keyWindow.title == "Ajustes" || keyWindow.title == "Settings" || keyWindow.identifier?.rawValue.contains("Settings") == true {
                    return event
                }
                
                var favoriteShortcut = Shortcut(keyCode: 3, modifiers: 1048576) // Cmd+F
                if let decoded = try? JSONDecoder().decode(Shortcut.self, from: UserDefaults.standard.data(forKey: "customFavoriteShortcut") ?? Data()) {
                    favoriteShortcut = decoded
                }
                
                var previewShortcut = Shortcut(keyCode: 14, modifiers: 1048576) // Cmd+E
                if let decoded = try? JSONDecoder().decode(Shortcut.self, from: UserDefaults.standard.data(forKey: "customPreviewShortcut") ?? Data()) {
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
                        CustomFloatingPanelManager.shared.hideAll()
                        CustomFloatingPanelManager.shared.hideAll()
                    } else {
                        NotificationCenter.default.post(name: NSNotification.Name("ClearHistory"), object: nil)
                    }
                    return nil
                }
                
                // Favorito
                if keyCode == favoriteShortcut.keyCode && modifiers.rawValue == favoriteShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        NotificationCenter.default.post(name: NSNotification.Name("ToggleFavorites"), object: hovered)
                    } else {
                        CustomFloatingPanelManager.shared.hideAll()
                    }
                    return nil // Consume event
                }
                
                if keyCode == previewShortcut.keyCode && modifiers.rawValue == previewShortcut.modifiers {
                    if let hovered = GlobalState.hoveredItemId {
                        NotificationCenter.default.post(name: NSNotification.Name("TogglePreview"), object: hovered)
                    } else {
                        CustomFloatingPanelManager.shared.hideAll()
                    }
                    return nil // Consume event
                }
                
                return event
            }
        }
    }
}

import AppKit

class ScrollInterceptor {
    static let shared = ScrollInterceptor()
    private var isConsuming = false
    private var lastEventTime: TimeInterval = 0
    func shouldConsume(event: NSEvent, popoverIsOpen: Bool) -> Bool {
        let currentTime = Date().timeIntervalSince1970
        if event.phase == .began || event.phase == .mayBegin || (currentTime - lastEventTime > 0.08) {
            isConsuming = false
        }
        lastEventTime = currentTime
        if popoverIsOpen {
            isConsuming = true
        }
        return isConsuming
    }
}

class CustomFloatingPanelManager: ObservableObject {
    static let shared = CustomFloatingPanelManager()
    var previewPanel: NSPanel?
    var favoritesPanel: NSPanel?
    @Published var activePreviewItemId: SwiftData.PersistentIdentifier?
    @Published var activeFavoritesItemId: SwiftData.PersistentIdentifier?
    
    func showPreview(for item: ClipboardItem, appTheme: String) {
        hideAll()
        activePreviewItemId = item.id
        
        var width: CGFloat = 500
        var height: CGFloat = 500
        
        if item.type == .image, let data = item.imageData, let nsImage = NSImage(data: data) {
            let imageSize = nsImage.size
            let maxDimension: CGFloat = 600 // Tamaño máximo para pantallas completas
            
            if imageSize.width > maxDimension || imageSize.height > maxDimension {
                if imageSize.width > imageSize.height {
                    width = maxDimension
                    height = (imageSize.height / imageSize.width) * maxDimension
                } else {
                    height = maxDimension
                    width = (imageSize.width / imageSize.height) * maxDimension
                }
            } else {
                width = imageSize.width
                height = imageSize.height
            }
            
            // Sumar el padding de la vista (14 pt de cada lado)
            width += 28
            height += 28
            
            // Tamaño mínimo para evitar recuadros muy pequeños
            width = max(width, 200)
            height = max(height, 200)
        } else {
            let lines = item.content.components(separatedBy: .newlines)
            let longestLine = lines.max(by: { $1.count > $0.count })?.count ?? 0
            let estimatedWidth = CGFloat(longestLine) * 7.5 + 40
            width = min(480, max(260, estimatedWidth))
            
            // Allow the view to calculate its own height up to 480
            let rootView = FloatingPreviewView(item: item, appTheme: appTheme)
                .frame(width: width) // We don't constrain height here yet
            
            let hostingView = NSHostingView(rootView: rootView)
            hostingView.sizingOptions = [.intrinsicContentSize]
            hostingView.layout() // Force layout to get fitting size
            
            height = min(480, hostingView.fittingSize.height)
            hostingView.frame = NSRect(x: 0, y: 0, width: width, height: height)
            
            let panel = createPanel(with: hostingView)
            self.previewPanel = panel
            positionAndShow(panel)
            return
        }
        
        let rootView = FloatingPreviewView(item: item, appTheme: appTheme)
            .frame(width: width, height: height)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let panel = createPanel(with: hostingView)
        self.previewPanel = panel
        positionAndShow(panel)
    }
    
    func showFavorites(for item: ClipboardItem, appTheme: String, onToggleFavorite: @escaping () -> Void, onSetFolder: @escaping (String) -> Void, onRequestNewFolder: @escaping () -> Void, availableFolders: [String]) {
        hideAll()
        activeFavoritesItemId = item.id
        let rootView = FloatingFavoritesView(item: item, appTheme: appTheme, onToggleFavorite: onToggleFavorite, onSetFolder: onSetFolder, onRequestNewFolder: onRequestNewFolder, availableFolders: availableFolders)
            .frame(width: 280, height: 260)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(x: 0, y: 0, width: 280, height: 260)
        let panel = createPanel(with: hostingView)
        self.favoritesPanel = panel
        positionAndShow(panel)
    }
    
    func hideAll() {
        if let pPanel = previewPanel {
            self.previewPanel = nil
            self.activePreviewItemId = nil
            if let parent = pPanel.parent { parent.removeChildWindow(pPanel) }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                pPanel.animator().alphaValue = 0.0
            }, completionHandler: {
                pPanel.close()
            })
        }
        if let fPanel = favoritesPanel {
            self.favoritesPanel = nil
            self.activeFavoritesItemId = nil
            if let parent = fPanel.parent { parent.removeChildWindow(fPanel) }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.15
                fPanel.animator().alphaValue = 0.0
            }, completionHandler: {
                fPanel.close()
            })
        }
    }
    
    func hideAllImmediately() {
        if let pPanel = previewPanel {
            pPanel.alphaValue = 0.0
            pPanel.orderOut(nil)
            self.previewPanel = nil
            self.activePreviewItemId = nil
            if let parent = pPanel.parent { parent.removeChildWindow(pPanel) }
            pPanel.close()
        }
        if let fPanel = favoritesPanel {
            fPanel.alphaValue = 0.0
            fPanel.orderOut(nil)
            self.favoritesPanel = nil
            self.activeFavoritesItemId = nil
            if let parent = fPanel.parent { parent.removeChildWindow(fPanel) }
            fPanel.close()
        }
    }
    
    private func createPanel(with view: NSView) -> FloatingPanel {
        let panel = FloatingPanel(contentRect: view.bounds, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isFloatingPanel = true; panel.level = .popUpMenu; panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.backgroundColor = .clear; panel.hasShadow = true; panel.contentView = view
        return panel
    }
    
    private func positionAndShow(_ panel: NSPanel) {
        guard let window = AppDelegate.shared?.mainWindow else { return }
        // Espaciado horizontal uniforme de 16px y alineado por arriba (maxY)
        var newOrigin = NSPoint(x: window.frame.maxX + 16, y: window.frame.maxY - panel.frame.height)
        if let screen = window.screen {
            // Si no cabe a la derecha, poner a la izquierda
            if newOrigin.x + panel.frame.width > screen.visibleFrame.maxX {
                newOrigin.x = window.frame.minX - panel.frame.width - 16
            }
            // Si se sale por abajo de la pantalla, subirlo un poco
            if newOrigin.y < screen.visibleFrame.minY + 16 {
                newOrigin.y = screen.visibleFrame.minY + 16
            }
        }
        panel.setFrameOrigin(newOrigin)
        window.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)
    }
}

struct FloatingPreviewView: View {
    let item: ClipboardItem
    let appTheme: String

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack {
                if item.type == .image, let data = item.imageData, let nsImage = NSImage(data: data) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    ScrollView { 
                        Text(item.content)
                            .font(.system(size: 13, weight: .regular, design: .monospaced))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.padding(14).background(Group { if appTheme == "light" { Color.white } else { Rectangle().fill(.regularMaterial) } }.clipShape(RoundedRectangle(cornerRadius: 12))).preferredColorScheme(appTheme == "light" ? .light : .dark)
        }
    }
}

struct FloatingFavoritesView: View {
    let item: ClipboardItem
    let appTheme: String
    let onToggleFavorite: () -> Void; let onSetFolder: (String) -> Void; let onRequestNewFolder: () -> Void; let availableFolders: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: { onToggleFavorite(); CustomFloatingPanelManager.shared.hideAll() }) { HStack(spacing: 8) { Image(systemName: item.isFavorite ? "star.slash.fill" : "star.fill"); Text(item.isFavorite ? "Quitar de Favoritos" : "Marcar como Favorito") }.foregroundStyle(item.isFavorite ? Color.red : Color.primary) }.buttonStyle(.plain)
            Divider().opacity(0.6)
            Text("Mover a Carpeta").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 5) {
                    ForEach(["WhatsApp", "Ventas", "General"] + availableFolders.filter { $0 != "WhatsApp" && $0 != "Ventas" && $0 != "General" }, id: \.self) { folderName in
                        Button(action: { if !item.isFavorite { onToggleFavorite() }; onSetFolder(folderName); CustomFloatingPanelManager.shared.hideAll() }) {
                            HStack(spacing: 8) {
                                Image(systemName: folderName == "WhatsApp" ? "message.fill" : (folderName == "Ventas" ? "dollarsign.circle.fill" : "folder.fill")).foregroundStyle(item.folderName == folderName ? Color.accentColor : Color.primary.opacity(0.6))
                                Text(folderName).font(.system(size: 12, weight: item.folderName == folderName ? .bold : .medium)).foregroundStyle(.primary)
                                Spacer()
                                if item.folderName == folderName { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.accentColor) }
                            }.padding(.horizontal, 10).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 8).fill(item.folderName == folderName ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06)))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Divider().opacity(0.6)
            Button(action: { CustomFloatingPanelManager.shared.hideAll(); onRequestNewFolder() }) { HStack(spacing: 8) { Image(systemName: "plus.circle.fill"); Text("Nueva Carpeta...") }.foregroundStyle(Color.accentColor) }.buttonStyle(.plain)
        }.padding(14).frame(width: 280).background(Group { if appTheme == "light" { Color.white } else { Rectangle().fill(.regularMaterial) } }.clipShape(RoundedRectangle(cornerRadius: 12))).preferredColorScheme(appTheme == "light" ? .light : .dark)
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode
    var state: NSVisualEffectView.State = .active
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}
