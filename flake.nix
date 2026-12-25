{
  description = "cnix nix";

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      imports = [
        ./hosts
        ./modules
        ./pkgs
        ./hydra.nix
        inputs.treefmt-nix.flakeModule
      ];

      perSystem = {
        config,
        pkgs,
        system,
        ...
      }: {
        _module.args.pkgs = import inputs.nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
            input-fonts.acceptLicense = true;
            permittedInsecurePackages = ["olm-3.2.16"];
          };
          overlays = [
            # python 3.14.11 docs only build from inside Doc/.
            # Drop once https://github.com/NixOS/nixpkgs/issues/607229 is fixed.
            (_: prev: {
              python3 =
                prev.python3
                // {
                  doc = prev.python3.doc.overrideAttrs {
                    preBuildSphinx = "cd Doc";
                    sphinxRoot = ".";
                  };
                };
            })
            (_: prev: {
              pythonPackagesExtensions =
                prev.pythonPackagesExtensions
                ++ [
                  (pyFinal: pyPrev: {
                    discogs-client = pyPrev.discogs-client.overridePythonAttrs {
                      pname = "python3-discogs-client";
                    };
                    hid-parser = pyPrev.hid-parser.overridePythonAttrs {
                      build-system = [pyFinal.flit-core_3];
                    };
                  })
                ];
            })
          ];
        };

        treefmt.imports = [./treefmt.nix];
        devShells.default = pkgs.mkShell {
          name = "dots";
          packages = [pkgs.git config.packages.repl];
          env.DIRENV_LOG_FORMAT = "";
        };
      };
    };

  inputs = {
    # Nix environment
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    nixpkgs-master.url = "github:NixOS/nixpkgs/master";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Miscellaneous
    helix-flake.url = "github:helix-editor/helix";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvf = {
      url = "github:notashelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ashell = {
      url = "github:MalpenZibo/ashell";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tailray = {
      url = "github:NotAShelf/tailray";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    luciole.url = "github:noctalia-dev/luciole";

    # Custom
    cnixpost = {
      url = "git+https://git.cnst.dev/cnst/cnixpost.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    river = {
      url = "git+https://codeberg.org/river/river?ref=main&shallow=1";
      flake = false;
    };

    kanagawa-paper-yazi = {
      url = "github:melindachang/kanagawa-paper.yazi";
      flake = false;
    };

    river-delta = {
      url = "git+https://git.cnst.dev/cnst/delta.git";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.river.follows = "river";
    };

    dotfiles = {
      url = "git+https://git.cnst.dev/cnst/dotfiles.git";
    };

    litecrazy = {
      url = "github:cnsta/litecrazy";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    byt = {
      url = "git+https://git.cnst.dev/cnst/byt.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    silt = {
      url = "git+https://git.cnst.dev/cnst/silt.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    fonts = {
      url = "git+https://git.cnst.dev/cnst/fonts.git";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
  };
}
