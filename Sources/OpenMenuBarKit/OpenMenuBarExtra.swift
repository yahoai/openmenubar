import SwiftUI

/// MenuBarExtra를 그대로 대체한다. `MenuBarExtra(`를 `OpenMenuBarExtra(`로 바꾸면 된다.
/// OpenMenuBar가 있으면 그 줄에 아이콘을 올리고 누르면 같은 content를 팝오버로 띄운다.
/// 없으면(또는 mode가 menuBar면) 평소처럼 메뉴바에 window 스타일 MenuBarExtra를 그린다.
@MainActor
public struct OpenMenuBarExtra<Content: View>: Scene {
    @ObservedObject private var model: OpenMenuBarExtraModel
    private let title: String
    private let image: String?
    private let systemImage: String?
    private let isInserted: Binding<Bool>
    private let content: () -> Content

    /// image: 에셋 카탈로그의 이미지 이름 (template 권장)
    public init(
        _ title: String,
        image: String,
        isInserted: Binding<Bool> = .constant(true),
        mode: OpenMenuBarMode = .automatic,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(title, image: image, systemImage: nil, isInserted: isInserted, mode: mode, content: content)
    }

    public init(
        _ title: String,
        systemImage: String,
        isInserted: Binding<Bool> = .constant(true),
        mode: OpenMenuBarMode = .automatic,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(title, image: nil, systemImage: systemImage, isInserted: isInserted, mode: mode, content: content)
    }

    private init(
        _ title: String,
        image: String?,
        systemImage: String?,
        isInserted: Binding<Bool>,
        mode: OpenMenuBarMode,
        content: @escaping () -> Content
    ) {
        self.title = title
        self.image = image
        self.systemImage = systemImage
        self.isInserted = isInserted
        self.content = content
        let model = OpenMenuBarExtraModel.shared(id: title)
        self.model = model
        let item = OpenMenuBarItem(
            id: "main",
            symbol: systemImage,
            png: image.flatMap(OpenMenuBarIcon.png(named:)),
            action: .event
        )
        model.configure(item: item, isVisible: isInserted.wrappedValue, mode: mode) {
            NSHostingView(rootView: content())
        }
    }

    public var body: some Scene {
        MenuBarExtra(isInserted: menuBarBinding) {
            content()
        } label: {
            icon.accessibilityLabel(title)
        }
        .menuBarExtraStyle(.window)
    }

    /// 메뉴바 아이콘은 앱이 켜 두었고(isInserted) SDK가 메뉴바로 그리라고 할 때만 보인다.
    /// OpenMenuBar 때문에 숨긴 동안의 writeback은 앱 설정을 덮어쓰지 않게 막는다.
    private var menuBarBinding: Binding<Bool> {
        Binding(
            get: { model.showsMenuBarIcon && isInserted.wrappedValue },
            set: { newValue in
                if model.showsMenuBarIcon {
                    isInserted.wrappedValue = newValue
                }
            }
        )
    }

    private var icon: Image {
        if let systemImage {
            return Image(systemName: systemImage)
        }
        return Image(image ?? "")
    }
}
