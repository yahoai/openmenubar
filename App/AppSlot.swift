import Foundation

/// 연결된 앱 하나의 자리. id는 연결 id라서 이벤트는 이 연결로만 간다.
struct AppSlot {
    let id: UUID
    let key: String
    let name: String
    var items: [TrayItem] = []
}
