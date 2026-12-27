import AppKit
import Foundation
import SwiftData
import SwiftUI

struct AbstractAvatarPreset: Identifiable, Equatable {
    let id: String
    let label: String
    let colors: [String]
    let symbol: String
}

enum AvatarLibrary {
    static let presets: [AbstractAvatarPreset] = [
        AbstractAvatarPreset(id: "nebula", label: "Nebula", colors: ["#A78BFA", "#22D3EE"], symbol: "sparkles"),
        AbstractAvatarPreset(id: "aurora", label: "Aurora", colors: ["#5EEAD4", "#7C9CFF"], symbol: "moon.stars.fill"),
        AbstractAvatarPreset(id: "solar", label: "Solar", colors: ["#FBBF24", "#F472B6"], symbol: "sun.max.fill"),
        AbstractAvatarPreset(id: "horizon", label: "Horizon", colors: ["#7C9CFF", "#A78BFA"], symbol: "circle.hexagongrid.fill"),
        AbstractAvatarPreset(id: "bloom", label: "Bloom", colors: ["#F472B6", "#F87171"], symbol: "leaf.fill"),
        AbstractAvatarPreset(id: "pulse", label: "Pulse", colors: ["#22D3EE", "#5EEAD4"], symbol: "waveform.path.ecg"),
    ]

    static func preset(for id: String?) -> AbstractAvatarPreset {
        presets.first { $0.id == id } ?? presets[0]
    }
}

enum ProfileValidationError: LocalizedError, Equatable {
    case emptyName
    case emptyUsername
    case invalidUsernameCharacters
    case usernameTooShort
    case duplicateUsername

    var errorDescription: String? {
        switch self {
        case .emptyName:
            "Please enter your display name."
        case .emptyUsername:
            "Please choose a username."
        case .invalidUsernameCharacters:
            "Usernames can only contain letters, numbers, and underscores."
        case .usernameTooShort:
            "Username must be at least 2 characters."
        case .duplicateUsername:
            "That username is already used by another local profile."
        }
    }
}

enum ProfileService {
    static func normalizedUsername(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizedName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @MainActor
    static func validate(
        name: String,
        username: String,
        excludingProfileID: UUID? = nil,
        in ctx: ModelContext
    ) -> ProfileValidationError? {
        let cleanName = normalizedName(name)
        guard !cleanName.isEmpty else { return .emptyName }

        let cleanUsername = normalizedUsername(username)
        guard !cleanUsername.isEmpty else { return .emptyUsername }
        guard cleanUsername.count >= 2 else { return .usernameTooShort }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        guard cleanUsername.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return .invalidUsernameCharacters
        }

        let lower = cleanUsername.lowercased()
        let existing = (try? ctx.fetch(FetchDescriptor<UserProfile>())) ?? []
        let conflict = existing.contains { profile in
            profile.id != excludingProfileID && profile.username.lowercased() == lower
        }
        return conflict ? .duplicateUsername : nil
    }
}

enum AvatarStorage {
    private static var avatarsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("FocusDeck/Avatars", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Saves a downscaled JPEG copy into local Application Support and returns its opaque filename.
    static func saveImage(_ image: NSImage, profileID: UUID) -> String? {
        guard let resized = resize(image: image, maxDimension: 512),
              let tiff = resized.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.86])
        else { return nil }

        let filename = "\(profileID.uuidString)-\(Int(Date().timeIntervalSince1970)).jpg"
        let dest = avatarsDirectory.appendingPathComponent(filename)
        do {
            try jpeg.write(to: dest, options: .atomic)
            return filename
        } catch {
            return nil
        }
    }

    static func loadImage(filename: String?) -> NSImage? {
        guard let filename, !filename.isEmpty else { return nil }
        let safeName = (filename as NSString).lastPathComponent
        let url = avatarsDirectory.appendingPathComponent(safeName)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return NSImage(contentsOf: url)
    }

    static func deleteImage(filename: String?) {
        guard let filename, !filename.isEmpty else { return }
        let safeName = (filename as NSString).lastPathComponent
        let url = avatarsDirectory.appendingPathComponent(safeName)
        try? FileManager.default.removeItem(at: url)
    }

    private static func resize(image: NSImage, maxDimension: CGFloat) -> NSImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = NSSize(width: round(size.width * scale), height: round(size.height * scale))
        let out = NSImage(size: target)
        out.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: target),
                   from: NSRect(origin: .zero, size: size),
                   operation: .copy,
                   fraction: 1)
        out.unlockFocus()
        return out
    }
}

/// Reusable circular avatar view handling image files (with graceful fallback), abstract presets, and initials.
struct ProfileAvatarView: View {
    var name: String
    var avatarKind: AvatarKind
    var avatarPreset: String?
    var avatarFilename: String?
    var previewImage: NSImage? = nil
    var size: CGFloat = 34

    private var initials: String {
        let parts = name.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "FD" : letters.uppercased()
    }

    var body: some View {
        Group {
            switch avatarKind {
            case .image:
                if let img = previewImage ?? AvatarStorage.loadImage(filename: avatarFilename) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    initialsBadge
                }
            case .abstract:
                let preset = AvatarLibrary.preset(for: avatarPreset)
                ZStack {
                    LinearGradient(
                        colors: preset.colors.map(Color.init(hex:)),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: preset.symbol)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                }
            case .initials:
                initialsBadge
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var initialsBadge: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: Theme.primaryHex), Color(hex: "#22D3EE").opacity(0.8)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(initials)
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
    }
}
