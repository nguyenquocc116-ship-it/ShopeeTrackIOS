import Foundation
import SwiftUI

@MainActor
final class OrderStore: ObservableObject {
    @Published var orders: [TrackedOrder] = []
    @Published var apiConfig: TrackingAPIConfig = TrackingAPIConfig()
    @Published var isRefreshingAll: Bool = false
    @Published var refreshingIds: Set<UUID> = []
    @Published var selectedOrderId: UUID?
    @Published var filterStage: ShipmentStage? = nil
    @Published var filterCarrier: CarrierCode? = nil
    @Published var searchQuery: String = ""
    @Published var availableUpdate: UpdateManifest? = nil
    @Published var isCheckingUpdate: Bool = false
    @Published var lastUpdateCheckMessage: String? = nil

    private let ordersFileURL: URL
    private let configFileURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.ordersFileURL = docs.appendingPathComponent("shopeetrack_orders_v1.json")
        self.configFileURL = docs.appendingPathComponent("shopeetrack_config_v1.json")
        loadFromDisk()
        if apiConfig.autoCheckUpdates {
            Task { await checkForUpdates(manual: false) }
        }
    }

    var filteredOrders: [TrackedOrder] {
        orders.filter { order in
            if let st = filterStage, order.stage != st {
                return false
            }
            if let cr = filterCarrier, order.carrier != cr {
                return false
            }
            let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !q.isEmpty {
                let hay = "\(order.trackingCode) \(order.shopeeOrderSN) \(order.title) \(order.shopName) \(order.carrier.displayName) \(order.latestSummary)".lowercased()
                if !hay.contains(q) {
                    return false
                }
            }
            return true
        }
    }

    func count(for stage: ShipmentStage) -> Int {
        orders.filter { $0.stage == stage }.count
    }

    // MARK: - CRUD & Sync
    @discardableResult
    func addOrUpdateOrder(
        trackingCode: String,
        shopeeOrderSN: String = "",
        carrier: CarrierCode? = nil,
        title: String = "",
        shopName: String = "",
        receiverPhoneLast4: String = "",
        codAmountVND: Double = 0,
        isSellerOrder: Bool = false,
        autoFetch: Bool = true
    ) -> TrackedOrder {
        let normalized = CarrierDetector.normalize(trackingCode)
        if let idx = orders.firstIndex(where: { $0.trackingCode == normalized }) {
            if !title.isEmpty { orders[idx].title = title }
            if !shopName.isEmpty { orders[idx].shopName = shopName }
            if !shopeeOrderSN.isEmpty { orders[idx].shopeeOrderSN = CarrierDetector.normalize(shopeeOrderSN) }
            if !receiverPhoneLast4.isEmpty { orders[idx].receiverPhoneLast4 = receiverPhoneLast4 }
            if let c = carrier, c != .unknown { orders[idx].carrier = c }
            if codAmountVND > 0 { orders[idx].codAmountVND = codAmountVND }
            orders[idx].isSellerOrder = isSellerOrder
            saveOrders()
            let updated = orders[idx]
            selectedOrderId = updated.id
            if autoFetch {
                Task { await refreshOrder(id: updated.id) }
            }
            return updated
        }

        let detected = (carrier == nil || carrier == .unknown) ? CarrierDetector.detect(rawCode: normalized) : carrier!
        let newOrder = TrackedOrder(
            trackingCode: normalized,
            shopeeOrderSN: shopeeOrderSN,
            carrier: detected,
            title: title.isEmpty ? "Đơn \(detected.shortBadge) • \(normalized.suffix(6))" : title,
            shopName: shopName,
            receiverPhoneLast4: receiverPhoneLast4,
            codAmountVND: codAmountVND,
            isSellerOrder: isSellerOrder
        )
        orders.insert(newOrder, at: 0)
        selectedOrderId = newOrder.id
        saveOrders()
        if autoFetch {
            Task { await refreshOrder(id: newOrder.id) }
        }
        return newOrder
    }

    /// Nhập hàng loạt nhiều mã vận đơn (mỗi dòng hoặc phân tách bằng dấu phẩy / khoảng trắng).
    func bulkImport(rawText: String, defaultPhoneLast4: String = "", isSeller: Bool = false) -> Int {
        let tokens = rawText
            .components(separatedBy: CharacterSet(charactersIn: "\n,;\t "))
            .map { CarrierDetector.normalize($0) }
            .filter { $0.count >= 6 }

        var uniqueCodes: [String] = []
        var seen = Set<String>()
        for t in tokens where !seen.contains(t) {
            seen.insert(t)
            uniqueCodes.append(t)
        }

        for code in uniqueCodes {
            addOrUpdateOrder(
                trackingCode: code,
                receiverPhoneLast4: defaultPhoneLast4,
                isSellerOrder: isSeller,
                autoFetch: false
            )
        }
        if !uniqueCodes.isEmpty {
            Task { await refreshAllActiveOrders() }
        }
        return uniqueCodes.count
    }

    func updateMetadata(
        id: UUID,
        title: String,
        shopName: String,
        shopeeOrderSN: String,
        carrier: CarrierCode,
        phoneLast4: String,
        codAmountVND: Double,
        isSellerOrder: Bool
    ) {
        guard let idx = orders.firstIndex(where: { $0.id == id }) else { return }
        orders[idx].title = title
        orders[idx].shopName = shopName
        orders[idx].shopeeOrderSN = CarrierDetector.normalize(shopeeOrderSN)
        orders[idx].carrier = carrier
        orders[idx].receiverPhoneLast4 = phoneLast4
        orders[idx].codAmountVND = codAmountVND
        orders[idx].isSellerOrder = isSellerOrder
        saveOrders()
    }

    func deleteOrders(ids: Set<UUID>) {
        orders.removeAll { ids.contains($0.id) }
        if let sel = selectedOrderId, ids.contains(sel) {
            selectedOrderId = orders.first?.id
        }
        saveOrders()
    }

    func refreshOrder(id: UUID) async {
        guard let idx = orders.firstIndex(where: { $0.id == id }) else { return }
        refreshingIds.insert(id)
        defer { refreshingIds.remove(id) }

        let target = orders[idx]
        let result = await TrackingEngine.shared.fetchRoute(for: target, config: apiConfig)

        guard let liveIdx = orders.firstIndex(where: { $0.id == id }) else { return }
        if let resolvedCarrier = result.resolvedCarrier, resolvedCarrier != .unknown {
            orders[liveIdx].carrier = resolvedCarrier
        }
        if let resolvedCode = result.resolvedTrackingCode,
           !resolvedCode.isEmpty,
           resolvedCode != orders[liveIdx].trackingCode {
            if orders[liveIdx].shopeeOrderSN.isEmpty && orders[liveIdx].carrier != .shopeeOrder {
                orders[liveIdx].shopeeOrderSN = orders[liveIdx].trackingCode
            }
            orders[liveIdx].trackingCode = resolvedCode
        }
        orders[liveIdx].stage = result.stage
        orders[liveIdx].latestSummary = result.latestSummary
        if !result.checkpoints.isEmpty {
            orders[liveIdx].checkpoints = result.checkpoints
        }
        orders[liveIdx].dataSourceLabel = result.sourceLabel
        orders[liveIdx].requiresPortalVerification = result.requiresPortalVerification
        orders[liveIdx].lastSyncedAt = Date()
        saveOrders()
    }

    func refreshAllActiveOrders() async {
        guard !isRefreshingAll else { return }
        isRefreshingAll = true
        defer { isRefreshingAll = false }

        let targets = orders.filter { $0.stage != .delivered }.map(\.id)
        await withTaskGroup(of: Void.self) { group in
            var active = 0
            for id in targets {
                if active >= 4 {
                    await group.next()
                    active -= 1
                }
                active += 1
                group.addTask { [weak self] in
                    await self?.refreshOrder(id: id)
                }
            }
        }
    }

    func saveConfig(_ newConfig: TrackingAPIConfig) {
        self.apiConfig = newConfig
        if let data = try? JSONEncoder().encode(newConfig) {
            try? data.write(to: configFileURL, options: .atomic)
        }
    }

    func checkForUpdates(manual: Bool = true) async {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        defer { isCheckingUpdate = false }

        if let manifest = await UpdateService.shared.checkForUpdate(config: apiConfig) {
            self.availableUpdate = manifest
            self.lastUpdateCheckMessage = "Có bản mới v\(manifest.version) (Build \(manifest.build)) từ \(manifest.sourceLabel)"
        } else if manual {
            self.availableUpdate = nil
            self.lastUpdateCheckMessage = "Đang ở phiên bản mới nhất (v\(AppVersion.version) Build \(AppVersion.build))"
        }
    }

    // MARK: - Backup JSON Export / Import & Demo Seed
    func exportBackupJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(orders),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    func importBackupJSON(_ jsonText: String) -> Int {
        guard let data = jsonText.data(using: .utf8) else { return 0 }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let imported = try? decoder.decode([TrackedOrder].self, from: data) else { return 0 }
        var added = 0
        for item in imported {
            if !orders.contains(where: { $0.trackingCode == item.trackingCode }) {
                orders.append(item)
                added += 1
            }
        }
        saveOrders()
        return added
    }

    func loadSampleDemoOrders() {
        let now = Date()
        let demoSPX = TrackedOrder(
            trackingCode: "SPXVN068294105231",
            shopeeOrderSN: "2612208F9K2M1P",
            carrier: .spx,
            title: "Tai nghe Bluetooth ANC Shopee Mall",
            shopName: "SoundCore Official Store",
            codAmountVND: 890_000,
            isSellerOrder: false,
            stage: .outForDelivery,
            latestSummary: "Bưu tá đang giao hàng đến địa chỉ của bạn. Vui lòng chú ý điện thoại.",
            checkpoints: [
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-1800), statusTitle: "Đang giao hàng", detail: "Bưu tá Nguyễn Văn Minh (+84 90***412) đang trên đường giao kiện hàng", location: "Bưu cục Cầu Giấy Hub, Hà Nội", stage: .outForDelivery),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-14400), statusTitle: "Đã đến bưu cục phát", detail: "Đơn hàng đã đến kho phát Cầu Giấy LM Hub", location: "Cầu Giấy LM Hub, Hà Nội", stage: .inTransit),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-43200), statusTitle: "Rời kho phân loại", detail: "Kiện hàng đã rời kho phân loại Bắc Ninhメガ SOC", location: "Bắc Ninh SOC", stage: .inTransit),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-79200), statusTitle: "Đã đến kho phân loại", detail: "Kiện hàng đang được phân loại tự động tại Củ Chi SOC → Bắc Ninh SOC", location: "Củ Chi SOC, TP.HCM", stage: .inTransit),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-100800), statusTitle: "Đã lấy hàng thành công", detail: "Tài xế SPX Express đã nhận kiện hàng từ người bán", location: "Quận 7, TP.HCM", stage: .pickedUp)
            ],
            dataSourceLabel: "Mẫu minh họa (SPX)",
            requiresPortalVerification: false,
            lastSyncedAt: now
        )

        let demoGHN = TrackedOrder(
            trackingCode: "GY8M4K2P",
            shopeeOrderSN: "2612194D7X9L2Q",
            carrier: .ghn,
            title: "Bàn phím cơ Hotswap 75%",
            shopName: "GearVN Official",
            codAmountVND: 1_250_000,
            isSellerOrder: false,
            stage: .inTransit,
            latestSummary: "Đang luân chuyển từ Kho Trung Chuyển Đà Nẵng → Kho Khai Thác Hà Nội",
            checkpoints: [
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-7200), statusTitle: "Đang trung chuyển", detail: "Đang luân chuyển trên chuyến xe tải đường trục Bắc - Nam", location: "Kho Trung Chuyển Đà Nẵng", stage: .inTransit),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-54000), statusTitle: "Nhập kho phân loại", detail: "Đã quét mã nhập Kho Phân Loại Quận 12", location: "Kho Phân Loại Q12, TP.HCM", stage: .inTransit),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-82000), statusTitle: "GHN đã lấy hàng", detail: "Nhân viên lấy hàng thành công tại cửa hàng", location: "Bưu cục Tân Bình, TP.HCM", stage: .pickedUp)
            ],
            dataSourceLabel: "Mẫu minh họa (GHN)",
            requiresPortalVerification: false,
            lastSyncedAt: now
        )

        let demoJNT = TrackedOrder(
            trackingCode: "841905827364",
            shopeeOrderSN: "2612181A3C9V7B",
            carrier: .jnt,
            title: "Áo khoác gió chống nước 2 lớp",
            shopName: "Coolmate Shopee Mall",
            receiverPhoneLast4: "6886",
            codAmountVND: 0,
            isSellerOrder: false,
            stage: .delivered,
            latestSummary: "Đã giao hàng thành công — Người nhận: Chính chủ ký nhận",
            checkpoints: [
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-86400), statusTitle: "Giao hàng thành công", detail: "Kiện hàng đã giao thành công cho người nhận", location: "Bưu cục Đống Đa, Hà Nội", stage: .delivered),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-97200), statusTitle: "Đang giao hàng", detail: "Bưu tá J&T đang phát kiện hàng", location: "Bưu cục Đống Đa, Hà Nội", stage: .outForDelivery),
                TrackingCheckpoint(timestamp: now.addingTimeInterval(-140000), statusTitle: "Đã lấy hàng", detail: "Đã nhận hàng từ kho người bán", location: "Kho Long Biên, Hà Nội", stage: .pickedUp)
            ],
            dataSourceLabel: "Mẫu minh họa (J&T)",
            requiresPortalVerification: false,
            lastSyncedAt: now
        )

        for sample in [demoJNT, demoGHN, demoSPX] {
            if !orders.contains(where: { $0.trackingCode == sample.trackingCode }) {
                orders.insert(sample, at: 0)
            }
        }
        selectedOrderId = orders.first?.id
        saveOrders()
    }

    private func loadFromDisk() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: ordersFileURL),
           let saved = try? decoder.decode([TrackedOrder].self, from: data) {
            self.orders = saved
            self.selectedOrderId = saved.first?.id
        }
        if let cfgData = try? Data(contentsOf: configFileURL),
           let cfg = try? JSONDecoder().decode(TrackingAPIConfig.self, from: cfgData) {
            self.apiConfig = cfg
        }
    }

    private func saveOrders() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(orders) {
            try? data.write(to: ordersFileURL, options: .atomic)
        }
    }
}
