import SwiftUI
import ImageIO
import Observation

struct CapturedPhoto: Identifiable {
    let id = UUID()
    /// Full-resolution JPEG exactly as captured (this is what gets uploaded).
    let jpegData: Data
    /// Small decoded image for the UI, so we don't hold several 12MP bitmaps in memory.
    let thumbnail: UIImage

    init?(jpegData: Data) {
        guard let thumb = CapturedPhoto.makeThumbnail(from: jpegData) else { return nil }
        self.jpegData = jpegData
        self.thumbnail = thumb
    }

    private static func makeThumbnail(from data: Data, maxPixelSize: Int = 600) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // respects EXIF orientation
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// State for one customer, from entering their details until "Next Customer".
@Observable
final class PhotoSession {
    static let maxSelection = 5

    var customerName = ""
    var phoneNumber = ""
    var email = ""
    private(set) var photos: [CapturedPhoto] = []
    /// Ordered, so the selection badges show 1...5 in the order tapped.
    private(set) var selectedIDs: [UUID] = []

    var selectedPhotos: [CapturedPhoto] {
        selectedIDs.compactMap { id in photos.first { $0.id == id } }
    }

    /// E.164 form (e.g. +15551234567), or nil if the number isn't valid.
    var normalizedPhone: String? { PhoneNumber.normalize(phoneNumber) }

    /// Trimmed email address, or nil if it isn't a plausible address.
    var normalizedEmail: String? { EmailAddress.normalize(email) }

    var firstName: String {
        customerName.trimmingCharacters(in: .whitespaces)
            .split(separator: " ").first.map(String.init) ?? ""
    }

    /// Customer's folder in S3, e.g. "José Núñez" + "(555) 123-4567" → "jose-nunez-4567".
    /// Only a-z, 0-9 and "-", so it's safe in a URL without encoding.
    var uploadFolderName: String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789")
        let folded = customerName
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()

        var slug = ""
        for scalar in folded.unicodeScalars {
            if allowed.contains(scalar) {
                slug.unicodeScalars.append(scalar)
            } else if !slug.isEmpty, !slug.hasSuffix("-") {
                slug.append("-") // spaces, apostrophes, etc. become a single dash
            }
        }
        slug = String(slug.prefix(40))
        while slug.hasSuffix("-") { slug.removeLast() }
        if slug.isEmpty { slug = "customer" } // e.g. names in non-Latin scripts

        let last4 = String(phoneNumber.filter(\.isNumber).suffix(4))
        return last4.isEmpty ? slug : "\(slug)-\(last4)"
    }

    func add(_ photo: CapturedPhoto) {
        photos.append(photo)
    }

    func selectionIndex(of id: UUID) -> Int? {
        selectedIDs.firstIndex(of: id)
    }

    /// Returns false if the selection limit was hit.
    @discardableResult
    func toggleSelection(_ id: UUID) -> Bool {
        if let index = selectedIDs.firstIndex(of: id) {
            selectedIDs.remove(at: index)
            return true
        }
        guard selectedIDs.count < Self.maxSelection else { return false }
        selectedIDs.append(id)
        return true
    }

    func reset() {
        customerName = ""
        phoneNumber = ""
        email = ""
        photos = []
        selectedIDs = []
    }
}

enum EmailAddress {
    /// Deliberately simple: something@something.tld, no spaces. The mail app does the real validation.
    static func normalize(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$"#
        return trimmed.range(of: pattern, options: .regularExpression) != nil ? trimmed : nil
    }
}

enum PhoneNumber {
    static func normalize(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        let digits = trimmed.filter(\.isNumber)
        if trimmed.hasPrefix("+") {
            return (8...15).contains(digits.count) ? "+" + digits : nil
        }
        if AppConfig.defaultCountryCode == "1" {
            if digits.count == 10 { return "+1" + digits }
            if digits.count == 11, digits.hasPrefix("1") { return "+" + digits }
            return nil
        }
        return (6...14).contains(digits.count) ? "+" + AppConfig.defaultCountryCode + digits : nil
    }
}
