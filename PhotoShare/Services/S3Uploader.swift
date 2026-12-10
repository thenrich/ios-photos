import AWSClientRuntime
import AWSS3
import AWSSDKIdentity
import ClientRuntime
import Foundation
import Security
import Smithy
import SmithyIdentity

/// Uploads each photo straight to S3 under its own unguessable name and returns
/// one public link per photo, in the same order as the input.
///
/// Uses the AWS SDK for Swift (signing, retries). The access key only has
/// s3:PutObject on the bucket's `p/` folder (see README.md).
struct S3Uploader {
    enum UploadError: LocalizedError {
        case randomGenerationFailed
        case s3(code: String, message: String, status: Int?)

        var errorDescription: String? {
            switch self {
            case .randomGenerationFailed:
                return "Couldn't generate a secure random name."
            case .s3(let code, let message, let status):
                let statusText = status.map { "HTTP \($0) " } ?? ""
                let hint: String
                switch code {
                case "InvalidAccessKeyId", "SignatureDoesNotMatch":
                    hint = "\nCheck accessKeyId / secretAccessKey in AppConfig.swift."
                case "NoSuchBucket", "InvalidBucketName", "PermanentRedirect", "AuthorizationHeaderMalformed":
                    hint = "\nCheck bucketName / region in AppConfig.swift."
                case "AccessDenied":
                    hint = "\nThe key isn't allowed to upload to this bucket's p/ folder."
                case "RequestTimeTooSkewed":
                    hint = "\nThe phone's clock is wrong: turn on Settings → General → Date & Time → Set Automatically."
                default:
                    hint = ""
                }
                return "\(statusText)\(code): \(message)\(hint)"
            }
        }

        /// Turns the SDK's often-opaque errors into S3's actual error code and message.
        static func from(_ error: Error) -> Error {
            print("S3 upload error: \(String(reflecting: error))") // full detail in Xcode's console
            guard let serviceError = error as? AWSServiceError else { return error }
            let status = (error as? HTTPError)?.httpResponse.statusCode.rawValue
            return UploadError.s3(
                code: serviceError.errorCode ?? "UnknownError",
                message: serviceError.message ?? "",
                status: status
            )
        }
    }

    /// Uploads to `p/<folder>/<random>.jpg`, e.g. `p/jane-doe-4567/Xk3…Q.jpg`.
    /// `folder` must contain only a-z, 0-9 and "-" (see PhotoSession.uploadFolderName).
    func upload(_ images: [Data],
                folder: String,
                progress: @escaping @MainActor @Sendable (Int) -> Void) async throws -> [URL] {
        let client = try await Self.makeClient()

        return try await withThrowingTaskGroup(of: (Int, URL).self) { group in
            for (index, data) in images.enumerated() {
                group.addTask {
                    let token = try Self.randomToken()
                    let key = "\(AppConfig.keyPrefix)/\(folder)/\(token).jpg"

                    var input = PutObjectInput(
                        body: ByteStream.data(data),
                        bucket: AppConfig.bucketName,
                        key: key
                    )
                    input.contentType = "image/jpeg"
                    // Readable file name, e.g. "jane-doe-4567-1.jpg". With downloadPhotoLinks,
                    // browsers download the file instead of displaying it.
                    let filename = "\(folder)-\(index + 1).jpg"
                    input.contentDisposition = AppConfig.downloadPhotoLinks
                        ? "attachment; filename=\"\(filename)\""
                        : "inline; filename=\"\(filename)\""
                    do {
                        _ = try await client.putObject(input: input)
                    } catch {
                        throw UploadError.from(error)
                    }

                    return (index, Self.publicURL(for: key))
                }
            }

            var urls = [URL?](repeating: nil, count: images.count)
            var completed = 0
            for try await (index, url) in group {
                urls[index] = url
                completed += 1
                await progress(completed)
            }
            return urls.compactMap { $0 }
        }
    }

    // MARK: - Client

    private static func makeClient() async throws -> S3Client {
        let credentials = AWSCredentialIdentity(
            accessKey: AppConfig.accessKeyId,
            secret: AppConfig.secretAccessKey
        )
        let identityResolver = try StaticAWSCredentialIdentityResolver(credentials)
        let config = try await S3Client.S3ClientConfig(
            awsCredentialIdentityResolver: identityResolver,
            region: AppConfig.region
        )
        return S3Client(config: config)
    }

    // MARK: - Naming

    /// 32 bytes (256 bits) from the system CSPRNG, base64url-encoded: 43 URL-safe characters.
    static func randomToken(byteCount: Int = 32) throws -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        guard SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes) == errSecSuccess else {
            throw UploadError.randomGenerationFailed
        }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Public link for an uploaded photo (readable only at this exact address).
    static func publicURL(for key: String) -> URL {
        URL(string: "https://\(AppConfig.bucketName).s3.\(AppConfig.region).amazonaws.com/\(key)")!
    }
}
