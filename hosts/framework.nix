# Machine-specific configuration for framework
_:

let
  # Monitor configuration for framework
  internalMonitor = "eDP-1";
  externalMonitor = "DisplayPort-1-0";
in
{
  imports = [ ../common.nix ];

  # Autorandr profiles for display configuration
  # To capture fingerprints for auto-detection, run:
  #   autorandr --save undocked  (when only internal monitor is connected)
  #   autorandr --save docked    (when both monitors are connected)
  programs.autorandr = {
    enable = true;
    profiles = {
      undocked = {
        fingerprint = {
          "${internalMonitor}" = "00ffffffffffff0009e5c90b0000000030200104a5221678033d35ae5043b1250e505400000001010101010101010101010101010101347000a0a040a0603020f60c59d71000001a000000000000000000000000000000000000000000fe00424f452043510a202020202020000000fe004e4531363051444d2d4e5a360a010a70207902002200147f0d0c85ff099f002f001f003f069f003e0005002500097f0d0c7f0d0c3ca580810013721a000003c13ca500006a426a42a5002faa0c21011d770d6a08000a400688e1aa503d24b151d20e023554b05cb05ccc3412782600090200000000001000000000000000000000000000000000000000000000f790";
        };
        config = {
          "${internalMonitor}" = {
            enable = true;
            primary = true;
            position = "0x0";
            mode = "1920x1200";
          };
        };
      };
      docked = {
        fingerprint = {
          "${internalMonitor}" = "00ffffffffffff0009e5c90b0000000030200104a5221678033d35ae5043b1250e505400000001010101010101010101010101010101347000a0a040a0603020f60c59d71000001a000000000000000000000000000000000000000000fe00424f452043510a202020202020000000fe004e4531363051444d2d4e5a360a010a70207902002200147f0d0c85ff099f002f001f003f069f003e0005002500097f0d0c7f0d0c3ca580810013721a000003c13ca500006a426a42a5002faa0c21011d770d6a08000a400688e1aa503d24b151d20e023554b05cb05ccc3412782600090200000000001000000000000000000000000000000000000000000000f790";
          "${externalMonitor}" = "00ffffffffffff000469a327ae3001000b1b0104a53c22783aa595aa544fa1260a5054b7ef00d1c0b300950081808140810081c0714f565e00a0a0a029503020350055502100001a000000ff0048334c4d54463037373939380a000000fd00184c18631e04110140f838f03c000000fc00415355532050423237380a2020015e020322714f0102031112130414051f900e0f1d1e2309170783010000656e0c0010008c0ad08a20e02d10103e9600555021000018011d007251d01e206e28550055502100001e011d00bc52d01e20b828554055502100001e8c0ad090204031200c40550055502100001800000000000000000000000000000000000000000096";
        };
        config = {
          "${internalMonitor}" = {
            enable = true;
            primary = true;
            position = "2560x0";
            mode = "1920x1200";
          };
          "${externalMonitor}" = {
            enable = true;
            primary = false;
            position = "0x0";
            mode = "2560x1440";
          };
        };
      };
    };
  };

  # Workspaces 1-4 land on the internal screen, 5-10 on the external.
  # Rendering is centralized in ../lib/i3-workspaces.nix; see i3.nix for
  # the option declaration and the extraConfig that consumes it.
  my.monitors = {
    internal = internalMonitor;
    external = externalMonitor;
  };

  # Framework has a single battery named BAT1
  my.batteries = [ "BAT1" ];
  my.batteryAdapter = "ACAD";

  xsession.windowManager.i3.extraConfig = ''
    # System polkit agent for fingerprint reader. MUST use the system
    # path (not pkgs.polkit_gnome) because the fingerprint device and
    # PAM stack are configured to authenticate via /usr/lib/policykit-1-gnome/.
    exec --no-startup-id /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1
  '';

  # Machine-specific oh-my-openagent config
  xdg.configFile."opencode/oh-my-openagent.json".source = ../modules/ai-tools/oh-my-openagent-framework.json;

  # Machine-specific omo config
  my.omo.configFile = ../modules/ai-tools/omo-framework.jsonc;

  # Anthropic is the only provider omo is logged in to here (as
  # anthropic-subscription, not anthropic); Haiku answers in ~2 s.
  my.dictate.cleanupModel = "anthropic-subscription/claude-haiku-5-5";

  # Atlassian Jira MCP server (OAuth-based, via mcp.atlassian.com)
  programs.opencode.settings.mcp.atlassian = {
    type = "remote";
    url = "https://mcp.atlassian.com/v1/mcp";
    oauth = {};
  };

  # Slack MCP server (OAuth-based, via mcp.slack.com). First use triggers a
  # browser OAuth flow; approve the workspace + scopes there. Grants read/post
  # tools (list channels, read history, post messages) to opencode agents.
  #
  # Two Slack-specific quirks we work around here:
  #  1. Slack's MCP does NOT support dynamic client registration (RFC 7591),
  #     so an empty `oauth = {}` fails with "Incompatible auth server". We must
  #     pass a pre-registered clientId. We reuse Slack's official Claude-plugin
  #     client (public app credential from ~/.claude/plugins/.../slack/.mcp.json).
  #  2. Slack exact-matches the redirect_uri. That client is registered ONLY for
  #     `http://localhost:3118/callback` (Claude Code's convention). opencode's
  #     `callbackPort` shorthand would instead build
  #     `http://127.0.0.1:3118/mcp/oauth/callback` (wrong host AND path), which
  #     Slack rejects with "redirect_uri did not match any configured URIs".
  #     So we set the full `redirectUri` explicitly to match Slack's allowlist.
  programs.opencode.settings.mcp.slack = {
    type = "remote";
    url = "https://mcp.slack.com/mcp";
    oauth = {
      clientId = "1601185624273.8899143856786";
      redirectUri = "http://localhost:3118/callback";
    };
  };

  # gh-jira config. Framework-only because it carries the work Jira site and
  # the grnhse repo-to-project mapping.
  xdg.configFile."gh-jira/config.yaml".source = ../modules/gh-jira/config.yaml;
}
