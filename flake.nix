{
  description = "Flake using flake parts";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = inputs @ {
    self,
    nixpkgs,
    flake-parts,
    ...
  }:
    flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [
        # To import an internal flake module: ./other.nix
        # To import an external flake module:
        #   1. Add foo to inputs
        #   2. Add foo as a parameter to the outputs function
        #   3. Add here: foo.flakeModule
      ];
      systems = ["x86_64-linux" "aarch64-linux" "aarch64-darwin" "x86_64-darwin"];
      perSystem = {
        pkgs,
        system,
        ...
      }: {
        # Per-system attributes can be defined here. The self' and inputs'
        # module parameters provide easy access to attributes of the same
        # system.
        _module.args.pkgs = import self.inputs.nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

        devShells.default = pkgs.mkShell {
          packages = [pkgs.python3 pkgs.wesnoth pkgs.lua5_4 pkgs.nodejs_24];
        };

        apps.dev.program = pkgs.writeShellApplication {
          name = "crownstone-dev";
          runtimeInputs = [pkgs.coreutils pkgs.wesnoth];
          text = ''
            checkout=$(pwd -P)
            if [[ ! -f "$checkout/_main.cfg" || ! -f "$checkout/scenarios/Crownstone_Pass.cfg" ]]; then
              printf '%s\n' 'Run nix run .#dev from the Crownstone Pass checkout root.' >&2
              exit 1
            fi

            profile="$HOME/.local/share/wesnoth-crownstone-dev"
            addons="$profile/userdata/data/add-ons"
            addon="$addons/wesnoth-crownstone"
            mkdir -p -- "$addons"

            if [[ ! -e "$addon" && ! -L "$addon" ]]; then
              ln -sT -- "$checkout" "$addon"
            fi
            if [[ ! -L "$addon" || ! "$addon" -ef "$checkout" ]]; then
              printf 'Inspect the existing add-on path before changing it: %s\n' "$addon" >&2
              exit 1
            fi

            exec wesnoth --nocache \
              --userdata-dir "$profile/userdata" \
              --userconfig-dir "$profile/config" \
              --usercache-dir "$profile/cache" \
              "$@"
          '';
        };
      };
    };
}
