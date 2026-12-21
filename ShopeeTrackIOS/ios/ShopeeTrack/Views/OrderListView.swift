import SwiftUI
import UIKit

struct OrderListView: View {
    @EnvironmentObject private var store: OrderStore
    let isSplitMode: Bool
    let onTapAdd: () -> Void
    let onTapScan: () -> Void

    @State private var clipboardToast: String? = nil
    @State private var showUpdateSheet = false

    var body: some View {
        VStack(spacing: 0) {
            if !isSplitMode {
                compactFilterBar
            }

            if let update = store.availableUpdate {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.app.fill")
                        .foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Có bản cập nhật mới v\(update.version) (Build \(update.build))")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                        Text(update.notes)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Cập nhật") {
                        showUpdateSheet = true
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white, in: Capsule())
                    .foregroundStyle(Color.accentColor)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.accentColor)
            }

            if let toast = clipboardToast {
                HStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard.fill")
                    Text(toast)
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.15))
                .foregroundStyle(Color.accentColor)
            }

            if store.filteredOrders.isEmpty {
                ScrollView {
                    ContentUnavailablePlaceholder(
                        onAdd: onTapAdd,
                        onLoadSample: { store.loadSampleDemoOrders() }
                    )
                    .padding(.top, 48)
                }
            } else {
                List(selection: isSplitMode ? $store.selectedOrderId : .constant(nil)) {
                    ForEach(store.filteredOrders) { order in
                        if isSplitMode {
                            OrderRowCard(order: order, isRefreshing: store.refreshingIds.contains(order.id))
                                .tag(order.id)
                                .contextMenu { rowContextMenu(order) }
                        } else {
                            NavigationLink {
                                OrderDetailView(orderId: order.id)
                            } label: {
                                OrderRowCard(order: order, isRefreshing: store.refreshingIds.contains(order.id))
                            }
                            .contextMenu { rowContextMenu(order) }
                        }
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { store.filteredOrders[$0].id })
                        store.deleteOrders(ids: ids)
                    }
                }
                .listStyle(.insetGrouped)
                .refreshable {
                    await store.refreshAllActiveOrders()
                }
            }
        }
        .sheet(isPresented: $showUpdateSheet) {
            if let update = store.availableUpdate {
                UpdateInstallerSheet(manifest: update)
            }
        }
        .navigationTitle("Đơn Shopee (\(store.filteredOrders.count))")
        .searchable(text: $store.searchQuery, prompt: "Tìm mã vận đơn, tên hàng, shop, ĐVVC...")
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Dán mã", systemImage: "doc.on.clipboard")
                }

                Button {
                    Task { await store.refreshAllActiveOrders() }
                } label: {
                    if store.isRefreshingAll {
                        ProgressView()
                    } else {
                        Label("Làm mới tất cả", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(store.isRefreshingAll || store.orders.isEmpty)
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(action: onTapScan) {
                    Label("Quét mã vạch", systemImage: "barcode.viewfinder")
                }
                Button(action: onTapAdd) {
                    Label("Thêm đơn", systemImage: "plus.circle.fill")
                }
            }
        }
    }

    private var compactFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(
                    title: "Tất cả (\(store.orders.count))",
                    isSelected: store.filterStage == nil && store.filterCarrier == nil,
                    tint: .accentColor
                ) {
                    store.filterStage = nil
                    store.filterCarrier = nil
                }

                ForEach(ShipmentStage.allCases) { stage in
                    let c = store.count(for: stage)
                    FilterChip(
                        title: "\(stage.title) (\(c))",
                        isSelected: store.filterStage == stage,
                        tint: stage.tintColor
                    ) {
                        store.filterStage = (store.filterStage == stage) ? nil : stage
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    @ViewBuilder
    private func rowContextMenu(_ order: TrackedOrder) -> some View {
        Button {
            UIPasteboard.general.string = order.trackingCode
        } label: {
            Label("Sao chép mã \(order.trackingCode)", systemImage: "doc.on.doc")
        }

        Button {
            Task { await store.refreshOrder(id: order.id) }
        } label: {
            Label("Cập nhật lộ trình ngay", systemImage: "arrow.clockwise")
        }

        Divider()

        Button(role: .destructive) {
            store.deleteOrders(ids: [order.id])
        } label: {
            Label("Xóa đơn hàng", systemImage: "trash")
        }
    }

    private func pasteFromClipboard() {
        guard let raw = UIPasteboard.general.string, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Clipboard đang trống")
            return
        }
        let count = store.bulkImport(rawText: raw)
        if count > 0 {
            showToast("Đã nhận & tra cứu \(count) mã từ Clipboard")
        } else {
            showToast("Không tìm thấy mã vận đơn hợp lệ trong Clipboard")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { clipboardToast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            await MainActor.run {
                withAnimation {
                    if clipboardToast == text { clipboardToast = nil }
                }
            }
        }
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? tint : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

struct OrderRowCard: View {
    let order: TrackedOrder
    let isRefreshing: Bool

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm dd/MM"
        return df
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(order.carrier.shortBadge)
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(order.carrier.brandColor, in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(.white)

                Text(order.trackingCode)
                    .font(.subheadline.monospaced().bold())
                    .lineLimit(1)

                Spacer()

                if isRefreshing {
                    ProgressView()
                        .scaleEffect(0.8)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: order.stage.systemIcon)
                        Text(order.stage.title)
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(order.stage.tintColor.opacity(0.14), in: Capsule())
                    .foregroundStyle(order.stage.tintColor)
                }
            }

            HStack {
                Text(order.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                if !order.shopName.isEmpty {
                    Text("• \(order.shopName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Text(order.latestSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 10) {
                Label("\(order.checkpoints.count) trạm", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                if let topDate = order.checkpoints.first?.timestamp ?? order.lastSyncedAt {
                    Text(Self.timeFormatter.string(from: topDate))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                if order.codAmountVND > 0 {
                    Text(formatVND(order.codAmountVND))
                        .font(.caption2.bold())
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func formatVND(_ amount: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.groupingSeparator = "."
        let s = nf.string(from: NSNumber(value: Int(amount))) ?? "\(Int(amount))"
        return "COD \(s)đ"
    }
}
