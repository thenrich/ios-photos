import AWSS3
import AWSSDKIdentity
import Foundation
import Security
import Smithy
import SmithyIdentity

/// Uploads each photo straight to S3 under its own unguessable name and returns
/// one public link per photo, in the same order as the input.
///
/// Uses the AWS SDK for Swift (signing, retries). The access key only has
/// s3:PutObject on the bucket's `p/` folder (see aws/photoshare-bucket.yaml).
struct S3Uploader {
    enum UploadError: LocalizedError {
        case randomGenerationFailed

        var errorDescription: String? {
            "Couldn't generate a secure random name."
        }
    }

    func upload(_ images: [Data],
                progress: @escaping @MainActor @Sendable (Int) -> Void) async throws -> [URL] {
        let client = try await Self.makeClient()

        return try await withThrowingTaskGroup(of: (Int, URL).self) { group in
            for (index, data) in images.enumerated() {
                group.addTask {
                    let token = try Self.randomToken()
                    let key = "\(AppConfig.keyPrefix)/\(token).jpg"

                    var input = PutObjectInput(
                        body: ByteStream.data(data),
                        bucket: AppConfig.bucketName,
                        key: key
                    )
                    input.contentType = "image/jpeg"
                    _ = try await client.putObject(input: input)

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
