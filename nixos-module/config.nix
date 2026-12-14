{
  config,
  lib,
  pkgs,
  utils,
}:
let
  cfg = config.services.displayManager.emptty;
  dmcfg = config.services.displayManager;
  autoLogin = dmcfg.autoLogin;
  desktops = dmcfg.sessionData.desktops;

  confFile = pkgs.writeText "emptty-conf" confText;
  confText = lib.generators.toKeyValue { } cfg.settings;
in
{
  assertions = [
    {
      assertion =
        !(config.services.greetd.enable or false)
        && !(config.services.displayManager.sddm.enable or false)
        && !(config.services.displayManager.gdm.enable or false)
        && !(config.services.xserver.displayManager.lightdm.enable or false)
        && !(config.services.displayManager.ly.enable or false)
        && !(config.services.displayManager.lemurs.enable or false)
        && !(config.services.displayManager.noctalia-greeter.enable or false)
        && !(config.services.displayManager.regreet.enable or false)
        && !(config.services.displayManager.cosmic-greeter.enable or false)
        && !(config.services.displayManager.phrog.enable or false)
        && !(config.services.displayManager.airlock.enable or false)
        && !(config.services.displayManager.dux-greeter.enable or false)
        && !(config.services.displayManager.plasma-login-manager.enable or false);
      message = "another display manager is enabled: emptty takes over the same job and the same VT.";
    }
  ];

  services.displayManager.enable = true;

  services.displayManager.emptty.settings =
    {
      TTY_NUMBER = 1;
      AUTOLOGIN = autoLogin.enable;
    }
    // lib.optionalAttrs autoLogin.enable {
      DEFAULT_USER = autoLogin.user;
      AUTOLOGIN_SESSION = lib.optionalString (dmcfg.sessionData.autologinSession != null) "${dmcfg.sessionData.autologinSession}.desktop";
    }
    // {
      LANG = lib.mkDefault config.i18n.defaultLocale;
      DBUS_LAUNCH = lib.mkDefault false;
      XORG_CMD = lib.mkDefault "${lib.getBin pkgs.xorg-server}/bin/X";
      XORG_SESSIONS_PATH = lib.mkDefault "${desktops}/share/xsessions/";
      WAYLAND_SESSIONS_PATH = lib.mkDefault "${desktops}/share/wayland-sessions/";
    };

  environment.systemPackages = [ cfg.package ];

  security.pam.services.emptty = {
    useDefaultRules = false;
    rules = {
      auth = utils.pam.autoOrderRules (
        lib.optional autoLogin.enable {
          name = "emptty-autologin-user";
          control = "sufficient";
          modulePath = "${config.security.pam.package}/lib/security/pam_succeed_if.so";
          args = [
            "user"
            "="
            autoLogin.user
          ];
        }
        ++ [
          {
            name = "login";
            control = "substack";
            modulePath = "login";
          }
        ]
      );
      account = utils.pam.autoOrderRules [
        {
          name = "login";
          control = "include";
          modulePath = "login";
        }
      ];
      password = utils.pam.autoOrderRules [
        {
          name = "login";
          control = "substack";
          modulePath = "login";
        }
      ];
      session = utils.pam.autoOrderRules [
        {
          name = "login";
          control = "include";
          modulePath = "login";
        }
      ];
    };
  };

  systemd = {
    services."autovt@tty1".enable = false;

    services.emptty = {
      description = "emptty display manager";
      wantedBy = [ "graphical.target" ];
      after = [
        "getty@tty1.service"
        "autovt@tty1.service"
        "systemd-logind.service"
        "systemd-user-sessions.service"
        "plymouth-quit-wait.service"
      ];
      wants = [ "systemd-user-sessions.service" ];
      conflicts = [
        "getty@tty1.service"
        "autovt@tty1.service"
      ];

      path = [
        "/run/current-system/sw/bin"
        pkgs.xauth
        pkgs.dbus
      ];

      serviceConfig = {
        Type = "idle";
        ExecStart = "${lib.getExe cfg.package} -d -c ${confFile}";
        StandardInput = "tty";
        TTYPath = "/dev/tty1";
        TTYReset = true;
        TTYVHangup = true;
        TTYVTDisallocate = true;
        Restart = "always";
        RestartSec = "200ms";
        KillMode = "process";
        IgnoreSIGPIPE = false;
        SendSIGHUP = true;
      };

      restartIfChanged = false;
      startLimitIntervalSec = 30;
      startLimitBurst = 3;
    };
  };
}
