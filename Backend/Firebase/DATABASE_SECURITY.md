# Realtime Database access

Rules published November 5, 2026 for vpn-se-default-rtdb.

- Database root reads and all client writes are denied.
- `/servers` is an intentional public, read-only location directory. Never store secrets or personal data under it.
- Update records through the Firebase console or a trusted Admin SDK backend. Anonymous node registration and ordinary Firebase client ID tokens cannot write with these rules.
- The app fetches `/servers.json` and wraps the result in the existing `ServerDatabase` cache format. Rebuild existing development installations before testing fresh server-list downloads.
- Firebase Functions peer requests and node-local WireGuard peer inventories are separate; their code was not changed by this rules update.

`database.rules.json` is tracked by `firebase.json`. Deploy only database rules when updating policy (`firebase deploy --only database --project vpn-se`); do not deploy unrelated services as part of rules maintenance.

Validation: anonymous root GET denied (401), directory GET succeeds (200), same-value PUT and root PATCH denied (401), and directory contents unchanged. Empty PATCH requests are no-ops and do not test write authorization.

Run `python3 Tests/ServerDirectorySecurity/run.py` for the production fetch/cache regression check.
