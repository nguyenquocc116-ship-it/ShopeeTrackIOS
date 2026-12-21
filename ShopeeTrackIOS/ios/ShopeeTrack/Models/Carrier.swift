import Foundation
import SwiftUI

/// Danh sách toàn bộ đơn vị vận chuyển Shopee Việt Nam & nội địa phổ biến.
enum CarrierCode: String, Codable, CaseIterable, Identifiable {
    case spx = "spx"
    case ghn = "ghn"
    case ghtk = "ghtk"
    case jnt = "jnt"
    case viettelpost = "viettelpost"
    case vnpost = "vnpost"
    case ninjavan = "ninjavan"
    case best = "best"
    case sls = "sls"
    case ahamove = "ahamove"
    case grab = "grab"
    case shopeeOrder = "shopee_order"
    case unknown = "unknown"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .spx: return "SPX Express"
        case .ghn: return "Giao Hàng Nhanh (GHN)"
        case .ghtk: return "Giao Hàng Tiết Kiệm (GHTK)"
        case .jnt: return "J&T Express"
        case .viettelpost: return "Viettel Post"
        case .vnpost: return "VNPost / EMS"
        case .ninjavan: return "Ninja Van"
        case .best: return "BEST Express"
        case .sls: return "Shopee Quốc Tế (SLS / LEX)"
        case .ahamove: return "Ahamove (Hỏa Tốc)"
        case .grab: return "GrabExpress (Hỏa Tốc)"
        case .shopeeOrder: return "Mã Đơn Shopee (Order SN)"
        case .unknown: return "Tự động / Khác"
        }
    }

    var shortBadge: String {
        switch self {
        case .spx: return "SPX"
        case .ghn: return "GHN"
        case .ghtk: return "GHTK"
        case .jnt: return "J&T"
        case .viettelpost: return "VTP"
        case .vnpost: return "VNPOST"
        case .ninjavan: return "NINJA"
        case .best: return "BEST"
        case .sls: return "SLS"
        case .ahamove: return "AHA"
        case .grab: return "GRAB"
        case .shopeeOrder: return "SHOPEE"
        case .unknown: return "AUTO"
        }
    }

    var brandColor: Color {
        switch self {
        case .spx, .shopeeOrder: return Color(red: 0.93, green: 0.30, blue: 0.18) // #EE4D2D
        case .ghn: return Color(red: 0.95, green: 0.44, blue: 0.13)               // #F27022
        case .ghtk: return Color(red: 0.02, green: 0.58, blue: 0.31)              // #06954F
        case .jnt: return Color(red: 0.84, green: 0.09, blue: 0.15)               // #D61726
        case .viettelpost: return Color(red: 0.89, green: 0.11, blue: 0.22)       // #E31C38
        case .vnpost: return Color(red: 0.93, green: 0.63, blue: 0.04)            // #EDA00A
        case .ninjavan: return Color(red: 0.76, green: 0.09, blue: 0.13)          // #C21820
        case .best: return Color(red: 0.11, green: 0.37, blue: 0.78)              // #1C5EC7
        case .sls: return Color(red: 0.45, green: 0.24, blue: 0.78)               // #733DC7
        case .ahamove: return Color(red: 0.96, green: 0.49, blue: 0.08)           // #F57D14
        case .grab: return Color(red: 0.00, green: 0.69, blue: 0.31)              // #00B14F
        case .unknown: return Color.secondary
        }
    }

    /// J&T Express VN và GHTK public portal thường yêu cầu 4 số cuối SĐT người nhận.
    var needsReceiverPhoneLast4: Bool {
        self == .jnt || self == .ghtk
    }

    /// Mã courier chuẩn trên TrackingMore API v4.
    var trackingMoreSlug: String {
        switch self {
        case .spx: return "spx-vn"
        case .ghn: return "ghn"
        case .ghtk: return "ghtk"
        case .jnt: return "jt-express-vn"
        case .viettelpost: return "viettelpost"
        case .vnpost: return "vietnam-post"
        case .ninjavan: return "ninjavan-vn"
        case .best: return "best-vn"
        case .sls: return "spx-vn"
        case .ahamove: return "ahamove"
        case .grab: return "grabexpress"
        case .shopeeOrder, .unknown: return "auto"
        }
    }

    /// Mã carrier numeric chuẩn trên 17TRACK API v2.2.
    var track17CarrierId: Int? {
        switch self {
        case .spx: return 100456
        case .ghn: return 100253
        case .jnt: return 100279
        case .viettelpost: return 100181
        case .vnpost: return 22041
        case .ninjavan: return 100148
        case .best: return 100350
        default: return nil
        }
    }

    /// Mã slug trên AfterShip API v4.
    var afterShipSlug: String? {
        switch self {
        case .spx: return "spx-vn"
        case .ghn: return "ghn"
        case .ghtk: return "ghtk"
        case .jnt: return "jtexpress-vn"
        case .viettelpost: return "viettelpost"
        case .vnpost: return "vnpost-ems"
        case .ninjavan: return "ninjavan-vn"
        default: return nil
        }
    }

    /// URL cổng tra cứu chính thức của từng hãng vận chuyển để mở trực tiếp trong WKWebView.
    func officialPortalURL(trackingCode: String, phoneLast4: String = "") -> URL {
        let encoded = trackingCode.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trackingCode
        let urlString: String
        switch self {
        case .spx, .sls:
            urlString = "https://spx.vn/m/tracking-detail/\(encoded)"
        case .ghn:
            urlString = "https://donhang.ghn.vn/?order_code=\(encoded)"
        case .ghtk:
            urlString = "https://i.ghtk.vn/\(encoded)"
        case .jnt:
            let phoneParam = phoneLast4.isEmpty ? "" : "&cellphone=\(phoneLast4)"
            urlString = "https://jtexpress.vn/vi/tracking?type=track&billcode=\(encoded)\(phoneParam)"
        case .viettelpost:
            urlString = "https://viettelpost.com.vn/tra-cuu-hanh-trinh-don/"
        case .vnpost:
            urlString = "https://vnpost.vn/vi-vn/dinh-vi/buu-pham?key=\(encoded)"
        case .ninjavan:
            urlString = "https://www.ninjavan.co/vi-vn/tracking?id=\(encoded)"
        case .best:
            urlString = "https://www.best-inc.vn/track?bills=\(encoded)"
        case .ahamove:
            urlString = "https://www.ahamove.com/"
        case .grab:
            urlString = "https://express.grab.com/"
        case .shopeeOrder:
            urlString = "https://shopee.vn/user/purchase/"
        case .unknown:
            urlString = "https://m.17track.net/vi/track-details?nums=\(encoded)"
        }
        return URL(string: urlString) ?? URL(string: "https://spx.vn")!
    }
}

