# Personal scripts, installed onto PATH via `pkgs.writeShellApplication`.
#
# writeShellApplication runs shellcheck at build time and prepends each
# script's `runtimeInputs` to PATH, so its tools resolve from the Nix
# store. PATH is prepended (not replaced), so host-only tools like
# emacsclient, regolith-look, gnome-control-center and getent still work
# without being listed here.
#
# This installs the "package-like" scripts in ../bin — tools meant to be
# run from anywhere, like any other installed program. Repo tooling lives
# in ../ci and system-mutation installers in ../setup; neither is
# installed on PATH (see those dirs).
#
# Each script is declared explicitly below. Its body lives in ../bin and
# is read in with `builtins.readFile`. To add a script: drop the file in
# ../bin, `git add` it (flakes only see tracked files), and add one line
# here.
{ config, pkgs, lib, ... }:

let
  # Scripts carry their own `set -eo pipefail` and handle optional
  # positional args, so don't inject writeShellApplication's default
  # `nounset` (it would break scripts that reference an unset "$2").
  # `vars` fills `@name@` placeholders in the script with Nix values.
  mkScriptWith =
    name: runtimeInputs: vars:
    pkgs.writeShellApplication {
      inherit name runtimeInputs;
      bashOptions = [ ];
      text = lib.replaceStrings
        (map (n: "@${n}@") (lib.attrNames vars))
        (lib.attrValues vars)
        (builtins.readFile (../bin + "/${name}"));
    };
  mkScript = name: runtimeInputs: mkScriptWith name runtimeInputs { };
in
{
  options.my.dictate.cleanupModel = lib.mkOption {
    type = lib.types.str;
    example = "openai/gpt-5.4-mini";
    description = ''
      omo model (provider/model) that cleans up dictated text. Per host,
      because each host has different providers logged in to omo.
    '';
  };

  config = {
  # dictate's model: small beats large-v3-turbo on CPU, where the large model
  # takes about 80 s per clip. The q5_1 quantization keeps it at 190 MB.
  xdg.dataFile."whisper-cpp/ggml-small-q5_1.bin".source = pkgs.fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin";
    hash = "sha256-roXkqTXXpWe9EC/lWvwWu1lb22GOEbL8dZG8CBIEEbs=";
  };

  home.packages = with pkgs; [
    (mkScript "argocd-remove-deleted-app-hook-finalizers" [ kubectl jq gawk ])
    (mkScript "backup-home" [ gnutar gzip ])
    (mkScript "clone-gh" [ git gawk ])
    (mkScript "create-test-branch" [ git ])
    (mkScriptWith "dictate" [
      sox whisper-cpp-vulkan xdotool libnotify pulseaudio gawk gnused coreutils
      config.my.omo.package
    ] {
      cleanupModel = config.my.dictate.cleanupModel;
      zshHistory = config.programs.zsh.history.path;
    })
    (mkScript "fix-audio" [ pulseaudio gnugrep gawk ])
    (mkScript "kdebug2" [ kubectl openssl envsubst ])
    (mkScript "list-ingress-lb" [ kubectl jq util-linux coreutils ])
    (mkScript "run-pod" [ kubectl ])
    (mkScript "shot" [ maim xclip coreutils ])
    (mkScript "toggle-colors" [ glib ])
  ];
  };
}
