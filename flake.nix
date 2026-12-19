{
  description = "Homebrew Explorer: tools to build and run it";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "x86_64-linux"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (s: f nixpkgs.legacyPackages.${s});
    in
    {
      # `nix develop` (or `nix develop -c task run`). Flutter and Task come
      # from here; building the macOS app also needs Xcode, which Nix can't
      # provide: install it from the App Store.
      devShells = forAll (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = [
            pkgs.flutter
            pkgs.go-task
          ]
          ++ pkgs.lib.optional pkgs.stdenv.hostPlatform.isDarwin pkgs.cocoapods;
          # Leave Xcode's own SDK and tools to xcodebuild: Nix's would
          # shadow them.
          shellHook = pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
            unset DEVELOPER_DIR SDKROOT
            export PATH=$(echo "$PATH" | tr : '\n' | grep -v xcbuild | paste -sd: -)
          '';
        };
      });
    };
}
