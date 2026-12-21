import SwiftUI

/// Giao diện tự thích ứng chuẩn Apple Human Interface Guidelines:
/// - iPad (Regular width): 3-Column NavigationSplitView (Bộ lọc ĐVVC/Trạng thái -> Danh sách đơn -> Full Lộ trình chi tiết).
/// - iPhone (Compact width): TabView (Đơn hàng, Thống kê & Cấu hình API) + NavigationStack gọn bằng 1 tay.
struct RootAdaptiveView: View {
    @EnvironmentObject private var store: OrderStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var showAddSheet = false
    @State private var showScannerSheet = false
    @State private var showSettingsModal = false

    var body: some View {
        if horizontalSizeClass == .regular {
            iPadSplitLayout
                .sheet(isPresented: $showAddSheet) {
                    AddOrderSheet()
                        .environmentObject(store)
                }
                .sheet(isPresented: $showScannerSheet) {
                    BarcodeScannerView { scannedCode in
                        store.addOrUpdateOrder(trackingCode: scannedCode)
                    }
                }
                .sheet(isPresented: $showSettingsModal) {
                    NavigationStack {
                        SettingsAndStatsView()
                            .environmentObject(store)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Đóng") { showSettingsModal = false }
                                }
                            }
                    }
                }
        } else {
            iPhoneTabLayout
                .sheet(isPresented: $showAddSheet) {
                    AddOrderSheet()
                        .environmentObject(store)
                }
                .sheet(isPresented: $showScannerSheet) {
                    BarcodeScannerView { scannedCode in
                        store.addOrUpdateOrder(trackingCode: scannedCode)
                    }
                }
        }
    }

    // MARK: - iPad Split View
    private var iPadSplitLayout: some View {
        NavigationSplitView {
            List {
                Section("Trạng thái lộ trình") {
                    Button {
                        store.filterStage = nil
                    } label: {
                        HStack {
                            Label("Tất cả đơn hàng", systemImage: "tray.full.fill")
                            Spacer()
                            Text("\(store.orders.count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(store.filterStage == nil ? Color.accentColor.opacity(0.14) : Color.clear)

                    ForEach(ShipmentStage.allCases) { stage in
                        Button {
                            store.filterStage = (store.filterStage == stage) ? nil : stage
                        } label: {
                            HStack {
                                Label(stage.title, systemImage: stage.systemIcon)
                                    .foregroundStyle(stage.tintColor)
                                Spacer()
                                Text("\(store.count(for: stage))")
                                    .font(.caption.monospacedDigit())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(stage.tintColor.opacity(0.15), in: Capsule())
                            }
                        }
                        .listRowBackground(store.filterStage == stage ? stage.tintColor.opacity(0.14) : Color.clear)
                    }
                }

                Section("Đơn vị vận chuyển") {
                    Button {
                        store.filterCarrier = nil
                    } label: {
                        HStack {
                            Text("Tất cả ĐVVC")
                            Spacer()
                            if store.filterCarrier == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }

                    ForEach(CarrierCode.allCases.filter { $0 != .unknown }) { carrier in
                        let cnt = store.orders.filter { $0.carrier == carrier }.count
                        Button {
                            store.filterCarrier = (store.filterCarrier == carrier) ? nil : carrier
                        } label: {
                            HStack {
                                Circle()
                                    .fill(carrier.brandColor)
                                    .frame(width: 10, height: 10)
                                Text(carrier.displayName)
                                    .lineLimit(1)
                                Spacer()
                                if cnt > 0 {
                                    Text("\(cnt)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if store.filterCarrier == carrier {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("ShopeeTrack")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSettingsModal = true
                    } label: {
                        Label("Cấu hình & Thống kê", systemImage: "slider.horizontal.3")
                    }
                }
            }
        } content: {
            OrderListView(
                isSplitMode: true,
                onTapAdd: { showAddSheet = true },
                onTapScan: { showScannerSheet = true }
            )
        } detail: {
            if let selId = store.selectedOrderId,
               let order = store.orders.first(where: { $0.id == selId }) {
                OrderDetailView(orderId: order.id)
            } else {
                ContentUnavailablePlaceholder(
                    onAdd: { showAddSheet = true },
                    onLoadSample: { store.loadSampleDemoOrders() }
                )
            }
        }
    }

    // MARK: - iPhone Tab Layout
    private var iPhoneTabLayout: some View {
        TabView {
            NavigationStack {
                OrderListView(
                    isSplitMode: false,
                    onTapAdd: { showAddSheet = true },
                    onTapScan: { showScannerSheet = true }
                )
            }
            .tabItem {
                Label("Đơn hàng", systemImage: "shippingbox.fill")
            }

            NavigationStack {
                SettingsAndStatsView()
            }
            .tabItem {
                Label("Thống kê & API", systemImage: "chart.bar.doc.horizontal.fill")
            }
        }
    }
}

struct ContentUnavailablePlaceholder: View {
    var onAdd: () -> Void
    var onLoadSample: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "map.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor.opacity(0.85))
            Text("Chọn hoặc thêm mã vận đơn Shopee")
                .font(.title3.bold())
            Text("Hỗ trợ tự động nhận diện SPX Express, GHN, GHTK, J&T, Viettel Post, VNPost, Ninja Van, BEST, SLS Quốc tế & Hỏa tốc.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            HStack(spacing: 12) {
                Button(action: onAdd) {
                    Label("Thêm mã đơn", systemImage: "plus.circle.fill")
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)

                Button(action: onLoadSample) {
                    Label("Nạp 3 đơn mẫu", systemImage: "sparkles")
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(24)
    }
}
