{
  description = "Odyssey desktop binary channels";

  nixConfig = {
    extra-substituters = [ "https://cache.odysseyarm.com" ];
    extra-trusted-public-keys = [ "odysseyarm-1:pQObqsDwZYUoo1CsL/NGvRPF+aAfKtDyZALe7CVyuI0=" ];
  };

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/a7868a727837f3c09cee2ce0ca671c76b1589fed";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      channels = builtins.fromJSON (builtins.readFile ./channels.json);
      appimage =
        channel: record:
        let
          suffix = if channel == "stable" then "" else "-${channel}";
          pname = "odyssey-desktop${suffix}";
          inherit (record) version;
          src = pkgs.fetchurl { inherit (record) url hash; };
          contents = pkgs.appimageTools.extract { inherit pname version src; };
        in
        pkgs.appimageTools.wrapType2 {
          inherit pname version src;
          meta.license = pkgs.lib.licenses.unfree;
          # Distinct binary and launcher names let stable and nightly install side by side.
          extraInstallCommands = ''
            install -Dm644 ${contents}/odyssey-desktop.desktop \
              $out/share/applications/${pname}.desktop
            substituteInPlace $out/share/applications/${pname}.desktop \
              --replace-fail 'Exec=odyssey-desktop' 'Exec=${pname}' \
              --replace-fail 'Name=Odyssey' 'Name=Odyssey${if channel == "stable" then "" else " Nightly"}'
            cp -r ${contents}/usr/share/icons $out/share/
          '';
        };
      native =
        channel: record:
        let
          inherit (record) storePath version;
          src = builtins.appendContext storePath { ${storePath}.path = true; };
          nightly = channel == "nightly";
          pname = if nightly then "odyssey-desktop-nightly" else "odyssey-desktop";
          title = if nightly then "Odyssey Nightly" else "Odyssey";
        in
        pkgs.runCommand "${pname}-${version}" {
          inherit pname version;
          meta.mainProgram = pname;
          meta.license = pkgs.lib.licenses.unfree;
        } ''
          icons=share/icons/hicolor/256x256/apps
          mkdir -p "$out/bin" "$out/share/applications" "$out/$icons"
          test -x ${src}/bin/odyssey-desktop
          ln -s ${src}/bin/odyssey-desktop "$out/bin/${pname}"
          ln -s ${src}/$icons/odyssey-desktop.png "$out/$icons/${pname}.png"
          substitute ${src}/share/applications/odyssey-desktop.desktop \
            "$out/share/applications/${pname}.desktop" \
            --replace-fail 'Name=Odyssey' 'Name=${title}' \
            --replace-fail 'Icon=odyssey-desktop' 'Icon=${pname}'
        '';
      packages = pkgs.lib.concatMapAttrs (channel: record: {
        ${channel} = if record ? storePath then native channel record else appimage channel record;
        "${channel}-appimage" = appimage channel record;
      }) channels;
      module = import ./nixos-module.nix { defaultPackage = packages.stable; };
    in
    {
      packages.${system} =
        packages // (if builtins.hasAttr "stable" packages then { default = packages.stable; } else { });
      nixosModules.default = module;
      checks.${system} = {
        nixos-module = import ./nixos-module-check.nix {
          inherit nixpkgs pkgs;
          nixosModule = module;
          defaultPackage = packages.stable;
        };
        usb-access = import ./usb-access-test.nix { inherit pkgs module; };
      };
    };
}
