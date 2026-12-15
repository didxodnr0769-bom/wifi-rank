import SwiftUI
import RankCore

extension Color {
    static let brand = Color(red: 0.12, green: 0.45, blue: 0.88)
}

struct MenuPanel: View {
    let model: PanelModel
    let access: () -> Void
    let save: (Set<String>) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "wifi").foregroundStyle(Color.brand)
                Text("Wi-Fi Rank").font(.system(size: 15, weight: .bold, design: .rounded))
                Spacer()
                Button { NSApp.terminate(nil) } label: {
                    Image(systemName: "power").frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Wi-Fi Rank 종료")
                .accessibilityLabel("Wi-Fi Rank 종료")
            }
            .padding(.horizontal, 18).frame(height: 48)
            Divider()
            switch model.phase {
            case .permission, .denied:
                let denied = model.phase == .denied
                notice(denied ? "location.slash" : "wifi", "위치 접근 권한이 필요해요",
                       denied ? "시스템 설정의 위치 서비스에서 Wi-Fi Rank를 허용한 뒤 메뉴를 다시 열어 주세요."
                              : "macOS에서 Wi-Fi 이름과 현재 연결을 확인하려면\n위치 권한이 필요해요. 위치 좌표는 수집하지 않아요.",
                       action: denied ? "위치 서비스 설정 열기" : "위치 권한 요청", perform: access)
            case .scanning:
                VStack(spacing: 16) {
                    ProgressView().controlSize(.regular)
                    Text("주변 Wi-Fi를 찾고 있어요").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).frame(height: 214)
            case .problem(let error):
                switch error {
                case .poweredOff:
                    notice("wifi.slash", "Wi-Fi가 꺼져 있어요", "Wi-Fi를 켠 뒤 메뉴를 다시 열어 주세요.")
                case .unavailable:
                    notice("wifi.exclamationmark", "Wi-Fi를 사용할 수 없어요", "Mac의 Wi-Fi 장치를 확인해 주세요.")
                case .unreadable:
                    notice("location.slash", "Wi-Fi 이름을 읽을 수 없어요",
                           "위치 서비스에서 Wi-Fi Rank의 권한을 확인한 뒤 메뉴를 다시 열어 주세요.",
                           action: "위치 서비스 설정 열기", perform: access)
                case .failed:
                    notice("exclamationmark.triangle", "검색을 마치지 못했어요", "잠시 후 메뉴를 다시 열어 주세요.")
                }
            case .ready:
                if model.editing {
                    TargetPicker(points: model.points, selected: model.selected, current: model.connection?.ssid,
                                 cancel: { model.editing = false }, save: save)
                } else {
                    RankingList(model: model)
                }
            }
        }
        .frame(width: 384)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(.brand)
    }

    private func notice(_ icon: String, _ title: String, _ message: String,
                        action: String? = nil, perform: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 29, weight: .semibold))
                .foregroundStyle(Color.brand).frame(width: 66, height: 66)
                .background(Color.brand.opacity(0.10), in: Circle())
            Text(title).font(.system(size: 17, weight: .semibold))
            Text(message).font(.system(size: 13)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            if let action {
                Button(action, action: perform).buttonStyle(.borderedProminent).controlSize(.large)
                    .padding(.top, 6)
            }
        }.padding(.horizontal, 24).padding(.vertical, 32).frame(maxWidth: .infinity)
    }
}

private struct TargetPicker: View {
    let names: [String]
    let nearby: Set<String>
    let current: String?
    let cancel: () -> Void
    let save: (Set<String>) -> Void
    @State private var draft: Set<String>

    init(points: [AccessPoint], selected: Set<String>, current: String?,
         cancel: @escaping () -> Void, save: @escaping (Set<String>) -> Void) {
        let visible = Set(points.map(\.ssid))
        nearby = visible
        names = visible.union(selected).sorted { a, b in
            if (a == current) != (b == current) { return a == current }
            if selected.contains(a) != selected.contains(b) { return selected.contains(a) }
            return a.localizedStandardCompare(b) == .orderedAscending
        }
        self.current = current
        self.cancel = cancel
        self.save = save
        _draft = State(initialValue: selected)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("비교할 Wi-Fi 선택").font(.system(size: 17, weight: .semibold))
            Text("선택한 이름만 이 Mac에 저장해요.").foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
        if names.isEmpty {
            Text("검색된 Wi-Fi가 없어요.\n잠시 후 메뉴를 다시 열어 주세요.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).frame(height: 116)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(names, id: \.self) { name in
                        Toggle(isOn: Binding(get: { draft.contains(name) }, set: { checked in
                            if checked { draft.insert(name) } else { draft.remove(name) }
                        })) {
                            HStack {
                                Text(verbatim: name).lineLimit(1).truncationMode(.middle).help(name)
                                Spacer()
                                if current == name {
                                    Text("현재 연결").font(.caption).foregroundStyle(Color.brand)
                                } else if !nearby.contains(name) {
                                    Text("검색되지 않음").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.leading, 6).contentShape(Rectangle())
                        }
                        .toggleStyle(.checkbox).frame(height: 40)
                        Divider()
                    }
                }.padding(.horizontal, 18)
            }.frame(height: CGFloat(min(8, names.count)) * 41)
        }
        Divider()
        HStack {
            Text("\(draft.count)개 선택").font(.callout).foregroundStyle(.secondary)
            Spacer()
            Button("취소", action: cancel)
            Button("저장") { save(draft) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }.padding(.horizontal, 18).frame(height: 54)
    }
}
