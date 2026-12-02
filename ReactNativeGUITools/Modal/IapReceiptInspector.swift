import Foundation

enum IapArtifactFormat: String, Equatable {
    case storeKitJWS = "StoreKit signed transaction"
    case legacyPKCS7 = "Legacy receipt"
}

enum IapTrustStatus: Equatable {
    case notVerified(reason: String)
    case failed(reason: String)
    case verified(detail: String)

    var title: String {
        switch self {
        case .notVerified:
            return "Decoded · Signature not verified"
        case .failed:
            return "Verification failed · Do not trust"
        case .verified:
            return "Verified"
        }
    }

    var explanation: String {
        switch self {
        case .notVerified(let reason),
             .failed(let reason),
             .verified(let reason):
            return reason
        }
    }

    var isVerified: Bool {
        if case .verified = self { return true }
        return false
    }
}

struct IapTransactionRecord: Identifiable, Equatable {
    let id: UUID
    let productId: String?
    let transactionId: String?
    let originalTransactionId: String?
    let purchaseDate: Date?
    let originalPurchaseDate: Date?
    let expiresDate: Date?
    let revocationDate: Date?
    let quantity: Int?
    let offerSummary: String?
    let environment: String?
    let type: String?

    init(
        id: UUID = UUID(),
        productId: String?,
        transactionId: String?,
        originalTransactionId: String?,
        purchaseDate: Date?,
        originalPurchaseDate: Date?,
        expiresDate: Date?,
        revocationDate: Date?,
        quantity: Int?,
        offerSummary: String?,
        environment: String?,
        type: String?
    ) {
        self.id = id
        self.productId = productId
        self.transactionId = transactionId
        self.originalTransactionId = originalTransactionId
        self.purchaseDate = purchaseDate
        self.originalPurchaseDate = originalPurchaseDate
        self.expiresDate = expiresDate
        self.revocationDate = revocationDate
        self.quantity = quantity
        self.offerSummary = offerSummary
        self.environment = environment
        self.type = type
    }
}

struct IapInspectionReport: Equatable {
    let format: IapArtifactFormat
    let environment: String?
    let bundleId: String?
    let appVersion: String?
    let originalAppVersion: String?
    let creationDate: Date?
    let expirationDate: Date?
    let trustStatus: IapTrustStatus
    let transactions: [IapTransactionRecord]
}

enum IapInspectorError: Error, Equatable {
    case emptyInput
    case oversized(maxBytes: Int)
    case unsupportedFormat
    case malformed(String)

    var message: String {
        switch self {
        case .emptyInput:
            return "Provide a local receipt file or paste a StoreKit JWS or base64 receipt."
        case .oversized(let maxBytes):
            let mb = max(1, maxBytes / (1024 * 1024))
            return "Input exceeds the \(mb) MB inspection limit."
        case .unsupportedFormat:
            return "Unrecognized artifact format. Expected a StoreKit 2 compact JWS or a PKCS#7 legacy receipt."
        case .malformed(let detail):
            return detail
        }
    }
}

enum IapVerificationVerdict: Equatable {
    case notVerified(reason: String)
    case verified(detail: String)
    case failed(reason: String)
}

protocol IapArtifactVerifying {
    func verifyJWS(headerData: Data, signingInput: Data, signature: Data, bundleId: String?) -> IapVerificationVerdict
    func verifyPKCS7(derData: Data, bundleId: String?) -> IapVerificationVerdict
}

struct LocalUnverifiedIapVerifier: IapArtifactVerifying {
    static let defaultLocalReason = "Decoded locally on this Mac. Signature verification and App Store Server checks were not performed."

    func verifyJWS(headerData: Data, signingInput: Data, signature: Data, bundleId: String?) -> IapVerificationVerdict {
        .notVerified(reason: Self.defaultLocalReason)
    }

    func verifyPKCS7(derData: Data, bundleId: String?) -> IapVerificationVerdict {
        .notVerified(reason: Self.defaultLocalReason)
    }
}

