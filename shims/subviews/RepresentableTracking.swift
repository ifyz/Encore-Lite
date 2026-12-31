#if ENCORE_MOBILE
import SwiftUI
import UIKit

// Since iOS 17, updateUIView(_:context:) and updateUIViewController(_:context:) run under Observation: when a value they
// read from an @Observable model changes, SwiftUI calls them again. iOS 16 does not, and it calls them outside the
// attribute that the registrar would record (Graph.c), so the change was lost. Claude's web pages never loaded: the
// address arrives after the first update.
//
// An app's representable enters the graph through its protocol's _makeView, which iOS 16 exports. `forced.txt` sends that
// call here. The type's witness table, which the runtime keeps in writable memory, then gets these versions of "update"
// and "dismantle". A repeated update uses the view value and context of the last one, as nothing else has changed.

@_silgen_name("encoreTrackUpdate")
private func trackUpdate(_ update: () -> Void, _ changed: () -> @Sendable () -> Void)

private typealias WitnessTable = UnsafeMutablePointer<UnsafeRawPointer?>
@_silgen_name("encoreRepresentableSlots")
private func representableSlots(_ controller: Bool, _ update: UnsafeMutablePointer<Int>, _ dismantle: UnsafeMutablePointer<Int>,
                                _ tracked: UnsafeMutablePointer<UnsafeRawPointer?>) -> Bool
@_silgen_name("encoreRepresentableSizeSlot")
private func representableSizeSlot(_ size: UnsafeMutablePointer<Int>, _ fitted: UnsafeMutablePointer<UnsafeRawPointer?>) -> Bool
@_silgen_name("encoreSetRepresentableTarget") private func setTarget(_ function: UnsafeRawPointer?)

#if ENCORE_IOS15
@_silgen_name("encoreUsesTrackedRefresh") func usesTrackedRefresh() -> Bool
@_silgen_name("encoreDismantleHeader") private func dismantleHeader(_ controller: UIViewController)
@_silgen_name("encorePreserveHeaderGraph") private func preserveHeaderGraph(_ table: WitnessTable)
@_silgen_name("encoreRepresentableOverride")
private func representableOverride(_ table: WitnessTable, _ slot: UnsafeMutablePointer<Int>, _ size: UnsafeMutablePointer<UnsafeRawPointer?>,
                                   _ tracked: UnsafeMutablePointer<UnsafeRawPointer?>) -> Bool
#endif

private struct Original {
    let update, dismantle: UnsafeRawPointer?
    var size, override: UnsafeRawPointer?
    #if ENCORE_IOS15
    var fitted = false
    var dotHeader = false
    #endif
}
private let lock = NSLock()
private var originals: [UnsafeRawPointer: Original] = [:]

private func original(_ table: WitnessTable) -> Original? {
    lock.lock(); defer { lock.unlock() }
    return originals[UnsafeRawPointer(table)]
}

// ChatGPT's message field takes whatever height it is offered once the composer has two rows. iOS 16 measures the composer
// without a height and then offers it that result, to which the composer adds the row of buttons again: 96, 144, 192 points.
// The field ended up four times as high as its text, over the top of the composer and behind the keyboard.
// The names are without type parameters: this one is generic over its model.
private let fittedViews: Set<String> = ["ChatGPTMessageInput.MessageInputUITextViewRepresentable"]

private func track(_ table: WitnessTable, controllerType: Any.Type? = nil, fitted: Bool = false) {
    let controller = controllerType != nil
    lock.lock(); defer { lock.unlock() }
    guard originals[UnsafeRawPointer(table)] == nil else { return }
    var update = 0, dismantle = 0, tracked: (UnsafeRawPointer?, UnsafeRawPointer?) = (nil, nil), image = Dl_info()
    let known = withUnsafeMutablePointer(to: &tracked) {
        $0.withMemoryRebound(to: UnsafeRawPointer?.self, capacity: 2) { representableSlots(controller, &update, &dismantle, $0) }
    }
    // A table that lies inside a binary is read-only. Only a type compiled together with SwiftUI has one.
    guard known, dladdr(table, &image) == 0 else { return }
    var saved = Original(update: table[update], dismantle: table[dismantle])
    var size = 0, replacement: UnsafeRawPointer?
    if fitted, representableSizeSlot(&size, &replacement) {
        saved.size = table[size]
        table[size] = replacement
    }
    #if ENCORE_IOS15
    if let controllerType, usesTrackedRefresh(),
       String(describing: controllerType).prefix(while: { $0 != "<" }) == "ChatGPTCalpicoTibroHeaderHost" {
        saved.dotHeader = true
        preserveHeaderGraph(table)
    }
    var measured: UnsafeRawPointer?
    if !controller, representableOverride(table, &size, &measured, &replacement) {
        (saved.size, saved.override) = (measured, table[size])
        saved.fitted = fitted
        table[size] = replacement
    }
    #endif
    originals[UnsafeRawPointer(table)] = saved
    table[dismantle] = tracked.1
    table[update] = tracked.0
}

