# NixOS module for Prizrak-Box.
#
# The upstream Linux packages register their TUN helper from a post-install
# hook (`px-service -install`, which writes /etc/systemd/system). On NixOS /etc
# is a symlink into the immutable store, so that hook cannot work: the unit has
# to be declared here instead. Everything else the packages do — the desktop
# entry, the icon, the polkit actions, the prizrak-box:// handler — comes with
# the package itself once it is on environment.systemPackages.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.prizrak-box;
in
{
  options.programs.prizrak-box = {
    enable = lib.mkEnableOption "Prizrak-Box, a Mihomo (Clash.Meta) proxy client";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.prizrak-box;
      defaultText = lib.literalExpression "pkgs.prizrak-box";
      description = "The Prizrak-Box package to use.";
    };

    tunService.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Declare the privileged TUN helper as a systemd service.

        TUN mode routes all traffic through the proxy, which needs a helper
        running as root. Upstream installs it with `px-service -install`;
        that writes to /etc and cannot work on NixOS, so the unit is declared
        here instead. Without it the application still runs, but its
        "Install Service" button reports an error and TUN stays unavailable.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # The desktop entry advertises MimeType=x-scheme-handler/prizrak-box for
    # the provider one-click links; make it the handler for them.
    xdg.mime.defaultApplications."x-scheme-handler/prizrak-box" = "com.legiz-ru.prizrak-box.desktop";

    assertions = [
      {
        assertion = !cfg.tunService.enable || config.security.polkit.enable;
        message = ''
          programs.prizrak-box.tunService.enable needs polkit: Prizrak-Box
          elevates with pkexec, and the package ships polkit actions for it.
          Enable security.polkit.enable or set
          programs.prizrak-box.tunService.enable = false.
        '';
      }
    ];

    # Reproduces the unit `px-service -install` writes (verified against the
    # shipped px-service binary: main.getSystemdUnitContent), with ExecStart
    # pointed at the store path. The service name is not cosmetic — the GUI
    # polls `systemctl is-active/is-enabled PrizrakBoxService.service` to
    # decide whether TUN is usable.
    systemd.services.PrizrakBoxService = lib.mkIf cfg.tunService.enable {
      description = "Prizrak Box TUN Service";
      documentation = [ "https://docs.prizrak.app/" ];

      after = [ "network.target" ];
      wantedBy = [ "multi-user.target" ];

      environment.GODEBUG = "";

      serviceConfig = {
        Type = "simple";
        ExecStart = "${cfg.package}/lib/prizrak-box/px-service";
        Restart = "on-failure";
        RestartSec = "5s";

        # The IPC socket lives here (/run/prizrak-box/service.sock) and systemd
        # recreates the directory on every start.
        RuntimeDirectory = "prizrak-box";
        RuntimeDirectoryMode = "0755";

        UMask = "0022";
        StandardOutput = "journal";
        StandardError = "journal";
        SyslogIdentifier = "prizrak-box";

        # What the helper needs: create the TUN device and configure it
        # (NET_ADMIN), open raw sockets for the core's ICMP handling
        # (NET_RAW), bind low ports (NET_BIND_SERVICE), read/write the user's
        # profile directory as root (DAC_READ_SEARCH, DAC_OVERRIDE, CHOWN,
        # FOWNER) and keep the socket owned by the invoking user
        # (SYS_PTRACE is upstream's, for the per-process traffic view).
        AmbientCapabilities = [
          "CAP_NET_ADMIN"
          "CAP_NET_RAW"
          "CAP_NET_BIND_SERVICE"
          "CAP_DAC_READ_SEARCH"
          "CAP_DAC_OVERRIDE"
          "CAP_CHOWN"
          "CAP_FOWNER"
          "CAP_SYS_PTRACE"
        ];
        CapabilityBoundingSet = [
          "CAP_NET_ADMIN"
          "CAP_NET_RAW"
          "CAP_NET_BIND_SERVICE"
          "CAP_DAC_READ_SEARCH"
          "CAP_DAC_OVERRIDE"
          "CAP_CHOWN"
          "CAP_FOWNER"
          "CAP_SYS_PTRACE"
        ];
      };
    };
  };
}
