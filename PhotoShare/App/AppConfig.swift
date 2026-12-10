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

    /// "Send via Email" opens a pre-filled draft in the Gmail app when it's installed
    /// (sent from whichever Google account is signed in there). If Gmail isn't installed,
    /// or this is false, it uses Apple Mail instead.
    static let preferGmailApp = true

    /// true: opening a photo link downloads the file (Android/computers save it directly;
    /// iPhones ask "Download?" and save to the Files app, not Photos).
    /// false: the photo is shown in the browser; press and hold → Save to Photos (best on iPhone).
    /// Applies to photos uploaded after the change.
    static let downloadPhotoLinks = true
}
