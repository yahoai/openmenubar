import AppKit
import SwiftUI

/// OpenMenuBarExtra 하나의 상태: 호스트 연결, 메뉴바 아이콘 표시 여부, 팝오버.
/// Scene은 App body가 다시 그려질 때마다 새로 만들어지므로 상태는 id별로 여기에 둔다.
/// 설정 화면 같은 Scene 밖에서도 `OpenMenuBarExtraModel.shared(id: 제목)`으로 같은 상태를 관찰할 수 있다.
@MainActor
public final class OpenMenuBarExtraModel: ObservableObject {
    @Published public private(set) var showsMenuBarIcon = false
    /// OpenMenuBar 호스트에 붙어 있는지. 모드가 openMenuBar인데 false면 아이콘이 어디에도 보이지 않는다.
    @Published public private(set) var isConnected = false

    public let client = OpenMenuBar()
    private let popover = OpenMenuBarPopover()
    private var makeContent: () -> NSView = { NSView() }
    private var item: OpenMenuBarItem?

    private static var models: [String: OpenMenuBarExtraModel] = [:]

    /// id는 OpenMenuBarExtra의 title과 같다.
    public static func shared(id: String) -> OpenMenuBarExtraModel {
        if let model = models[id] {
            return model
        }
        let model = OpenMenuBarExtraModel()
        models[id] = model
        return model
    }

    private init() {
        client.onShowsMenuBarIconChange = { [weak self] shows in
            MainActor.assumeIsolated { self?.showsMenuBarIcon = shows }
        }
        client.onConnectionChange = { [weak self] connected in
            MainActor.assumeIsolated { self?.isConnected = connected }
        }
        client.onClick = { [weak self] _, anchor in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.popover.toggle(below: anchor, makeContent: self.makeContent)
            }
        }
    }

    /// Scene이 만들어질 때마다 불린다. 바뀐 것만 반영하고 연결은 한 번만 시작한다.
    /// isVisible이 false면 (앱이 아이콘을 끈 경우) OpenMenuBar 줄에서도 뺀다.
    func configure(
        item: OpenMenuBarItem,
        isVisible: Bool,
        mode: OpenMenuBarMode,
        makeContent: @escaping () -> NSView
    ) {
        self.makeContent = makeContent
        if client.mode != mode {
            client.mode = mode
        }
        if !isVisible {
            if let current = self.item {
                client.remove(current.id)
                self.item = nil
                popover.close()
            }
        } else if self.item?.json(features: OpenMenuBarItem.knownFeatures) as NSDictionary?
                    != item.json(features: OpenMenuBarItem.knownFeatures) as NSDictionary {
            self.item = item
            client.set(item)
        }
        client.start()
    }
}
