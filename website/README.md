# AbilityKids website

A lightweight, responsive landing page for AbilityKids. It is a standalone static site so it can be previewed or deployed without adding a web framework to the Android app.

## Run locally

Open `index.html` in a browser, or serve this folder with any static file server. For example:

```sh
cd website
python3 -m http.server 8000
```

Then visit <http://localhost:8000>.

There is no package install or compile step. The visual scene, navigation, responsive layouts, and motion use CSS and small browser-native JavaScript. The product screenshots are the originals from `docs/images/`; the Baloo 2 font and Tembo artwork are copied from the app/content assets.

## Build and deploy

The site is already in deployable static form. Upload the contents of `website/` to a static host such as GitHub Pages, Cloudflare Pages, or an object store configured for website hosting. Set the published directory to `website`. On GitHub Pages this is done by `.github/workflows/pages.yml`, because Pages can only publish the repo root or `/docs` on its own. Use HTTPS and add the final production domain to the host configuration.

The public domain is not configured yet, so a canonical URL, `sitemap.xml`, and domain-specific robots rules should be added when the deployment address is known.

## Download button

Every "Download" link points at

```
https://github.com/PJAdino/AbilityKids/releases/latest/download/AbilityKids.apk
```

This always serves the newest GitHub Release, so the site never needs editing for a new version. For it to work:

1. The repository must be public (private release files need a GitHub login).
2. Each release must have an asset named exactly `AbilityKids.apk`.

The page says "About 75 MB" and "Android 7 or newer"; update those if the APK changes.

## Replace product assets

- Replace `assets/counting.png` with the approved Number Garden screenshot.
- Replace `assets/daily-life-town.png` with the approved Daily Life Town screenshot.
- Replace `assets/parent-progress.png` with an approved parent progress screenshot if the family section is updated to show it.
- Tembo (`assets/tembo.png`) is the same elephant the app uses (`content/media/images/animals/elephant.png`). It is the logo, favicon and hero character. `assets/glowing_star.png` and `assets/sparkles.png` come from `app/assets/ui/`. Keep using the app's own art so the site and the app look like one product.
- Replace `assets/Baloo2-Variable.ttf` only with a properly licensed Baloo 2 font file.

Keep screenshots uncropped and portrait to preserve the app interface. If the source screenshots change, copy the approved files from `docs/images/` again.

## Demo request form

The form validates required fields in the browser and clearly reports that sending requests is not configured. It does not store or submit information. In `script.js`, connect the validated form data to the approved backend endpoint, then add server-side validation, spam protection, consent and retention language, and a real success response before enabling submissions. Do not collect sensitive information about children.

## Video

The video area is an intentional placeholder and does not load stock footage or a made-up URL. When a demo is available, replace the placeholder in `index.html` with an accessible `<video controls poster="...">` element for MP4, or a privacy-enhanced YouTube/Vimeo embed. Include captions and a descriptive title.

## Accessibility and motion

The page includes landmark navigation, a skip link, visible keyboard focus, accessible mobile navigation, image descriptions, form error announcements, and a reduced-motion mode. Review contrast and keyboard behavior again after replacing assets or copy.
