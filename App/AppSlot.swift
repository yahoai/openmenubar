import Foundation

/// 연결된 앱 하나의 자리. id는 연결 id라서 이벤트는 이 연결로만 간다.
struct AppSlot {
    let id: UUID
    let key: String
    /// 커널이 알려 준 실행 파일의 번들에서 읽은 이름 (앱이 보낸 값이 아님)
    let name: String
    /// 서명 없는(ad-hoc) 앱. 줄에 표시를 붙인다.
    var isUnsigned = false
    var items: [TrayItem] = []
    /// 허용을 기다리는 앱. 있으면 아이템 대신 흐린 앱 아이콘과 주황 점을 그리고, 그 자리에서 허용 말풍선이 나온다.
    var pendingPeer: PeerIdentity?

    /// 툴팁에 쓰는 이름. 서명 없는 앱은 "(Unsigned)"를 붙인다.
    var shownName: String {
        isUnsigned ? "\(name) (\(String(localized: "Unsigned")))" : name
    }
}
