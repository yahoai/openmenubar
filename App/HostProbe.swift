import Foundation
import Network

/// 켜기 전에 후보 포트를 모두 두드려 본다 (PROTOCOL.md 4.3).
/// 다른 호스트가 답하면 그 이름을, 아니면 비어 있는 첫 포트를 알려 준다.
/// 연결은 되는데 답이 없는 포트는 다른 프로그램이 쓰는 것으로 보고 건너뛴다.
final class HostProbe {
    enum Outcome {
        case hostRunning(name: String)
        case free(port: UInt16)
        case noFreePort
    }

    private let ports: [UInt16]
    private var index = 0
    private var firstFree: UInt16?
    private var connection: NWConnection?
    private var buffer = Data()
    private var timeout: DispatchWorkItem?
    private var completion: ((Outcome) -> Void)?

    init(ports: [UInt16]) {
        self.ports = ports
    }

    func run(completion: @escaping (Outcome) -> Void) {
        self.completion = completion
        probeNext()
    }

    private func probeNext() {
        guard index < ports.count else {
            finish(firstFree.map { .free(port: $0) } ?? .noFreePort)
            return
        }
        let port = ports[index]
        index += 1
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { return probeNext() }
        let conn = NWConnection(host: "127.0.0.1", port: endpointPort, using: .tcp)
        connection = conn
        buffer = Data()
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn, conn === self.connection else { return }
            switch state {
            case .ready:
                self.ask(conn)
            case .failed, .waiting:
                // 연결 거부: 아무도 안 쓰는 포트
                self.firstFree = self.firstFree ?? port
                self.endAttempt()
            default:
                break
            }
        }
        conn.start(queue: .main)
    }

    private func ask(_ conn: NWConnection) {
        let probe: [String: Any] = ["type": "probe", "v": HostProtocol.versions.max() ?? 1]
        var line = (try? JSONSerialization.data(withJSONObject: probe)) ?? Data()
        line.append(0x0A)
        conn.send(content: line, completion: .contentProcessed { _ in })
        let work = DispatchWorkItem { [weak self] in self?.endAttempt() }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + HostProtocol.probeTimeout, execute: work)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, _, _ in
            guard let self, conn === self.connection else { return }
            self.buffer.append(data ?? Data())
            guard let newline = self.buffer.firstIndex(of: 0x0A) else { return self.endAttempt() }
            let json = try? JSONSerialization.jsonObject(with: self.buffer.prefix(upTo: newline))
            if let reply = json as? [String: Any], reply["type"] as? String == "host" {
                self.finish(.hostRunning(name: reply["name"] as? String ?? "OpenMenuBar"))
            } else {
                self.endAttempt()
            }
        }
    }

    /// 이 포트는 끝. 다음 포트로 넘어간다.
    private func endAttempt() {
        timeout?.cancel()
        timeout = nil
        let current = connection
        connection = nil
        current?.cancel()
        probeNext()
    }

    private func finish(_ outcome: Outcome) {
        timeout?.cancel()
        let current = connection
        connection = nil
        current?.cancel()
        let handler = completion
        completion = nil
        handler?(outcome)
    }
}
