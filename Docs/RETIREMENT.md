# SkyLink retirement

Retired by the owner on December 2, 2026.

## Development and releases

SkyLink is retired and no longer under active development. The public repository preserves the consolidated iOS, web, Firebase backend and Linux/Windows operations source. It is reference material, not a maintained or supported VPN product. No public iOS App Store release has been verified. The dashboard remained a prototype and automatic failover remained a proposal.

## Website access

Public access was removed using Sites custom access controls with all non-owner user and group allowlists cleared. The owner retains access. Anonymous requests to the former custom-domain homepage, `/admin/`, and the platform-hosted URL returned HTTP 401 after the change. The site and saved source were preserved; the content was not deleted. This is an access restriction, not deletion of the hosting project or removal of its domain registration/DNS.

## Services outside this change

VPN nodes, WireGuard peers, Firebase Authentication, database contents, Cloud Functions and associated billing were not stopped or deleted as part of website retirement. Their current operational state has not been established by this change. Any full infrastructure shutdown should separately inventory those resources and preserve required backups before disabling them.

## Source preservation

The GitHub repository remains public. Private operational configurations, credentials, runtime data and historical backups remain excluded. Historical website pages are retained in `Web/dist/` for reference; their coming-soon and marketing copy is not current product status. Self-hosting this source elsewhere would be a new deployment and requires independent configuration and review.

The GitHub repository has not been placed in GitHub's read-only archived mode by this documentation update.

## Exposed client-key revocation

Following GitHub secret-scanning alert #1, the live Firebase client API key was removed from `Web/dist/assets/admin.js` and deactivated in Google Cloud. A validation request using the old key returned HTTP 400 with an expired-key response. The retired admin preview now contains placeholder configuration and disables sign-in until a separate Firebase project is configured.

The old value remains in earlier Git commits, but the credential is no longer usable. This revocation does not establish whether historical use was authorized or unauthorized. Any retained app configured with that key can no longer use it for Firebase requests.
