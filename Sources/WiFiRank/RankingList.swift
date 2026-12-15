import SwiftUI
import RankCore

private extension RatedPoint {
    var quality: Quality { Quality(score: score) }
    var color: Color {
        switch quality {
        case .excellent: .teal
        case .good: .green
        case .fair: .yellow
        case .poor: .orange
        case .weak: .red
        }
    }

    var bandLabel: String {
        switch point.band {
        case .ghz2: "2.4 GHz"
        case .ghz5: "5 GHz"
        case .ghz6: "6 GHz"
        case .unknown: "대역 미상"
        }
    }

    var summary: String {
        let overlap = !hasChannelEstimate ? "채널 겹침 미상" :
            (overlaps == 0 ? "채널 겹침 없음" : "채널 겹침 \(overlaps)개")
        return "\(bandLabel)  ·  \(point.rssi) dBm  ·  \(overlap)"
    }
}

struct RankingList: View {
    let model: PanelModel
    @State private var expanded: String?
    @State private var showingInfo = false
    private var networks: [NetworkRank] { model.comparison.networks }

    var body: some View {
        VStack(spacing: 0) {
            currentCard.padding(.horizontal, 14).padding(.top, 14)
            HStack {
                Text("신호 품질 순위").font(.system(size: 13, weight: .semibold))
                Text("\(networks.count)").font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Button { showingInfo.toggle() } label: {
                    Image(systemName: "info.circle").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).accessibilityLabel("점수 기준").help("점수 기준")
                .popover(isPresented: $showingInfo, arrowEdge: .leading) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("신호 품질 점수").font(.headline)
                        Text("신호 세기 35% · 잡음 15%\n신호 대 잡음비 30% · 채널 겹침 20%")
                        Text("등록한 Wi-Fi끼리만 비교해요. 이름이 같으면 가장 높은 점수를 표시해요.")
                        Text("인터넷 속도와 실제 채널 사용량은 측정하지 않아요.").foregroundStyle(.secondary)
                    }.font(.callout).frame(width: 204, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(14)
                }
            }.padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 6)
            if networks.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(networks.enumerated()), id: \.element.ssid) { index, network in
                            row(network, index: index)
                            if index != networks.count - 1 { Divider().padding(.leading, 32) }
                        }
                    }.padding(.horizontal, 16)
                }
                .frame(height: expanded == nil ? min(280, CGFloat(networks.count) * 65) : 280)
            }
            Divider()
            HStack(spacing: 6) {
                Button { model.editing = true } label: {
                    Label("비교 대상 관리", systemImage: "slider.horizontal.3")
                }.buttonStyle(.plain).foregroundStyle(Color.brand)
                Spacer()
                let missing = model.selected.count - networks.count
                Text(missing > 0 ? "등록 \(model.selected.count)개 · 미발견 \(missing)개" : "등록 \(model.selected.count)개")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 18).frame(height: 46)
        }
    }

    private var currentCard: some View {
        let report = model.comparison
        let name = model.connection?.ssid
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Label("현재 연결", systemImage: "wifi").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(verbatim: name ?? "연결된 Wi-Fi 없음")
                        .font(.system(size: 19, weight: .bold)).lineLimit(1).truncationMode(.middle)
                        .help(name ?? "")
                    if let actual = report.current {
                        Text(actual.summary).font(.system(size: 11.5)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    } else if let name {
                        Text(model.selected.contains(name) ? "연결된 공유기 확인 불가" : "비교 대상에서 제외됨")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if let actual = report.current {
                    ZStack {
                        Circle().stroke(actual.color.opacity(0.14), lineWidth: 5)
                        Circle().trim(from: 0, to: CGFloat(actual.score) / 100)
                            .stroke(actual.color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(actual.score)").font(.system(size: 20, weight: .bold, design: .rounded))
                            Text(actual.quality.rawValue).font(.system(size: 10, weight: .medium))
                        }
                    }.frame(width: 62, height: 62).padding(.trailing, 2)
                }
            }
            if let suggestion = report.suggestion, let actual = report.current {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.right.circle.fill").foregroundStyle(Color.brand)
                    Text("추천").foregroundStyle(Color.brand)
                    Text(verbatim: suggestion.ssid).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 2)
                    Text("현재보다 \(suggestion.best.score - actual.score)점 높음").foregroundStyle(.secondary)
                }.font(.system(size: 12)).help(suggestion.ssid)
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(0.07)))
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark").font(.title2)
            Text(model.selected.isEmpty ? "비교 대상 관리에서 Wi-Fi를 선택해 주세요." :
                 "등록한 Wi-Fi를 찾지 못했어요.\n메뉴를 다시 열면 새로 검색해요.")
                .multilineTextAlignment(.center).lineSpacing(3)
        }.frame(maxWidth: .infinity).frame(height: 120).foregroundStyle(.secondary)
    }

    private func row(_ network: NetworkRank, index: Int) -> some View {
        let best = network.best
        let open = expanded == network.ssid
        return VStack(spacing: 0) {
            Button { expanded = open ? nil : network.ssid } label: {
                HStack(spacing: 8) {
                    Text("\(index + 1)").font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(index == 0 ? Color.brand : Color.secondary)
                        .frame(width: 22, height: 24)
                        .background(index == 0 ? Color.brand.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Text(verbatim: network.ssid).font(.system(size: 14, weight: .semibold))
                                .lineLimit(1).truncationMode(.middle)
                            if network.points.count > 1 {
                                Text("×\(network.points.count)").font(.caption).foregroundStyle(.secondary)
                            }
                            if network.ssid == model.connection?.ssid {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brand)
                                    .accessibilityLabel("연결됨")
                            }
                        }
                        Text(best.summary).font(.system(size: 11.5)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(best.score)점").font(.system(size: 14, weight: .bold, design: .rounded))
                        HStack(spacing: 4) {
                            Circle().fill(best.color).frame(width: 7, height: 7)
                            Text(best.quality.rawValue).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(width: 12)
                }.frame(height: 64).contentShape(Rectangle())
            }.buttonStyle(.plain).help(network.ssid)
            if open {
                VStack(spacing: 10) {
                    ForEach(Array(network.points.enumerated()), id: \.offset) { number, rating in
                        if number > 0 { Divider() }
                        details(rating, number: number)
                    }
                }.padding(12).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                    .padding(.bottom, 8)
            }
        }
    }

    private func details(_ rating: RatedPoint, number: Int) -> some View {
        let ap = rating.point
        let channel = ap.channel > 0 ? "\(ap.channel)" : "—"
        let width = ap.width > 0 ? " · \(ap.width) MHz" : ""
        let noise = ap.noise.map { "\($0) dBm" } ?? "—"
        let margin = rating.snr.map { "\($0) dB" } ?? "—"
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("공유기 \(number + 1)").fontWeight(.semibold)
                if model.connection?.matches(ap) == true {
                    Text("연결됨").foregroundStyle(Color.brand)
                }
                Spacer()
                Text("\(rating.bandLabel) · 채널 \(channel)\(width)")
                Text("\(rating.score)점").fontWeight(.semibold)
            }
            Text("신호 \(ap.rssi) dBm  ·  잡음 \(noise)  ·  SNR \(margin)").foregroundStyle(.secondary)
        }.font(.system(size: 11.5)).lineLimit(1).minimumScaleFactor(0.85)
    }
}
