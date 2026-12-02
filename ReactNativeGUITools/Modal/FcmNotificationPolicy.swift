import Foundation

enum FcmRecipientKind: String, CaseIterable, Identifiable, Equatable {
    case deviceToken = "Device token"
    case topic = "Topic"

    var id: String { rawValue }
}

enum FcmAndroidPriority: String, CaseIterable, Identifiable, Equatable {
    case defaultValue = "Default"
    case normal = "Normal"
    case high = "High"

    var id: String { rawValue }

    var apiValue: String? {
        switch self {
        case .defaultValue: return nil
        case .normal: return "normal"
        case .high: return "high"
        }
    }
}

struct FcmDataEntry: Identifiable, Equatable {
    let id: UUID
    var key: String
    var value: String

    init(id: UUID = UUID(), key: String = "", value: String = "") {
        self.id = id
        self.key = key
        self.value = value
    }
}

struct FcmDraft: Equatable {
    var projectId: String = ""
    var credential: String = ""
    var recipientKind: FcmRecipientKind = .deviceToken
    var deviceToken: String = ""
    var topic: String = ""
    var title: String = ""
    var body: String = ""
    var imageUrl: String = ""
    var dataEntries: [FcmDataEntry] = []
    var androidChannelId: String = ""
    var androidPriority: FcmAndroidPriority = .defaultValue
    var apnsSound: String = ""
    var apnsBadge: String = ""
}

struct FcmValidationErrors: Equatable {
    var projectId: String?
    var credential: String?
    var recipient: String?
    var imageUrl: String?
    var messageContent: String?
    var dataKeys: String?
    var apnsBadge: String?

    var isValid: Bool {
        projectId == nil
            && credential == nil
            && recipient == nil
            && imageUrl == nil
            && messageContent == nil
            && dataKeys == nil
            && apnsBadge == nil
    }

    var firstMessage: String? {
        [projectId, credential, recipient, messageContent, imageUrl, dataKeys, apnsBadge]
            .compactMap { $0 }
            .first
    }
}

/// Session-only history snapshot of a validated or sent payload. Never stores credentials or recipient values.
struct FcmSessionHistoryItem: Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let projectId: String
    let recipientKind: FcmRecipientKind
    let title: String
    let body: String
    let imageUrl: String
    let dataEntries: [FcmDataEntry]
    let androidChannelId: String
    let androidPriority: FcmAndroidPriority
    let apnsSound: String
    let apnsBadge: String
    let wasValidationOnly: Bool
    let messageId: String?

    var summaryTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty { return trimmedTitle }
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBody.isEmpty { return trimmedBody }
        let keyCount = dataEntries.filter { !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        return "Data payload (\(keyCount) \(keyCount == 1 ? "key" : "keys"))"
    }
}

enum FcmErrorKind: Error, Equatable {
    case invalidInput(String)
    case authentication(String)
    case permissionDenied(String)
    case invalidRecipient(String)
    case quotaExceeded(String)
    case serverError(Int, String)
    case timeout
    case cancelled
    case network(String)

    var message: String {
        switch self {
        case .invalidInput(let msg),
             .authentication(let msg),
             .permissionDenied(let msg),
             .invalidRecipient(let msg),
             .quotaExceeded(let msg),
             .network(let msg):
            return msg
        case .serverError(let code, let msg):
            return "FCM server error (HTTP \(code)): \(msg) Outcome is uncertain; check Firebase console before resending."
        case .timeout:
            return "Request timed out after waiting for FCM. Outcome may be uncertain; avoid blind retries."
        case .cancelled:
            return "Request cancelled."
        }
    }
}

enum FcmNotificationPolicy {
    static let maxPayloadBytes = 4096

    static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizedTopic(_ raw: String) -> String {
        let value = trimmed(raw)
        if value.hasPrefix("/topics/") {
            return String(value.dropFirst("/topics/".count))
        }
        return value
    }

