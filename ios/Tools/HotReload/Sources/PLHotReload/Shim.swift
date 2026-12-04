import DLKitD
import Foundation
import InjectionLite
import UIKit
import notify

// The hot reload shim, inserted into the app by ios/Tools/hot_reload.sh and never linked into it. It writes one JSON line per event to the
// host file $PL_HOT_LOG, which ios/Tools/hot_reload_wait.py reads, draws the status pill, and decides whether a reload can show the edit.
//
// Events, each with "t" (seconds since 1970) and, for a file, "file" (its name, as InjectionLite gives it):
//   boot, watching, ready                 the session's start; the launcher waits for ready
//   compiling, compiled (compileMs)       from InjectionLite's Recompiler.onCompilationEvent
//   failed                                the edit does not compile; InjectionLite prints the errors on standard output
//   reloaded (ms)                         the new code runs and the app redrew
//   rebuild (reason, views)               the new code cannot show the edit, or InjectionLite would not load it
//   pill-hidden                           the pill is off the screen, for a picture

@_cdecl("pl_hot_reload_start")
public func plHotReloadStart() {
    // InjectionLite stays off under XCTest and in previews (InjectionBoot.mm); the shim follows it, so it reports no session that is not there.
    let env = ProcessInfo.processInfo.environment
    guard let path = env["PL_HOT_LOG"], env["XCTestConfigurationFilePath"] == nil, env["XCTestSessionIdentifier"] == nil,
        env["XCTestBundlePath"] == nil, env["XCODE_RUNNING_FOR_PREVIEWS"] == nil
    else { return }
    // The launcher sends standard output to a host file, where the wait command reads compile errors; line buffering puts each
    // InjectionLite line there before the event that follows it.
    setvbuf(stdout, nil, _IOLBF, 0)
    // dyld runs constructors on the main thread.
    MainActor.assumeIsolated { HotReloadShim.shared = HotReloadShim(log: path, warmup: env["PL_HOT_WARMUP"]) }
}

@MainActor
final class HotReloadShim {
    static var shared: HotReloadShim?

    private let log: FileHandle?
    private let warmup: String?
    private var compileStarted = Date()
    /// The file whose new code InjectionLite compiled and has not loaded yet.
    private var awaitingLoad: String?
    private var lastFile = ""
    private let pill = StatusPill()
    private var hidePillToken: Int32 = 0

    init(log path: String, warmup: String?) {
        FileManager.default.createFile(atPath: path, contents: nil)
        log = FileHandle(forWritingAtPath: path)
        self.warmup = warmup
        write(["event": "boot"])
        // InjectionLite's +load queued its file watcher on the main queue before this constructor ran, so this block runs once the
        // watcher has started.
        DispatchQueue.main.async { MainActor.assumeIsolated { self.start() } }
    }

