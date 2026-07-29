import Foundation
import SwiftData

/// Modelo de SwiftData para persistir los elementos copiados del portapapeles.
@Model
public final class ClipboardItem {
    @Attribute(.unique) public var id: UUID
    public var content: String
    @Attribute(.externalStorage) public var imageData: Data?
    public var timestamp: Date
    public var typeString: String
    public var isFavorite: Bool
    public var folderName: String?
    
    public init(id: UUID = UUID(), content: String = "", imageData: Data? = nil, timestamp: Date = Date(), isFavorite: Bool = false, folderName: String? = nil) {
        self.id = id
        self.content = content
        self.imageData = imageData
        self.timestamp = timestamp
        self.isFavorite = isFavorite
        self.folderName = folderName
        if imageData != nil {
            self.typeString = ClipboardType.image.rawValue
        } else {
            self.typeString = ClipboardItem.classify(content: content).rawValue
        }
    }
    
    /// Tipo enum para manejar con seguridad tipada la interfaz de usuario.
    public enum ClipboardType: String, Codable, CaseIterable {
        case text = "Text"
        case link = "Link"
        case code = "Code"
        case image = "Image"
        
        public var iconName: String {
            switch self {
            case .text: return "doc.text"
            case .link: return "link"
            case .code: return "chevron.left.forwardslash.chevron.right"
            case .image: return "photo.fill"
            }
        }
        
        public var displayName: String {
            switch self {
            case .text: return "Texto"
            case .link: return "Enlace"
            case .code: return "Código"
            case .image: return "Imagen"
            }
        }
    }
    
    /// Devuelve el tipo enum a partir del string persistido.
    public var type: ClipboardType {
        ClipboardType(rawValue: typeString) ?? .text
    }
    
    /// Clasifica de manera básica el texto para detectar si es un enlace, código o texto plano.
    private static func classify(content: String) -> ClipboardType {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Detección de Enlaces (URLs)
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let range = NSRange(location: 0, length: trimmed.utf16.count)
            let matches = detector.matches(in: trimmed, options: [], range: range)
            if let firstMatch = matches.first, firstMatch.range.location == 0, firstMatch.range.length == trimmed.utf16.count {
                return .link
            }
        }
        
        // Detección básica de Código
        let codeIndicators = [
            "{", "}", "import ", "func ", "class ", "let ", "var ",
            "const ", "def ", "function ", "<html>", "</div>", "struct ",
            "public ", "private ", "NSLog", "println", "console.log"
        ]
        
        let lines = trimmed.components(separatedBy: .newlines)
        var codeScore = 0
        
        for line in lines {
            let lineTrimmed = line.trimmingCharacters(in: .whitespaces)
            for indicator in codeIndicators {
                if lineTrimmed.hasPrefix(indicator) || lineTrimmed.contains(indicator) {
                    codeScore += 1
                }
            }
        }
        
        // Si hay varios indicadores de código o llaves cerradas/abiertas, clasificar como código
        if codeScore >= 2 || (trimmed.contains("{") && trimmed.contains("}")) {
            return .code
        }
        
        return .text
    }
}
