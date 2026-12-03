# Firebase provisioning backend

This component connects the native app's location selection to a VPN node's peer-allocation API. It configures a tunnel; it does not relay VPN traffic.

## Read the code

- [`functions/index.js`](functions/index.js): the `requestIPAddress` callable function.
- [`database.rules.json`](database.rules.json): public directory reads under `/servers`, with broader reads/writes denied.
- [`firebase.json`](firebase.json): functions and database-rule deployment configuration.
- [`DATABASE_SECURITY.md`](DATABASE_SECURITY.md): directory-rule background and validation notes.

## Request flow

The iOS app sends a node address, API port and client WireGuard public key. The function posts that public key to the node's `/assign-ip` endpoint. It maps the response into the assigned client IP, node public key and WireGuard port used by the app's tunnel configuration.

See the [architecture guide](../../Docs/ARCHITECTURE.md) for the complete app/function/node flow.

## Local setup

The function declares **Node.js 22**. Run dependency commands from `Backend/Firebase/functions/`:

```sh
npm ci
```

Run Firebase CLI commands from `Backend/Firebase/`, which contains `firebase.json`. Configure your own Firebase project before using emulator or deployment commands. The retained `.firebaserc` describes the original project; it is not a portable credential or authorization to deploy to that account.

The original Firebase users, database contents, provider credentials and billing configuration are not included. The iOS Firebase client plist is excluded, and the website has its own public client configuration.

## Implementation boundaries

This is an experimental integration. The function preserves a legacy HTTP provisioning path and emits diagnostic logs. The Ubuntu node's default loopback/bearer API and its optional public HTTP compatibility mode are distinct. Authentication, transport security, node validation and subscription enforcement require further work before a production deployment.

SkyLink is retired. Publishing or reading this source does not imply that its original Firebase services are available. See [retirement notes](../../Docs/RETIREMENT.md).
