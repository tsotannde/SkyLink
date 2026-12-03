# SkyLink website — portable export

Exported November 29, 2026 from SkyLink's Sites source repository.
Source commit: `ec489277ec0c890cee5eb4b700ecde6cc3cbac98`.
Former public domain: `https://skylink.phonevillage.net/`.

**Retired December 2, 2026:** public website access is disabled; only the owner retains access through Sites. These files are preserved as a historical export. The instructions below describe how the source could be previewed or redeployed; they do not indicate an active SkyLink service.

## What is included

- `dist/`: all editable HTML, CSS, JavaScript, bundled fonts and image assets. This is both the source and the deployable website; no compilation or npm install is needed.
- Pages: `/`, `/admin/`, `/privacy/`, `/terms/`.
- Historical account setup notes are retained privately and excluded from this public repository.
- `Dockerfile`, `compose.yaml`, `hosting/nginx.conf`: optional container hosting.
- Original Sites identity metadata is retained privately; it is not needed to host the static export.
- `SHA256SUMS.txt`: checksums of the exported website files.

## Preview on your Mac

```sh
cd /path/to/SkyLink/Web
python3 -m http.server 8080 --bind 127.0.0.1 --directory dist
```

Open http://localhost:8080/. Stop with Control-C. Use localhost rather than the numeric address for Firebase login, and authorize any preview hostname in Firebase if required. This Python server is for local preview, not public production hosting.

## Deploy to another static provider

Upload the CONTENTS of `dist/` as the web root, or select `dist` as the publish/output directory. No build command or server-side JavaScript runtime is required. Preserve subdirectories and serve their `index.html` files. Do not upload the entire export as the public web root. Do not add a catch-all SPA rewrite: these are separate HTML pages.

This works with Cloudflare Pages, Netlify, Firebase Hosting or an ordinary static host. For Git-based deployment, create your own repository with these files and set the output directory to `dist`.

## Self-host with Docker

From this folder, with Docker and Compose installed:

```sh
docker compose up -d --build
```

The site is available at http://localhost:8080/. The container binds to loopback deliberately; put an HTTPS reverse proxy on the same host in front of port 8080 for public hosting. For a proxy in another container, connect it to the same Docker network instead of using its own localhost. To stop: `docker compose down`.

Without Docker, copy the contents of `dist/` into an Nginx web root and adapt `hosting/nginx.conf`. Configure your production hostname and TLS certificate using your host or reverse proxy.

## Domain cutover

1. Deploy the site on the new provider and test all four routes and assets.
2. Configure `skylink.phonevillage.net` on that provider, including HTTPS.
3. Update that hostname's Cloudflare DNS record to the exact target supplied by the new provider. Do not change unrelated Phone Village records. Keep the existing hosting available until the new endpoint is verified.
4. Test homepage, legal links and Apple/Google sign-in through the real domain.

No DNS or production hosting changes were made during this export.

## Firebase and external dependencies

The admin page uses Firebase Authentication project `vpn-se`. Its web configuration in `dist/assets/admin.js` contains public client identifiers, not an administrator secret. It imports Firebase JavaScript modules from Google's CDN, so admin sign-in needs internet access and the existing Firebase project. The marketing pages, fonts and icon are local assets.

Moving the SAME domain does not require replacing Firebase solely because hosting changed. If you use a NEW hostname, authorize it in Firebase Authentication and review any Apple/Google provider configuration. The present Firebase auth handler uses `vpn-se.firebaseapp.com`; update provider callbacks consistently if you deliberately change that auth domain.

This export does not include Firebase users, database records, Cloud Functions, Apple private keys, OAuth secrets, DNS credentials, the native VPN app, or VPN server software. Those are separate services, not website files. No private credentials are needed to serve the static pages. Creating a different Firebase project requires separately migrating/configuring identity and updating the public web config.

## Admin portal limits

The portal offers Apple and Google sign-in. It is a static operations prototype. `dist/assets/admin-access.js` restricts the visible workspace to the existing owner's Firebase UID, but client-side gating is not backend authorization. Node tests, team management, notes and other displayed operations are not a working management backend. Add server-side token and role enforcement before connecting private operational data or controls.
