# Firebase backend

Moved from the retired `SkyLink-main` project root without changing deployment configuration.

- `functions/`: Node 22 Firebase Cloud Functions source and dependency manifests.
- `firebase.json`: functions and database-rule deployment configuration.
- `.firebaserc`: existing Firebase project selection.
- `database.rules.json`: Realtime Database access policy.
- `DATABASE_SECURITY.md`: existing security-policy documentation.

Use this directory as the working directory for Firebase CLI commands. Install the matching Node runtime and dependencies before local development. No dependencies were installed, functions executed or backend deployed during reorganization.

Authentication, live users, billing and database contents remain in Firebase; copying this source does not clone those services. The website's Firebase client configuration remains in `Web/dist/assets/admin.js`, and the iOS client plist stays alongside the Xcode project.

The public repository uses this directory as the canonical backend location. Any private archive compatibility links under `iOS/` are excluded from the public snapshot. Run Firebase CLI commands here rather than from the iOS directory.
