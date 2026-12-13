{
  lib,
  pkgs,
}:
{
  options.services.displayManager.emptty = {
    enable = lib.mkEnableOption "" // {
      description = ''
        Whether to enable emptty, a dead simple CLI display manager on TTY.

        Unlike a greetd greeter, emptty authenticates first and shows the session
        selector afterwards, so it can pick up sessions declared per-user
        (e.g. by home-manager).

        ::: {.note}
        emptty is a standalone display manager: disable `services.greetd` (and
        any other display manager) before enabling it.
        :::

        ::: {.note}
        The session environment is sparse by default — emptty does not source
        `/etc/profile`. If your WM needs a full `PATH`, see `~/.config/emptty`
        in the upstream `SAMPLES.md`.
        :::
      '';
    };

    package = lib.mkPackageOption pkgs "emptty" { };

    settings = lib.mkOption {
      # Mirrors exactly what lib.generators.mkValueStringDefault can render
      # (and lib.generators.toKeyValue serializes): bool/int/float/str/package.
      # `null` is excluded because it would serialize to the literal "null";
      # paths are excluded because `"${path}"` interpolation is the better
      # spelling for files.
      type = lib.types.attrsOf (
        lib.types.oneOf [
          lib.types.bool
          lib.types.int
          lib.types.float
          lib.types.str
          lib.types.package
        ]
      );
      default = { };
      example = {
        SELECT_LAST_USER = "global";
        FG_COLOR = "LIGHT_BLACK";
        BG_COLOR = "BLACK";
      };
      description = ''
        Options written verbatim into the config file passed to emptty via
        `-c` (a store path), as `KEY=VALUE` lines. See the [upstream configuration reference](https://github.com/tvrzna/emptty#configuration)
        for all keys. Module defaults (`LANG`, the NixOS session paths, …) are
        applied at `lib.mkDefault` priority and can be overridden
        here.

        `TTY_NUMBER` and `AUTOLOGIN` are always defined by the
        module (fixed VT1 / `services.displayManager.autoLogin`): a differing
        value here is a merge error, `lib.mkForce` is the escape hatch.
        `DEFAULT_USER` and `AUTOLOGIN_SESSION` are additionally defined while
        autoLogin is on; while off they keep upstream's standalone semantics
        (pin the login user, still password-protected).
      '';
    };
  };
}
