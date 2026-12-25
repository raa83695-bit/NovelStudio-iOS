import SwiftUI
import UIKit
import CryptoKit
import Security

private final class Pin: NSObject, URLSessionDelegate {
    let digest: Data
    init(_ value: Data) { digest = value }
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
              Data(SHA256.hash(data: SecCertificateCopyData(leaf) as Data)) == digest,
              SecTrustSetAnchorCertificates(trust, [leaf] as CFArray) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil)
        else { completionHandler(.cancelAuthenticationChallenge, nil); return }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}



@main
struct NovelStudioApp: App {
    var body: some Scene { WindowGroup { Reader() } }
}

private struct Reader: View {
    @State private var link = "https://standardebooks.org/ebooks/lewis-carroll/alices-adventures-in-wonderland/john-tenniel"
    @State private var pairing = ""
    @State private var chapter: Chapter?
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SecureField("رمز الاقتران من الكمبيوتر", text: $pairing)
                        .environment(\.layoutDirection, .leftToRight)
                    TextField("رابط الرواية", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().environment(\.layoutDirection, .leftToRight)
                    Button("استيراد وترجمة") { Task { await load() } }
                        .buttonStyle(.borderedProminent).disabled(busy)
                    if busy { ProgressView("جارٍ استيراد الفصل وترجمته…") }
                    if !message.isEmpty { Text(message).foregroundStyle(.red) }
                    if let chapter {
                        if let image = UIImage(data: chapter.cover) {
                            Image(uiImage: image).resizable().scaledToFit().frame(height: 168)
                        }
                        Text(chapter.title).font(.title2)
                        ForEach(chapter.parts.indices, id: \.self) { index in
                            Text(verbatim: chapter.parts[index])
                                .font(index == 0 ? .headline : .body)
                                .lineSpacing(6).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }.padding().textFieldStyle(.roundedBorder)
            }.navigationTitle("Novel Studio")
        }.environment(\.layoutDirection, .rightToLeft)
    }

    @MainActor private func load() async {
        guard !busy else { return }
        chapter = nil
        message = ""
        let fields = pairing.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "|")
        guard fields.count == 3, fields[0].allSatisfy({ "0123456789.".contains($0) }),
              let url = URL(string: "https://\(fields[0]):9443/first"),
              let digest = Data(base64Encoded: fields[1]), digest.count == 32,
              fields[2].count == 32 else { message = "تحقق من رمز الاقتران."; return }
        busy = true
        defer { busy = false }
        let session = URLSession(configuration: .ephemeral, delegate: Pin(digest), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url, timeoutInterval: 330)
        request.httpMethod = "POST"
        request.setValue("Bearer " + fields[2], forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            request.httpBody = try JSONEncoder().encode(["url": link])
            let (data, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200: chapter = try JSONDecoder().decode(Chapter.self, from: data)
            case 400: message = "يدعم النموذج رابط أليس المحدد فقط."
            case 403: message = "أعد الاقتران بالخادم."
            case 503: message = "الترجمة متوقفة حتى تأكيد استخدام الاشتراك فقط."
            case 429: message = "هناك طلب قيد المعالجة."
            default: message = "تعذّرت ترجمة الفصل كاملًا."
            }
        } catch { message = "تحقّق من الشبكة المحلية ورمز الاقتران واستجابة الخادم." }
    }
}

