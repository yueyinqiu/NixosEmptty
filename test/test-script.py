from datetime import timedelta

start_all()

machine.wait_for_unit("emptty.service", timeout=120)
machine.wait_for_unit("multi-user.target", timeout=120)
machine.wait_until_succeeds("pgrep -x emptty", timeout=timedelta(seconds=60))

pid = machine.succeed("pgrep -x emptty").strip()

tty_path = machine.succeed("systemctl show -p TTYPath --value emptty").strip()
assert tty_path == "/dev/tty1", f"TTYPath = {tty_path!r}, want /dev/tty1"

unit = machine.succeed("systemctl cat emptty")
assert "Conflicts=getty@tty1.service autovt@tty1.service" in unit, unit
assert "After=getty@tty1.service autovt@tty1.service systemd-logind.service systemd-user-sessions.service plymouth-quit-wait.service" in unit, unit
assert machine.succeed(f"readlink /proc/{pid}/exe").strip().endswith(
    "/bin/emptty"
), f"exe = {machine.succeed(f'readlink /proc/{pid}/exe')!r}"
assert machine.succeed(f"readlink /proc/{pid}/fd/0").strip() == "/dev/tty1"

import re

m = re.search(r"-c (/nix/store/\S+)", unit)
assert m, f"no -c store path in unit:\n{unit}"
conf = machine.succeed(f"cat {m.group(1)}")
assert "TTY_NUMBER=1\n" in conf, conf
assert "SWITCH_TTY" not in conf, conf
assert "XORG_CMD=/nix/store/" in conf and "/bin/Xorg" in conf, conf
assert "XORG_SESSIONS_PATH=/nix/store/" in conf, conf
assert "WAYLAND_SESSIONS_PATH=/nix/store/" in conf, conf
assert "FG_COLOR=LIGHT_BLACK\n" in conf, conf
assert "VERTICAL_SELECTION=true\n" in conf, conf
assert "INDENT_SELECTION=4\n" in conf, conf
assert "AUTOLOGIN=true\n" in conf, conf
assert "DEFAULT_USER=alice\n" in conf, conf

pam = machine.succeed("cat /etc/pam.d/emptty")
assert "substack" in pam and "include" in pam, pam
generated = pam.splitlines()
succeed_if_line = [l for l in generated if "succeed_if" in l]
assert succeed_if_line, pam
assert "sufficient" in succeed_if_line[0], pam
assert "user = alice" in succeed_if_line[0].replace(" ", " "), succeed_if_line[0]
assert any("account include login" in l for l in generated), pam
assert any("session include login" in l for l in generated), pam
assert any("password substack login" in l for l in generated), pam

machine.fail("systemctl is-active autovt@tty1.service")
(status, out) = machine.execute("systemctl is-enabled autovt@tty1.service")
assert out.strip() == "masked", f"is-enabled autovt@tty1 = {out!r} (status {status})"

machine.fail("systemctl is-active display-manager.service")

machine.succeed("test -f /var/log/emptty/1.log")
