{{flutter_js}}
{{flutter_build_config}}

// The drawing engine (CanvasKit) is loaded from this site's own files, not
// from Google's CDN, so the content security policy in index.html can keep
// script-src to 'self'.
_flutter.loader.load({
  config: { canvasKitBaseUrl: "canvaskit/" },
});