enum IapReceiptInspector {
    static let maxInputBytes = 2 * 1024 * 1024

    static func inspect(
        text: String,
        expectedBundleId: String? = nil,
        verifier: IapArtifactVerifying = LocalUnverifiedIapVerifier()
    ) -> Result<IapInspectionReport, IapInspectorError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.emptyInput)
        }
        guard trimmed.utf8.count <= maxInputBytes else {
            return .failure(.oversized(maxBytes: maxInputBytes))
        }

        if looksLikeCompactJWS(trimmed) {
            return inspectJWS(trimmed, expectedBundleId: expectedBundleId, verifier: verifier)
        }

        let compactBase64 = trimmed.components(separatedBy: .whitespacesAndNewlines).joined()
        if !compactBase64.isEmpty,
           compactBase64.allSatisfy({ $0.isASCII }),
           let decoded = Data(base64Encoded: compactBase64), !decoded.isEmpty {
            return inspectBinaryReceipt(decoded, expectedBundleId: expectedBundleId, verifier: verifier)
        }

        return .failure(.unsupportedFormat)
    }

    static func inspect(
        data: Data,
        expectedBundleId: String? = nil,
        verifier: IapArtifactVerifying = LocalUnverifiedIapVerifier()
    ) -> Result<IapInspectionReport, IapInspectorError> {
        guard !data.isEmpty else {
            return .failure(.emptyInput)
        }
        guard data.count <= maxInputBytes else {
            return .failure(.oversized(maxBytes: maxInputBytes))
        }

        if let utf8 = String(data: data, encoding: .utf8) {
            let trimmed = utf8.trimmingCharacters(in: .whitespacesAndNewlines)
            if looksLikeCompactJWS(trimmed) {
                return inspectJWS(trimmed, expectedBundleId: expectedBundleId, verifier: verifier)
            }
            let compactBase64 = trimmed.components(separatedBy: .whitespacesAndNewlines).joined()
            if !compactBase64.isEmpty,
               compactBase64.allSatisfy({ $0.isASCII }),
               let decoded = Data(base64Encoded: compactBase64), !decoded.isEmpty {
                return inspectBinaryReceipt(decoded, expectedBundleId: expectedBundleId, verifier: verifier)
            }
        }

        return inspectBinaryReceipt(data, expectedBundleId: expectedBundleId, verifier: verifier)
    }

    private static func looksLikeCompactJWS(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && parts.allSatisfy { !$0.isEmpty }
    }

    private static func inspectJWS(
        _ token: String,
        expectedBundleId: String?,
        verifier: IapArtifactVerifying
    ) -> Result<IapInspectionReport, IapInspectorError> {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3,
              let headerData = decodeBase64URL(parts[0]),
              let payloadData = decodeBase64URL(parts[1]),
              let signatureData = decodeBase64URL(parts[2]),
              !signatureData.isEmpty else {
            return .failure(.malformed("Invalid or truncated JWS segments."))
        }

        guard let headerJSON = (try? JSONSerialization.jsonObject(with: headerData)) as? [String: Any],
              let alg = headerJSON["alg"] as? String, !alg.isEmpty else {
            return .failure(.malformed("JWS header is missing a valid signing algorithm."))
        }

        guard let payload = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any] else {
            return .failure(.malformed("JWS payload is not valid JSON."))
        }

        let bundleId = stringValue(payload["bundleId"])
        let productId = stringValue(payload["productId"])
        let transactionId = stringValue(payload["transactionId"])
        guard bundleId != nil || productId != nil || transactionId != nil else {
            return .failure(.malformed("JWS payload does not contain StoreKit transaction fields."))
        }

        let signingInput = Data("\(parts[0]).\(parts[1])".utf8)
        let verdict = verifier.verifyJWS(
            headerData: headerData,
            signingInput: signingInput,
            signature: signatureData,
            bundleId: bundleId
        )
        let trust = resolveTrust(verdict: verdict, foundBundleId: bundleId, expectedBundleId: expectedBundleId)

        let record = IapTransactionRecord(
            productId: productId,
            transactionId: transactionId,
            originalTransactionId: stringValue(payload["originalTransactionId"]),
            purchaseDate: dateValue(payload["purchaseDate"]),
            originalPurchaseDate: dateValue(payload["originalPurchaseDate"]),
            expiresDate: dateValue(payload["expiresDate"]),
            revocationDate: dateValue(payload["revocationDate"]),
            quantity: intValue(payload["quantity"]),
            offerSummary: jwsOfferSummary(type: intValue(payload["offerType"]), identifier: stringValue(payload["offerIdentifier"])),
            environment: stringValue(payload["environment"]),
            type: stringValue(payload["type"])
        )

        return .success(IapInspectionReport(
            format: .storeKitJWS,
            environment: record.environment,
            bundleId: bundleId,
            appVersion: nil,
            originalAppVersion: nil,
            creationDate: dateValue(payload["signedDate"]),
            expirationDate: record.expiresDate,
            trustStatus: trust,
            transactions: [record]
        ))
    }

    private static func inspectBinaryReceipt(
        _ data: Data,
        expectedBundleId: String?,
        verifier: IapArtifactVerifying
    ) -> Result<IapInspectionReport, IapInspectorError> {
        do {
            let root = try Asn1Node.parse(data: data)
            let payloadData = try extractPKCS7Payload(from: root)
            let attributeSet = try Asn1Node.parse(data: payloadData)
            guard attributeSet.tag == .set else {
                return .failure(.malformed("Legacy receipt payload does not begin with an ASN.1 SET."))
            }

            var bundleId: String?
            var appVersion: String?
            var originalAppVersion: String?
            var creationDate: Date?
            var expirationDate: Date?
            var environment: String?
            var inAppAttributes: [Data] = []
            var transactions: [IapTransactionRecord] = []

            for attr in attributeSet.children {
                guard let (attrType, rawValue) = try parseReceiptAttribute(attr) else { continue }
                switch attrType {
                case 0:
                    environment = try parseStringAttribute(rawValue)
                case 2:
                    bundleId = try parseStringAttribute(rawValue)
                case 3:
                    appVersion = try parseStringAttribute(rawValue)
                case 12:
                    creationDate = try parseDateAttribute(rawValue)
                case 17:
                    inAppAttributes.append(rawValue)
                case 19:
                    originalAppVersion = try parseStringAttribute(rawValue)
                case 21:
                    expirationDate = try parseDateAttribute(rawValue)
                default:
                    break
                }
            }
            for rawValue in inAppAttributes {
                if let tx = try parseInAppAttribute(rawValue, environment: environment) {
                    transactions.append(tx)
                }
            }

            guard bundleId != nil || appVersion != nil || !transactions.isEmpty else {
                return .failure(.malformed("No readable StoreKit receipt attributes were found inside the CMS container."))
            }

            let verdict = verifier.verifyPKCS7(derData: data, bundleId: bundleId)
            let trust = resolveTrust(verdict: verdict, foundBundleId: bundleId, expectedBundleId: expectedBundleId)

            return .success(IapInspectionReport(
                format: .legacyPKCS7,
                environment: environment,
                bundleId: bundleId,
                appVersion: appVersion,
                originalAppVersion: originalAppVersion,
                creationDate: creationDate,
                expirationDate: expirationDate,
                trustStatus: trust,
                transactions: transactions
            ))
        } catch let err as IapInspectorError {
            return .failure(err)
        } catch {
            return .failure(.malformed("Unable to parse ASN.1 receipt structure."))
        }
    }

    private static func resolveTrust(
        verdict: IapVerificationVerdict,
        foundBundleId: String?,
        expectedBundleId: String?
    ) -> IapTrustStatus {
        if let expected = expectedBundleId?.trimmingCharacters(in: .whitespacesAndNewlines), !expected.isEmpty {
            if let found = foundBundleId, found != expected {
                return .failed(reason: "Bundle identifier mismatch: artifact targets \"\(found)\" instead of \"\(expected)\".")
            }
            if foundBundleId == nil {
                return .failed(reason: "Bundle identifier is missing and cannot match \"\(expected)\".")
            }
        }
        switch verdict {
        case .notVerified(let reason):
            return .notVerified(reason: reason)
        case .verified(let detail):
            return .verified(detail: detail)
        case .failed(let reason):
            return .failed(reason: reason)
        }
    }

    private static func extractPKCS7Payload(from contentInfo: Asn1Node) throws -> Data {
        guard contentInfo.tag == .sequence, contentInfo.children.count >= 2 else {
            throw IapInspectorError.unsupportedFormat
        }
        let oid = contentInfo.children[0].oidString
        guard oid == "1.2.840.113549.1.7.2" else {
            throw IapInspectorError.unsupportedFormat
        }
        let signedDataWrapper = contentInfo.children[1]
        guard let signedData = signedDataWrapper.children.first,
              signedData.tag == .sequence,
              signedData.children.count >= 3 else {
            throw IapInspectorError.malformed("Malformed PKCS#7 SignedData structure.")
        }

        // encapContentInfo is the first SEQUENCE in SignedData whose first child is OID 1.2.840.113549.1.7.1
        guard let encapInfo = signedData.children.first(where: {
            $0.tag == .sequence && $0.children.first?.oidString == "1.2.840.113549.1.7.1"
        }) else {
            throw IapInspectorError.malformed("PKCS#7 SignedData is missing embedded receipt content.")
        }

        guard encapInfo.children.count >= 2 else {
            throw IapInspectorError.malformed("Detached PKCS#7 receipts contain no embedded payload.")
        }

        let explicitContent = encapInfo.children[1]
        if let octetNode = explicitContent.children.first, let bytes = octetNode.assembledOctetBytes() {
            return bytes
        }
        if let directBytes = explicitContent.assembledOctetBytes() {
            return directBytes
        }
        throw IapInspectorError.malformed("Unable to extract embedded OCTET STRING payload from PKCS#7 container.")
    }

    private static func parseReceiptAttribute(_ node: Asn1Node) throws -> (Int, Data)? {
        guard node.tag == .sequence, node.children.count >= 3 else { return nil }
        guard let type = node.children[0].intValue,
              let valueData = node.children[2].assembledOctetBytes() else {
            return nil
        }
        return (type, valueData)
    }

    private static func parseInAppAttribute(_ rawValue: Data, environment: String?) throws -> IapTransactionRecord? {
        let subSet = try Asn1Node.parse(data: rawValue)
        guard subSet.tag == .set else { return nil }

        var quantity: Int?
        var productId: String?
        var transactionId: String?
        var originalTransactionId: String?
        var purchaseDate: Date?
        var originalPurchaseDate: Date?
        var expiresDate: Date?
        var revocationDate: Date?
        var introPeriod: Int?

        for sub in subSet.children {
            guard let (subType, subRaw) = try parseReceiptAttribute(sub) else { continue }
            switch subType {
            case 1701:
                quantity = try parseIntAttribute(subRaw)
            case 1702:
                productId = try parseStringAttribute(subRaw)
            case 1703:
                transactionId = try parseStringAttribute(subRaw)
            case 1704:
                purchaseDate = try parseDateAttribute(subRaw)
            case 1705:
                originalTransactionId = try parseStringAttribute(subRaw)
            case 1706:
                originalPurchaseDate = try parseDateAttribute(subRaw)
            case 1708:
                expiresDate = try parseDateAttribute(subRaw)
            case 1712:
                revocationDate = try parseDateAttribute(subRaw)
            case 1719:
                introPeriod = try parseIntAttribute(subRaw)
            default:
                break
            }
        }

        guard productId != nil || transactionId != nil else { return nil }
        let offer = (introPeriod == 1) ? "Introductory period" : nil
        return IapTransactionRecord(
            productId: productId,
            transactionId: transactionId,
            originalTransactionId: originalTransactionId,
            purchaseDate: purchaseDate,
            originalPurchaseDate: originalPurchaseDate,
            expiresDate: expiresDate,
            revocationDate: revocationDate,
            quantity: quantity,
            offerSummary: offer,
            environment: environment,
            type: nil
        )
    }

    private static func parseStringAttribute(_ data: Data) throws -> String? {
        guard !data.isEmpty else { return nil }
        let node = try Asn1Node.parse(data: data)
        return node.utf8OrAsciiString
    }

    private static func parseIntAttribute(_ data: Data) throws -> Int? {
        guard !data.isEmpty else { return nil }
        let node = try Asn1Node.parse(data: data)
        return node.intValue
    }

    private static func parseDateAttribute(_ data: Data) throws -> Date? {
        guard let str = try parseStringAttribute(data), !str.isEmpty else { return nil }
        return parseISO8601Date(str)
    }

    private static func parseISO8601Date(_ str: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: str) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: str)
    }

    private static func decodeBase64URL(_ input: String) -> Data? {
        var base64 = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder == 1 { return nil }
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }

    private static func stringValue(_ raw: Any?) -> String? {
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let num = raw as? NSNumber {
            return num.stringValue
        }
        return nil
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let num = raw as? Int { return num }
        if let num = raw as? NSNumber { return num.intValue }
        if let str = raw as? String { return Int(str) }
        return nil
    }

    private static func dateValue(_ raw: Any?) -> Date? {
        if let ms = raw as? Double {
            return Date(timeIntervalSince1970: ms > 10_000_000_000 ? ms / 1000.0 : ms)
        }
        if let ms = raw as? Int64 {
            let d = Double(ms)
            return Date(timeIntervalSince1970: d > 10_000_000_000 ? d / 1000.0 : d)
        }
        if let str = raw as? String {
            if let num = Double(str) {
                return Date(timeIntervalSince1970: num > 10_000_000_000 ? num / 1000.0 : num)
            }
            return parseISO8601Date(str)
        }
        return nil
    }

    private static func jwsOfferSummary(type: Int?, identifier: String?) -> String? {
        let base: String?
        switch type {
        case 1: base = "Introductory"
        case 2: base = "Promotional"
        case 3: base = "Offer Code"
        case 4: base = "Win-Back"
        default: base = nil
        }
        if let base = base, let id = identifier {
            return "\(base) (\(id))"
        }
        return base ?? identifier
    }
}

