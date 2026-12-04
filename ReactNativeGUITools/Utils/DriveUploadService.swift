//
//  DriveUploadService.swift
//  ReactNativeGUITools
//

import Foundation
import Security

protocol DriveTokenStoring: AnyObject {
    func loadToken() -> String?
    func saveToken(_ token: String?)
}

final class KeychainDriveTokenStore: DriveTokenStoring {
    private let service = "com.rnguitools.drive-upload"
    private let account = "oauth-access-token"

    func loadToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty else {
            return nil
        }
        return token
    }

    func saveToken(_ token: String?) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)
        guard let trimmed = token?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8) else {
            return
        }
        var attributes = baseQuery
        attributes[kSecValueData as String] = data
        SecItemAdd(attributes as CFDictionary, nil)
    }
}

protocol DriveUploading: AnyObject {
    func upload(
        artifact: BuildArtifactMetadata,
        settings: DriveUploadSettings,
        completion: @escaping (Result<DriveUploadReceipt, Error>) -> Void
    )
}

final class DriveUploadService: DriveUploading {
    private let session: URLSession
    private let tokenStore: DriveTokenStoring

    init(
        session: URLSession = .shared,
        tokenStore: DriveTokenStoring = KeychainDriveTokenStore()
    ) {
        self.session = session
        self.tokenStore = tokenStore
    }

    func upload(
        artifact: BuildArtifactMetadata,
        settings: DriveUploadSettings,
        completion: @escaping (Result<DriveUploadReceipt, Error>) -> Void
    ) {
        let token = settings.destinationKind == .googleDriveAPI ? tokenStore.loadToken() : nil
        do {
            try DriveUploadPolicy.validateSettings(settings, apiToken: token)
        } catch {
            DispatchQueue.main.async { completion(.failure(error)) }
            return
        }

        switch settings.destinationKind {
        case .syncedFolder:
            uploadToSyncedFolder(artifact: artifact, settings: settings, completion: completion)
        case .googleDriveAPI:
            uploadToGoogleDriveAPI(artifact: artifact, settings: settings, token: token ?? "", completion: completion)
        }
    }

    private func uploadToSyncedFolder(
        artifact: BuildArtifactMetadata,
        settings: DriveUploadSettings,
        completion: @escaping (Result<DriveUploadReceipt, Error>) -> Void
    ) {
        DispatchQueue.global(qos: .utility).async {
            do {
                let folderURL = URL(fileURLWithPath: settings.folderPath)
                let destinationURL = folderURL.appendingPathComponent(artifact.uploadFilename)
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                try FileManager.default.copyItem(at: artifact.sourceURL, to: destinationURL)

                if settings.includeChecksumFile {
                    let checksumURL = folderURL.appendingPathComponent(artifact.checksumFilename)
                    try Data(artifact.checksumContent.utf8).write(to: checksumURL, options: .atomic)
                }

                let receipt = DriveUploadReceipt(
                    destinationDescription: destinationURL.path,
                    artifactFilename: artifact.uploadFilename,
                    sha256: artifact.sha256
                )
                DispatchQueue.main.async { completion(.success(receipt)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    private func uploadToGoogleDriveAPI(
        artifact: BuildArtifactMetadata,
        settings: DriveUploadSettings,
        token: String,
        completion: @escaping (Result<DriveUploadReceipt, Error>) -> Void
    ) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            do {
                let fileData = try Data(contentsOf: artifact.sourceURL)
                let folderID = settings.driveFolderID.trimmingCharacters(in: .whitespacesAndNewlines)
                let description = "Version: \(artifact.version)\nSHA-256: \(artifact.sha256)"
                let mimeType = artifact.sourceURL.pathExtension.lowercased() == "aab"
                    ? "application/octet-stream"
                    : "application/vnd.android.package-archive"
                let boundary = "rngui-drive-\(UUID().uuidString)"
                let body = try DriveUploadPolicy.buildMultipartBody(
                    filename: artifact.uploadFilename,
                    mimeType: mimeType,
                    folderID: folderID,
                    description: description,
                    fileData: fileData,
                    boundary: boundary
                )

                var request = URLRequest(url: URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart")!)
                request.httpMethod = "POST"
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                request.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
                request.httpBody = body

                let task = self.session.dataTask(with: request) { data, response, error in
                    if let error = error {
                        DispatchQueue.main.async { completion(.failure(error)) }
                        return
                    }
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200...299).contains(status) else {
                        let detail = data.flatMap { String(data: $0, encoding: .utf8) } ?? "HTTP \(status)"
                        DispatchQueue.main.async {
                            completion(.failure(ToolInputError(message: "Google Drive upload failed (\(status)): \(detail)")))
                        }
                        return
                    }
                    if settings.includeChecksumFile {
                        self.uploadChecksumSidecar(artifact: artifact, folderID: folderID, token: token)
                    }
                    let receipt = DriveUploadReceipt(
                        destinationDescription: "Google Drive folder \(folderID)",
                        artifactFilename: artifact.uploadFilename,
                        sha256: artifact.sha256
                    )
                    DispatchQueue.main.async { completion(.success(receipt)) }
                }
                task.resume()
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    private func uploadChecksumSidecar(artifact: BuildArtifactMetadata, folderID: String, token: String) {
        let boundary = "rngui-drive-sha-\(UUID().uuidString)"
        guard let body = try? DriveUploadPolicy.buildMultipartBody(
            filename: artifact.checksumFilename,
            mimeType: "text/plain",
            folderID: folderID,
            description: "SHA-256 checksum for \(artifact.uploadFilename)",
            fileData: Data(artifact.checksumContent.utf8),
            boundary: boundary
        ) else { return }

        var request = URLRequest(url: URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        session.dataTask(with: request) { _, _, _ in }.resume()
    }
}
