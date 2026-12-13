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

  # /etc/emptty/conf is a KEY=VALUE env-style file; toKeyValue renders each
  # line with a trailing newline (including the last) and turns booleans into
  # the "true"/"false" emptty parses. The file lives in the store and is handed
  # to the daemon with `-c` — the same greetd/lemurs do.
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
        && !(config.services.displayManager.ly.enable or false)
        && !(config.services.displayManager.lemurs.enable or false)
        && !(config.services.displayManager.noctalia-greeter.enable or false)
        && !(config.services.displayManager.regreet.enable or false);
      message = "another display manager is enabled: emptty takes over the same job and the same VT.";
    }
  ];

  # The NixOS-wide "a display manager exists" flag, set hard: it drives the
  # tty1 handover in getty.nix and graphical-desktop.nix (which switches
  # systemd.defaultUnit to graphical.target), both of which emptty depends on.
  services.displayManager.enable = true;

  services.displayManager.emptty.settings =
    {
      # Module-owned keys, defined at normal priority the lemurs way: a differing
      # value in the user's `settings` is a NixOS merge error (which points here),
      # and `lib.mkForce` remains the documented escape hatch.
      TTY_NUMBER = 1; # module-owned: the unit's fixed TTYPath, the masked autovt@tty1, the log file name
      # AUTOLOGIN is always defined (false when disabled): setting it without
      # the shared option would put emptty into an autologin attempt its PAM
      # service doesn't grant — a silent dead end, so it stays guarded.
      AUTOLOGIN = autoLogin.enable;
    }
    // lib.optionalAttrs autoLogin.enable {
      # Defined only while autoLogin is on, so they collide with user overrides
      # here (the shared option is the way in). While off, DEFAULT_USER and
      # AUTOLOGIN_SESSION stay free for upstream's standalone semantics
      # (pin the login user, still password-protected) and default to unset.
      DEFAULT_USER = autoLogin.user;
      AUTOLOGIN_SESSION = lib.optionalString (dmcfg.sessionData.autologinSession != null) "${dmcfg.sessionData.autologinSession}.desktop";
    }
    // {
      # Overridable defaults, at mkDefault priority.
      LANG = lib.mkDefault config.i18n.defaultLocale;

      # There is no /usr/bin/Xorg (nor /usr/bin/xauth, /usr/bin/mcookie) on NixOS —
      # the store paths must be handed to emptty explicitly.
      XORG_CMD = lib.mkDefault "${lib.getBin pkgs.xorg-server}/bin/Xorg";

      # Prepend the xsessions/wayland-sessions NixOS generates from
      # services.displayManager.sessionPackages (programs.sway.enable etc.).
      XORG_SESSIONS_PATH = lib.mkDefault "${desktops}/share/xsessions/";
      WAYLAND_SESSIONS_PATH = lib.mkDefault "${desktops}/share/wayland-sessions/";

      LOGGING_FILE = lib.mkDefault "/var/log/emptty/1.log";
    };

  environment.systemPackages = [ cfg.package ];

  security.pam.services.emptty = {
    # Mirror NixOS's `login` service — the greetd/sddm/lightDM approach: a DM
    # login is a console login. auth/password run it as a `substack` so a
    # failed attempt doesn't abort the stack (the login prompt can loop);
    # account/session `include` it so failures propagate. Whatever other
    # modules attach to `login` (gnome-keyring, oo7, motd via users.motd, …)
    # is inherited.
    useDefaultRules = false;
    rules = {
      auth = utils.pam.autoOrderRules (
        lib.optional autoLogin.enable {
          # `sufficient` grants passwordless login for the single configured
          # user — the NixOS-idiomatic stand-in for upstream's
          # `pam_succeed_if user ingroup nopasswdlogin`, which would need a
          # group and would bless the interactive path for all its members.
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
    # logind spawns autovt@ttyN on VT switch on demand; without this, switching
    # away and back would let getty reclaim our VT and evict emptty.
    services."autovt@tty1".enable = false;

    services.emptty = {
      description = "emptty display manager";
      wantedBy = [ "graphical.target" ];
      after = [
        # `After` mirrors `conflicts` so systemd's replacement semantics kick in:
        # getty@tty1 is fully stopped before we open the tty.
        "getty@tty1.service"
        "autovt@tty1.service"
        "systemd-logind.service"
        "systemd-user-sessions.service"
        # Pure `After` on a unit that isn't there is ignored, so this is unconditional
        # (the greetd/lemurs/ly convention — TTY DMs wait for the boot splash).
        "plymouth-quit-wait.service"
      ];
      wants = [ "systemd-user-sessions.service" ];
      conflicts = [
        "getty@tty1.service"
        "autovt@tty1.service"
      ];

      # emptty execs these by PATH lookup (with /usr/bin fallbacks that do not
      # exist on NixOS), so the daemon must find them.
      path = [
        pkgs.xauth # xauth
        pkgs.util-linux # mcookie
        pkgs.dbus # dbus-launch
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
        KillMode = "process"; # from upstream res/systemd-service: keep the session out of the kill scope
        IgnoreSIGPIPE = false;
        SendSIGHUP = true;
      };

      # Don't kill a logged-in session on `nixos-rebuild switch`.
      restartIfChanged = false;
      startLimitIntervalSec = 30;
      startLimitBurst = 3;
    };
  };
}
