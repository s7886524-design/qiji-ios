import SwiftUI
import UniformTypeIdentifiers

private enum SettingsImportError: LocalizedError {
    case unreadable
    var errorDescription: String? {
        "系统没有返回文件内容。请先将文件保存到 iPhone「文件」App，再重新导入。"
    }
}

struct SettingsView: View {
    @StateObject private var store = LocalStore()
    @State private var showImporter = false
    @State private var showResult = false
    @State private var resultMessage = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("设置")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .foregroundStyle(QijiDesign.ink)

                VStack(alignment: .leading, spacing: 13) {
                    Text("地图数据")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)

                    HStack(spacing: 12) {
                        metric("\(store.communities.count)", title: "小区")
                        metric("\(store.buildings.count)", title: "楼栋")
                    }

                    Button {
                        showImporter = true
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(QijiDesign.blue)
                                .frame(width: 40, height: 40)
                                .background(QijiDesign.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                            Text("导入楼栋数据")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(QijiDesign.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                        .padding(13)
                        .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(QijiPressStyle())
                }
                .padding(16)
                .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .background(QijiDesign.canvas.ignoresSafeArea())
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, UTType(filenameExtension: "geojson") ?? .json, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else {
                    resultMessage = "没有选中文件。"
                    showResult = true
                    return
                }
                let hasSecurityScope = url.startAccessingSecurityScopedResource()
                defer {
                    if hasSecurityScope { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    var coordinatedData: Data?
                    var coordinationError: NSError?
                    let coordinator = NSFileCoordinator(filePresenter: nil)
                    coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) { readableURL in
                        coordinatedData = try? Data(contentsOf: readableURL)
                    }
                    if let coordinationError { throw coordinationError }
                    guard let data = coordinatedData, !data.isEmpty else {
                        throw SettingsImportError.unreadable
                    }
                    let counts = try store.importGeoJSON(data)
                    resultMessage = "导入完成\n新增小区 \(counts.communities) 个，楼栋 \(counts.buildings) 栋\n更新小区 \(counts.updatedCommunities) 个，楼栋 \(counts.updatedBuildings) 栋"
                } catch {
                    resultMessage = "导入失败：\(error.localizedDescription)\n请确认文件为 WGS84 坐标的 GeoJSON。"
                }
                showResult = true
            case .failure(let error):
                resultMessage = "读取失败：\(error.localizedDescription)"
                showResult = true
            }
        }
        .alert("导入结果", isPresented: $showResult) {
            Button("好", role: .cancel) {}
        } message: {
            Text(resultMessage)
        }
    }

    private func metric(_ value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(QijiDesign.ink)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(QijiDesign.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}
