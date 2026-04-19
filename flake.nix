{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {flake-parts, ...} @ inputs:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      perSystem = {
        pkgs,
        system,
        ...
      }: let
        fenixPkgs = inputs.fenix.packages.${system};

        rustToolchain = fenixPkgs.combine [
          fenixPkgs.latest.cargo
          fenixPkgs.latest.rustc
          fenixPkgs.latest.clippy
          fenixPkgs.latest.rustfmt
          fenixPkgs.latest.rust-src
          fenixPkgs.latest.rust-analyzer
          fenixPkgs.targets.x86_64-pc-windows-gnu.latest.rust-std
        ];

        crossPkgs = pkgs.pkgsCross.mingwW64;
        cc = crossPkgs.stdenv.cc;
        pthreads = crossPkgs.windows.pthreads;
        mcfgthreads = crossPkgs.windows.mcfgthreads;

        # Contains only static .a libs (no .dll.a import libs) so the
        # linker resolves -lstdc++, -lgcc, and -lmcfgthread statically
        # when this path is searched first.
        staticLibs = pkgs.runCommand "mingw-static-libs" {} ''
          mkdir -p $out/lib
          find ${cc.cc} -name 'libstdc++.a' -exec cp {} $out/lib/ \;
          find ${cc.cc} -name 'libgcc_eh.a' -exec cp {} $out/lib/ \;
          find ${cc.cc} -name 'libgcc.a'    -exec cp {} $out/lib/ \;
          cp ${mcfgthreads}/lib/libmcfgthread.a $out/lib/
        '';

        buildWindows = pkgs.writeShellScriptBin "build-windows" ''
          cargo build --target x86_64-pc-windows-gnu "$@"
        '';
      in {
        formatter = pkgs.alejandra;

        devShells.default = pkgs.mkShell {
          packages = [
            rustToolchain
            cc
            buildWindows
          ];

          env = {
            CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER = "${cc}/bin/x86_64-w64-mingw32-cc";
            CARGO_TARGET_X86_64_PC_WINDOWS_GNU_RUSTFLAGS = "-L ${pthreads}/lib -Z pre-link-arg=-L${staticLibs}/lib -C link-arg=-lmcfgthread -C link-arg=-lntdll -C link-arg=-lkernel32";
            CC_x86_64_pc_windows_gnu = "${cc}/bin/x86_64-w64-mingw32-cc";
            CXX_x86_64_pc_windows_gnu = "${cc}/bin/x86_64-w64-mingw32-c++";
            AR_x86_64_pc_windows_gnu = "${cc}/bin/x86_64-w64-mingw32-ar";
            CFLAGS_x86_64_pc_windows_gnu = "-I${pthreads}/include";
            CXXFLAGS_x86_64_pc_windows_gnu = "-I${pthreads}/include";
          };
        };
      };
    };
}
