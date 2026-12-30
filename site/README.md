# SlideScroll legacy domain

The landing page lives in the moeldotdev repository under `slidescroll/`.
Publish that directory on moel.dev before deploying this folder to
slidescroll.moel.dev.

Keep the old domain active for existing links and published install commands.
Hosts that support `_redirects` can redirect the homepage directly. The HTML
refresh handles other static hosts. Keep serving `/install.sh` as a script.
When changing the installer, sync it to `slidescroll/install.sh` in moeldotdev.
