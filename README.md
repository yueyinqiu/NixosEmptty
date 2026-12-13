# NixosEmptty

NixOS module for [emptty](https://github.com/tvrzna/emptty) — a *dead simple* CLI display manager that runs directly on a TTY.

emptty is not a greeter for another login daemon: it does PAM authentication itself, then shows the session selector, then starts the Xorg/Wayland session. This module wires it into NixOS the same way `greetd` or `lemurs` are wired in.

## Why not greetd + a greeter?

The classic setup is `greetd` plus a greeter (tuigreet, noctalia, regreet …). That model has one structural limitation, which [bit a NixOS + home-manager user on the forum](https://discourse.nixos.org/t/noctalia-greeter-does-not-see-hm-declared-sessions/81768):

> The greeter runs **before** anyone is logged in, as a system user (`greeter`). It cannot read your `HOME`, so sessions declared per-user (home-manager WMs, self-built compositors) are invisible to it. Registering a WM then becomes a **system-level** decision — exactly the thing home-manager is supposed to avoid.

emptty inverts the order:

```
 TTY: hostname login: [lastuser]      ← PAM authentication first
      Password: ******
      ↓  (now running as *you*)
      Available desktops:             ← session selection under your own identity
      Select [0]:
      ↓
      Xorg / Wayland session
```

Because the selector runs *after* login, it reads whatever is in your `HOME`: `~/.config/emptty-custom-sessions/`, `~/.local/share/wayland-sessions/`, or the `~/.config/emptty` init file — no root, no `/usr/share/xsessions/`, nothing outside `~`.

## How it works

```
 systemd: display-manager job (this module)
   │  ExecStart = emptty -d, owns /dev/tty1
   ▼
 emptty (root): TTY login prompt
   │  PAM (`/etc/pam.d/emptty`: substack `login` + autoLogin grant)
   ▼
 session selector as the logged-in user
   │  scans NixOS sessionPaths + ~/.local/share + ~/.config/emptty-custom-sessions
   ▼
 Xorg (XORG_CMD from the store) / Wayland compositor
```

The module performs the usual NixOS display-manager handover on VT1 (fixed, like greetd and lemurs):

- sets `services.displayManager.enable` so `getty.target` stops pulling `autovt@tty1` in at boot,
- masks `autovt@tty1` and declares `Conflicts=` on it (`logind` spawns `autovt@ttyN` on VT switch, which would otherwise resurrect getty on the DM's VT),
- switches `systemd.defaultUnit` to `graphical.target` (via `services.displayManager.enable`, see below),
- builds `/etc/pam.d/emptty` as `substack`/`include` of NixOS's `login` PAM service (so it inherits whatever that gets — gnome-keyring etc.) plus, when `services.displayManager.autoLogin` is set, a `sufficient pam_succeed_if.so user = <user>` passwordless grant.

Everything else on the other VTs is untouched: `Ctrl+Alt+F2` and beyond keep their on-demand text login (spawned by `logind`), so a broken display manager can never lock you out.

NixOS-specific fixes applied on top of the upstream defaults: no `/usr/bin/Xorg` or `/usr/bin/xauth` exists here, so `XORG_CMD` points at the nixpkgs store and `xauth`, `mcookie` and `dbus-launch` are put on the daemon's `PATH`; the session directories point at the store path NixOS generates from `services.displayManager.sessionPackages`.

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

`services.greetd` (and any other display manager) must be disabled — the module asserts this for greetd. The `emptty` package itself comes from nixpkgs, so nothing needs to be built from source.

### Module options

Options under `services.displayManager.emptty`:

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `enable` | bool | `false` | Whether to run emptty as the display manager |
| `package` | package | `pkgs.emptty` | The emptty package to run |
| `settings` | attrs of bool/int/float/str/package | `{}` | `KEY=VALUE` lines in the config file passed via `-c` (must match what `lib.generators.toKeyValue` can render) |

`settings` defaults supplied by the module (all overridable, at `mkDefault` priority): `LANG`, `XORG_CMD`, `XORG_SESSIONS_PATH`, `WAYLAND_SESSIONS_PATH`, `LOGGING_FILE`. `TTY_NUMBER` and `AUTOLOGIN` are module-owned (fixed VT1 / the shared `autoLogin` option): a differing value is a merge error, `lib.mkForce` is the escape hatch. See the [upstream README](https://github.com/tvrzna/emptty#configuration) for every key.

## Registering sessions

**System-wide** — anything that adds to `services.displayManager.sessionPackages` (`programs.sway.enable`, `programs.niri.enable`, …) is picked up automatically via the NixOS-generated `xsessions/` and `wayland-sessions/` directories.

**Per user, no root involved** — any of these works:

```nix
# home-manager
home.file.".config/emptty-custom-sessions/niri.desktop".text = ''
  [Desktop Entry]
  Name=Niri
  Exec=niri-session
  Environment=wayland
'';
```

```sh
# or a handmade session file
mkdir -p ~/.config/emptty-custom-sessions/
# or drop a .desktop into ~/.local/share/wayland-sessions/
# or pin the session outright:
cat > ~/.config/emptty <<'EOF'
Exec=niri-session
Environment=wayland
EOF
```

`~/.config/emptty` can also be an executable script (a modern, Wayland-aware `.xinitrc`) that sets up the environment and `exec`s the WM. emptty also keeps the last used session per user in `~/.cache/emptty/last-session` and preselects it in the menu; setting

```
SELECT_LAST_USER=global
```

additionally remembers the last *user* (`/var/cache/emptty/lastuser`), so the login prompt shows `host login [you]:` and an empty Enter reuses it — the emptty counterpart of `tuigreet --remember`.

## Caveats

- **Sparse session environment.** emptty does *not* source `/etc/profile` or `~/.profile` by default, so the WM starts with a minimal environment. If you need a full `PATH`, make `~/.config/emptty` a script that sources what you need, or set `LoginShell=/run/current-system/sw/bin/bash --login` in it.
- Automatic login uses the shared NixOS option: `services.displayManager.autoLogin = { enable = true; user = "you"; }`. The module then adds a `sufficient pam_succeed_if.so user = you` rule to the PAM service (in place of upstream's `ingroup nopasswdlogin`) and derives `AUTOLOGIN`/`DEFAULT_USER` in the conf — `AUTOLOGIN` is always module-owned (a differing value is a merge error), while `DEFAULT_USER`/`AUTOLOGIN_SESSION` stay free for upstream's standalone semantics while autoLogin is off (pin the login user, still password-protected).
- **`XINITRC_LAUNCH`** users: emptty can run `~/.xinitrc` for Xorg sessions — see the upstream `SAMPLES.md`.

## Locked out? (you're not)

emptty own only its single VT. If it crashes or the configuration is wrong: `Ctrl+Alt+F2` is an ordinary text login (logind's `autovt`), `sshd` is unaffected, and the bootloader still offers the previous generations. To try the module risk-free before committing:

```sh
nixos-rebuild build-vm --flake .#your-host   # boot the whole config in QEMU first
# or
nixos-rebuild test --flake .#your-host       # activate now, revert on reboot
```

## Development

```sh
cd test
nix flake check        # builds and runs the NixOS VM test
```

The VM test covers the generated config file, the PAM service, the getty handover (`autovt@tty1` masked, `display-manager.service` free), and the daemon's log output. It does not exercise the interactive login flow — do that in the `build-vm` above.

## License

[MIT](LICENSE)

---

All documentation, option description fields, and tests in this repository are AI-generated.
