import Foundation
import SwiftUI

enum ShipmentStage: String, Codable, CaseIterable, Identifiable {
    case pending = "pending"
    case pickedUp = "picked_up"
    case inTransit = "in_transit"
    case outForDelivery = "out_for_delivery"
    case delivered = "delivered"
    case exception = "exception"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pending: return "Chờ lấy hàng"
        case .pickedUp: return "Đã lấy hàng"
        case .inTransit: return "Đang trung chuyển"
        case .outForDelivery: return "Đang giao hàng"
        case .delivered: return "Đã giao thành công"
        case .exception: return "Hoàn / Sự cố"
        }
    }

    var systemIcon: String {
        switch self {
        case .pending: return "clock.badge"
        case .pickedUp: return "shippingbox.fill"
        case .inTransit: return "box.truck.fill"
        case .outForDelivery: return "figure.walk.motion"
        case .delivered: return "checkmark.seal.fill"
        case .exception: return "exclamationmark.triangle.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .pending: return .secondary
        case .pickedUp: return .indigo
        case .inTransit: return .blue
        case .outForDelivery: return .orange
        case .delivered: return .green
        case .exception: return .red
        }
    }

    /// Phân loại trạng thái tự động từ nội dung checkpoint tiếng Việt / tiếng Anh.
    static func infer(from text: String, rawCode: String = "") -> ShipmentStage {
        let lower = (text + " " + rawCode).lowercased()
        if lower.contains("giao hàng thành công") || lower.contains("đã giao") || lower.contains("delivered") || lower.contains("completed") || lower.contains("nhận hàng thành công") {
            return .delivered
        }
        if lower.contains("hoàn") || lower.contains("hủy") || lower.contains("không thành công") || lower.contains("thất bại") || lower.contains("return") || lower.contains("cancel") || lower.contains("exception") || lower.contains("failed") {
            return .exception
        }
        if lower.contains("đang giao") || lower.contains("bưu tá") || lower.contains("tài xế đang") || lower.contains("out for delivery") || lower.contains("delivering") || lower.contains("sắp giao") {
            return .outForDelivery
        }
        if lower.contains("đã đến") || lower.contains("rời khỏi") || lower.contains("trung chuyển") || lower.contains("kho") || lower.contains("bưu cục") || lower.contains("hub") || lower.contains("soc") || lower.contains("in transit") || lower.contains("sorting") {
            return .inTransit
        }
        if lower.contains("đã lấy hàng") || lower.contains("lấy hàng thành công") || lower.contains("picked up") || lower.contains("received by carrier") {
            return .pickedUp
        }
        return .pending
    }
}

/// Một mốc trạm / bưu cục / trạng thái trên toàn bộ hành trình đơn hàng.
struct TrackingCheckpoint: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var timestamp: Date
    var statusTitle: String
    var detail: String
    var location: String
    var stage: ShipmentStage
}

/// Đơn hàng Shopee / Mã vận đơn được quản lý trong ứng dụng.
struct TrackedOrder: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var trackingCode: String
    var shopeeOrderSN: String
    var carrier: CarrierCode
    var title: String
    var shopName: String
    var receiverPhoneLast4: String
    var codAmountVND: Double
    var isSellerOrder: Bool
    var stage: ShipmentStage
    var latestSummary: String
    var checkpoints: [TrackingCheckpoint]
    var dataSourceLabel: String
    var requiresPortalVerification: Bool
    var lastSyncedAt: Date?
    var createdAt: Date

    init(
        trackingCode: String,
        shopeeOrderSN: String = "",
        carrier: CarrierCode? = nil,
        title: String = "",
        shopName: String = "",
        receiverPhoneLast4: String = "",
        codAmountVND: Double = 0,
        isSellerOrder: Bool = false,
        stage: ShipmentStage = .pending,
        latestSummary: String = "Chưa đồng bộ lộ trình",
        checkpoints: [TrackingCheckpoint] = [],
        dataSourceLabel: String = "Local",
        requiresPortalVerification: Bool = false,
        lastSyncedAt: Date? = nil,
        createdAt: Date = Date()
    ) {
        let normalized = CarrierDetector.normalize(trackingCode)
        self.trackingCode = normalized
        self.shopeeOrderSN = CarrierDetector.normalize(shopeeOrderSN)
        self.carrier = carrier ?? CarrierDetector.detect(rawCode: normalized)
        self.title = title
        self.shopName = shopName
        self.receiverPhoneLast4 = receiverPhoneLast4.trimmingCharacters(in: .whitespacesAndNewlines)
        self.codAmountVND = codAmountVND
        self.isSellerOrder = isSellerOrder
        self.stage = stage
        self.latestSummary = latestSummary
        self.checkpoints = checkpoints
        self.dataSourceLabel = dataSourceLabel
        self.requiresPortalVerification = requiresPortalVerification
        self.lastSyncedAt = lastSyncedAt
        self.createdAt = createdAt
    }
}

/// Cấu hình API đa tầng để mở khóa JSON timeline cho tất cả ĐVVC không giới hạn.
struct TrackingAPIConfig: Codable, Equatable {
    /// URL Companion Backend Proxy (tùy chọn, ví dụ http://192.168.1.10:8787)
    var companionServerURL: String = ""
    /// TrackingMore API v4 Key (1 key tra cứu được SPX, GHN, GHTK, J&T, ViettelPost, VNPost, NinjaVan, Best)
    var trackingMoreKey: String = ""
    /// 17TRACK API v2.2 Key
    var track17Key: String = ""
    /// AfterShip API v4 Key
    var afterShipKey: String = ""
    /// GHN Shiip OpenAPI Token
    var ghnToken: String = ""
    /// GHTK OpenAPI Token
    var ghtkToken: String = ""
    /// Shopee Open Platform v2 (dành cho chủ shop tra trực tiếp bằng Mã đơn Shopee Order SN)
    var shopeePartnerId: String = ""
    var shopeePartnerKey: String = ""
    var shopeeShopId: String = ""
    var shopeeAccessToken: String = ""
    /// GitHub repo slug để tự động kiểm tra bản cập nhật IPA mới (VD: username/ShopeeTrackIOS)
    var githubUpdateRepo: String = "nguyenquocc116-ship-it/ShopeeTrackIOS"
    var autoCheckUpdates: Bool = true
}

struct TrackingFetchResult {
    var resolvedCarrier: CarrierCode?
    var resolvedTrackingCode: String?
    var stage: ShipmentStage
    var latestSummary: String
    var checkpoints: [TrackingCheckpoint]
    var sourceLabel: String
    var requiresPortalVerification: Bool
}