private enum Asn1Tag: Equatable {
    case integer
    case octetString
    case objectIdentifier
    case utf8String
    case ia5String
    case sequence
    case set
    case other(UInt8)
}

private struct Asn1Node {
    let rawTag: UInt8
    let isConstructed: Bool
    let tag: Asn1Tag
    let content: Data
    let children: [Asn1Node]

    static let maxDepth = 16

    static func parse(data: Data) throws -> Asn1Node {
        var offset = 0
        let node = try parseNode(data: data, offset: &offset, depth: 0)
        return node
    }

    private static func parseNode(data: Data, offset: inout Int, depth: Int) throws -> Asn1Node {
        guard depth <= maxDepth else {
            throw IapInspectorError.malformed("ASN.1 nesting depth exceeded.")
        }
        guard offset < data.count else {
            throw IapInspectorError.malformed("Unexpected end of ASN.1 input.")
        }

        let first = data[offset]
        offset += 1
        let isConstructed = (first & 0x20) != 0

        // Reject high-tag-number multi-byte tags cleanly if malformed/huge
        if (first & 0x1F) == 0x1F {
            while offset < data.count {
                let b = data[offset]
                offset += 1
                if (b & 0x80) == 0 { break }
            }
        }

        guard offset < data.count else {
            throw IapInspectorError.malformed("Truncated ASN.1 length.")
        }

        let lengthByte = data[offset]
        offset += 1

        let contentData: Data
        if lengthByte == 0x80 {
            guard isConstructed else {
                throw IapInspectorError.malformed("Indefinite length is only valid for constructed ASN.1 nodes.")
            }
            let start = offset
            var childNodes: [Asn1Node] = []
            while true {
                guard offset + 1 < data.count else {
                    throw IapInspectorError.malformed("Missing ASN.1 end-of-contents marker.")
                }
                if data[offset] == 0x00 && data[offset + 1] == 0x00 {
                    let end = offset
                    offset += 2
                    contentData = data.subdata(in: start..<end)
                    return Asn1Node(
                        rawTag: first,
                        isConstructed: isConstructed,
                        tag: classify(first),
                        content: contentData,
                        children: childNodes
                    )
                }
                let child = try parseNode(data: data, offset: &offset, depth: depth + 1)
                childNodes.append(child)
            }
        } else {
            let length: Int
            if lengthByte < 0x80 {
                length = Int(lengthByte)
            } else {
                let count = Int(lengthByte & 0x7F)
                guard count > 0, count <= 4, offset + count <= data.count else {
                    throw IapInspectorError.malformed("Invalid ASN.1 length field.")
                }
                var computed = 0
                for _ in 0..<count {
                    computed = (computed << 8) | Int(data[offset])
                    offset += 1
                }
                length = computed
            }

            guard length >= 0, offset + length <= data.count else {
                throw IapInspectorError.malformed("Truncated ASN.1 content.")
            }
            contentData = data.subdata(in: offset..<(offset + length))
            offset += length

            var childNodes: [Asn1Node] = []
            if isConstructed {
                var childOffset = 0
                while childOffset < contentData.count {
                    let child = try parseNode(data: contentData, offset: &childOffset, depth: depth + 1)
                    childNodes.append(child)
                }
            }
            return Asn1Node(
                rawTag: first,
                isConstructed: isConstructed,
                tag: classify(first),
                content: contentData,
                children: childNodes
            )
        }
    }

