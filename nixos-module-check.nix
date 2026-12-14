{ nixpkgs, pkgs, nixosModule, defaultPackage }:
let
  eval = settings: nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ nixosModule ({ ... }: {
      services.odyssey = settings;
      system.stateVersion = "26.11";
    }) ];
  };
  disabled = eval { };
  online = eval { enable = true; };
  offline = eval {
    enable = true;
    offline = true;
    firmwarePackDir = "/srv/odyssey-firmware";
  };
  override = eval {
    enable = true;
    package = pkgs.hello;
  };
  disabledConfig = disabled.config;
  onlineConfig = online.config;
  offlineConfig = offline.config;
  overrideConfig = override.config;
  rulePackages = nixpkgs.lib.subtractLists
    disabledConfig.services.udev.packages
    onlineConfig.services.udev.packages;
in
assert !(builtins.hasAttr "odyssey/policy.json" disabledConfig.environment.etc);
assert !(builtins.elem defaultPackage disabledConfig.environment.systemPackages);
assert disabledConfig.services.udev.extraRules == onlineConfig.services.udev.extraRules;
assert onlineConfig.environment.etc."odyssey/policy.json".text == builtins.toJSON { offline = false; };
assert builtins.elem defaultPackage onlineConfig.environment.systemPackages;
assert offlineConfig.environment.etc."odyssey/policy.json".text == builtins.toJSON {
  offline = true;
  firmware_pack_dir = "/srv/odyssey-firmware";
};
assert builtins.elem pkgs.hello overrideConfig.environment.systemPackages;
assert !(builtins.elem defaultPackage overrideConfig.environment.systemPackages);
assert builtins.length rulePackages == 1;
assert !(builtins.tryEval (eval {
  enable = true;
  firmwarePackDir = "relative/pack";
}).config.services.odyssey.firmwarePackDir).success;
pkgs.runCommand "odyssey-nixos-module-check" {
  nativeBuildInputs = [ pkgs.systemd ];
} ''
  rules=${builtins.head rulePackages}/lib/udev/rules.d/70-odyssey.rules
  udevadm verify "$rules"
  test "$(grep -c '^SUBSYSTEM==' "$rules")" -eq 11
  for product in 520f 5210 5211 5212 5213 521f 5220 5221 5222 5223; do
    grep -Fx "SUBSYSTEM==\"usb\", ENV{DEVTYPE}==\"usb_device\", ATTR{idVendor}==\"1915\", ATTR{idProduct}==\"$product\", TAG+=\"uaccess\"" "$rules"
  done
  grep -Fx 'SUBSYSTEM=="tty", ATTRS{idVendor}=="1915", ATTRS{idProduct}=="521f", TAG+="uaccess"' "$rules"
  touch $out
''
