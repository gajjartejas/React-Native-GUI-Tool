import CryptoKit
import Foundation
import Security

/// Verifies JWS ES256 signatures against an optional caller-provided trusted P-256 public key for test/future verification flows.
/// Without an explicit trust anchor verified against Apple roots, local inspection reports unverified trust.
struct TrustedKeyJwsIapVerifier: IapArtifactVerifying {
    private let trustedPublicKey: P256.Signing.PublicKey

    init(publicKey: P256.Signing.PublicKey) {
        self.trustedPublicKey = publicKey
    }

    func verifyJWS(headerData: Data, signingInput: Data, signature: Data, bundleId: String?) -> IapVerificationVerdict {
        guard let header = (try? JSONSerialization.jsonObject(with: headerData)) as? [String: Any],
              (header["alg"] as? String) == "ES256" else {
            return .failed(reason: "Unsupported or mismatched JWS signing algorithm.")
        }
        guard let ecdsaSignature = try? P256.Signing.ECDSASignature(rawRepresentation: signature) else {
            return .failed(reason: "Invalid ES256 signature encoding.")
        }
        if trustedPublicKey.isValidSignature(ecdsaSignature, for: signingInput) {
            return .verified(detail: "Verified against provided trusted public key.")
        }
        return .failed(reason: "Signature verification failed for this signed transaction.")
    }

    func verifyPKCS7(derData: Data, bundleId: String?) -> IapVerificationVerdict {
        .notVerified(reason: LocalUnverifiedIapVerifier.defaultLocalReason)
    }
}
