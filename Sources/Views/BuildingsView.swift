import SwiftUI

struct BuildingsView: View {
    @StateObject private var store = LocalStore()
    @State private var communityName = ""
    @State private var selectedCommunityID: UUID?
    @State private var buildingNumber = ""
    @State private var showCommunityField = false
    @State private var showBuildingField = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.communities.isEmpty {
                        Text("先添加一个小区，再登记其中的楼栋。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.communities) { community in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(community.name).font(.headline)
                            let items = store.buildings.filter { $0.communityID == community.id }
                            Text("\(items.count) 栋已登记")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(items) { building in
                                HStack {
                                    Image(systemName: "building.2")
                                    Text(building.buildingNumber)
                                    Spacer()
                                    Text(statusText(building.verification))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 3)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("小区与楼栋")
                }

                Section {
                    Button {
                        showCommunityField = true
                    } label: {
                        Label("添加小区", systemImage: "plus")
                    }
                    Button {
                        showBuildingField = true
                    } label: {
                        Label("给小区添加楼栋", systemImage: "building.2.crop.circle")
                    }
                    .disabled(store.communities.isEmpty)
                }
            }
            .navigationTitle("楼栋档案")
            .alert("添加小区", isPresented: $showCommunityField) {
                TextField("小区名称", text: $communityName)
                Button("取消", role: .cancel) { communityName = "" }
                Button("保存") {
                    store.addCommunity(name: communityName)
                    communityName = ""
                }
            }
            .confirmationDialog("选择所属小区", isPresented: $showBuildingField, titleVisibility: .visible) {
                ForEach(store.communities) { community in
                    Button(community.name) { selectedCommunityID = community.id }
                }
            }
            .alert("添加楼栋", isPresented: Binding(
                get: { selectedCommunityID != nil },
                set: { if !$0 { selectedCommunityID = nil; buildingNumber = "" } }
            )) {
                TextField("楼栋号，例如 3栋", text: $buildingNumber)
                Button("取消", role: .cancel) { selectedCommunityID = nil; buildingNumber = "" }
                Button("保存") {
                    if let id = selectedCommunityID { store.addBuilding(communityID: id, number: buildingNumber) }
                    selectedCommunityID = nil
                    buildingNumber = ""
                }
            }
        }
    }

    private func statusText(_ status: DeliveryBuilding.Verification) -> String {
        switch status {
        case .verified: return "已核实"
        case .mapFootprintOnly: return "仅有建筑轮廓"
        case .needsReview: return "待核实"
        case .userCorrected: return "人工确认"
        }
    }
}
