import Foundation

/// Fill these in after creating the AWS resources (see README.md).
enum AppConfig {
    /// `BucketName` output of the CloudFormation stack. Must not contain dots.
    static let bucketName = "REPLACE_WITH_BUCKET_NAME"

    /// AWS region the bucket is in, e.g. "us-east-1".
    static let region = "us-east-1"

    /// Access key for the stack's upload-only IAM user. It can only *add* files under p/
    /// in this bucket: it can't read, list or delete anything. Delete it after the event.
    static let accessKeyId = "REPLACE_WITH_ACCESS_KEY_ID"
    static let secretAccessKey = "REPLACE_WITH_SECRET_ACCESS_KEY"

    /// Folder photos are uploaded to. Must match the bucket and IAM policies.
    static let keyPrefix = "p"

    /// Country calling code prepended to numbers entered without a leading "+".
    static let defaultCountryCode = "1"
}
