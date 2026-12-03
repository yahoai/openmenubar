import AppKit
import SwiftUI

/// 줄의 대기 자리에서 아래로 나오는 허용 말풍선. 바깥을 눌러도 닫히지 않고 답할 때까지 그대로 있다.
/// 줄은 store가 바뀔 때마다 다시 그려지므로, 그때마다 새 자리 뷰에 다시 붙인다 (이미 떠 있으면 자리만 옮긴다).
final class AllowPopover {
    private let popover = NSPopover()
    private var slotID: UUID?

    init() {
        popover.behavior = .applicationDefined
        popover.animates = true
    }

    func show(_ slotID: UUID, peer: PeerIdentity, below view: NSView) {
        if self.slotID != slotID {
            popover.close()
            self.slotID = slotID
            let content = AllowPopoverView(peer: peer) { [weak self] allowed in
                self?.close()
                AllowPrompt.answer(peer, allowed: allowed)
            }
            let controller = NSHostingController(rootView: content)
            controller.sizingOptions = .preferredContentSize
            popover.contentViewController = controller
        }
        view.window?.layoutIfNeeded()
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    func close() {
        popover.close()
        slotID = nil
    }
}
