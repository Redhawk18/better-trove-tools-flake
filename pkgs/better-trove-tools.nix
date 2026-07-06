{
  lib,
  stdenv,
  fetchFromGitHub,
  python3,
  wrapGAppsHook3,
  gobject-introspection,
  gtk3,
  webkitgtk_4_1,
  libsoup_3,
  glib-networking,
  gst_all_1,
  copyDesktopItems,
  makeDesktopItem,
}:

# Better Trove Tools is a "run-from-source" Python desktop app: there is no
# setup.py / pyproject.toml, so we don't build a wheel. We stage the source
# tree into $out/share and wrap a launcher that runs main.py with a Python
# interpreter carrying all runtime deps. The Windows-only bits (cx-Freeze MSI,
# pythonnet self-updater, registry auto-detect) are inert on Linux.

let
  python = python3;

  # WebKitGTK renders media through GStreamer; without these on
  # GST_PLUGIN_SYSTEM_PATH_1_0 it warns "element appsink not found" and audio/
  # video in the webview stays silent. base carries appsink + core codecs,
  # good/bad/libav cover the common web formats (mp4/h264, webm, mp3, ...).
  gstPlugins = with gst_all_1; [
    gstreamer
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad
    gst-libav
  ];

  pythonEnv = python.withPackages (
    ps: with ps; [
      aiofiles
      aiohttp
      bottle
      eel # provided by the overlay in this repo's flake.nix
      gevent
      pydantic
      pywebview
      requests
      toml
      vdf
      binary-reader # provided by the overlay in this repo's flake.nix
      # GTK/WebKit backend so pywebview opens a real window instead of falling
      # back to the browser.
      pygobject3
      # tkinter powers the native folder/file pickers; without it the "Browse"
      # buttons silently no-op.
      tkinter
    ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "better-trove-tools";
  version = "2026.07.03";

  src = fetchFromGitHub {
    owner = "AallynReed";
    repo = "BetterTroveTools";
    tag = finalAttrs.version;
    # The only hash that still needs filling — it's a GitHub NAR hash, so use:
    #   nix run nixpkgs#nurl -- https://github.com/AallynReed/BetterTroveTools 2026.07.03
    # and paste the result here (replacing this whole `src` block is fine).
    hash = "sha256-P2ksCisDyUB0+ELYqEYFkqi/vs5rxO/I6J34aabHLQs=";
  };

  nativeBuildInputs = [
    wrapGAppsHook3
    gobject-introspection
    copyDesktopItems
  ];

  buildInputs = [
    gtk3
    webkitgtk_4_1
    # webkitgtk doesn't propagate libsoup's Soup-3.0 typelib, which pywebview's
    # GTK backend requires; without it the backend fails to import and pywebview
    # silently falls back to Qt (which has no working platform plugin → crash).
    libsoup_3
    glib-networking
  ] ++ gstPlugins;

  dontConfigure = true;
  dontBuild = true;

  # We build our own wrapper and feed it gappsWrapperArgs, so don't auto-wrap.
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    appdir="$out/share/better-trove-tools"
    mkdir -p "$appdir"
    cp -r . "$appdir/"
    # Drop build/CI/dev-only bits the Linux app never touches.
    rm -rf "$appdir"/{.git,.github,android,compile.py,capacitor.config.json} \
           "$appdir"/{package.json,package-lock.json,requirements*.txt,web-requirements.txt} \
           "$appdir"/{install-linux.sh,run.sh}

    # The app hardcodes web/favicon.ico as its pywebview window icon, but it's a
    # PNG-compressed .ico that gdk-pixbuf refuses ("Compressed icons are not
    # supported"), aborting window creation. GdkPixbuf sniffs format by content,
    # not extension, so drop the plain PNG in under the same filename.
    cp assets/icon.png "$appdir/web/favicon.ico"

    makeWrapper ${pythonEnv}/bin/python $out/bin/better-trove-tools \
      "''${gappsWrapperArgs[@]}" \
      --prefix GI_TYPELIB_PATH : "$GI_TYPELIB_PATH" \
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${lib.makeSearchPath "lib/gstreamer-1.0" gstPlugins}" \
      --set-default PYWEBVIEW_GUI gtk \
      --add-flags "$appdir/main.py" \
      --chdir "$appdir"

    install -Dm644 assets/icon.png \
      "$out/share/icons/hicolor/256x256/apps/better-trove-tools.png"

    runHook postInstall
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "better-trove-tools";
      desktopName = "Better Trove Tools";
      comment = "Desktop companion for Trove players, collectors, and modders";
      exec = "better-trove-tools";
      icon = "better-trove-tools";
      categories = [
        "Game"
        "Utility"
      ];
      startupWMClass = "Better Trove Tools";
    })
  ];

  meta = {
    description = "Offline-capable suite of utilities for players and modders of the game Trove";
    homepage = "https://github.com/AallynReed/BetterTroveTools";
    changelog = "https://github.com/AallynReed/BetterTroveTools/releases/tag/${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "better-trove-tools";
    platforms = lib.platforms.linux;
    maintainers = with lib.maintainers; [ ];
  };
})
