import Foundation

/// Fill these in after creating the AWS resources (see README.md).
enum AppConfig {
    /// S3 bucket name. Must not contain dots.
    static let bucketName = "rootform-photos"

    /// AWS region the bucket is in, e.g. "us-east-1".
    static let region = "us-east-1"

    /// Access key for an upload-only IAM user (s3:PutObject on p/* only). It can only *add* files under p/
    /// in this bucket: it can't read, list or delete anything. Delete it after the event.
    static let accessKeyId = "REPLACE_WITH_ACCESS_KEY_ID"
    static let secretAccessKey = "REPLACE_WITH_SECRET_ACCESS_KEY"

    /// Folder photos are uploaded to. Must match the bucket and IAM policies.
    static let keyPrefix = "p"

    /// Country calling code prepended to numbers entered without a leading "+".
    static let defaultCountryCode = "1"
}
