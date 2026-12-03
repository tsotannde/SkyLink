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
