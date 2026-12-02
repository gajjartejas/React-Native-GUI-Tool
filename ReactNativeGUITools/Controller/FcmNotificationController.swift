import Foundation

enum FcmComposerStatus: Equatable {
    case idle
    case validating
    case sending
    case validated
    case sent(messageId: String)
    case failed(String)

    var message: String {
        switch self {
        case .idle:
            return "Ready to validate or send a test notification."
        case .validating:
            return "Validating payload with FCM…"
        case .sending:
            return "Sending test notification to FCM…"
        case .validated:
            return "Validated. No notification sent."
        case .sent(let messageId):
            if messageId.isEmpty {
                return "Accepted by FCM for asynchronous delivery."
            }
            return "Accepted by FCM (\(messageId)). Delivery to devices is asynchronous."
        case .failed(let reason):
            return reason
        }
    }

    var isError: Bool {
        if case .failed = self { return true }
        return false
    }
}

@MainActor
final class FcmNotificationController: ObservableObject {
    @Published var draft = FcmDraft() {
        didSet {
            if draft != oldValue {
                refreshDerivedState()
            }
        }
    }
    @Published private(set) var validation = FcmNotificationPolicy.validate(FcmDraft())
    @Published private(set) var previewJSON: String = "{}"
    @Published private(set) var status: FcmComposerStatus = .idle
    @Published private(set) var isSending: Bool = false
    @Published private(set) var isLoadingAdc: Bool = false
    @Published private(set) var hasAttemptedSubmit: Bool = false
    @Published private(set) var sessionHistory: [FcmSessionHistoryItem] = []
    @Published var isShowingSendConfirmation: Bool = false

    private let sender: FcmNotificationSending
    private let adcReader: FcmAdcTokenReading
    private var activeTask: FcmCancellableTask?
    private var activeRequestID: UUID?
    private var activeAdcRequestID: UUID?

    init(
        sender: FcmNotificationSending = LiveFcmNotificationService(),
        adcReader: FcmAdcTokenReading = LiveFcmAdcTokenReader()
    ) {
        self.sender = sender
        self.adcReader = adcReader
        refreshDerivedState()
    }

    var canValidateOrSend: Bool {
        !isSending && validation.isValid
    }

    func refreshDerivedState() {
        validation = FcmNotificationPolicy.validate(draft)
        previewJSON = FcmNotificationPolicy.maskedPreviewJSON(for: draft, validateOnly: true)
    }

    func addDataEntry() {
        draft.dataEntries.append(FcmDataEntry())
    }

    func removeDataEntry(id: UUID) {
        draft.dataEntries.removeAll { $0.id == id }
    }

    func validate() {
        submit(validateOnly: true)
    }

    func requestSendTest() {
        guard !isSending else { return }
        hasAttemptedSubmit = true
        guard validation.isValid else {
            if let first = validation.firstMessage {
                status = .failed(first)
            }
            return
        }
        isShowingSendConfirmation = true
    }

    func confirmSendTest() {
        isShowingSendConfirmation = false
        submit(validateOnly: false)
    }

    func cancelActiveRequest() {
        guard isSending else { return }
        activeTask?.cancel()
        activeTask = nil
        activeRequestID = nil
        isSending = false
        status = .failed(FcmErrorKind.cancelled.message)
    }

