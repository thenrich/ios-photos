# PhotoShare

An iOS app for taking photos of a customer and sending them up to 5 of them.

**Flow:** customer name and phone → camera (take as many photos as you like) → choose up to 5 → **Show QR Codes** or **Send via SMS**.

## How it works

- Each chosen photo is uploaded straight from the iPhone to S3 as `p/<random>.jpg`, using the official AWS SDK for Swift. There's no server in between.
- `<random>` is 32 bytes from iOS's secure random generator (`SecRandomCopyBytes`), written as 43 URL-safe characters. **Each photo gets its own link**, and nobody can guess it.
- **Show QR Codes** shows one QR code per photo. The customer scans one, then you swipe to the next.
- **Send via SMS** opens Messages with the customer's number and all the links already filled in, one per line. Staff tap Send. In iMessage the photos usually appear as previews.
- A link opens the photo itself. To keep it, the customer presses and holds it, then taps *Save to Photos* (iPhone) or *Download image* (Android).
- The bucket allows reading a photo **only at its exact address**. Listing the bucket is never allowed, so nobody can browse it.
- The app's AWS key can only **add** photos: it can't read, list or delete anything.
- Photos are deleted automatically after `RetentionDays` (30 by default).

## 1. Create the AWS resources (about 5 minutes, in the AWS console)

1. **CloudFormation → Create stack → With new resources**. Upload `aws/photoshare-bucket.yaml` and name the stack `photoshare`. Leave `RetentionDays` at 30 or change it. Tick *"I acknowledge that AWS CloudFormation might create IAM resources"*, then create the stack.
   - If it fails on the bucket policy with an *Access Denied* / *BlockPublicPolicy* error, your **account-level** Block Public Access is on. Go to S3 → *Block Public Access settings for this account*, turn off the two "…bucket policies" options, then delete and recreate the stack.
2. Open the stack's **Outputs** tab and note `BucketName`, `Region` and `UploaderUserName`.
3. **IAM → Users →** *(UploaderUserName)* **→ Security credentials → Create access key**. Choose *"Application running outside AWS"* and copy the **Access key ID** and **Secret access key**. The secret is shown only once.

## 2. Configure the app

Edit `PhotoShare/App/AppConfig.swift` and fill in `bucketName`, `region`, `accessKeyId` and `secretAccessKey`.

Don't commit this file with real keys to a shared repo.

## 3. Build and install on a Mac (free Apple ID)

You need a Mac that can run current Xcode (MacBook Pro 2018 or later, ideally Apple silicon).

1. Install **Xcode** from the Mac App Store, then XcodeGen with `brew install xcodegen` (requires [Homebrew](https://brew.sh)).
2. Copy this folder to the Mac. Change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` to something unique, e.g. `com.yourname.photoshare`.
3. Run `xcodegen`, then `open PhotoShare.xcodeproj`. On first open, Xcode downloads the AWS SDK for Swift package. The first build takes several minutes while it compiles; later builds are fast.
4. Under **Signing & Capabilities → Team → Add an Account…**, sign in with your Apple ID and choose *Your Name (Personal Team)*.
5. Connect the iPhone and tap **Trust**. Then turn on **Settings → Privacy & Security → Developer Mode**; the phone restarts.
6. In Xcode, select the iPhone and press **Run** (⌘R).
7. The first time, go to **Settings → General → VPN & Device Management → (your Apple ID) → Trust**.

With a free Apple ID **the app stops opening after 7 days**. Press Run in Xcode again to renew it. Install it a day or two before the event. Links already sent keep working; only the app expires.

The **Simulator** has no camera and can't send SMS. The camera screen shows an **Add Sample** button so you can test choosing photos, uploading and the QR codes.

## 4. Test before the event

Do the whole flow with your own number:
1. Take several photos and choose them.
2. Send via SMS to yourself and open each link.
3. Scan each QR code with another phone.

If an upload fails with *RequestTimeTooSkewed*, the phone's clock is wrong. Turn on automatic date and time.

## 5. Clean up afterwards

Once customers have had time to save their photos:
1. **IAM →** *(uploader user)* **→ Security credentials**: delete the access key.
2. **S3 →** the bucket **→ Empty**.
3. **CloudFormation →** the `photoshare` stack **→ Delete**.

After that, all links stop working.

## Notes

- Photos are full-resolution 12 MP JPEGs, about 3–5 MB each. JPEG is used so they open on any phone or computer. To use the full 48 MP sensor on newer Pro iPhones, see the comment in `CameraController.swift`.
- The camera uses the iPhone's highest-quality processing (Deep Fusion and Smart HDR) and switches lenses automatically, including macro on Pro models. Tap the screen to focus.
