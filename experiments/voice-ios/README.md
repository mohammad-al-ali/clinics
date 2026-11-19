# On-device Arabic voice probe

The probe tests the floating microphone and Apple's local speech recognition
on a physical iPhone with iOS 17 or later. It displays the final transcript
on the device. It has no network or backend client.

## Install on an iPhone

1. On a Mac with Xcode, create an iOS **App** named `VoiceProbe`. Choose
   **SwiftUI** and **Swift**, and set the deployment target to iOS 17 or later.
2. Replace the template app and content view with
   `VoiceProbeApp.swift` and `LocalSpeechProbe.swift`. Confirm both files are
   included in the app target. There should be one `@main` declaration.
3. In the target's **Info** tab, add the following property keys. Xcode may
   display their human-readable names.

   | Key | Value |
   | --- | --- |
   | `NSMicrophoneUsageDescription` | The microphone records your test phrase. |
   | `NSSpeechRecognitionUsageDescription` | The app transcribes test phrases on this device. |

4. Select a signing team, connect the iPhone, choose it as the run destination,
   and run from Xcode. Apple's [account guide](https://developer.apple.com/help/account/basics/about-your-developer-account)
   describes personal device testing. TestFlight distribution is a separate
   signed build and account workflow.

## Test

- Select Arabic (Saudi Arabia) or Arabic (United Arab Emirates), tap the
  permission button, and grant microphone and speech access.
- Hold the floating microphone, say a fictional name such as
  “افتح سجل مريضة جديدة، اسمها لينا حسن”, and release. Repeat with fictional
  phone digits starting with zero, a short pause, and light background noise.
- Turn on airplane mode and turn Wi-Fi off, then repeat. Record the device,
  iOS version, selected locale, exact name and digit matches, and time from
  release to the final text. Compare both locale settings if supported.
- Check that dragging outside and releasing cancels, and that the app
  recovers after a short tap, a denied permission, or leaving the app mid-clip.

The adapter checks `supportsOnDeviceRecognition` and sets
`requiresOnDeviceRecognition` on every request. It stores the short WAV
temporarily and removes it when the request finishes or is canceled.

Verification status: the Apple frameworks and physical-device behavior require
Xcode and an iPhone. This repository does not contain a signed test build.
