# Doriterm: your devices, one terminal (encrypted remote terminal workspace).
#
# Two pieces are needed: the desktop client (upstream Linux AppImage), and
# herdr-core (`hc`), the terminal runtime the client and its host drive.
# Neither is in nixpkgs. As with OpsTrellis, appimageTools.wrapType2 would
# relink the AppImage against Nix libraries; keep the upstream binary with
# APPIMAGE_EXTRACT_AND_RUN and no FUSE dependency.
#
# The in-app updater cannot replace a store path. Bump `version` and `hash`
# here, then run home-manager switch.
# Upstream: https://github.com/sisyphuslabs/doriterm
{ pkgs, lib, ... }:

let
  version = "0.1.49";

  # Doriterm needs hc >= 0.1.17 and brings itself up to 0.1.22 when it finds
  # an older one. nixpkgs carries 0.1.20, so a host would write its own copy
  # into ~/.local/bin and leave Nix behind. Pin the release Doriterm's signed
  # mirror recommends instead; that keeps the app from self-updating.
  # Manifest: https://get.doriterm.com/core/latest.json
  herdrCoreVersion = "0.1.22";

  herdrCore = pkgs.stdenvNoCC.mkDerivation {
    pname = "herdr-core";
    version = herdrCoreVersion;

    src = pkgs.fetchurl {
      url =
        "https://get.doriterm.com/core/${herdrCoreVersion}/"
        + "herdr-core-linux-x86_64.tar.gz";
      hash = "sha256-MFTsOZLOgMVxXXIcqp3O+mBWch0V3BE/R1CvznY7pd8=";
    };

    # The tarball has no top-level directory.
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      # The binary is a static-pie ELF; upstream exposes it as `hc` too.
      install -Dm755 herdr-core "$out/bin/herdr-core"
      ln -s herdr-core "$out/bin/hc"

      runHook postInstall
    '';

    meta = {
      description = "Persistent terminal and coding agent backend for Herdr";
      homepage = "https://github.com/herdrdev/herdr-core";
      license = lib.licenses.asl20;
      mainProgram = "hc";
      platforms = [ "x86_64-linux" ];
    };
  };

  doriterm = pkgs.stdenvNoCC.mkDerivation {
    pname = "doriterm";
    inherit version;

    src = pkgs.fetchurl {
      url =
        "https://github.com/sisyphuslabs/doriterm/releases/download/v${version}/"
        + "Doriterm-${version}-x86_64.AppImage";
      hash = "sha256-nq1jv13Nvf2ZIfXawO+Q/ja/AC1dPGdUu2RyAJ9wVqc=";
    };

    dontUnpack = true;
    # The AppImage is an ELF with a squashfs payload. strip would corrupt it.
    dontStrip = true;

    nativeBuildInputs = [ pkgs.makeWrapper ];

    installPhase = ''
      runHook preInstall

      install -Dm755 "$src" "$out/libexec/Doriterm.AppImage"
      makeWrapper "$out/libexec/Doriterm.AppImage" "$out/bin/doriterm" \
        --set APPIMAGE_EXTRACT_AND_RUN 1 \
        --add-flags --no-sandbox

      # Pull the bundled icon out of the AppImage rather than redrawing it.
      cp "$src" "$TMPDIR/Doriterm.AppImage"
      chmod +x "$TMPDIR/Doriterm.AppImage"
      ( cd "$TMPDIR" && ./Doriterm.AppImage --appimage-extract \
          'usr/share/icons/hicolor/512x512/apps/Doriterm.png' >/dev/null )
      install -Dm644 "$TMPDIR/squashfs-root/usr/share/icons/hicolor/512x512/apps/Doriterm.png" \
        "$out/share/icons/hicolor/512x512/apps/doriterm.png"

      runHook postInstall
    '';

    meta = {
      description = "Encrypted remote terminal workspace for your own machines";
      homepage = "https://github.com/sisyphuslabs/doriterm";
      license = lib.licenses.agpl3Only;
      mainProgram = "doriterm";
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  home.packages = [ doriterm herdrCore ];

  xdg.desktopEntries.doriterm = {
    name = "Doriterm";
    comment = "Doriterm desktop shell";
    exec = "${lib.getExe doriterm} %U";
    icon = "doriterm";
    type = "Application";
    terminal = false;
    categories = [ "Development" ];
    mimeType = [ "x-scheme-handler/doriface" ];
    settings.StartupWMClass = "Doriterm";
  };

  # Upstream registers doriface:// links so the app can open its own URLs.
  xdg.mimeApps.defaultApplications."x-scheme-handler/doriface" = "doriterm.desktop";
}
