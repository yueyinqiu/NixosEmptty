# NixosEmptty

NixOS module for [emptty](https://github.com/tvrzna/emptty), a dead simple CLI display manager on TTY.

## Installation

Add the module as a flake input and enable it:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    emptty.url = "github:yueyinqiu/NixosEmptty";
  };

  outputs =
    { nixpkgs, emptty, ... }:
    {
      nixosConfigurations.your-host = nixpkgs.lib.nixosSystem {
        modules = [
          emptty.nixosModules.emptty
          {
            services.displayManager.emptty.enable = true;
          }
        ];
      };
    };
}
```

`services.greetd` (and any other display manager) must be disabled — the module asserts this. Nothing else is needed to try it: the other VTs keep their text login (`Ctrl+Alt+F2`), and `nixos-rebuild build-vm --flake .#your-host` boots the whole config in QEMU first.

### Module options

Options under `services.displayManager.emptty`:

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `enable` | bool | `false` | Run emptty as the display manager |
| `package` | package | `pkgs.emptty` | The emptty package to run |
| `settings` | attrs of bool/int/float/str/package | `{}` | `KEY=VALUE` options written to the config file passed via `-c` (see the [upstream reference](https://github.com/tvrzna/emptty#configuration) for every key) |

`settings` carries the module's defaults at `mkDefault` priority (`LANG`, `XORG_CMD`, the NixOS session paths, and `DBUS_LAUNCH=false` — everyone uses the systemd user bus at `$XDG_RUNTIME_DIR/bus` instead of a `dbus-launch` bus). `TTY_NUMBER` and `AUTOLOGIN` are always module-owned (fixed VT1 / the shared autoLogin option): a differing value is a merge error, `lib.mkForce` is the escape hatch. `DEFAULT_USER` and `AUTOLOGIN_SESSION` are additionally defined while autoLogin is on; while off they keep upstream's standalone semantics.

## Usage

### X11 sessions

The X server is started by the emptty daemon itself, like `ly` and `lemurs` do, via `XORG_CMD` (defaults to the nixpkgs `xorg-server` `X`). The daemon's `PATH` carries the system profile, so `Exec` names from the generated session `.desktop` files resolve. Two upstream-shape limits apply: session scripts run directly (no `xsession-wrapper` pass, so `~/.xprofile` is not sourced — emptty has no session-wrapper knob), and custom session files must declare `Environment=xorg|wayland` themselves (`DEFAULT_ENV` fills in for undeclared entries; there is no text session type).

Automatic login goes through the shared NixOS option:

```nix
services.displayManager.autoLogin = {
  enable = true;
  user = "you";
};
```

Sessions registered at the system level (`programs.sway.enable`, `programs.niri.enable`, …) show up in the selector automatically. For everything else — per-user sessions, the `~/.config/emptty` init file, colors, motd — see the [upstream documentation](https://github.com/tvrzna/emptty#configuration); those are emptty features, this module only wires them into NixOS.

## Development

```sh
cd test
nix flake check
```

## License

[MIT](LICENSE)

---

All documentation, option description fields, and tests in this repository are AI-generated.
