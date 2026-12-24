{{flutter_js}}
{{flutter_build_config}}

// Démarrage OnGère : CanvasKit est servi par le site lui-même (pas de
// dépendance à un CDN externe) et toute erreur de démarrage est affichée
// à l'utilisateur par l'écran de secours de index.html.
_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}}
  },
  config: {
    canvasKitBaseUrl: "canvaskit/"
  },
  onEntrypointLoaded: async function (engineInitializer) {
    try {
      const appRunner = await engineInitializer.initializeEngine({
        canvasKitBaseUrl: "canvaskit/"
      });
      await appRunner.runApp();
    } catch (e) {
      console.error("[OnGère] démarrage impossible", e);
      if (window.ongereBootError) window.ongereBootError();
    }
  }
}).catch(function (e) {
  console.error("[OnGère] chargement impossible", e);
  if (window.ongereBootError) window.ongereBootError();
});