    private static func classify(_ byte: UInt8) -> Asn1Tag {
        guard (byte & 0xC0) == 0 else { return .other(byte) }
        switch byte & 0x1F {
        case 0x02: return .integer
        case 0x04: return .octetString
        case 0x06: return .objectIdentifier
        case 0x0C: return .utf8String
        case 0x16: return .ia5String
        case 0x10: return .sequence
        case 0x11: return .set
        default: return .other(byte)
        }
    }

    func assembledOctetBytes() -> Data? {
        guard tag == .octetString else { return nil }
        if !isConstructed {
            return content
        }
        var combined = Data()
        for child in children {
            guard let part = child.assembledOctetBytes() else { return nil }
            combined.append(part)
        }
        return combined
    }

    var utf8OrAsciiString: String? {
        guard tag == .utf8String || tag == .ia5String else { return nil }
        return String(data: content, encoding: .utf8) ?? String(data: content, encoding: .ascii)
    }

    var intValue: Int? {
        guard tag == .integer, !content.isEmpty, content.count <= MemoryLayout<Int>.size else { return nil }
        var value = (content[0] & 0x80) != 0 ? -1 : 0
        for byte in content {
            value = (value << 8) | Int(byte)
        }
        return value
    }

    var oidString: String? {
        guard tag == .objectIdentifier, !content.isEmpty else { return nil }
        var components: [UInt64] = []
        let first = content[0]
        components.append(UInt64(first / 40))
        components.append(UInt64(first % 40))
        var current: UInt64 = 0
        for i in 1..<content.count {
            let b = content[i]
            guard (current >> 57) == 0 else { return nil }
            current = (current << 7) | UInt64(b & 0x7F)
            if (b & 0x80) == 0 {
                components.append(current)
                current = 0
            }
        }
        return components.map(String.init).joined(separator: ".")
    }
}
