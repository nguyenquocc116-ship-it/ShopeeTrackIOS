import SwiftUI
import UIKit

struct SettingsAndStatsView: View {
    @EnvironmentObject private var store: OrderStore

    @State private var draftConfig = TrackingAPIConfig()
    @State private var savedBanner = false
    @State private var showImportAlert = false
    @State private var statusMessage: String? = nil

    private var totalCOD: Double {
        store.orders.filter { $0.stage != .delivered && $0.stage != .exception }.reduce(0) { $0 + $1.codAmountVND }
    }

    var body: some View {
        Form {
            Section("Tổng quan đơn hàng") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatTile(label: "Tổng đơn", value: "\(store.orders.count)", color: .accentColor)
                    StatTile(label: "Đang giao", value: "\(store.count(for: .outForDelivery))", color: .orange)
                    StatTile(label: "Trung chuyển", value: "\(store.count(for: .inTransit))", color: .blue)
                    StatTile(label: "Chờ/Đã lấy", value: "\(store.count(for: .pending) + store.count(for: .pickedUp))", color: .indigo)
                    StatTile(label: "Đã giao", value: "\(store.count(for: .delivered))", color: .green)
                    StatTile(label: "Hoàn/Sự cố", value: "\(store.count(for: .exception))", color: .red)
                }
                .padding(.vertical, 4)

                if totalCOD > 0 {
                    LabeledContent("Tổng COD đơn chưa hoàn tất") {
                        Text("\(Int(totalCOD).formatted()) đ")
                            .font(.callout.bold())
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                LabeledContent("Phiên bản hiện tại") {
                    Text("v\(AppVersion.version) (Build \(AppVersion.build))")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                TextField("GitHub Repo cập nhật (VD: tenban/ShopeeTrackIOS)", text: $draftConfig.githubUpdateRepo)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle("Tự động kiểm tra cập nhật khi mở app", isOn: $draftConfig.autoCheckUpdates)

                Button {
                    store.saveConfig(draftConfig)
                    Task { await store.checkForUpdates(manual: true) }
                } label: {
                    HStack {
                        Label("Kiểm tra bản cập nhật mới ngay", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                        Spacer()
                        if store.isCheckingUpdate {
                            ProgressView()
                        }
                    }
                }

                if let updateMsg = store.lastUpdateCheckMessage {
                    Text(updateMsg)
                        .font(.caption)
                        .foregroundStyle(store.availableUpdate != nil ? Color.accentColor : .secondary)
                }
            } header: {
                Text("Cập nhật tự động (OTA / TrollStore / AltStore)")
            } footer: {
                Text("Khi anh yêu cầu sửa code ở đây và đẩy lên GitHub (hoặc chạy Companion Server), app sẽ tự phát hiện bản build mới và cho phép bấm cài đè 1 chạm qua TrollStore / AltStore / SideStore.")
            }

            Section {
                TextField("Companion Proxy URL (VD: http://192.168.1.15:8787)", text: $draftConfig.companionServerURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("1. Companion Multi-Carrier Server (Tùy chọn)")
            } footer: {
                Text("Mặc định SPX Express và Ninja Van tra trực tiếp ngay trên iPhone/iPad không cần Server. Nếu anh chạy thêm Node.js Server đi kèm trên PC/VPS thì dán URL vào đây.")
            }

            Section {
                SecureField("TrackingMore v4 API Key (Khuyên dùng - 1 key cho 11 hãng)", text: $draftConfig.trackingMoreKey)
                SecureField("17TRACK v2.2 Token (17token)", text: $draftConfig.track17Key)
                SecureField("AfterShip v4 API Key (as-api-key)", text: $draftConfig.afterShipKey)
            } header: {
                Text("2. API Đa Hãng (Mở tự động GHN, GHTK, J&T, ViettelPost, VNPost, BEST)")
            } footer: {
                Text("Chỉ cần điền 1 trong 3 khóa trên, app tự động đồng bộ toàn bộ lộ trình JSON của mọi ĐVVC mà không vướng CAPTCHA web.")
            }

            Section("3. Token Trực Tiếp Hãng & Shopee Seller OpenAPI") {
                SecureField("GHN Shiip OpenAPI Token", text: $draftConfig.ghnToken)
                SecureField("GHTK OpenAPI Token", text: $draftConfig.ghtkToken)
                TextField("Shopee Partner ID", text: $draftConfig.shopeePartnerId)
                    .keyboardType(.numberPad)
                SecureField("Shopee Partner Secret Key", text: $draftConfig.shopeePartnerKey)
                TextField("Shopee Shop ID", text: $draftConfig.shopeeShopId)
                    .keyboardType(.numberPad)
                SecureField("Shopee Access Token", text: $draftConfig.shopeeAccessToken)
            }

            Section {
                Button {
                    store.saveConfig(draftConfig)
                    savedBanner = true
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        await MainActor.run { savedBanner = false }
                    }
                } label: {
                    HStack {
                        Label("Lưu cấu hình API", systemImage: "checkmark.circle.fill")
                        Spacer()
                        if savedBanner {
                            Text("Đã lưu!")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            Section("Sao lưu & Dữ liệu") {
                Button {
                    UIPasteboard.general.string = store.exportBackupJSON()
                    statusMessage = "Đã chép toàn bộ \(store.orders.count) đơn hàng (JSON) vào Clipboard."
                } label: {
                    Label("Sao chép bản sao lưu JSON vào Clipboard", systemImage: "square.and.arrow.up")
                }

                Button {
                    if let raw = UIPasteboard.general.string {
                        let added = store.importBackupJSON(raw)
                        statusMessage = "Đã khôi phục thêm \(added) đơn hàng từ Clipboard JSON."
                    }
                } label: {
                    Label("Khôi phục đơn hàng từ JSON trong Clipboard", systemImage: "square.and.arrow.down")
                }

                Button {
                    store.loadSampleDemoOrders()
                    statusMessage = "Đã nạp 3 đơn mẫu (SPX, GHN, J&T) với đầy đủ các mốc trạm."
                } label: {
                    Label("Nạp dữ liệu mẫu minh họa", systemImage: "sparkles")
                }

                if let msg = statusMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Thống kê & Cấu hình")
        .onAppear {
            draftConfig = store.apiConfig
        }
    }
}

struct StatTile: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
    }
}
