{ defaultPackage }:
{ config, lib, pkgs, ... }:
let
  cfg = config.services.odyssey;
  policy = {
    offline = cfg.offline;
  } // lib.optionalAttrs (cfg.firmwarePackDir != null) {
    firmware_pack_dir = cfg.firmwarePackDir;
  };
  usbIds = [
    "1915:520f" "1915:5210" "1915:5211" "1915:5212" "1915:5213"
    "1915:521f" "1915:5220" "1915:5221" "1915:5222" "1915:5223"
  ];
  access = ''TAG+="uaccess"'' + lib.optionalString cfg.headless '', GROUP="odyssey", MODE="0660"'';
  usbRules = lib.concatMapStringsSep "\n" (id:
    let
      vendor = builtins.substring 0 4 id;
      product = builtins.substring 5 4 id;
    in
    ''SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${vendor}", ATTR{idProduct}=="${product}", ${access}''
  ) usbIds;
  udevRules = usbRules + "\n" + ''
    SUBSYSTEM=="tty", ATTRS{idVendor}=="1915", ATTRS{idProduct}=="521f", ${access}
  '';
in
{
  options.services.odyssey = {
    enable = lib.mkEnableOption "Odyssey Desktop";
    headless = lib.mkEnableOption "USB access for members of the odyssey group without an active seat";
    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPackage;
      description = "Odyssey Desktop package to install.";
    };
    offline = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Disable Odyssey network access through machine policy.";
    };
    firmwarePackDir = lib.mkOption {
      type = lib.types.nullOr (lib.types.addCheck lib.types.str (path: lib.hasPrefix "/" path));
      default = null;
      description = "Absolute path to locally installed Odyssey firmware pack.";
    };
  };
  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    users.groups.odyssey = lib.mkIf cfg.headless { };
    environment.etc."odyssey/policy.json".text = builtins.toJSON policy;
    # Session ACLs are applied by 73-seat-late.rules after these tags are set.
    services.udev.packages = [
      (pkgs.writeTextDir "lib/udev/rules.d/70-odyssey.rules" udevRules)
    ];
  };
}
