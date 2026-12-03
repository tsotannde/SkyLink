# SkyLink website

The website is the product-facing part of the SkyLink project: a static landing page, legal pages and a Firebase sign-in/admin-dashboard prototype.

> SkyLink retired on December 2, 2026. The original website is no longer publicly accessible. The source below is preserved for review and local preview; its historical marketing copy is not current product status.

## Where to look

| Path | Purpose |
| --- | --- |
| [`dist/index.html`](dist/index.html) | Product landing page and interactive phone preview |
| [`dist/assets/site.css`](dist/assets/site.css) · [`site.js`](dist/assets/site.js) | Responsive presentation and local interactions |
| [`dist/admin/index.html`](dist/admin/index.html) | Admin sign-in and workspace interface |
| [`dist/assets/admin.js`](dist/assets/admin.js) | Firebase Apple/Google sign-in and prototype dashboard behavior |
| [`dist/assets/admin-access.js`](dist/assets/admin-access.js) | Client-side prototype operator allowlist |
| [`dist/privacy/`](dist/privacy/) · [`dist/terms/`](dist/terms/) | Historical legal pages |
| [`Dockerfile`](Dockerfile) · [`hosting/nginx.conf`](hosting/nginx.conf) | Optional static container hosting |

There is no build step. The HTML, CSS, JavaScript, bundled Sora fonts and icon under `dist/` are the editable source and the deployable website.

## Preview

From the repository root:

```sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory Web/dist
```

Open **http://localhost:8080/**. Stop with Control-C. This previews the website, not the mobile VPN. The Python server is intended for local review.

## Dependencies and scope

The marketing pages use local assets. The admin page imports Firebase JavaScript modules from Google's CDN and depends on Firebase Authentication. It cannot be reviewed as a complete offline authentication flow.

The original live Firebase API key has been removed and deactivated. The admin preview disables sign-in until its `FIREBASE_CONFIG` placeholders are replaced with a separately configured Firebase project. The retained operator UID refers to the original prototype. For a separate deployment, configure your own project, authorized domains, Apple/Google providers and administrator policy. Private provider keys, users, database contents and backend services are not part of this website export.

The UID allowlist only hides/shows the prototype interface. It is not backend authorization. The dashboard does not have a complete node-monitoring, team-management or notes service, and the product illustration does not create a VPN connection.

## Hosting the static source

A static provider can serve the **contents of `dist/`** as its web root. Preserve `/admin/`, `/privacy/` and `/terms/` as separate directory-index pages. No catch-all SPA rewrite is required.

With Docker and Compose installed, from this `Web/` directory:

```sh
docker compose up -d --build
```

The container binds to `127.0.0.1:8080`; put an HTTPS reverse proxy in front of it for a public deployment. A proxy in another container should connect over the Docker network rather than its own localhost. Stop with `docker compose down`.

Hosting these files elsewhere is a new deployment. It does not reactivate the retired service or recreate its Firebase configuration. Configure your own hostname, TLS and identity-provider callbacks before exposing a new instance.

The export originated from website source commit `ec489277ec0c890cee5eb4b700ecde6cc3cbac98` on November 29, 2026. [`SHA256SUMS.txt`](SHA256SUMS.txt) records the website-file checksums, updated when the live key was removed. Private historical account-setup notes and Sites identity metadata are excluded from this public repository.

See the [project overview](../README.md), [architecture guide](../Docs/ARCHITECTURE.md) and [retirement record](../Docs/RETIREMENT.md) for context.
