import SwiftUI

/// 허용 말풍선의 내용: 누가 왔는지(아이콘, 이름, 번들 ID, Team ID 또는 서명 없음)와 거절/허용.
/// 시안: .workflow/directive/allow-popover.html
struct AllowPopoverView: View {
    let peer: PeerIdentity
    let onAnswer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(nsImage: peer.icon)
                    .resizable()
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("“\(peer.name)” wants to join this row")
                        .font(.system(size: 14, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: "OpenMenuBar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text("If you allow it, its icons and menus appear here.")
                .fixedSize(horizontal: false, vertical: true)
            details
            HStack(spacing: 8) {
                Button { onAnswer(false) } label: { Text("Don’t Allow").frame(maxWidth: .infinity) }
                Button { onAnswer(true) } label: { Text("Allow").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            Text("You can change this later in OpenMenuBar Settings > Apps.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        }
        .padding(16)
        .frame(width: 300)
    }

    private var details: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
            GridRow {
                Text("Bundle ID").foregroundStyle(.secondary)
                Text(verbatim: peer.bundleID).font(.system(size: 11.5, design: .monospaced))
            }
            GridRow {
                if let teamID = peer.teamID {
                    Text("Team ID").foregroundStyle(.secondary)
                    Text(verbatim: teamID).font(.system(size: 11.5, design: .monospaced))
                } else {
                    Text("Signature").foregroundStyle(.secondary)
                    Text("None. You’ll be asked again after each new build.")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}
