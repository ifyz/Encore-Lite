#if ENCORE_MOBILE && ENCORE_IOS15
import UIKit

// The sidebar panel and the full-screen list overlap. Track the live composer
// independently of its collapsed preview, and undo the masks when the probe moves.

@MainActor final class ComposerList: NSObject {
    static var enabled: Bool { usesTrackedRefresh() }
    static let probes = NSMapTable<UITextView, ScrollProbe>.weakToWeakObjects()
    weak var probe: ScrollProbe?
    private weak var panel: UIScrollView?
    private var panelSize = CGSize.zero
    private weak var platform: UIView?
    private weak var editor: UITextView?
    private var mask: CAGradientLayer?
    private var searches = 0
    private weak var compactRow: UIView?
    private var restoreCapsule: (() -> Void)?
    private weak var preview: UIView?
    private lazy var editorMask = CALayer()
    private lazy var previewMask = CALayer()
    private lazy var hiddenTools = NSHashTable<UIView>.weakObjects()

    static func sidePan(in host: UIView) -> UIPanGestureRecognizer? {
        var candidate = host.superview
        for _ in 0..<16 {
            guard let ancestor = candidate, !(ancestor is UIWindow) else { break }
            if String(cString: object_getClassName(ancestor)).contains("ModernSideMenuSurfaceContainerView") {
                return ancestor.superview?.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first
            }
            candidate = ancestor.superview
        }
        return nil
    }

    static func watchSidebar(_ probe: ScrollProbe, in host: UIView, panel: UIScrollView) -> NSKeyValueObservation? {
        guard let window = panel.window, panel.superview === host, panel.bounds.height == window.bounds.height,
              panel.bounds.width < window.bounds.width, isComposerHost(host), let pan = sidePan(in: host) else { return nil }
        return pan.observe(\.state) { [weak probe, weak panel] gesture, _ in
            MainActor.assumeIsolated {
                guard let probe, let panel, probe.scroll === panel, let host = panel.superview else { return }
                if gesture.state == .began {
                    guard let editor = findEditor(in: host), editor.isFirstResponder,
                          let owner = probes.object(forKey: editor), let list = owner.scroll as? UITableView,
                          list.superview?.superview?.isUserInteractionEnabled == false,
                          Self.host(of: list) === host else { return }
                    owner.pendingSidebarHost = host
                    probe.sidebarActive = true
                    probe.handle?(panel)
                } else if probe.sidebarActive, gesture.state != .changed {
                    probe.sidebarActive = false
                    probe.requestSample()
                }
            }
        }
    }

    private static func isComposerHost(_ host: UIView) -> Bool {
        host.gestureRecognizers?.contains(where: {
            String(cString: object_getClassName($0)).contains("ChatGPTMessageInputUI22ComposerHoldRecognizer")
        }) == true
    }

    static func host(of list: UITableView) -> UIView? {
        guard let holder = list.superview, holder.bounds.size == list.window?.bounds.size,
              String(cString: object_getClassName(holder)).contains("ListRepresentable") else { return nil }
        var parent = holder.superview
        for _ in 0..<2 {
            guard let host = parent else { break }
            if isComposerHost(host) { return host }
            parent = host.superview
        }
        return nil
    }

    func restore() {
        panel = nil
        guard platform != nil || editor != nil || mask != nil || searches != 0 else { return }
        probe?.pendingSidebarHost = nil
        NotificationCenter.default.removeObserver(self)
        if let editor, Self.probes.object(forKey: editor) === probe {
            Self.probes.removeObject(forKey: editor)
        }
        restoreTools()
        if let platform, let mask, platform.layer.mask === mask { platform.layer.mask = nil }
        platform = nil
        editor = nil
        mask = nil
        searches = 0
    }

    private static func findEditor(in host: UIView) -> UITextView? {
        for child in host.subviews.reversed() where !child.isHidden && !(child is UIScrollView) {
            guard let first = child.subviews.first else { continue }
            let presenter = first is UITextView ? child : first
            guard let field = presenter.subviews.first as? UITextView,
                  String(cString: object_getClassName(presenter)).contains("CodexRemoteThread27CodexRemoteComposerTextView"),
                  SheetEditor.isComposer(NSStringFromClass(type(of: field)), editable: field.isEditable,
                                         secure: field.isSecureTextEntry) else { continue }
            return field
        }
        return nil
    }

    private func observe(_ field: UITextView) {
        editor = field
        Self.probes.setObject(probe, forKey: field)
        let center = NotificationCenter.default
        for name in [UITextView.textDidBeginEditingNotification, UITextView.textDidEndEditingNotification] {
            center.addObserver(self, selector: #selector(resample(_:)), name: name, object: field)
        }
        for name in [UIResponder.keyboardDidHideNotification, UIApplication.didBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(resample(_:)), name: name, object: nil)
        }
    }

    @objc private func resample(_ notification: Notification) {
        if notification.name == UITextView.textDidBeginEditingNotification { restoreTools() }
        probe?.requestSample()
    }