// The last update of one UIKit object by one type. It lives as long as the object, or until it is dismantled: the
// context holds the coordinator, which often holds the object.
@MainActor private final class LastUpdate {
    var pass = 0
    var repeatUpdate: (() -> Void)?
    var measure: ((ProposedViewSize) -> CGSize?)?           // iOS 15 only

    static var key: UInt8 = 0
    static func of(_ object: AnyObject, _ table: WitnessTable) -> LastUpdate {
        let all = objc_getAssociatedObject(object, &key) as? NSMutableDictionary ?? NSMutableDictionary()
        if all.count == 0 { objc_setAssociatedObject(object, &key, all, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
        let type = NSNumber(value: UInt(bitPattern: table))
        if let found = all[type] as? LastUpdate { return found }
        let made = LastUpdate()
        all[type] = made
        return made
    }

    func run(_ update: () -> Void, again: @escaping () -> Void) {
        pass += 1
        let current = pass
        repeatUpdate = nil
        trackUpdate(update) {
            // Reached only if the update read a model.
            repeatUpdate = again
            return { [weak self] in
                DispatchQueue.main.async {
                    guard let self, self.pass == current else { return }     // SwiftUI has updated it since
                    self.repeatUpdate?()
                }
            }
        }
    }

    func stop() {
        pass += 1
        repeatUpdate = nil
        measure = nil
    }
}

@MainActor private func resize(_ view: UIView?) {
    guard let host = view?.superview, NSStringFromClass(type(of: host)).range(of: "PlatformViewHost") != nil else { return }
    host.invalidateIntrinsicContentSize()
}

extension UIViewRepresentable {
    private static var table: WitnessTable {
        unsafeBitCast(Self.self as any UIViewRepresentable.Type, to: (UnsafeRawPointer, WitnessTable).self).1
    }

    @_silgen_name("encoreOriginalViewMake")
    private static func originalMake(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs
    @_silgen_name("encoreTrackedViewMake")
    public static func encoreMake(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        track(table, fitted: fittedViews.contains(String(String(reflecting: Self.self).prefix { $0 != "<" })))
        return originalMake(view: view, inputs: inputs)
    }

    @_silgen_name("encoreOriginalViewUpdate")
    @MainActor private func originalUpdate(_ uiView: UIViewType, context: Context)
    @_silgen_name("encoreTrackedViewUpdate")
    @MainActor public func encoreUpdate(_ uiView: UIViewType, context: Context) {
        let table = Self.table
        guard let original = original(table) else { return }
        #if ENCORE_IOS15
        if let size = original.size {
            let fitted = original.fitted
            LastUpdate.of(uiView, table).measure = { [weak uiView] proposal in
                guard let uiView else { return nil }
                if fitted { return encoreSize(proposal, uiView: uiView, context: context) }
                setTarget(size)
                return originalSize(proposal, uiView: uiView, context: context)
            }
        }
        #endif
        LastUpdate.of(uiView, table).run {
            setTarget(original.update)
            originalUpdate(uiView, context: context)
        } again: { [weak uiView] in
            guard let uiView else { return }
            encoreUpdate(uiView, context: context)
            resize(uiView)
        }
        #if ENCORE_IOS15
        if ComposerList.enabled, let field = uiView as? UITextView, !field.isFirstResponder {
            ComposerList.probes.object(forKey: field)?.requestSample()
        }
        #endif
    }

    @_silgen_name("encoreOriginalViewDismantle")
    @MainActor private static func originalDismantle(_ uiView: UIViewType, coordinator: Coordinator)
    @_silgen_name("encoreTrackedViewDismantle")
    @MainActor public static func encoreDismantle(_ uiView: UIViewType, coordinator: Coordinator) {
        guard let original = original(table) else { return }
        LastUpdate.of(uiView, table).stop()
        setTarget(original.dismantle)
        originalDismantle(uiView, coordinator: coordinator)
    }

    #if ENCORE_IOS15
    @_silgen_name("encoreOriginalViewOverride")
    @MainActor private func originalOverride(_ size: inout CGSize, in proposed: _ProposedSize, uiView: UIViewType)
    /// What iOS 15 asks for a view's size. The program answers with iOS 16's function, if it has an answer.
    @_silgen_name("encoreTrackedViewOverride")
    @MainActor public func encoreOverride(_ size: inout CGSize, in proposed: _ProposedSize, uiView: UIViewType) {
        let table = Self.table
        guard let original = original(table) else { return }
        let proposal = withUnsafeBytes(of: proposed) { bytes -> ProposedViewSize in       // two optional numbers
            ProposedViewSize(width: bytes[8] == 0 ? bytes.load(as: CGFloat.self) : nil, height: bytes[24] == 0 ? bytes.load(fromByteOffset: 16, as: CGFloat.self) : nil)
        }
        if let own = LastUpdate.of(uiView, table).measure?(proposal) { size = own; return }
        setTarget(original.override)
        originalOverride(&size, in: proposed, uiView: uiView)
    }
    #endif

    @_silgen_name("encoreOriginalViewSize")
    @MainActor private func originalSize(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize?
    /// As high as the content, and no higher than what is offered, so that a long text still scrolls.
    @_silgen_name("encoreFittedViewSize")
    @MainActor public func encoreSize(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? {
        guard let original = original(Self.table)?.size else { return nil }
        setTarget(original)
        guard proposal.width != nil, let offered = proposal.height, offered > 0 else {
            return originalSize(proposal, uiView: uiView, context: context)
        }
        guard let ideal = originalSize(ProposedViewSize(width: proposal.width, height: nil), uiView: uiView, context: context)
        else { return nil }
        return CGSize(width: ideal.width, height: min(ideal.height, offered))
    }
}

extension UIViewControllerRepresentable {
    private static var table: WitnessTable {
        unsafeBitCast(Self.self as any UIViewControllerRepresentable.Type, to: (UnsafeRawPointer, WitnessTable).self).1
    }

    @_silgen_name("encoreOriginalControllerMake")
    private static func originalMake(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs
    @_silgen_name("encoreTrackedControllerMake")
    public static func encoreMake(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        track(table, controllerType: Self.self)
        return originalMake(view: view, inputs: inputs)
    }

    @_silgen_name("encoreOriginalControllerUpdate")
    @MainActor private func originalUpdate(_ controller: UIViewControllerType, context: Context)
    @_silgen_name("encoreTrackedControllerUpdate")
    @MainActor public func encoreUpdate(_ controller: UIViewControllerType, context: Context) {
        let table = Self.table
        guard let original = original(table) else { return }
        LastUpdate.of(controller, table).run {
            setTarget(original.update)
            originalUpdate(controller, context: context)
        } again: { [weak controller] in
            guard let controller else { return }
            encoreUpdate(controller, context: context)
            resize(controller.viewIfLoaded)
        }
    }

    @_silgen_name("encoreOriginalControllerDismantle")
    @MainActor private static func originalDismantle(_ controller: UIViewControllerType, coordinator: Coordinator)
    @_silgen_name("encoreTrackedControllerDismantle")
    @MainActor public static func encoreDismantle(_ controller: UIViewControllerType, coordinator: Coordinator) {
        guard let original = original(table) else { return }
        #if ENCORE_IOS15
        if original.dotHeader { dismantleHeader(controller) }
        #endif
        LastUpdate.of(controller, table).stop()
        setTarget(original.dismantle)
        originalDismantle(controller, coordinator: coordinator)
    }
}
#endif
