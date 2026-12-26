import SwiftUI
import CoreLocation

struct OfflineMapSheet: View {
    @ObservedObject var service: OfflineMapService
    let center: CLLocationCoordinate2D
    @Environment(\.dismiss) private var dismiss
    @State private var radius = 5.0
    @State private var showRemoveConfirmation = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("把常用配送区域提前下载到手机")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("下载后，进入已下载区域时可在无网络环境下显示底图。楼栋档案和订单仍保存在骑迹本地。")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("下载范围")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text("当前位置为中心")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        radiusButton(3)
                        radiusButton(5)
                        radiusButton(8)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(service.status)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(2)
                        Spacer()
                        if service.isDownloading {
                            Text("\(Int(service.progress * 100))%")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                    }
                    ProgressView(value: service.progress)
                        .tint(Color(red: 0.86, green: 0.12, blue: 0.16))
                }

                if service.isDownloading {
                    Button("取消下载") { service.cancel() }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                } else {
                    Button {
                        service.download(center: center, radiusKilometers: radius)
                    } label: {
                        Text(service.isDownloaded ? "重新下载 / 更新地图" : "下载离线地图")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Color(red: 0.86, green: 0.12, blue: 0.16), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    if service.isDownloaded {
                        Button("删除离线地图", role: .destructive) {
                            showRemoveConfirmation = true
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Text("提示：下载需要网络，地图数据可能占用较多空间。离线底图不等于离线导航；真实骑行/步行路线仍需要可用的路网与路线数据。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("离线地图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .confirmationDialog("删除已下载的离线地图？", isPresented: $showRemoveConfirmation, titleVisibility: .visible) {
                Button("删除离线地图", role: .destructive) { service.remove() }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func radiusButton(_ value: Double) -> some View {
        Button {
            radius = value
        } label: {
            Text("\(Int(value)) 公里")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(radius == value ? .white : .primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(radius == value ? Color(red: 0.86, green: 0.12, blue: 0.16) : Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .disabled(service.isDownloading)
    }
}
