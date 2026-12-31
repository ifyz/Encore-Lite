#if ENCORE_MOBILE && ENCORE_IOS15
import CoreGraphics

enum SheetEditor {
    static func isComposer(_ className: String, editable: Bool, secure: Bool) -> Bool {
        let module = "ChatGPTMessageInputUI."
        return editable && !secure && (className.hasPrefix(module) || className.hasPrefix("NSKVONotifying_" + module))
    }
}

enum ComposerScroll {
    static func inset(_ probe: CGRect, in list: CGRect) -> Bool {
        !probe.isEmpty && !probe.isInfinite && list.contains(probe) &&
            list.minX < probe.minX && list.maxX > probe.maxX
    }

    static func matches(_ probe: CGRect, overlay: CGRect, list: CGRect) -> Bool {
        guard inset(probe, in: list), overlay.contains(probe) else { return false }
        return abs(overlay.minX - probe.minX) < 0.5 && abs(overlay.maxX - probe.maxX) < 0.5
    }

    static func fixedPanel(_ probe: CGRect, overlay: CGRect, window: CGRect, content: CGSize,
                           top: CGFloat, bottom: CGFloat) -> Bool {
        matches(probe, overlay: overlay, list: window) && abs(overlay.midX - window.midX) < 0.5 &&
            abs(overlay.height - window.height) < 0.5 && top > 0 && bottom > 0 &&
            abs(probe.minY - overlay.minY - top) < 0.5 && abs(overlay.maxY - probe.maxY - bottom) < 0.5 &&
            abs(content.width - probe.width) < 0.5 && abs(content.height - probe.height) < 0.5
    }

    static func displacedPicker(in panel: CGRect, icon: CGRect, label: CGRect, arrow: CGRect) -> Bool {
        guard !panel.isEmpty, !panel.isInfinite, !icon.isEmpty, !label.isEmpty, !arrow.isEmpty,
              panel.minX <= icon.minX, icon.maxX <= label.minX, label.maxX <= arrow.minX,
              arrow.maxX <= panel.maxX, icon.width <= 32, icon.height <= 32, label.height <= 32,
              EditorGeometry.matchesSize(icon.size, arrow.size),
              abs(icon.midY - label.midY) < 1, abs(arrow.midY - icon.midY) < 1
        else { return false }
        return min(icon.minY, label.minY, arrow.minY) >= panel.maxY && icon.midY <= panel.maxY + 48.5
    }

    static func visibleList(_ bounds: CGRect, editor: CGRect, bottomInset: CGFloat) -> CGRect? {
        guard !bounds.isEmpty, !bounds.isInfinite, !editor.isEmpty, bounds.contains(editor),
              editor.width >= bounds.width * 0.75, abs(editor.midX - bounds.midX) < 1,
              bottomInset.isFinite, bottomInset > 0 else { return nil }
        let compact = abs(editor.height - 44) < 0.5 && abs(bounds.maxY - editor.minY - 82) < 0.5
        let edge = editor.minY - (compact ? 16 : 48)
        guard edge > bounds.minY, edge >= bounds.maxY - bottomInset else { return nil }
        return CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: edge - bounds.minY)
    }

    static func paddedCapsule(_ row: CGRect, in target: CGRect) -> CGRect? {
        let padded = row.insetBy(dx: -8, dy: -6)
        guard abs(row.height - 48) < 0.5, row.width > 4 * row.height, !target.isInfinite,
              abs(target.width - row.width - 24) < 0.5, abs(target.height - 68) < 0.5,
              abs(target.midX - row.midX) < 0.5, abs(row.minY - target.minY - 8) < 0.5,
              target.contains(padded) else { return nil }
        return padded
    }

    static func duplicateTools(in row: CGRect, expanded: CGRect, compact: CGRect) -> Bool {
        guard !row.isEmpty, !row.isInfinite, row.width > 4 * row.height, abs(row.height - 48) < 0.5,
              row.insetBy(dx: -0.5, dy: -0.5).contains(expanded), expanded.contains(compact) else { return false }
        return abs(expanded.minX - row.minX) < 0.5 && abs(expanded.width - 48) < 0.5 &&
            abs(expanded.height - 48) < 0.5 && abs(compact.width - 44) < 0.5 &&
            abs(compact.height - 44) < 0.5 && abs(compact.midY - expanded.midY) < 0.5
    }

    static func preview(_ rect: CGRect, in row: CGRect) -> Bool {
        !rect.isEmpty && abs(row.height - 48) < 0.5 && rect.height <= 28 &&
            abs(rect.midY - row.midY) < 1 && row.insetBy(dx: 44, dy: 0).contains(rect)
    }
}
#endif
