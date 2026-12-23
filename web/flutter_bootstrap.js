{{flutter_js}}
{{flutter_build_config}}

// Flutter generates a new id for every web build. The running page keeps the id
// it started with, and compares it with the one in the deployed copy of this
// file, so a gh-pages deploy is noticed even without a pubspec version bump.
// Used by lib/utils/web_update_bridge_web.dart.
window.msmUpdate = (() => {
  const buildId = String({{flutter_service_worker_version}});
  const pattern = /const buildId = String\("([^"]+)"/;

  // 'reload' skips the browser cache and refreshes the cached copy, so the
  // next page load starts from the new file. Rejects when offline.
  const fetchBuildId = async () => {
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), 8000);
    try {
      const url = new URL('flutter_bootstrap.js', document.baseURI);
      const response = await fetch(url, {cache: 'reload', signal: abort.signal});
      if (!response.ok) throw new Error('HTTP ' + response.status);
      const match = pattern.exec(await response.text());
      if (!match) throw new Error('No build id in flutter_bootstrap.js');
      return match[1];
    } finally {
      clearTimeout(timer);
    }
  };

  return {
    buildId,
    // The deployed build id if it differs from this page's, otherwise ''.
    check: async () => {
      const latest = await fetchBuildId();
      return latest === buildId ? '' : latest;
    },
    // Confirms the site is reachable first: reloading offline would lose the app.
    reload: async () => {
      await fetchBuildId();
      window.location.reload();
    },
  };
})();

// Tie the app code to this build id. GitHub Pages lets browsers cache files for
// 10 minutes, which could otherwise pair this file with an older main.dart.js.
for (const build of _flutter.buildConfig.builds) {
  if (build.mainJsPath) {
    build.mainJsPath += '?v=' + encodeURIComponent(window.msmUpdate.buildId);
  }
}

// serviceWorkerSettings only matters to browsers that still have a worker from
// an older Flutter version: Flutter then swaps in one that removes itself,
// before the app starts. New visitors never get a service worker.
_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}}
  }
});