enum CarrierDetector {
    /// Tự động nhận diện đơn vị vận chuyển dựa trên định dạng mã vận đơn hoặc mã đơn Shopee.
    static func detect(rawCode: String) -> CarrierCode {
        let code = normalize(rawCode)
        guard !code.isEmpty else { return .unknown }

        // 1. SPX Express (SPXVN05..., VN24..., SPX...)
        if code.hasPrefix("SPXVN") || code.hasPrefix("SPX") {
            return .spx
        }
        if code.range(of: #"^VN\d{9,15}[A-Z0-9]?$"#, options: .regularExpression) != nil {
            return .spx
        }

        // 2. Ninja Van Shopee (SPEVN..., NVVN..., NJV..., SHP...)
        if code.hasPrefix("SPEVN") || code.hasPrefix("NVVN") || code.hasPrefix("NJV") || code.hasPrefix("NVSG") {
            return .ninjavan
        }

        // 3. Giao Hàng Tiết Kiệm (S12345.MN1..., 10... dot separated, hoặc GHTK...)
        if code.contains(".") && code.range(of: #"^(S\d+\.|[A-Z0-9]+\.[A-Z0-9]+\.\d+)"#, options: .regularExpression) != nil {
            return .ghtk
        }
        if code.hasPrefix("GHTK") {
            return .ghtk
        }

        // 4. VNPost / EMS Quốc tế & Nội địa (E...VN, C...VN, R...VN, B...VN)
        if code.range(of: #"^[ECRBL][A-Z]\d{9}VN$"#, options: .regularExpression) != nil {
            return .vnpost
        }

        // 5. Giao Hàng Nhanh (GHN..., G..., GY..., GA..., 5F..., 8 ký tự chữ+số viết hoa đặc trưng GHN)
        if code.hasPrefix("GHN") || code.hasPrefix("GY") || code.hasPrefix("GA") || code.hasPrefix("G8") || code.hasPrefix("LB") {
            return .ghn
        }
        if code.range(of: #"^[A-Z0-9]{8}$"#, options: .regularExpression) != nil,
           code.rangeOfCharacter(from: .letters) != nil,
           code.rangeOfCharacter(from: .decimalDigits) != nil {
            return .ghn
        }

        // 6. J&T Express VN (12 chữ số bắt đầu bằng 84 hoặc 85)
        if code.range(of: #"^(84|85)\d{10}$"#, options: .regularExpression) != nil {
            return .jnt
        }

        // 7. BEST Express VN (14 chữ số bắt đầu bằng 84 hoặc 66)
        if code.range(of: #"^(84|66)\d{12}$"#, options: .regularExpression) != nil {
            return .best
        }

        // 8. Viettel Post (VTP... hoặc dãy 11-13 chữ số thuần không thuộc J&T)
        if code.hasPrefix("VTP") || code.hasPrefix("VT") {
            return .viettelpost
        }
        if code.range(of: #"^\d{11,13}$"#, options: .regularExpression) != nil {
            return .viettelpost
        }

        // 9. Shopee Quốc tế SLS (SLS..., MY..., CN..., TW..., KR...)
        if code.hasPrefix("SLS") || code.range(of: #"^(MY|CN|TW|KR|TH|ID)\d{9,15}[A-Z0-9]*$"#, options: .regularExpression) != nil {
            return .sls
        }

        // 10. Ahamove / GrabExpress
        if code.hasPrefix("AHA") || code.hasPrefix("25-") {
            return .ahamove
        }
        if code.hasPrefix("GRAB") || code.hasPrefix("GE-") {
            return .grab
        }

        // 11. Mã đơn hàng Shopee (Order SN: YYMMDD + 8 ký tự chữ-số viết hoa, tổng 14 ký tự, ví dụ 261221ABC123XY)
        if code.range(of: #"^2[3-9](0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])[A-Z0-9]{8}$"#, options: .regularExpression) != nil {
            return .shopeeOrder
        }

        return .unknown
    }

    static func normalize(_ input: String) -> String {
        input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
    }
}