    func loadAdcToken() {
        guard !isSending, !isLoadingAdc else { return }
        let requestID = UUID()
        activeAdcRequestID = requestID
        isLoadingAdc = true
        let initialCredential = draft.credential
        adcReader.readAccessToken { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, self.activeAdcRequestID == requestID else { return }
                self.isLoadingAdc = false
                self.activeAdcRequestID = nil
                switch result {
                case .success(let token):
                    if self.draft.credential == initialCredential {
                        self.draft.credential = token
                    }
                    if !self.isSending {
                        self.status = .idle
                    }
                case .failure(let error):
                    let raw = (error as? FcmErrorKind)?.message ?? error.localizedDescription
                    if !self.isSending {
                        self.status = .failed(FcmNotificationPolicy.redactSecrets(in: raw, draft: self.draft))
                    }
                }
            }
        }
    }

    func restoreMessage(from item: FcmSessionHistoryItem) {
        // Restores only message fields from session history; never restores credentials, recipient tokens, or auto-sends.
        draft.title = item.title
        draft.body = item.body
        draft.imageUrl = item.imageUrl
        draft.dataEntries = item.dataEntries
        draft.androidChannelId = item.androidChannelId
        draft.androidPriority = item.androidPriority
        draft.apnsSound = item.apnsSound
        draft.apnsBadge = item.apnsBadge
        status = .idle
    }

    func clearHistory() {
        sessionHistory.removeAll()
    }

    func reset() {
        cancelIfRunningSilently()
        activeAdcRequestID = nil
        isLoadingAdc = false
        draft = FcmDraft()
        hasAttemptedSubmit = false
        status = .idle
    }

    private func submit(validateOnly: Bool) {
        guard !isSending else { return }
        hasAttemptedSubmit = true
        let snapshot = draft
        let request: URLRequest
        do {
            request = try FcmNotificationPolicy.buildURLRequest(for: snapshot, validateOnly: validateOnly)
        } catch let err as FcmErrorKind {
            status = .failed(err.message)
            return
        } catch {
            status = .failed(error.localizedDescription)
            return
        }

        let requestID = UUID()
        activeRequestID = requestID
        isSending = true
        status = validateOnly ? .validating : .sending

        activeTask = sender.send(request: request) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, self.activeRequestID == requestID else { return }
                self.activeTask = nil
                self.activeRequestID = nil
                self.isSending = false

                switch result {
                case .success(let (code, data)):
                    switch FcmNotificationPolicy.mapHTTPResponse(statusCode: code, data: data) {
                    case .success(let messageId):
                        self.status = validateOnly ? .validated : .sent(messageId: messageId)
                        self.recordHistory(from: snapshot, validateOnly: validateOnly, messageId: validateOnly ? nil : messageId)
                    case .failure(let kind):
                        self.status = .failed(FcmNotificationPolicy.redactSecrets(in: kind.message, draft: snapshot))
                    }
                case .failure(let error):
                    let nsError = error as NSError
                    if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                        self.status = .failed(FcmErrorKind.cancelled.message)
                    } else if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
                        self.status = .failed(FcmErrorKind.timeout.message)
                    } else if let kind = error as? FcmErrorKind {
                        self.status = .failed(FcmNotificationPolicy.redactSecrets(in: kind.message, draft: snapshot))
                    } else {
                        self.status = .failed(FcmNotificationPolicy.redactSecrets(in: error.localizedDescription, draft: snapshot))
                    }
                }
            }
        }
    }

    private func recordHistory(from snapshot: FcmDraft, validateOnly: Bool, messageId: String?) {
        let item = FcmSessionHistoryItem(
            id: UUID(),
            timestamp: Date(),
            projectId: FcmNotificationPolicy.trimmed(snapshot.projectId),
            recipientKind: snapshot.recipientKind,
            title: snapshot.title,
            body: snapshot.body,
            imageUrl: snapshot.imageUrl,
            dataEntries: snapshot.dataEntries,
            androidChannelId: snapshot.androidChannelId,
            androidPriority: snapshot.androidPriority,
            apnsSound: snapshot.apnsSound,
            apnsBadge: snapshot.apnsBadge,
            wasValidationOnly: validateOnly,
            messageId: messageId
        )
        sessionHistory.insert(item, at: 0)
        if sessionHistory.count > 10 {
            sessionHistory.removeLast(sessionHistory.count - 10)
        }
    }

    private func cancelIfRunningSilently() {
        activeTask?.cancel()
        activeTask = nil
        activeRequestID = nil
        isSending = false
    }

    deinit {
        activeTask?.cancel()
    }
}
