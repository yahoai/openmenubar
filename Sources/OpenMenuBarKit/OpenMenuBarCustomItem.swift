import AppKit
import SwiftUI

/// 앱이 직접 그리는 아이템 (ITEMS.md 6). 메뉴바 NSStatusItem에 넣던 뷰를 그대로 넘기면 된다.
/// 호스트가 custom을 그리면 줄의 칸 위에 창을 띄워 그 뷰를 보이고, 칸이 움직이면 같이 움직인다.
/// 호스트가 없거나 custom을 모르면(또는 mode가 menuBar면) 같은 뷰를 메뉴바 NSStatusItem에 넣는다.
///
/// ```swift
/// let clock = OpenMenuBarCustomItem(id: "clock", width: 72, title: "Clock", symbol: "clock") {
///     ClockFace()
/// }
/// clock.start()
/// ```
///
/// 뷰는 칸마다(모니터마다) 하나씩 새로 만들므로 makeView는 부를 때마다 새 뷰를 돌려줘야 한다.
/// 앱의 연결은 하나라서, 한 앱에서 OpenMenuBarExtra나 다른 custom 아이템과 함께 쓰지 않는다.
@MainActor
public final class OpenMenuBarCustomItem {
    /// ⌘를 누르는 동안 창이 마우스를 통과시켜 호스트에서 끌어 순서를 바꾸게 한다 (ITEMS.md 6.3)
    static let modifierPoll: TimeInterval = 0.1

    public let client = OpenMenuBar()
    public let id: String
    /// 칸 너비 (포인트, 1에서 400). 바꾸면 줄과 메뉴바 아이콘이 같이 바뀐다.
    public var width: CGFloat {
        didSet { update() }
    }
    /// 호스트가 +N 메뉴나 설정 창에서 이 아이템을 부를 때 쓰는 이름과 아이콘
    public var title: String?
    public var symbol: String?
    /// 지금 OpenMenuBar 줄에 그리고 있는지 (호스트가 custom을 그린다)
    public private(set) var isInRow = false
    /// isInRow가 바뀔 때
    public var onRowChange: ((Bool) -> Void)?
    /// 메뉴바 아이콘을 지금 보여야 하는지. drawsMenuBarIcon이 false인 앱은 이 값이 true인 동안만 자기
    /// NSStatusItem을 보인다. 모드나 isInRow로 직접 계산하지 않는다 (OpenMenuBarFallback).
    public private(set) var showsMenuBarIcon = false
    /// showsMenuBarIcon이 바뀔 때
    public var onShowsMenuBarIconChange: ((Bool) -> Void)?
    /// false면 SDK가 메뉴바 NSStatusItem을 만들지 않는다. 앱이 자기 status item을 따로 관리할 때 쓴다.
    public let drawsMenuBarIcon: Bool

    private let makeView: () -> NSView
    private var windows: [OpenMenuBarCustomWindow] = []
    private var statusItem: NSStatusItem?
    private var modifierTimer: Timer?
    private var isStarted = false

    public init(
        id: String, width: CGFloat, title: String? = nil, symbol: String? = nil,
        mode: OpenMenuBarMode = .automatic, drawsMenuBarIcon: Bool = true,
        makeView: @escaping () -> NSView
    ) {
        self.id = id
        self.drawsMenuBarIcon = drawsMenuBarIcon
        self.width = width
        self.title = title
        self.symbol = symbol
        self.makeView = makeView
        client.mode = mode
        client.onFrame = { [weak self] itemID, frame in
            MainActor.assumeIsolated {
                guard let self, itemID == self.id else { return }
                self.place(frame)
            }
        }
        client.onConnectionChange = { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        client.onShowsMenuBarIconChange = { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
    }

    public convenience init<Content: View>(
        id: String, width: CGFloat, title: String? = nil, symbol: String? = nil,
        mode: OpenMenuBarMode = .automatic, drawsMenuBarIcon: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            id: id, width: width, title: title, symbol: symbol, mode: mode, drawsMenuBarIcon: drawsMenuBarIcon
        ) {
            NSHostingView(rootView: content())
        }
    }

    public func start() {
        isStarted = true
        client.start()
        update()
    }

    /// 줄과 메뉴바에서 모두 뺀다
    public func stop() {
        isStarted = false
        client.remove(id)
        update()
    }

    private func update() {
        let inRow = isStarted && client.isConnected && client.supports("custom")
        if inRow != isInRow {
            isInRow = inRow
            onRowChange?(inRow)
        }
        guard isStarted else {
            closeWindows()
            setMenuBarIcon(false)
            return
        }
        client.set(OpenMenuBarItem(id: id, symbol: symbol, title: title, customWidth: width))
        if !inRow {
            closeWindows()
        }
        // client.showsMenuBarIcon이 모드, 끊긴 뒤 유예, 앱을 다시 연 경우를 맡는다.
        // 붙어 있어도 호스트가 custom을 모르면 automatic에서는 메뉴바에 그린다.
        let fallback = client.mode == .automatic && client.isConnected && !client.supports("custom")
        setMenuBarIcon(client.showsMenuBarIcon || fallback)
    }

    private func setMenuBarIcon(_ shows: Bool) {
        setStatusItem(visible: drawsMenuBarIcon && shows)
        guard shows != showsMenuBarIcon else { return }
        showsMenuBarIcon = shows
        onShowsMenuBarIconChange?(shows)
    }

    // MARK: 줄의 칸

    private func place(_ frame: OpenMenuBarFrame) {
        guard isStarted, isInRow else { return }
        while windows.count < frame.spots.count {
            windows.append(OpenMenuBarCustomWindow(content: makeView()))
        }
        while windows.count > frame.spots.count {
            windows.removeLast().close()
        }
        for (window, spot) in zip(windows, frame.spots) {
            window.move(to: spot, in: frame)
        }
        watchModifiers()
    }

    private func closeWindows() {
        windows.forEach { $0.close() }
        windows = []
        modifierTimer?.invalidate()
        modifierTimer = nil
    }

    /// ⌘는 전역 키 감시 없이 NSEvent.modifierFlags로 본다 (권한 불필요).
    // ponytail: 0.1초 폴링. 창이 있을 때만 돌고, 느리게 느껴지면 간격만 줄이면 된다.
    private func watchModifiers() {
        guard modifierTimer == nil, !windows.isEmpty else { return }
        modifierTimer = Timer.scheduledTimer(withTimeInterval: Self.modifierPoll, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let passThrough = NSEvent.modifierFlags.contains(.command)
                for window in self.windows where window.ignoresMouseEvents != passThrough {
                    window.ignoresMouseEvents = passThrough
                }
            }
        }
    }

    // MARK: 메뉴바 폴백

    private func setStatusItem(visible: Bool) {
        guard visible else {
            statusItem.map(NSStatusBar.system.removeStatusItem)
            statusItem = nil
            return
        }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: width)
            if let button = item.button {
                let view = makeView()
                view.frame = button.bounds
                view.autoresizingMask = [.width, .height]
                button.addSubview(view)
            }
            statusItem = item
        }
        statusItem?.length = width
    }
}
