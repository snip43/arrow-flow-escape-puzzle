# Stage 2G · Branding and launch

The native Android theme uses the supplied RomiQo Lab mark over the same dark background as the engine boot image. The application then renders the supplied loading artwork with the actual threaded scene load ratio and opens the existing home scene. A rendered-frame signal allows the loading artwork to appear even when the scene is already cached. There is no timer delaying entry.

[First rendered loading frame](screenshots/stage_2g/540x960-loading.png) · [Application ready](screenshots/stage_2g/540x960-ready.png). Both images came from Godot 4.3 on Windows. The loading illustration follows reference 12 and the studio mark follows reference 11. The home and secondary screens use the same navigation in both palettes. Light mode uses white surfaces, dark text, and darker cyan and magenta controls.

The startup test loaded the production packed scene and captured the actual renderer. The launcher and adaptive icon use the approved artwork. The release keeps the existing package ID, signing configuration and Activity implementation. Cold-launch frames, system splash timing and the absence of a white flash on Android require an installed APK. **PENDING ANDROID QA**. **PENDING OWNER QA**.

The additional launch matrix captured eight real loading-to-home transitions, covering both saved themes at 360×640, 540×960, 432×960 and 1080×2400. All eight passed. [Launch matrix log](diagnostics/stage2/stage2_launch_sizes.log).
