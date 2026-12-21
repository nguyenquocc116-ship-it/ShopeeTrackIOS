import Foundation
import CryptoKit

enum CryptoHelper {
    /// SHA-256 hex lowercase (dùng tạo chữ ký truy vấn trực tiếp cổng SPX Express `spx.vn`).
    static func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// HMAC-SHA256 hex lowercase (dùng ký Shopee Open Platform API v2 `/api/v2/logistics/get_tracking_info`).
    static func hmacSHA256Hex(message: String, secret: String) -> String {
        let key = SymmetricKey(data: Data(secret.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: key)
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    /// Tạo tham số `sls_tracking_number` có chữ ký thời gian chuẩn của `spx.vn`.
    static func buildSPXSignedQueryParam(trackingCode: String, timestamp: Int = Int(Date().timeIntervalSince1970)) -> String {
        let clientSaltBase64 = "MGViZmZmZTYzZDJhNDgxY2E1N2ZlN2Q1ZjNiYzlmZDY="
        let signature = sha256Hex("\(trackingCode)\(timestamp)\(clientSaltBase64)")
        return "\(trackingCode)|\(timestamp)\(signature)"
    }
}
