# slidescroll.moel.dev

The SlideScroll landing page and its installer, as plain static files. No
build step: deploy this folder as it is to any static host.

- `index.html`, `style.css`: the page.
- `main.js`: the scroll film, the shortcuts demo and the install buttons.
- `windows.js`: the Mac windows drawn on the strip.
- `install.sh`: served at `https://slidescroll.moel.dev/install.sh`, so that
  `curl -fsSL https://slidescroll.moel.dev/install.sh | sh` installs the
  latest release. Serve it as `text/plain` or `application/x-sh`; any host's
  default for `.sh` works with curl.
- `assets/`: the app icon, and the wallpaper and photos seen in the film
  (original generated artwork). The page sets its type in the system font (SF Pro
  on a Mac), so it loads no web fonts. It loads a self-hosted Umami script
  (cookieless, counts only `slidescroll.moel.dev`) and asks GitHub's API for the
  latest release. The demo video is a link to YouTube.
- `robots.txt`, `sitemap.xml`: for search engines. `llms.txt`: a plain summary
  of SlideScroll for AI assistants. Keep its facts in step with the main README.
- `assets/og.jpg`: the preview image when the page is shared, 1200 × 630.
- `CNAME`: the custom domain, for GitHub Pages. Other hosts ignore it.

`.hallmark/` holds design-tool notes and renders, git-ignored; don't deploy it.

## Deploying

**Netlify, Cloudflare Pages, Vercel:** set the publish directory to `site` and
leave the build command empty. Add `slidescroll.moel.dev` as the custom
domain and the DNS record the host asks for.

**Any web server:** copy the folder's files (not `.hallmark/`) into the web root
for `slidescroll.moel.dev`.

**GitHub Pages:** Pages serves only a repository's root or `/docs`, so publish
`site/` with a Pages workflow (`actions/upload-pages-artifact` with
`path: site`) and set Settings, Pages, Source to GitHub Actions. `CNAME`
already names the domain; point a `CNAME` DNS record for `slidescroll` at
`majnioui.github.io`.

## Updating for a release

The download button links to the 1.0.0 disk image and, once the page loads,
switches to the latest release's. `install.sh` always fetches the latest
release, so neither needs editing for a new version.

The stylesheet and scripts are linked with `?v=<version>` in `index.html`, so
browsers fetch them again after a change. Bump it whenever you change one.
