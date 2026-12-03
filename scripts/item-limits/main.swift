// 선 위에서는 안 보이는 한도(set 합치기, 메뉴 자르기, flash/attention 시간)를 프로세스 안에서 확인한다.
// 사용 (저장소 루트에서):
//   swiftc -o /tmp/omb-item-limits scripts/item-limits/main.swift \
//     App/ItemMessages.swift App/ItemLimits.swift App/TrayStore.swift App/TrayItem.swift \
//     App/MenuEntry.swift App/AppSlot.swift && /tmp/omb-item-limits
import AppKit

let store = TrayStore()
let slot = UUID()
store.addSlot(AppSlot(id: slot, key: "test", name: "test"))
var errors: [String] = []
var changes = 0
store.onChange = { changes += 1 }
let messages = ItemMessages(store: store, slotID: slot) { code, _ in errors.append(code) }

func wait(_ seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

func check(_ passed: Bool, _ label: String) {
    print(passed ? "ok  " : "FAIL", label)
    if !passed { exit(1) }
}

func depthAndCount(_ entries: [MenuEntry]) -> (depth: Int, count: Int) {
    entries.reduce((entries.isEmpty ? 0 : 1, entries.count)) { result, entry in
        let sub = depthAndCount(entry.submenu)
        return (max(result.depth, sub.depth + 1), result.count + sub.count)
    }
}

// set: 첫 번째는 바로, 나머지는 0.25초 뒤 한 번에 마지막 값으로
for index in 0..<20 {
    messages.handle("set", item: "main", ["title": "t\(index)"])
}
check(store.item("main", in: slot)?.title == "t0", "첫 set은 바로 반영")
changes = 0
wait(0.4)
check(store.item("main", in: slot)?.title == "t19" && changes == 1, "나머지 19개는 한 번에, 마지막 값으로")

// 합칠 때 필드는 섞인다
messages.handle("set", item: "main", ["title": "merged"])
messages.handle("set", item: "main", ["icon": ["symbol": "star"]])
wait(0.4)
check(store.item("main", in: slot)?.title == "merged" && store.item("main", in: slot)?.symbol == "star", "필드 합치기")

// 메뉴: 전체 50개, 2단계까지
let deep: [[String: Any]] = (0..<80).map { index in
    ["id": "e\(index)", "title": "e", "submenu": [["id": "s", "title": "s", "submenu": [["id": "x", "title": "x"]]]]]
}
messages.handle("set", item: "main", ["menu": deep])
wait(0.4)
let shape = depthAndCount(store.item("main", in: slot)?.menu ?? [])
check(shape.count == 50 && shape.depth == 2, "메뉴는 50개, 2단계 (\(shape.count)개, \(shape.depth)단계)")

// 아이콘이 너무 크면 error, 이전 아이콘 유지
let big = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)
let bigPNG = big?.representation(using: .png, properties: [:])?.base64EncodedString() ?? ""
messages.handle("set", item: "main", ["icon": ["png": bigPNG]])
wait(0.4)
check(errors == ["icon"] && store.item("main", in: slot)?.symbol == "star", "64 px 넘는 PNG는 무시")

// 아이템 16개까지 보관
errors = []
for index in 1...20 {
    messages.handle("set", item: "i\(index)", ["title": "x"])
}
check(store.itemCount(in: slot) == 16 && errors.count == 5, "아이템은 16개까지, 나머지는 items error")

// flash는 4초, attention은 3초 뒤 지워지고, 간격 안의 두 번째는 무시
errors = []
messages.handle("flash", item: "main", ["text": "hi"])
messages.handle("attention", item: "main", [:])
check(store.item("main", in: slot)?.flashText == "hi", "flash 글자")
check(store.item("main", in: slot)?.attentionUntil != nil, "attention 시각")
messages.handle("flash", item: "main", ["text": "again"])
messages.handle("attention", item: "main", [:])
messages.handle("flash", item: "ghost", ["text": "x"])
check(errors == ["rate", "rate", "unknown-item"], "두 번째 flash/attention은 rate, 없는 아이템은 unknown-item")
wait(3.2)
check(store.item("main", in: slot)?.attentionUntil == nil, "attention은 3초 뒤 끝남")
check(store.item("main", in: slot)?.flashText == "hi", "flash는 3초 때 아직 보임")
wait(1)
check(store.item("main", in: slot)?.flashText == nil, "flash는 4초 뒤 사라짐")
print("모두 통과")
