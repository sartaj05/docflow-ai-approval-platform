# Mobile production checklist

## Offline and sync

- Save a request from the request form with `Save offline`.
- Reopen it from `Offline drafts` and confirm that the draft is removed after a successful server save.
- Turn off the network, upload a document, and confirm it is queued for retry.
- Restore the network and keep the document workspace open long enough for the retry timer to process the upload.
- Resume the app after backgrounding it and confirm queued request mutations are flushed.

## Accessibility and localization

- Run `flutter analyze` and `flutter test`.
- Test TalkBack on Android and VoiceOver on iOS for navigation, forms, dialogs, upload status, and error messages.
- Switch the app between English, Hindi, and Spanish and verify that navigation, authentication, request creation, notifications, and compliance flows remain usable.
- Verify minimum touch targets, text scaling, keyboard navigation, and contrast on a small phone and a tablet.

## Real-device release gate

- `flutter build apk --release`
- Install the release build on a physical Android device and test login, request creation, document upload/retry, approval, push notification deep link, and logout.
- Build and run the iOS release configuration on a physical iPhone when Apple signing is available.
- Record device model, OS version, build number, test result, and any blocked capability before public launch.
