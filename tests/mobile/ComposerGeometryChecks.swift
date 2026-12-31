// Build with EditorGeometry.swift and ComposerGeometry.swift using ENCORE_MOBILE and ENCORE_IOS15.
import CoreGraphics

@main private struct ComposerGeometryChecks {
    static func checkComposerScroll() {
        let list = CGRect(x: 0, y: 0, width: 428, height: 926)
        let overlay = list.insetBy(dx: 12, dy: 0)
        for height: CGFloat in [345, 377, 701] {
            let probe = CGRect(x: 12, y: 91, width: 404, height: height)
            let bottom = list.maxY - probe.maxY
            let panel = CGRect(origin: .zero, size: probe.size)
            let icon = CGRect(x: 12.7, y: height - 36.7, width: 23, height: 25.7)
            let label = CGRect(x: 48, y: height - 34, width: 96.3, height: 20.3)
            let arrow = icon.offsetBy(dx: 133, dy: 0)
            func displaced(_ delta: CGFloat, text: CGRect, end: CGRect) -> Bool {
                ComposerScroll.displacedPicker(in: panel, icon: icon.offsetBy(dx: 0, dy: delta),
                                                label: text.offsetBy(dx: 0, dy: delta),
                                                arrow: end.offsetBy(dx: 0, dy: delta))
            }
            precondition(displaced(72, text: label, end: arrow))
            precondition(!displaced(0, text: label, end: arrow))
            precondition(!displaced(30, text: label, end: arrow))
            precondition(!displaced(124, text: label, end: arrow))
            precondition(!displaced(72, text: label.offsetBy(dx: 0, dy: 4), end: arrow))
            precondition(!displaced(72, text: label.offsetBy(dx: -16, dy: 0), end: arrow))
            precondition(!displaced(72, text: label, end: arrow.offsetBy(dx: 270, dy: 0)))
            precondition(!displaced(72, text: .zero, end: arrow))
            func fixed(_ size: CGSize, inset: CGFloat) -> Bool {
                ComposerScroll.fixedPanel(probe, overlay: overlay, window: list, content: size, top: 91, bottom: inset)
            }
            precondition(fixed(probe.size, inset: bottom))
            precondition(!fixed(probe.size, inset: bottom - 1))
            precondition(!fixed(probe.size, inset: .nan))
            precondition(!fixed(CGSize(width: 404, height: height + 1), inset: bottom))
            precondition(!fixed(CGSize(width: 405, height: height), inset: bottom))
            precondition(!ComposerScroll.fixedPanel(probe, overlay: list, window: list, content: probe.size,
                                                    top: 91, bottom: bottom))
            precondition(!ComposerScroll.fixedPanel(probe, overlay: overlay, window: list, content: probe.size,
                                                    top: 163, bottom: bottom - 72))
            precondition(ComposerScroll.matches(probe, overlay: overlay, list: list))
            precondition(!ComposerScroll.matches(probe, overlay: list, list: overlay))
            precondition(!ComposerScroll.matches(probe, overlay: overlay, list: overlay))
            precondition(!ComposerScroll.matches(probe, overlay: overlay.offsetBy(dx: 1, dy: 0), list: list))
            precondition(!ComposerScroll.matches(probe, overlay: list, list: list))
            precondition(!ComposerScroll.matches(probe, overlay: overlay, list: list.offsetBy(dx: 30, dy: 0)))
            precondition(!ComposerScroll.matches(probe, overlay: overlay.offsetBy(dx: 0, dy: 140), list: list))
        }
        precondition(!ComposerScroll.matches(.zero, overlay: overlay, list: list))
        precondition(!ComposerScroll.inset(.infinite, in: list))
        precondition(!ComposerScroll.inset(CGRect(x: 0, y: 91, width: 404, height: 377), in: list))
        precondition(ComposerScroll.matches(CGRect(x: 12, y: 163, width: 404, height: 377), overlay: overlay, list: list))
        let collapsed = CGRect(x: 34, y: 844, width: 360, height: 44.33)
        let expanded = CGRect(x: 34, y: 797, width: 360, height: 50)
        let focused = CGRect(x: 12, y: 473, width: 404, height: 50)
        func visible(_ editor: CGRect, inset: CGFloat) -> CGRect? {
            ComposerScroll.visibleList(list, editor: editor, bottomInset: inset)
        }
        precondition(visible(collapsed, inset: 192) == CGRect(x: 0, y: 0, width: 428, height: 828))
        precondition(visible(collapsed, inset: 98)?.maxY == 828)
        precondition(visible(collapsed, inset: 97) == nil)
        precondition(visible(collapsed.offsetBy(dx: 0, dy: -72), inset: 326)?.maxY == 724)
        precondition(visible(CGRect(x: 34, y: 844, width: 360, height: 50), inset: 192)?.maxY == 796)
        precondition(visible(expanded, inset: 326)?.maxY == 749)
        precondition(visible(focused, inset: 650)?.maxY == 425)
        precondition(visible(focused, inset: 192) == nil)
        precondition(visible(collapsed, inset: 34) == nil)
        precondition(visible(collapsed, inset: .nan) == nil)
        precondition(visible(collapsed, inset: .infinity) == nil)
        precondition(visible(expanded.offsetBy(dx: 6, dy: 0), inset: 326) == nil)
        precondition(visible(expanded.insetBy(dx: 80, dy: 0), inset: 326) == nil)
        precondition(visible(expanded.offsetBy(dx: 0, dy: 90), inset: 326) == nil)
        precondition(visible(.zero, inset: 326) == nil)
        precondition(visible(focused.offsetBy(dx: 0, dy: -440), inset: 926) == nil)
        precondition(ComposerScroll.visibleList(.zero, editor: collapsed, bottomInset: 192) == nil)
        let row = CGRect(x: 0, y: 0, width: 360, height: 48)
        let back = CGRect(x: 0, y: 0, width: 48, height: 48)
        let front = CGRect(x: 3, y: 2, width: 44, height: 44)
        precondition(ComposerScroll.duplicateTools(in: row, expanded: back, compact: front))
        let origin = CGPoint(x: 34, y: 844)
        let located = CGRect(origin: origin, size: row.size)
        let target = CGRect(x: 22, y: 836, width: 384, height: 68)
        let padded = CGRect(x: 26, y: 838, width: 376, height: 60)
        precondition(ComposerScroll.paddedCapsule(located, in: target) == padded)
        precondition(padded.midY == located.midY && padded.midX == located.midX)
        precondition(padded.minY - visible(collapsed, inset: 192)!.maxY == 10)
        precondition(ComposerScroll.paddedCapsule(located, in: target.offsetBy(dx: 1, dy: 0)) == nil)
        let settling = located.insetBy(dx: 0.01, dy: 0.01).offsetBy(dx: 0, dy: 0.15)
        precondition(ComposerScroll.paddedCapsule(settling, in: target) != nil)
        precondition(ComposerScroll.paddedCapsule(located, in: target.insetBy(dx: 1, dy: 0)) == nil)
        precondition(ComposerScroll.paddedCapsule(located, in: target.offsetBy(dx: 0, dy: 1)) == nil)
        precondition(ComposerScroll.paddedCapsule(located, in: .infinite) == nil)
        precondition(ComposerScroll.paddedCapsule(expanded, in: target) == nil)
        precondition(ComposerScroll.paddedCapsule(focused, in: target) == nil)
        precondition(ComposerScroll.duplicateTools(in: located, expanded: back.offsetBy(dx: 34, dy: 843.99),
                                                  compact: front.offsetBy(dx: 34, dy: 844)))
        precondition(!ComposerScroll.duplicateTools(in: row, expanded: front, compact: back))
        precondition(!ComposerScroll.duplicateTools(in: row, expanded: back, compact: back))
        precondition(!ComposerScroll.duplicateTools(in: row, expanded: back, compact: front.offsetBy(dx: 44, dy: 0)))
        precondition(!ComposerScroll.duplicateTools(in: row, expanded: back, compact: front.offsetBy(dx: 0, dy: 1)))
        precondition(!ComposerScroll.duplicateTools(in: row, expanded: back.offsetBy(dx: 1, dy: 0), compact: front))
        let tall = CGRect(x: 0, y: 0, width: 404, height: 92)
        precondition(!ComposerScroll.duplicateTools(in: tall, expanded: back, compact: front))
        precondition(!ComposerScroll.duplicateTools(in: .zero, expanded: back, compact: front))
        precondition(!ComposerScroll.duplicateTools(in: .infinite, expanded: back, compact: front))
        precondition(!ComposerScroll.duplicateTools(in: row, expanded: back, compact: .zero))
        let preview = CGRect(x: 85, y: 858, width: 190, height: 20.33)
        precondition(ComposerScroll.preview(preview, in: located))
        precondition(ComposerScroll.preview(CGRect(x: 85, y: 858, width: 250.3, height: 20.33), in: located))
        precondition(!ComposerScroll.preview(preview.offsetBy(dx: -12, dy: 0), in: located))
        precondition(!ComposerScroll.preview(preview.offsetBy(dx: 0, dy: 4), in: located))
        precondition(!ComposerScroll.preview(preview.offsetBy(dx: 90, dy: 0), in: located))
        precondition(!ComposerScroll.preview(preview, in: tall))
        precondition(!ComposerScroll.preview(front, in: row))
        precondition(!ComposerScroll.preview(.zero, in: located))
        print("Composer scroll passed keyboard and overlapping list checks")
    }

    static func main() {
        checkComposerScroll()
        let name = "ChatGPTMessageInputUI.MessageInputUITextView"
        precondition(SheetEditor.isComposer(name, editable: true, secure: false))
        precondition(SheetEditor.isComposer("NSKVONotifying_" + name, editable: true, secure: false))
        precondition(!SheetEditor.isComposer(name, editable: true, secure: true))
        precondition(!SheetEditor.isComposer(name, editable: false, secure: false))
        precondition(!SheetEditor.isComposer("UITextView", editable: true, secure: false))
        precondition(!SheetEditor.isComposer("Other" + name, editable: true, secure: false))
        print("Composer class checks passed")
    }
}
