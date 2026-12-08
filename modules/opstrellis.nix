# OpsTrellis: system-wide voice dictation.
#
# Not in nixpkgs. Package the upstream Linux AppImage (built for Ubuntu).
# appimageTools.wrapType2 would relink it against Nix libraries and can break
# WebKit and the bundled speech libraries. APPIMAGE_EXTRACT_AND_RUN keeps the
# upstream binary and does not need FUSE.
#
# The in-app updater cannot replace a store path. Bump `version` and the
# hash here, then run home-manager switch.
# Upstream: https://github.com/mtr1920/opstrellis
{ pkgs, lib, ... }:

let
  version = "0.3.5";

  # 1Password owns Ctrl+Shift+Space. Super+X is free in i3 (Super+Z is i3's
  # focus child). Command mode is the same key plus Shift, also free in i3.
  # The app still tries Ctrl+Shift+Space as a fallback; that grab fails, and
  # 1Password keeps the key.
  dictateHotkey = "Super+X";
  commandHotkey = "Super+Shift+X";

  # Offline speech model for the built-in local provider. The app downloads
  # it on first use; this is the one picked in Settings → Transcription.
  localModel = "parakeet-unified-en";
  localSttEntry = {
    id = "local-default";
    provider = "local";
    model = localModel;
    baseUrl = null;
    region = null;
    streaming = false;
    enabled = true;
  };

  opstrellis = pkgs.stdenvNoCC.mkDerivation {
    pname = "opstrellis";
    inherit version;

    src = pkgs.fetchurl {
      url =
        "https://github.com/mtr1920/opstrellis/releases/download/v${version}/"
        + "opstrellis-linux-x86_64.AppImage";
      hash = "sha256-/Xz+ElilJf+eo3UbfpFVHYQuW6o5eUnw7mZL2kF6R00=";
    };

    dontUnpack = true;
    # The AppImage is an ELF with a squashfs payload. strip would corrupt it.
    dontStrip = true;

    nativeBuildInputs = [ pkgs.makeWrapper ];

    installPhase = ''
      runHook preInstall

      install -Dm755 "$src" "$out/libexec/OpsTrellis.AppImage"
      makeWrapper "$out/libexec/OpsTrellis.AppImage" "$out/bin/opstrellis" \
        --set APPIMAGE_EXTRACT_AND_RUN 1

      runHook postInstall
    '';

    meta = {
      description = "Voice dictation for every app";
      homepage = "https://github.com/mtr1920/opstrellis";
      license = lib.licenses.mit;
      mainProgram = "opstrellis";
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  home.packages = [ opstrellis ];

  xdg.desktopEntries.opstrellis = {
    name = "OpsTrellis";
    comment = "Voice dictation for every app";
    exec = lib.getExe opstrellis;
    icon = "audio-input-microphone";
    type = "Application";
    terminal = false;
    categories = [ "Office" ];
    settings.StartupWMClass = "opstrellis";
  };

  # The hotkey works only while the program runs. always = false so an i3
  # reload does not start a second copy.
  xsession.windowManager.i3.config.startup = [
    {
      command = lib.getExe opstrellis;
      always = false;
      notification = false;
    }
  ];

  # settings.json is app state. A store symlink would make saves fail, and the
  # next switch would then refuse to replace the file the app wrote. Merge the
  # hotkeys and the local model into the file instead, so Nix owns them and the
  # app keeps the other settings. A value changed in the app is reset on the
  # next switch.
  home.activation.opstrellisSettings = lib.hm.dag.entryAfter [ "installPackages" ] ''
    if [[ -v DRY_RUN ]]; then
      echo "Would set OpsTrellis shortcuts to ${dictateHotkey} and model to ${localModel}"
    else
      dataHome="''${XDG_DATA_HOME:-$HOME/.local/share}"
      settingsFile="$dataHome/app.opstrellis.desktop/settings.json"
      mkdir -p "$(dirname "$settingsFile")"
      chmod 700 "$(dirname "$settingsFile")"
      changed=0
      if [[ ! -e "$settingsFile" ]]; then
        ${pkgs.jq}/bin/jq -n \
          --arg dictate ${lib.escapeShellArg dictateHotkey} \
          --arg command ${lib.escapeShellArg commandHotkey} \
          --argjson stt ${lib.escapeShellArg (builtins.toJSON localSttEntry)} \
          '{hotkeys: {dictate: $dictate, command: $command, pasteLast: "Ctrl+Alt+V"},
            sttChain: [$stt]}' \
          > "$settingsFile"
        chmod 600 "$settingsFile"
        changed=1
      else
        current="$(${pkgs.jq}/bin/jq -r '"\(.hotkeys.dictate)|\(.hotkeys.command)|\(
          first(.sttChain[]? | select(.id == "local-default") | .model) // "")"' "$settingsFile")"
        if [[ "$current" != ${
          lib.escapeShellArg "${dictateHotkey}|${commandHotkey}|${localModel}"
        } ]]; then
          tmp="$(mktemp)"
          ${pkgs.jq}/bin/jq \
            --arg dictate ${lib.escapeShellArg dictateHotkey} \
            --arg command ${lib.escapeShellArg commandHotkey} \
            --argjson stt ${lib.escapeShellArg (builtins.toJSON localSttEntry)} \
            '.hotkeys.dictate = $dictate | .hotkeys.command = $command
             | .sttChain = ((.sttChain // [])
                 | if any(.[]; .id == "local-default")
                   then map(if .id == "local-default" then .model = $stt.model else . end)
                   else [$stt] + . end)' \
            "$settingsFile" > "$tmp"
          chmod 600 "$tmp"
          mv "$tmp" "$settingsFile"
          changed=1
        fi
      fi
      if [[ "$changed" == 1 && -n "''${DISPLAY:-}" ]]; then
        if ${pkgs.procps}/bin/pgrep -x opstrellis >/dev/null; then
          ${pkgs.procps}/bin/pkill -x opstrellis || true
          for _ in 1 2 3 4 5 6 7 8 9 10; do
            ${pkgs.procps}/bin/pgrep -x opstrellis >/dev/null || break
            sleep 0.2
          done
        fi
        nohup ${lib.getExe opstrellis} >/dev/null 2>&1 &
        disown || true
      fi
    fi
  '';
}
