import SwiftUI
import UIKit

struct OrderDetailView: View {
    @EnvironmentObject private var store: OrderStore
    let orderId: UUID

    @State private var showPortalSheet = false
    @State private var showEditSheet = false
    @State private var copiedBanner = false

    private var order: TrackedOrder? {
        store.orders.first(where: { $0.id == orderId })
    }

    private static let fullDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss • dd/MM/yyyy"
        return df
    }()

    var body: some View {
        Group {
            if let order {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerSummaryCard(order)
                        quickActionRow(order)
                        if order.requiresPortalVerification {
                            portalNoticeBanner(order)
                        }
                        fullRouteTimelineSection(order)
                    }
                    .padding(16)
                }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(order.trackingCode)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            showEditSheet = true
                        } label: {
                            Label("Sửa thông tin", systemImage: "pencil")
                        }

                        Button {
                            Task { await store.refreshOrder(id: order.id) }
                        } label: {
                            if store.refreshingIds.contains(order.id) {
                                ProgressView()
                            } else {
                                Label("Làm mới", systemImage: "arrow.clockwise")
                            }
                        }
                    }
                }
                .sheet(isPresented: $showPortalSheet) {
                    CarrierPortalSheet(order: order)
                }
                .sheet(isPresented: $showEditSheet) {
                    EditOrderMetadataSheet(order: order)
                        .environmentObject(store)
                }
            } else {
                Text("Đơn hàng không còn tồn tại.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func headerSummaryCard(_ order: TrackedOrder) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(order.carrier.displayName)
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(order.carrier.brandColor, in: Capsule())
                            .foregroundStyle(.white)

                        Text(order.isSellerOrder ? "Đơn Bán" : "Đơn Mua")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                    }

                    Text(order.title)
                        .font(.title3.bold())
                        .padding(.top, 4)

                    if !order.shopName.isEmpty {
                        Label(order.shopName, systemImage: "storefront.fill")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Label(order.stage.title, systemImage: order.stage.systemIcon)
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(order.stage.tintColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(order.stage.tintColor)

                    if order.codAmountVND > 0 {
                        Text("COD: \(Int(order.codAmountVND).formatted()) đ")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                    }
                }
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("Mã vận đơn:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text(order.trackingCode)
                            .font(.callout.monospaced().bold())
                        if copiedBanner {
                            Text("Đã chép")
                                .font(.caption2.bold())
                                .foregroundStyle(.green)
                        }
                    }
                }
                if !order.shopeeOrderSN.isEmpty {
                    GridRow {
                        Text("Mã đơn Shopee:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(order.shopeeOrderSN)
                            .font(.caption.monospaced())
                    }
                }
                if !order.receiverPhoneLast4.isEmpty {
                    GridRow {
                        Text("4 số cuối SĐT:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(order.receiverPhoneLast4)
                            .font(.caption.monospaced())
                    }
                }
                GridRow {
                    Text("Nguồn dữ liệu:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(order.dataSourceLabel)
                        .font(.caption)
                }
                if let synced = order.lastSyncedAt {
                    GridRow {
                        Text("Cập nhật cuối:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(Self.fullDateFormatter.string(from: synced))
                            .font(.caption)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func quickActionRow(_ order: TrackedOrder) -> some View {
        HStack(spacing: 10) {
            Button {
                UIPasteboard.general.string = order.trackingCode
                copiedBanner = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    await MainActor.run { copiedBanner = false }
                }
            } label: {
                Label("Chép mã", systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                Task { await store.refreshOrder(id: order.id) }
            } label: {
                Label("Đồng bộ API", systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                showPortalSheet = true
            } label: {
                Label("Mở cổng ĐVVC", systemImage: "safari.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .font(.caption.weight(.semibold))
    }

    private func portalNoticeBanner(_ order: TrackedOrder) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Cổng tra cứu trực tiếp \(order.carrier.displayName)", systemImage: "info.circle.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.orange)
            Text(order.latestSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                showPortalSheet = true
            } label: {
                Label("Xem trực tiếp lộ trình trên cổng \(order.carrier.shortBadge) (tự điền mã)", systemImage: "arrow.up.forward.app.fill")
                    .font(.caption.bold())
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }

    private func fullRouteTimelineSection(_ order: TrackedOrder) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Toàn bộ lộ trình đơn hàng (\(order.checkpoints.count) mốc)", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.headline)
                Spacer()
            }

            if order.checkpoints.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Chưa có mốc trạm JSON được lưu.")
                        .font(.subheadline.weight(.medium))
                    Text("Bấm 'Đồng bộ API' hoặc 'Mở cổng ĐVVC' để tra toàn bộ hành trình từng kho/bưu cục.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(order.checkpoints.enumerated()), id: \.element.id) { index, cp in
                        let isLatest = index == 0
                        let isLast = index == order.checkpoints.count - 1
                        HStack(alignment: .top, spacing: 14) {
                            // Cột trục dọc & Node
                            VStack(spacing: 0) {
                                Circle()
                                    .fill(isLatest ? cp.stage.tintColor : Color.secondary.opacity(0.4))
                                    .frame(width: isLatest ? 16 : 11, height: isLatest ? 16 : 11)
                                    .overlay {
                                        if isLatest {
                                            Circle()
                                                .stroke(cp.stage.tintColor.opacity(0.32), lineWidth: 5)
                                        }
                                    }
                                    .padding(.top, 4)

                                if !isLast {
                                    Rectangle()
                                        .fill(Color.secondary.opacity(0.26))
                                        .frame(width: 2)
                                        .frame(maxHeight: .infinity)
                                }
                            }
                            .frame(width: 20)

                            // Nội dung mốc trạm
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(cp.statusTitle)
                                        .font(.subheadline.weight(isLatest ? .bold : .semibold))
                                        .foregroundStyle(isLatest ? cp.stage.tintColor : .primary)
                                    Spacer()
                                    Text(Self.fullDateFormatter.string(from: cp.timestamp))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                if cp.detail != cp.statusTitle && !cp.detail.isEmpty {
                                    Text(cp.detail)
                                        .font(.callout)
                                        .foregroundStyle(isLatest ? .primary : .secondary)
                                }

                                if !cp.location.isEmpty {
                                    Label(cp.location, systemImage: "mappin.and.ellipse")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 2)
                                }
                            }
                            .padding(.bottom, isLast ? 6 : 20)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct EditOrderMetadataSheet: View {
    @EnvironmentObject private var store: OrderStore
    @Environment(\.dismiss) private var dismiss

    let order: TrackedOrder
    @State private var title: String = ""
    @State private var shopName: String = ""
    @State private var shopeeOrderSN: String = ""
    @State private var carrier: CarrierCode = .unknown
    @State private var phoneLast4: String = ""
    @State private var codText: String = ""
    @State private var isSeller: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Định danh vận đơn") {
                    LabeledContent("Mã vận đơn", value: order.trackingCode)
                    Picker("Đơn vị vận chuyển", selection: $carrier) {
                        ForEach(CarrierCode.allCases) { c in
                            Text(c.displayName).tag(c)
                        }
                    }
                    TextField("Mã đơn Shopee (Order SN tùy chọn)", text: $shopeeOrderSN)
                        .textInputAutocapitalization(.characters)
                }

                Section("Thông tin ghi chú") {
                    TextField("Tên sản phẩm / Ghi chú đơn", text: $title)
                    TextField("Tên Shop", text: $shopName)
                    TextField("4 số cuối SĐT nhận hàng (cho J&T / GHTK)", text: $phoneLast4)
                        .keyboardType(.numberPad)
                    TextField("Tiền thu hộ COD (VNĐ)", text: $codText)
                        .keyboardType(.numberPad)
                    Toggle("Đây là đơn khách đặt (Chế độ Người bán)", isOn: $isSeller)
                }
            }
            .navigationTitle("Chỉnh sửa đơn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        store.updateMetadata(
                            id: order.id,
                            title: title,
                            shopName: shopName,
                            shopeeOrderSN: shopeeOrderSN,
                            carrier: carrier,
                            phoneLast4: String(phoneLast4.prefix(4)),
                            codAmountVND: Double(codText) ?? 0,
                            isSellerOrder: isSeller
                        )
                        Task { await store.refreshOrder(id: order.id) }
                        dismiss()
                    }
                }
            }
            .onAppear {
                title = order.title
                shopName = order.shopName
                shopeeOrderSN = order.shopeeOrderSN
                carrier = order.carrier
                phoneLast4 = order.receiverPhoneLast4
                codText = order.codAmountVND > 0 ? "\(Int(order.codAmountVND))" : ""
                isSeller = order.isSellerOrder
            }
        }
    }
}