    private func start() {
        write(["event": "watching", "dirs": ProcessInfo.processInfo.environment["INJECTION_DIRECTORIES"] ?? ""])
        Recompiler.onCompilationEvent = { file, status, detail in MainActor.assumeIsolated { self.compilation(file: file, status: status, detail: detail) } }
        NotificationCenter.default.addObserver(forName: Notification.Name("INJECTION_BUNDLE_NOTIFICATION"), object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { self.loaded() }
        }
        notify_register_dispatch("com.rojcarranza.praiselineup.hot-reload.hide-pill", &hidePillToken, .main) { _ in
            MainActor.assumeIsolated {
                self.pill.hide()
                CATransaction.flush()
                self.write(["event": "pill-hidden"])
            }
        }
        // InjectionLite's watcher drops the first change it sees: it restarts its stream from that event (FileWatcher.filesChanged).
        // A throwaway write in a watched folder outside the project takes that place, so the first real save is never lost. The watcher
        // hears of it after its 0.1 s latency; a second is ample before the session reports ready.
        guard let warmup else { return write(["event": "ready"]) }
        FileManager.default.createFile(atPath: warmup, contents: Data("\(Date().timeIntervalSince1970)\n".utf8))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.write(["event": "ready"]) }
    }

    private func compilation(file: String, status: String, detail: String?) {
        lastFile = file
        switch status {
        case "compiling":
            compileStarted = Date()
            pill.show("Compiling \(file)", tone: .working)
            write(["event": "compiling", "file": file])
        case "compiled":
            write(["event": "compiled", "file": file, "compileMs": milliseconds()])
            // InjectionLite loads the new code right after this, in the same main queue block, and posts its notification in a block it
            // queues then. A block queued from a block queued now runs after that one: if no notification came by then, nothing loaded.
            awaitingLoad = file
            DispatchQueue.main.async {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard self.awaitingLoad == file else { return }
                        self.awaitingLoad = nil
                        self.rebuild(file: file, reason: "InjectionLite did not load the new code, most often because a type's size changed", views: [])
                    }
                }
            }
        case "failed":
            pill.show("Does not compile: \(file)", tone: .failed)
            write(["event": "failed", "file": file, "ms": milliseconds()])
        default:
            write(["event": status, "file": file, "detail": detail ?? ""])
        }
    }

    private func loaded() {
        let file = awaitingLoad ?? lastFile
        awaitingLoad = nil
        let changed = ShapeCheck.changes()
        if !changed.isEmpty {
            return rebuild(file: file, reason: "the edit changes what a view is made of or a type's stored properties", views: changed)
        }
        // Only now does the app redraw (HotReloadRedraw): drawing a view whose body returns a type the app was not built with crashes it.
        // The new view identity is drawn in this turn of the main run loop, so the line is written in the next one.
        NotificationCenter.default.post(name: Notification.Name("PLHotReloadRedraw"), object: nil)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                let ms = self.milliseconds()
                self.pill.show(String(format: "Reloaded %@ in %.1f s", file, Double(ms) / 1000), tone: .done)
                self.write(["event": "reloaded", "file": file, "ms": ms])
            }
        }
    }

    private func rebuild(file: String, reason: String, views: [String]) {
        pill.show("Rebuild needed: \(file)", tone: .failed)
        write(["event": "rebuild", "file": file, "reason": reason, "views": views, "ms": milliseconds()])
    }

    private func milliseconds() -> Int { Int(Date().timeIntervalSince(compileStarted) * 1000) }

    nonisolated private func write(_ fields: [String: Any]) {
        var line = fields
        line["t"] = Date().timeIntervalSince1970
        guard let data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else { return }
        log?.seekToEndOfFile()
        log?.write(data + Data("\n".utf8))
    }
}

/// Finds edits a reload cannot show. A SwiftUI view's body returns an opaque type, and the app was compiled against the type the body
/// returned when it was built: new code returning another type, such as one with a modifier added, shows the old look at best and
/// crashes the app when the view is drawn again. So for each `some` type the newly loaded code defines, the underlying type is compared with the app's; and for each struct and
/// enum, its size, which a stored property or case changes.
enum ShapeCheck {
    /// Names of the views and types whose shape differs from the app's; empty when the reload can show the edit.
    static func changes() -> [String] {
        guard let image = injectedImage() else { return [] }
        var defined: [String: UnsafeMutableRawPointer] = [:]
        for entry in image { if let value = entry.value { defined[entry.symbol] = value } }
        var changed: [String] = []
        for (symbol, new) in defined {
            guard let old = dlsym(DLKit.RTLD_DEFAULT, symbol), old != new else { continue }
            if symbol.hasSuffix("QOMQ") {
                if let newType = underlyingType(of: new), let oldType = underlyingType(of: old), newType != oldType {
                    changed.append(describe(symbol, prefix: "opaque type descriptor for <<opaque return type of "))
                }
            } else if symbol.hasSuffix("VN") || symbol.hasSuffix("ON") {
                // A struct with a field of a resilient type, such as any SwiftUI view, finishes its metadata on first use, so the
                // copy in the new code has no size yet: its accessor completes it.
                let accessor = String(symbol.dropLast()) + "Ma"
                guard let newAccessor = defined[accessor], let oldAccessor = dlsym(DLKit.RTLD_DEFAULT, accessor) else { continue }
                if let newSize = valueSize(complete(newAccessor)), let oldSize = valueSize(complete(oldAccessor)), newSize != oldSize {
                    changed.append(describe(symbol, prefix: "type metadata for "))
                }
            }
        }
        return changed.sorted()
    }