    static func validate(_ draft: FcmDraft) -> FcmValidationErrors {
        var errors = FcmValidationErrors()

        let projectId = trimmed(draft.projectId)
        if projectId.isEmpty {
            errors.projectId = "Enter a Firebase project ID."
        } else if !isValidProjectId(projectId) {
            errors.projectId = "Project ID must contain only letters, digits, or hyphens without spaces."
        }

        if trimmed(draft.credential).isEmpty {
            errors.credential = "Provide a short-lived OAuth bearer token."
        }

        switch draft.recipientKind {
        case .deviceToken:
            let token = trimmed(draft.deviceToken)
            if token.isEmpty {
                errors.recipient = "Enter a registration device token."
            } else if token.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
                errors.recipient = "Device token cannot contain spaces or line breaks."
            }
        case .topic:
            let topic = normalizedTopic(draft.topic)
            if topic.isEmpty {
                errors.recipient = "Enter a topic name."
            } else if !isValidTopic(topic) {
                errors.recipient = "Topic names may contain letters, digits, '.', '_', '-', '~', or '%'."
            }
        }

        let imageUrl = trimmed(draft.imageUrl)
        if !imageUrl.isEmpty {
            let url = URL(string: imageUrl)
            let isHttps = url?.scheme?.lowercased() == "https" && !(url?.host ?? "").isEmpty
            if !isHttps {
                errors.imageUrl = "Image URL must be a valid https:// URL."
            }
        }

        var seenKeys = Set<String>()
        var nonEmptyDataCount = 0
        for entry in draft.dataEntries {
            let key = trimmed(entry.key)
            let val = entry.value
            if key.isEmpty && !trimmed(val).isEmpty {
                errors.dataKeys = "Every data entry with a value needs a non-empty key."
                break
            }
            guard !key.isEmpty else { continue }
            nonEmptyDataCount += 1
            if !seenKeys.insert(key).inserted {
                errors.dataKeys = "Duplicate data key \"\(key)\"."
                break
            }
            if isReservedDataKey(key) {
                errors.dataKeys = "Reserved FCM data key \"\(key)\" cannot be used."
                break
            }
        }

        let badge = trimmed(draft.apnsBadge)
        if !badge.isEmpty {
            if Int(badge) == nil || (Int(badge) ?? -1) < 0 {
                errors.apnsBadge = "APNs badge must be a non-negative integer."
            }
        }

        let hasNotification = !trimmed(draft.title).isEmpty || !trimmed(draft.body).isEmpty || !imageUrl.isEmpty
        if !hasNotification && nonEmptyDataCount == 0 {
            errors.messageContent = "Enter a title, body, image URL, or at least one data entry."
        }

