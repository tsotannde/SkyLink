# SwiftUI migration

Startup and subscriptions render with SwiftUI. Following design feedback, home and server selection use the original UIKit controllers and cells through SwiftUI adapters. UIKit app/scene delegates and small hosting-controller adapters remain for lifecycle compatibility. The existing animated `PowerButtonView` is preserved through `UIViewRepresentable`; the SwiftUI button owns its 150-point tap target and accessibility label.

Screen sources are in `SkyLink/SwiftUI/`, with startup in `SkyLink/ViewController/Splash/SplashViewController.swift`. Legacy reusable UIKit cards, cells, and the optional logs controller remain in the project but are no longer used by these screens.

Behavior fixes include distinct VPN transition states, subscription entitlement checks and restoration, localized StoreKit prices, stable searchable country groups, unavailable-server filtering, and traffic rates calculated from byte-counter differences. The Cloud Function uses Node 22's built-in fetch; deploying that change is a separate operation.

A source backup was saved beside the checkout at `../SkyLink-before-swiftui`.

## Build and device checks

Use the SkyLink scheme in Xcode. The checked-in `SkyLink/libwg-go.a` is an arm64 physical-iOS library; simulator linking requires a separately built WireGuard Go library for the simulator SDK.

Before release, validate on a signed iPhone build:

- Startup, retry after a network failure, and cached-location startup.
- Connect, disconnect, failed setup, and foreground/background transitions.
- Location search, country expansion, premium gating, and switching servers.
- Download/upload rates during traffic and reset after disconnection.
- StoreKit sandbox purchase, cancellation, pending approval, restoration, expiry, and plan-specific trial terms.
- Small-screen and accessibility text sizes.

## Verification completed

- Full Debug build for generic physical iOS succeeded with code signing disabled using Xcode at `/Applications/Xcode.app`.
- All app Swift sources passed type checking against the resolved iOS dependencies.
- App Info.plist validation passed.
- Simulator build reached WireGuard linking and failed because the bundled archive targets physical iOS.

No signed-device execution, live VPN connection, sandbox purchase, or Cloud Function deployment was performed.

## Layout repair

Restored Skylink's explicit blue-and-white palette and Sora typography. Premium now opens full screen, preserves the star animation, and shows horizontal plan cards even when StoreKit cannot return prices. Landscape iPad uses a feature-card/plan-panel layout. Home uses the available screen height, and the preserved UIKit power button is constrained inside a correctly sized SwiftUI bridge.

The final physical-iOS Debug build passed. Visual checks used an isolated simulator harness with the actual SwiftUI screens and bundled UI resources on landscape iPad and portrait/landscape iPhone. This validates layout, not live VPN or purchase behavior. Screenshot artifacts are saved in the chat workspace's `skylink-layout-checks` directory. The temporary harness was removed from the simulators afterward.


## Original controls restored

Restored the original home layout, selected-location row, power-button implementation, CountryCell, and ServerCell. SwiftUI adapters reuse those views rather than recreating their appearance. Connection counts and utilization bars are omitted from the location UI, and reported peer totals no longer filter server selection. Node statistics and a backend dashboard are deferred. The final unsigned physical-iOS Debug build passed; an isolated simulator harness was used to visually inspect the restored home and country cells with sample data.

## VPN state and elapsed-time repair

VPNManager now retains the active SkyLink manager, prefers an active profile when duplicates exist, and serializes manager access on the main actor. Home observes system NEVPNStatusDidChange notifications, refreshes immediately after setup and foregrounding, and retains a common-run-loop polling fallback. Connected transitions are no longer suppressed during setup. The connection date is read from the system and the elapsed timer renders immediately, advances in common run-loop modes, and restores its timestamp after foregrounding. Power-button transitions clear stale animations so a prior disconnect callback cannot overwrite a connected state.

The original 130-point button artwork is unchanged. Its bounds now match that artwork, with 20 points between button and status, then 16 points above the selected-location row.

Verification: final unsigned generic physical-iOS Debug build passed. An isolated simulator harness passed assertions for connecting/connected/disconnected UI, restored elapsed time, timer ticks, duplicate-state handling, foreground resume, and timer/date reset on disconnection. The connected screenshot uses simulated state; no live VPN connection was exercised by that harness.

## Premium navigation repair

Premium enters from the left and closes back to the left through NavigationManager. Its SwiftUI hosting controller opts into a live-view UIKit slide animator, avoiding Hero snapshotting of that hosting hierarchy. Other existing Hero navigation paths remain available. Hosting/window backgrounds are explicitly blue to avoid a white surface during rendering. Duplicate taps during navigation are ignored, and the close action routes through NavigationManager.

An isolated simulator navigation check verified entry direction via the presentation layer, three open/close cycles, duplicate-tap protection, a visible premium page, and preservation of the home screen and premium button on return. This test used the actual screen controllers and navigation manager with sample data.

The final unsigned physical-iOS Debug build passed after the Premium navigation changes.

## Follow-up: Premium direction and connection highlights

Premium now enters from the right and exits to the right. The simulator's presentation-layer direction assertion and three open/close cycles passed. Added a connection-aware panel below the download/upload cards, with a green checked shield when connected, red warning shield when disconnected, transitional states, and WireGuard/location/control feature highlights. The panel hides when the available space would overlap the original controls. No node counts or utilization metrics are shown. Simulated state checks including green/red shield values passed, and the final physical-iOS build succeeded.