    private func restoreTools() {
        restoreCapsule?()
        restoreCapsule = nil
        if let compactRow, compactRow.layer.mask === editorMask { compactRow.layer.mask = nil }
        compactRow = nil
        if let preview, preview.layer.mask === previewMask { preview.layer.mask = nil }
        preview = nil
        for tool in hiddenTools.allObjects { tool.isHidden = false }
        hiddenTools.removeAllObjects()
    }

    private func fitCapsule(to row: UIView) {
        guard let host = row.superview, let layers = host.layer.sublayers,
              let index = layers.firstIndex(of: row.layer), index >= 2,
              let background = layers[index - 1].delegate as? UIView, background.superview === host,
              String(cString: object_getClassName(background)).hasSuffix("_UIGraphicsView"),
              background.subviews.isEmpty, background.transform.isIdentity,
              abs(background.layer.cornerRadius - 24) < 0.5,
              let target = layers[index - 2].delegate as? UIView, target.superview === host,
              String(cString: object_getClassName(target)).contains("GestureProbe"),
              let padded = ComposerScroll.paddedCapsule(row.frame, in: target.frame),
              abs(background.frame.midX - padded.midX) < 0.5, abs(background.frame.midY - padded.midY) < 0.5,
              abs(background.bounds.width - row.frame.width) < 0.5,
              abs(background.bounds.height - row.frame.height) < 0.5 else { return }
        let original = background.frame
        let radius = background.layer.cornerRadius
        UIView.performWithoutAnimation {
            background.frame = padded
            background.layer.cornerRadius = padded.height / 2
        }
        restoreCapsule = { [weak background] in
            guard let background else { return }
            UIView.performWithoutAnimation {
                if background.transform.isIdentity, background.frame == padded { background.frame = original }
                if background.layer.cornerRadius == padded.height / 2 { background.layer.cornerRadius = radius }
            }
        }
    }

    private func compactControls(in row: UIView) -> (tools: [UIView], preview: UIView?)? {
        guard !row.isUserInteractionEnabled, abs(row.bounds.height - 48) < 0.5, let host = row.superview,
              let layers = host.layer.sublayers, let start = layers.firstIndex(of: row.layer) else { return nil }
        let strip = row.convert(row.bounds, to: host)
        let region = strip.insetBy(dx: -0.5, dy: -0.5)
        var expanded: CGRect?
        var compact = false
        var tools: [UIView] = []
        for layer in layers.dropFirst(start + 1).prefix(16) {
            guard let child = layer.delegate as? UIView, child.superview === host,
                  region.contains(child.convert(child.bounds, to: host)) else { continue }
            if compact {
                if child.isUserInteractionEnabled, ComposerScroll.preview(child.frame, in: strip),
                   String(cString: object_getClassName(child)).hasSuffix("CGDrawingView") {
                    return (tools, child)
                }
                continue
            }
            if let anchor = layer.sublayers?.first, anchor.bounds.width >= 43,
               let source = anchor.sublayers?.first?.delegate,
               String(cString: object_getClassName(source)).contains("ElevatedPresentationSourceElementView") {
                let frame = anchor.convert(anchor.bounds, to: host.layer)
                if child.isUserInteractionEnabled {
                    guard let expanded, !child.isHidden, child.alpha > 0,
                          ComposerScroll.duplicateTools(in: strip, expanded: expanded, compact: frame) else { return nil }
                    compact = true
                    continue
                }
                if expanded == nil { expanded = frame }
            }
            if expanded != nil, !child.isUserInteractionEnabled { tools.append(child) }
        }
        return compact ? (tools, nil) : nil
    }

