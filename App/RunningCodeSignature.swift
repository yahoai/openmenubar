import Darwin

/// 실행 중인 프로세스의 코드 서명을 커널에게 묻는다 (csops).
///
/// SecCodeCheckValidity를 쓰지 않는 이유: 이 함수는 동적 검사 말고도 항상 디스크의 번들을 다시 검사하고,
/// 디스크 cdhash가 실행 중인 코드와 다르면 errSecCSStaticCodeChanged로 실패한다. 건너뛰는 플래그도 없다.
/// 그래서 앱이 실행 중에 재빌드되거나 업데이트되면 다시 켤 때까지 계속 거절된다.
/// 실행 중인 코드는 커널이 실행할 때 검증한 옛 코드 그대로이므로, 커널이 들고 있는 값(CS_VALID, cdhash,
/// 서명 identifier, Team ID)을 그대로 쓴다. 커널은 실행 파일의 vnode에 붙은 서명을 보므로
/// 디스크 파일이 새것으로 바뀌어도 이 값은 실행 중인 코드의 것이다.
/// csops는 SDK 헤더에 없지만 libSystem이 내보내는 시스템 콜이고 Security.framework도 이걸 쓴다.
struct RunningCodeSignature {
    let identifier: String
    /// ad-hoc 서명이면 nil. ad-hoc 서명의 Team ID는 아무나 적을 수 있어 믿지 않는다.
    let teamID: String?
    let cdhash: String

    // xnu bsd/sys/codesign.h
    private static let opsStatus: UInt32 = 0
    private static let opsCDHash: UInt32 = 5
    private static let opsIdentity: UInt32 = 11
    private static let opsTeamID: UInt32 = 14
    private static let flagValid: UInt32 = 0x0000_0001
    private static let flagAdhoc: UInt32 = 0x0000_0002
    private static let flagPlatform: UInt32 = 0x0400_0000
    private static let flagDebugged: UInt32 = 0x1000_0000
    private static let cdhashLength = 20
    /// identity, teamid 앞에 붙는 blob 머리 (magic 4바이트 + 길이 4바이트)
    private static let blobHeaderLength = 8

    private typealias CSOps = @convention(c) (pid_t, UInt32, UnsafeMutableRawPointer?, Int) -> Int32
    private static let csops: CSOps? = {
        // RTLD_DEFAULT
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "csops") else { return nil }
        return unsafeBitCast(symbol, to: CSOps.self)
    }()

    /// 서명이 유효하지 않으면 nil.
    /// 디버거가 붙은 앱(Xcode로 실행)은 중단점 때문에 CS_VALID가 꺼질 수 있어, SecCodeCheckValidity처럼
    /// 플랫폼 바이너리가 아닌 한 CS_DEBUGGED도 받아 준다. 디버거를 붙인 쪽은 같은 사용자라 위협 범위 밖이다 (PROTOCOL.md 11).
    init?(pid: pid_t) {
        guard let status = Self.status(of: pid) else { return nil }
        let valid = status & Self.flagValid != 0
        let debugged = status & Self.flagDebugged != 0 && status & Self.flagPlatform == 0
        guard valid || debugged,
              let identifier = Self.string(pid, Self.opsIdentity),
              let cdhash = Self.cdhash(of: pid) else { return nil }
        self.identifier = identifier
        self.teamID = status & Self.flagAdhoc != 0 ? nil : Self.string(pid, Self.opsTeamID)
        self.cdhash = cdhash
    }

    private static func status(of pid: pid_t) -> UInt32? {
        var flags: UInt32 = 0
        guard let csops, csops(pid, opsStatus, &flags, MemoryLayout<UInt32>.size) == 0 else { return nil }
        return flags
    }

    private static func cdhash(of pid: pid_t) -> String? {
        var bytes = [UInt8](repeating: 0, count: cdhashLength)
        guard let csops, csops(pid, opsCDHash, &bytes, bytes.count) == 0 else { return nil }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// identity, teamid: blob 머리 뒤에 NUL로 끝나는 문자열이 온다. 없으면 nil.
    private static func string(_ pid: pid_t, _ ops: UInt32) -> String? {
        var bytes = [UInt8](repeating: 0, count: 1024)
        guard let csops, csops(pid, ops, &bytes, bytes.count) == 0 else { return nil }
        let text = bytes.dropFirst(blobHeaderLength).prefix { $0 != 0 }
        return text.isEmpty ? nil : String(decoding: text, as: UTF8.self)
    }
}