    /// The dylib InjectionLite loaded last, NSTemporaryDirectory()/eval<n>.dylib (Recompiler.tmpbase).
    private static func injectedImage() -> ImageSymbols? {
        var number = DLKit.imageCount
        while number > 0 {
            number -= 1
            let name = URL(fileURLWithPath: String(cString: _dyld_get_image_name(number))).lastPathComponent
            if name.hasPrefix("eval"), name.hasSuffix(".dylib") { return ImageSymbols(imageNumber: number) }
        }
        return nil
    }

    private static func describe(_ symbol: String, prefix: String) -> String {
        let text = symbol.swiftDemangle ?? symbol
        return text.replacingOccurrences(of: prefix, with: "").replacingOccurrences(of: " : some>>", with: "")
            .replacingOccurrences(of: ">>", with: "")
    }

    /// The underlying type of an opaque type descriptor, as its mangled name with each symbolic reference spelled out, or nil when it
    /// is not one. Layout (swift/ABI/Metadata.h, TargetOpaqueTypeDescriptor): flags (UInt32: kind 4 in the low five bits, generic bit
    /// 0x80, the number of underlying type arguments in the top 16 bits), the parent (Int32), when generic a header (UInt16 counts of
    /// parameters and requirements, then two more UInt16), one byte per parameter padded to four, 12 bytes per requirement, then one
    /// relative pointer per mangled name: the underlying type first, the conformances it needs after it.
    private static func underlyingType(of descriptor: UnsafeMutableRawPointer) -> String? {
        let flags = descriptor.load(as: UInt32.self)
        guard flags & 0x1F == 4, flags >> 16 > 0 else { return nil }
        var offset = 8
        if flags & 0x80 != 0 {
            let parameters = Int(descriptor.load(fromByteOffset: 8, as: UInt16.self))
            let requirements = Int(descriptor.load(fromByteOffset: 10, as: UInt16.self))
            offset += 8 + (parameters + 3) / 4 * 4 + 12 * requirements
        }
        let field = UnsafeRawPointer(descriptor + offset)
        return spelled((field + Int(field.load(as: Int32.self))).assumingMemoryBound(to: UInt8.self))
    }

    /// A mangled name ends at a zero byte; bytes 1 to 0x17 start a 4-byte relative symbolic reference and 0x18 to 0x1F an absolute
    /// pointer (swift/docs/ABI/Mangling.rst, "Symbolic references"). A reference points into its own image, so the app's and the new
    /// code's differ for the same type: each is spelled as the name of the context it reaches. Nothing is resolved, so no metadata is
    /// made for a type the app never built.
    private static func spelled(_ name: UnsafePointer<UInt8>) -> String {
        var text = ""
        var index = 0
        while name[index] != 0 {
            let byte = name[index]
            let at = UnsafeRawPointer(name + index + 1)
            switch byte {
            case 0x01...0x17:
                var target = at + Int(at.loadUnaligned(as: Int32.self))
                // 2 is an indirect reference: a pointer to the descriptor, often one in another library.
                if byte == 0x02 { target = target.load(as: UnsafeRawPointer.self) }
                text += "<\(byte):\(byte <= 0x02 ? contextName(target) : symbolName(target))>"
                index += 5
            case 0x18...0x1F:
                text += "<\(byte):\(symbolName(at.loadUnaligned(as: UnsafeRawPointer.self)))>"
                index += 1 + MemoryLayout<UnsafeRawPointer>.size
            default:
                text.unicodeScalars.append(UnicodeScalar(byte))
                index += 1
            }
        }
        return text
    }