        return errors
    }

    static func buildPayloadObject(from draft: FcmDraft, validateOnly: Bool, redactRecipient: Bool = false) throws -> [String: Any] {
        let validation = validate(draft)
        if !redactRecipient, let firstError = validation.firstMessage {
            throw FcmErrorKind.invalidInput(firstError)
        }

        var message: [String: Any] = [:]
        switch draft.recipientKind {
        case .deviceToken:
            let token = trimmed(draft.deviceToken)
            message["token"] = redactRecipient ? "••••••••" : token
        case .topic:
            let topic = normalizedTopic(draft.topic)
            message["topic"] = redactRecipient ? "••••••••" : topic
        }

        var notification: [String: String] = [:]
        let title = trimmed(draft.title)
        let body = trimmed(draft.body)
        let image = trimmed(draft.imageUrl)
        if !title.isEmpty { notification["title"] = title }
        if !body.isEmpty { notification["body"] = body }
        if !image.isEmpty { notification["image"] = image }
        if !notification.isEmpty {
            message["notification"] = notification
        }

        var dataDict: [String: String] = [:]
        for entry in draft.dataEntries {
            let key = trimmed(entry.key)
            if !key.isEmpty {
                dataDict[key] = entry.value
            }
        }
        if !dataDict.isEmpty {
            message["data"] = dataDict
        }

        var android: [String: Any] = [:]
        if let priority = draft.androidPriority.apiValue {
            android["priority"] = priority
        }
        let channel = trimmed(draft.androidChannelId)
        if !channel.isEmpty {
            android["notification"] = ["channel_id": channel]
        }
        if !android.isEmpty {
            message["android"] = android
        }

        var aps: [String: Any] = [:]
        let sound = trimmed(draft.apnsSound)
        if !sound.isEmpty { aps["sound"] = sound }
        let badge = trimmed(draft.apnsBadge)
        if let badgeNumber = Int(badge), badgeNumber >= 0 {
            aps["badge"] = badgeNumber
        }
        if !image.isEmpty {
            aps["mutable-content"] = 1
        }
        var apns: [String: Any] = [:]
        if !aps.isEmpty {
            apns["payload"] = ["aps": aps]
        }
        if !image.isEmpty {
            apns["fcm_options"] = ["image": image]
        }
        if !apns.isEmpty {
            message["apns"] = apns
        }

        var root: [String: Any] = ["message": message]
        if validateOnly {
            root["validate_only"] = true
        }
        return root
    }

    static func buildURLRequest(for draft: FcmDraft, validateOnly: Bool) throws -> URLRequest {
        let projectId = trimmed(draft.projectId)
        let credential = trimmed(draft.credential)
        let payload = try buildPayloadObject(from: draft, validateOnly: validateOnly, redactRecipient: false)
        let bodyData = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        guard bodyData.count <= maxPayloadBytes else {
            throw FcmErrorKind.invalidInput("FCM payload (\(bodyData.count) bytes) exceeds the \(maxPayloadBytes)-byte limit.")
        }

        guard let encodedProject = projectId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://fcm.googleapis.com/v1/projects/\(encodedProject)/messages:send") else {
            throw FcmErrorKind.invalidInput("Invalid Firebase project ID.")
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = bodyData
        request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        return request
    }

    static func maskedPreviewJSON(for draft: FcmDraft, validateOnly: Bool) -> String {
        guard let payload = try? buildPayloadObject(from: draft, validateOnly: validateOnly, redactRecipient: true),
              let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    static func redactSecrets(in text: String, draft: FcmDraft) -> String {
        var sanitized = text
        let secrets = [trimmed(draft.credential), trimmed(draft.deviceToken)]
        for secret in secrets where !secret.isEmpty && secret.count >= 4 {
            sanitized = sanitized.replacingOccurrences(of: secret, with: "••••••••")
        }
        return sanitized
    }

    static func mapHTTPResponse(statusCode: Int, data: Data) -> Result<String, FcmErrorKind> {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if (200..<300).contains(statusCode) {
            let name = (json?["name"] as? String) ?? ""
            return .success(name)
        }

        let errorObj = json?["error"] as? [String: Any]
        let rawMessage = trimmed((errorObj?["message"] as? String) ?? "")
        let status = (errorObj?["status"] as? String)?.uppercased() ?? ""
        let details = errorObj?["details"] as? [[String: Any]] ?? []
        let detailCode = details.compactMap { $0["errorCode"] as? String }.first?.uppercased() ?? ""

        let fallback = rawMessage.isEmpty ? "Unexpected FCM response (HTTP \(statusCode))." : rawMessage

        if statusCode == 401 || status == "UNAUTHENTICATED" {
            return .failure(.authentication("Authentication expired or invalid. Refresh your short-lived OAuth bearer token and retry."))
        }
        if statusCode == 403 || status == "PERMISSION_DENIED" || detailCode == "SENDER_ID_MISMATCH" {
            return .failure(.permissionDenied("Permission denied for this Firebase project. Confirm the Firebase Cloud Messaging API is enabled and your credential has firebase.messaging access."))
        }
        if detailCode == "UNREGISTERED" || statusCode == 404 || (status == "INVALID_ARGUMENT" && rawMessage.lowercased().contains("token")) || detailCode == "INVALID_ARGUMENT" {
            return .failure(.invalidRecipient("Invalid or unregistered recipient: \(fallback)"))
        }
        if statusCode == 429 || detailCode == "QUOTA_EXCEEDED" || status == "RESOURCE_EXHAUSTED" {
            return .failure(.quotaExceeded("FCM quota or rate limit exceeded. Wait before sending another test message."))
        }
        if statusCode >= 500 || status == "UNAVAILABLE" || status == "INTERNAL" {
            return .failure(.serverError(statusCode, fallback))
        }
        return .failure(.invalidInput(fallback))
    }

    private static func isValidProjectId(_ value: String) -> Bool {
        guard value.count >= 4, value.count <= 64 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        return value.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func isValidTopic(_ value: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~%")
        return !value.isEmpty && value.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func isReservedDataKey(_ key: String) -> Bool {
        let lower = key.lowercased()
        return lower == "from"
            || lower == "notification"
            || lower == "message_type"
            || lower.hasPrefix("google.")
            || lower.hasPrefix("gcm.")
    }
}
