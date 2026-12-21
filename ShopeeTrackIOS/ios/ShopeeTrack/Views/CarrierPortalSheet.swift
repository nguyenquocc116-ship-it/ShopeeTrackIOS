import SwiftUI
import WebKit
import UIKit

/// Trình xem trực tiếp cổng ĐVVC ngay trong app (WKWebView), tự động chèn mã vận đơn & 4 số cuối SĐT vào ô tìm kiếm.
struct CarrierPortalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let order: TrackedOrder

    @State private var isLoading = true
    @State private var selectedPortalCarrier: CarrierCode

    init(order: TrackedOrder) {
        self.order = order
        _selectedPortalCarrier = State(initialValue: order.carrier)
    }

    private var targetURL: URL {
        selectedPortalCarrier.officialPortalURL(
            trackingCode: order.trackingCode,
            phoneLast4: order.receiverPhoneLast4
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Menu {
                        ForEach(CarrierCode.allCases) { c in
                            Button(c.displayName) {
                                selectedPortalCarrier = c
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(selectedPortalCarrier.displayName)
                                .font(.caption.bold())
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selectedPortalCarrier.brandColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(selectedPortalCarrier.brandColor)
                    }

                    Button {
                        UIPasteboard.general.string = order.trackingCode
                    } label: {
                        Label(order.trackingCode, systemImage: "doc.on.doc")
                            .font(.caption.monospaced().bold())
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.8)
                    }

                    Link(destination: targetURL) {
                        Image(systemName: "safari")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(uiColor: .secondarySystemBackground))

                PortalWKWebView(
                    url: targetURL,
                    trackingCode: order.trackingCode,
                    phoneLast4: order.receiverPhoneLast4,
                    isLoading: $isLoading
                )
            }
            .navigationTitle("Cổng \(selectedPortalCarrier.shortBadge)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

struct PortalWKWebView: UIViewRepresentable {
    let url: URL
    let trackingCode: String
    let phoneLast4: String
    @Binding var isLoading: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: cfg)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastLoadedURL != url {
            context.coordinator.lastLoadedURL = url
            webView.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: PortalWKWebView
        var lastLoadedURL: URL?

        init(parent: PortalWKWebView) {
            self.parent = parent
            self.lastLoadedURL = parent.url
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            parent.isLoading = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.isLoading = false
            // Tự động điền mã vận đơn vào ô input tra cứu của ViettelPost / GHN / J&T / VNPost nếu trang chưa tự nhận qua URL query
            let escapedCode = parent.trackingCode.replacingOccurrences(of: "'", with: "")
            let escapedPhone = parent.phoneLast4.replacingOccurrences(of: "'", with: "")
            let autofillJS = """
            (function() {
                const code = '\(escapedCode)';
                const phone = '\(escapedPhone)';
                const inputs = Array.from(document.querySelectorAll('input[type="text"], input[type="search"], textarea'));
                for (const el of inputs) {
                    const hint = ((el.placeholder || '') + ' ' + (el.name || '') + ' ' + (el.id || '')).toLowerCase();
                    if (!el.value && (hint.includes('mã') || hint.includes('bill') || hint.includes('order') || hint.includes('track') || hint.includes('phiếu') || inputs.length === 1)) {
                        el.value = code;
                        el.dispatchEvent(new Event('input', { bubbles: true }));
                        el.dispatchEvent(new Event('change', { bubbles: true }));
                        break;
                    }
                }
                if (phone) {
                    for (const el of inputs) {
                        const hint = ((el.placeholder || '') + ' ' + (el.name || '') + ' ' + (el.id || '')).toLowerCase();
                        if (!el.value && (hint.includes('phone') || hint.includes('điện thoại') || hint.includes('sđt') || hint.includes('4 số'))) {
                            el.value = phone;
                            el.dispatchEvent(new Event('input', { bubbles: true }));
                            el.dispatchEvent(new Event('change', { bubbles: true }));
                            break;
                        }
                    }
                }
            })();
            """
            webView.evaluateJavaScript(autofillJS, completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }
    }
}