    private func updateTools(_ field: UITextView) {
        guard !field.isFirstResponder, let row = field.superview?.superview,
              row.layer.mask == nil || row.layer.mask === editorMask,
              let controls = compactControls(in: row) else {
            restoreTools()
            return
        }
        if row !== compactRow {
            restoreTools()
            compactRow = row
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(400)) { [weak self, weak row] in
                guard let self, let row, row.window != nil, self.compactRow === row,
                      self.editor?.isFirstResponder == false else { return }
                self.probe?.requestSample()
            }
        }
        fitCapsule(to: row)
        if row.layer.mask == nil {
            editorMask.frame = row.bounds
            row.layer.mask = editorMask
        }
        let draft = field.hasText ? controls.preview : nil
        if draft !== preview {
            if let preview, preview.layer.mask === previewMask { preview.layer.mask = nil }
            preview = draft
        }
        if let draft, draft.layer.mask == nil {
            previewMask.frame = draft.bounds
            draft.layer.mask = previewMask
        }
        for old in hiddenTools.allObjects where !controls.tools.contains(old) {
            old.isHidden = false
            hiddenTools.remove(old)
        }
        for tool in controls.tools where !tool.isHidden {
            hiddenTools.add(tool)
            tool.isHidden = true
        }
    }

    private func updatePanel(_ scroll: UIScrollView) {
        guard scroll !== panel || scroll.contentSize != panelSize,
              let window = scroll.window, let host = scroll.superview,
              scroll.bounds.height == window.bounds.height, scroll.bounds.width < window.bounds.width,
              probe?.bounds.width == scroll.bounds.width, Self.isComposerHost(host) else { return }
        panel = scroll
        let size = scroll.contentSize
        panelSize = size
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(350)) { [weak self, weak scroll] in
            guard let self, let scroll, scroll === self.panel, self.panelSize == size else { return }
            self.refreshPicker(in: scroll)
        }
    }

    private func refreshPicker(in scroll: UIScrollView) {
        guard !scroll.isTracking, !scroll.isDragging, !scroll.isDecelerating,
              let probe, probe.scroll === scroll, let window = scroll.window, let host = scroll.superview,
              host.bounds.size == window.bounds.size, Self.isComposerHost(host),
              ComposerScroll.fixedPanel(probe.convert(probe.bounds, to: host),
                                        overlay: scroll.convert(scroll.bounds, to: host), window: host.bounds,
                                        content: scroll.contentSize, top: scroll.adjustedContentInset.top,
                                        bottom: scroll.adjustedContentInset.bottom),
              let group = scroll.subviews.first, EditorGeometry.matchesSize(group.bounds.size, scroll.contentSize),
              String(cString: object_getClassName(group)).hasSuffix("PlatformGroupContainer") else { return }
        let parts = group.subviews
        guard parts.count == 3,
              ComposerScroll.displacedPicker(in: group.bounds, icon: parts[0].frame,
                                              label: parts[1].frame, arrow: parts[2].frame),
              String(cString: object_getClassName(parts[1])).hasSuffix("CGDrawingView"),
              Self.findEditor(in: host)?.isFirstResponder == true else { return }
        let rest = scroll.contentOffset
        let pixel = 1 / window.screen.scale
        guard abs(rest.y + scroll.adjustedContentInset.top) < pixel / 2 else { return }
        let sample = CGPoint(x: rest.x, y: rest.y - 2)
        scroll.setContentOffset(sample, animated: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(34)) { [weak scroll] in
            guard let scroll, !scroll.isTracking, !scroll.isDragging, !scroll.isDecelerating,
                  abs(scroll.contentOffset.y - sample.y) < pixel / 2, scroll.contentOffset.x == rest.x,
                  abs(rest.y + scroll.adjustedContentInset.top) < pixel / 2 else { return }
            scroll.setContentOffset(rest, animated: false)
        }
    }

    private func refreshSidebarCoordinates(_ list: UITableView, in window: UIWindow) {
        guard let probe, let host = probe.pendingSidebarHost, host.window === window,
              host.bounds.size == window.bounds.size, Self.host(of: list) === host,
              abs(host.convert(host.bounds, to: window).minX - window.bounds.minX) < 0.5 else { return }
        probe.pendingSidebarHost = nil
        let center = host.center
        let pixel = 1 / window.screen.scale
        UIView.performWithoutAnimation {
            host.center = CGPoint(x: center.x + pixel, y: center.y)
            host.center = center
            host.setNeedsLayout()
            host.layoutIfNeeded()
        }
    }

    func update(_ scroll: UIScrollView) {
        guard let list = scroll as? UITableView else {
            if platform != nil { restore() }
            updatePanel(scroll)
            return
        }
        panel = nil
        guard let holder = list.superview, let window = list.window,
              probe?.bounds.width == list.bounds.width, holder.bounds.size == window.bounds.size, holder.subviews.count == 1,
              list.frame == holder.bounds, holder.layer.mask == nil || holder.layer.mask === mask else {
            restore()
            return
        }
        if holder !== platform || ((editor != nil || mask != nil) && editor?.window !== window) {
            restore()
            platform = holder
        }
        if editor == nil {
            guard searches < 6 else { return }
            searches += 1
            guard let host = Self.host(of: list), let field = Self.findEditor(in: host) else { return }
            observe(field)
        }
        guard let editor, !editor.isHidden, editor.alpha > 0 else {
            restore()
            return
        }
        let covered = editor.isFirstResponder || holder.superview?.isUserInteractionEnabled == false
        if !covered { refreshSidebarCoordinates(list, in: window) }
        let opacity: Float = covered ? 0 : 1
        guard let frame = covered ? holder.bounds : ComposerScroll.visibleList(
            holder.bounds, editor: editor.convert(editor.bounds, to: holder), bottomInset: list.adjustedContentInset.bottom
        ) else {
            restore()
            return
        }
        if !list.isDragging && !list.isDecelerating { updateTools(editor) }
        if let mask, mask.frame == frame, mask.opacity == opacity, holder.layer.mask === mask { return }
        let fade = mask ?? CAGradientLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.opacity = opacity
        fade.frame = frame
        fade.colors = [UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.startPoint = CGPoint(x: 0.5, y: max(0, 1 - 16 / frame.height))
        fade.endPoint = CGPoint(x: 0.5, y: 1)
        holder.layer.mask = fade
        mask = fade
        CATransaction.commit()
    }
}
#endif
