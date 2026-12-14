{ pkgs, module }:
pkgs.testers.runNixOSTest {
  name = "odyssey-usb-access";
  nodes.machine = { pkgs, ... }: {
    imports = [ module ];
    services.odyssey = {
      enable = true;
      package = pkgs.hello;
    };
    users.users.operator.isNormalUser = true;
    users.users.other.isNormalUser = true;
    services.getty.autologinUser = "operator";
    environment.systemPackages = [ pkgs.usbutils ];
  };
  testScript = ''
    machine.wait_for_unit("multi-user.target")
    machine.wait_until_succeeds("loginctl show-seat seat0 -p ActiveSession | grep -E 'ActiveSession=.+'", timeout=30)
    machine.succeed("modprobe dummy_hcd")
    for product in ("5210", "5220", "5211", "5221", "ffff"):
        machine.succeed(f"modprobe g_zero idVendor=0x1915 idProduct=0x{product}")
        find = f"lsusb -d 1915:{product}"
        machine.wait_until_succeeds(find)
        machine.succeed("udevadm settle")
        fields = machine.succeed(find).split()
        node = f"/dev/bus/usb/{fields[1]}/{fields[3].rstrip(':')}"
        check = machine.fail if product == "ffff" else machine.succeed
        check(f"su -s /bin/sh operator -c 'exec 3<>{node}'")
        machine.fail(f"su -s /bin/sh other -c 'exec 3<>{node}'")
        machine.succeed("modprobe -r g_zero")
  '';
}
