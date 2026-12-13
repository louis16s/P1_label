import Foundation

/// Shared document safety limits. Keeping these in one value type prevents
/// file import, editing and rendering from silently accepting different
/// bounds.
enum DocumentLimits {
    static let maximumLayerCount = 10_000
    static let maximumNameLength = 512
    static let maximumTextLength = 32_768
    static let maximumImageBytes = 32 * 1_024 * 1_024
    static let maximumDocumentImageBytes = 64 * 1_024 * 1_024
    static let minimumDimensionMM = 0.125
}