    /// A context descriptor's dotted name, from its module down. Modules, protocols and types keep their name at offset 8, after the
    /// flags and the parent, which is a relative pointer whose low bit means it points to a pointer.
    private static func contextName(_ descriptor: UnsafeRawPointer, depth: Int = 0) -> String {
        let flags = descriptor.load(as: UInt32.self)
        var prefix = ""
        let parentField = descriptor + 4
        let relative = Int(parentField.load(as: Int32.self))
        if relative != 0, depth < 16 {
            var parent = parentField + (relative & ~1)
            if relative & 1 != 0 { parent = parent.load(as: UnsafeRawPointer.self) }
            prefix = contextName(parent, depth: depth + 1) + "."
        }
        switch flags & 0x1F {
        case 0, 3, 16, 17, 18:
            let field = descriptor + 8
            return prefix + String(cString: (field + Int(field.load(as: Int32.self))).assumingMemoryBound(to: CChar.self))
        case 1: return prefix + "extension"
        case 2: return prefix + "private"
        case let kind: return prefix + "kind\(kind)"
        }
    }

    private static func symbolName(_ address: UnsafeRawPointer) -> String {
        var info = Dl_info()
        guard dladdr(address, &info) != 0, let name = info.dli_sname else { return "?" }
        return String(cString: name)
    }

    /// The complete metadata a non-generic type's accessor returns (the same call InjectionLite's Reloader.patchClasses makes).
    private static func complete(_ accessor: UnsafeMutableRawPointer) -> UnsafeMutableRawPointer {
        typealias Accessor = @convention(thin) (UInt) -> (UnsafeMutableRawPointer, UInt)
        return unsafeBitCast(accessor, to: Accessor.self)(0).0
    }

    /// A struct's or enum's size from its value witness table, the word before its metadata.
    private static func valueSize(_ metadata: UnsafeMutableRawPointer) -> Int? {
        let kind = metadata.load(as: UInt.self)
        guard kind == 0x200 || kind == 0x201 else { return nil }
        guard let witnesses = metadata.load(fromByteOffset: -MemoryLayout<UnsafeRawPointer>.size, as: UnsafeRawPointer?.self) else { return nil }
        // size follows the eight function pointers of the value witness table.
        return witnesses.load(fromByteOffset: 8 * MemoryLayout<UnsafeRawPointer>.size, as: Int.self)
    }
}

/// The pill at the top of the screen: what the last save did. It never takes a touch, and hide-pill takes it off before a picture.
@MainActor
final class StatusPill {
    enum Tone { case working, done, failed }

    private var window: UIWindow?
    private let label = UILabel()
    private var hideWork: DispatchWorkItem?

    func show(_ text: String, tone: Tone) {
        guard let window = window ?? makeWindow() else { return }
        hideWork?.cancel()
        label.text = "  \(text)  "
        label.backgroundColor =
            switch tone {
            case .working: .systemGray
            case .done: .systemGreen
            case .failed: .systemRed
            }
        let size = label.sizeThatFits(CGSize(width: window.bounds.width - 32, height: 28))
        label.frame = CGRect(x: (window.bounds.width - size.width) / 2, y: window.safeAreaInsets.top, width: size.width, height: 28)
        // The window stays up, clear and untouchable, and only the label hides: a window shown again after hiding stayed off the screen.
        window.isHidden = false
        label.isHidden = false
        guard tone == .done else { return }
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }

    func hide() {
        hideWork?.cancel()
        label.isHidden = true
    }

    private func makeWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return nil }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.isUserInteractionEnabled = false
        window.backgroundColor = .clear
        let root = UIViewController()
        root.view.backgroundColor = .clear
        root.view.isUserInteractionEnabled = false
        window.rootViewController = root
        label.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.layer.cornerRadius = 14
        label.layer.masksToBounds = true
        label.lineBreakMode = .byTruncatingMiddle
        root.view.addSubview(label)
        self.window = window
        return window
    }
}
