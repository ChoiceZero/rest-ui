{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    // Chrome's default CanvasKit path draws into an OffscreenCanvas and copies
    // every frame to the page with createImageBitmap, a GPU readback that
    // dominates frame time on low-power devices. Draw straight to the
    // on-screen canvas instead, as Safari and Firefox already do.
    canvasKitForceMultiSurfaceRasterizer: true,
  },
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
});
