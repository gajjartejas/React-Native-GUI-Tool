import Foundation

protocol FcmCancellableTask: AnyObject {
    func cancel()
}

protocol FcmNotificationSending {
    @discardableResult
    func send(
        request: URLRequest,
        completion: @escaping @Sendable (Result<(Int, Data), Error>) -> Void
    ) -> FcmCancellableTask
}

protocol FcmAdcTokenReading {
    func readAccessToken(completion: @escaping @Sendable (Result<String, Error>) -> Void)
}

private final class URLSessionFcmTask: FcmCancellableTask {
    private let task: URLSessionDataTask

    init(_ task: URLSessionDataTask) {
        self.task = task
    }

    func cancel() {
        task.cancel()
    }
}

final class LiveFcmNotificationService: FcmNotificationSending {
    private let session: URLSession

    init(timeout: TimeInterval = 20) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 5
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    @discardableResult
    func send(
        request: URLRequest,
        completion: @escaping @Sendable (Result<(Int, Data), Error>) -> Void
    ) -> FcmCancellableTask {
        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                completion(.failure(FcmErrorKind.network("Invalid response from FCM server.")))
                return
            }
            completion(.success((http.statusCode, data ?? Data())))
        }
        task.resume()
        return URLSessionFcmTask(task)
    }
}

/// Explicitly invokes `gcloud auth application-default print-access-token` on user demand without reading or persisting private keys.
final class LiveFcmAdcTokenReader: FcmAdcTokenReading {
    func readAccessToken(completion: @escaping @Sendable (Result<String, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            let output = Pipe()
            let errors = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["gcloud", "auth", "application-default", "print-access-token"]
            var env = ProcessInfo.processInfo.environment
            let extraPaths = "/opt/homebrew/bin:/usr/local/bin"
            env["PATH"] = [extraPaths, env["PATH"]].compactMap { $0 }.joined(separator: ":")
            process.environment = env
            process.standardOutput = output
            process.standardError = errors

            do {
                try process.run()
            } catch {
                completion(.failure(FcmErrorKind.authentication("Unable to invoke gcloud ADC helper. Paste a short-lived OAuth bearer token manually.")))
                return
            }

            let group = DispatchGroup()
            group.enter()
            process.terminationHandler = { _ in group.leave() }
            if group.wait(timeout: .now() + 8) == .timedOut {
                process.terminate()
                completion(.failure(FcmErrorKind.timeout))
                return
            }

            let outData = output.fileHandleForReading.readDataToEndOfFile()
            let errData = errors.fileHandleForReading.readDataToEndOfFile()
            let token = String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if process.terminationStatus == 0 && !token.isEmpty {
                completion(.success(token))
            } else {
                let errText = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                let msg = errText.isEmpty
                    ? "No active Application Default Credentials token found. Run `gcloud auth application-default login` or paste a bearer token."
                    : "Unable to read ADC token: \(errText)"
                completion(.failure(FcmErrorKind.authentication(msg)))
            }
        }
    }
}
