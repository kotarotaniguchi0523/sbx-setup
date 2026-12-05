{
  description = "sbx common environment — tooling (dev shell + pinned CLIs)";

  # Everything the repo's builds and hooks need, declared as a flake:
  #   - the dev toolchain (node, go, gh, curl, jq, lefthook, betterleaks, docker)
  #     comes from nixpkgs and is pinned by flake.lock;
  #   - the CLIs that are not in nixpkgs (waza, ax, sisakulint, depgraph) are packaged here
  #     as fixed-output derivations (release binaries verified by sha256);
  #   - the images' Node.js is the official nodejs.org build of the newest
  #     v26 (nixpkgs lags behind the v26 line), packaged the same way.
  #
  # Secrets must never go here: the Nix store is world-readable.

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      # Packaged CLIs. Versions/hashes are pinned here (hashes are the values
      # published in each project's release checksums.txt).
      overlays.default = final: prev:
        let
          system = final.stdenv.hostPlatform.system;

          wazaVersion = "0.42.2";
          axVersion = "0.1.25";
          sisakulintVersion = "0.4.5";
          depgraphVersion = "0.7.6";
          nodeVersion = "26.14.0";

          wazaAssets = {
            x86_64-linux = { name = "waza-linux-amd64"; sha256 = "c44b0f43a7385f822f33a26f92b437f073705b1dfe7173c7157b5de2235e47dd"; };
            aarch64-linux = { name = "waza-linux-arm64"; sha256 = "7dc99af564460e7bab9268a14076f7dd35084850db39accfd067e16da5f181c3"; };
            x86_64-darwin = { name = "waza-darwin-amd64"; sha256 = "87f161c362e79d7af24715480052db3b3af77e0ab6f133021571321d0e69ebb9"; };
            aarch64-darwin = { name = "waza-darwin-arm64"; sha256 = "d36f11cc3fd6fbfb9cfa3f50f342024f5fd2149d179245c64756260d1bf0de8a"; };
          };
          axAssets = {
            x86_64-linux = { name = "ax-linux-x64"; sha256 = "6e72297182074038a202d94e1cca9d61e8908d8a4fd5206b3c25ab91957cae2f"; };
            aarch64-linux = { name = "ax-linux-arm64"; sha256 = "631fabf91071b30022039edb0c89a5e8768067cc00c8cf7ddb598326f02d2d5c"; };
            x86_64-darwin = { name = "ax-darwin-x64"; sha256 = "c33b0a72df9960116e8467bfa0b170eec3f57244630ec8018efc593c7c375083"; };
            aarch64-darwin = { name = "ax-darwin-arm64"; sha256 = "94633f9d61c743cffcf51e5338289d974c21428efb70bd2995e6c6ec13e062c1"; };
          };
          sisakulintAssets = {
            x86_64-linux = { name = "sisakulint_${sisakulintVersion}_linux_amd64.tar.gz"; sha256 = "ef2a3d0073c9944f3e258db61c63a0ae6bb61cd18940e046eb807be6579d028a"; };
            aarch64-linux = { name = "sisakulint_${sisakulintVersion}_linux_arm64.tar.gz"; sha256 = "b15fa1df30a5b5df810eefe696bf560b1cf96715031a9ab97e10eedf5ad382bc"; };
            x86_64-darwin = { name = "sisakulint_${sisakulintVersion}_darwin_amd64.tar.gz"; sha256 = "c479b85027cab658fce58bd5bce5512655b515e11e3e87aee1aab1b1ab3d06f2"; };
            aarch64-darwin = { name = "sisakulint_${sisakulintVersion}_darwin_arm64.tar.gz"; sha256 = "9df0d57620e3ec08a706670eff57b86c01bb8c801aa094c51b92cc92ad5fd29f"; };
          };
          # TamaT-LLC/depgraph-cli ships no Intel macOS build; the images only need
          # the Linux ones. Hashes come from each asset's own .sha256 file.
          depgraphAssets = {
            x86_64-linux = { name = "depgraph-${depgraphVersion}-x86_64-unknown-linux-gnu.tar.gz"; sha256 = "c461399a561eed32fa87d772728aa614195a7caeca9fc1a49b1f8dd8e22c7dec"; };
            aarch64-linux = { name = "depgraph-${depgraphVersion}-aarch64-unknown-linux-gnu.tar.gz"; sha256 = "dba8e5407bccdb272cf115c0ab8a5e80905f29a73283d8c157821f9377a4514d"; };
            aarch64-darwin = { name = "depgraph-${depgraphVersion}-aarch64-apple-darwin.tar.gz"; sha256 = "8fd757950b757bfb79fe3ad8ec182f1cc2574a5cbf0109604550dd659bf686da"; };
          };

          # Official Node.js builds; hashes are the published SHASUMS256.txt values.
          nodeAssets = {
            x86_64-linux = { name = "node-v${nodeVersion}-linux-x64.tar.xz"; sha256 = "9d71dc178e15eb59247e7acfc863b1ad501d0c8feffbec81ff775d43cfb0e8f1"; };
            aarch64-linux = { name = "node-v${nodeVersion}-linux-arm64.tar.xz"; sha256 = "99064162db575e6a4cf77a6c34ea278b41d535808078766ec6ebd833915e872b"; };
            x86_64-darwin = { name = "node-v${nodeVersion}-darwin-x64.tar.xz"; sha256 = "01aaf60d9c3b1c31f455775aa9d5412505b1de6298e50ce1d5d9adb3f2076b1a"; };
            aarch64-darwin = { name = "node-v${nodeVersion}-darwin-arm64.tar.xz"; sha256 = "57b68150e469154b550b3c7cc37311c53daeeb8517641d601e40c53e4c8ce26a"; };
          };

          pick = name: table:
            table.${system} or (throw "${name}: unsupported system ${system}");
        in
        {
          waza = final.stdenvNoCC.mkDerivation {
            pname = "waza";
            version = wazaVersion;
            src = final.fetchurl {
              url = "https://github.com/microsoft/waza/releases/download/v${wazaVersion}/${(pick "waza" wazaAssets).name}";
              sha256 = (pick "waza" wazaAssets).sha256;
            };
            dontUnpack = true;
            installPhase = ''
              install -D -m 0755 "$src" "$out/bin/waza"
            '';
          };

          ax = final.stdenvNoCC.mkDerivation {
            pname = "ax";
            version = axVersion;
            src = final.fetchurl {
              url = "https://github.com/yusukebe/ax/releases/download/v${axVersion}/${(pick "ax" axAssets).name}";
              sha256 = (pick "ax" axAssets).sha256;
            };
            dontUnpack = true;
            installPhase = ''
              install -D -m 0755 "$src" "$out/bin/ax"
            '';
          };

          # The release tree is kept intact: depgraph finds its workers under
          # ../libexec relative to the real binary path, so bin/ only links in.
          # No fixup: the official binaries and their bundled sysroot stay
          # byte-identical to the verified archive.
          depgraph = final.stdenvNoCC.mkDerivation {
            pname = "depgraph";
            version = depgraphVersion;
            src = final.fetchurl {
              url = "https://github.com/TamaT-LLC/depgraph-cli/releases/download/v${depgraphVersion}/${(pick "depgraph" depgraphAssets).name}";
              sha256 = (pick "depgraph" depgraphAssets).sha256;
            };
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            installPhase = ''
              mkdir -p "$out/share" "$out/bin"
              cp -a . "$out/share/depgraph"
              ln -s "$out/share/depgraph/bin/depgraph" "$out/bin/depgraph"
              ln -s "$out/share/depgraph/bin/depgraph-mcp" "$out/bin/depgraph-mcp"
            '';
          };

          # The official tree as published (bin/node, npm, npx, corepack and
          # lib/node_modules); no fixup, so the binary and npm's shebangs stay
          # byte-identical to the verified archive.
          nodejs-official = final.stdenvNoCC.mkDerivation {
            pname = "nodejs-official";
            version = nodeVersion;
            src = final.fetchurl {
              url = "https://nodejs.org/dist/v${nodeVersion}/${(pick "nodejs" nodeAssets).name}";
              sha256 = (pick "nodejs" nodeAssets).sha256;
            };
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            installPhase = ''
              mkdir -p "$out"
              cp -a . "$out"
            '';
          };

          sisakulint = final.stdenvNoCC.mkDerivation {
            pname = "sisakulint";
            version = sisakulintVersion;
            src = final.fetchurl {
              url = "https://github.com/sisaku-security/sisakulint/releases/download/v${sisakulintVersion}/${(pick "sisakulint" sisakulintAssets).name}";
              sha256 = (pick "sisakulint" sisakulintAssets).sha256;
            };
            sourceRoot = ".";
            installPhase = ''
              install -D -m 0755 sisakulint "$out/bin/sisakulint"
            '';
          };
        };

      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; overlays = [ self.overlays.default ]; };
        in
        {
          inherit (pkgs) waza ax sisakulint nodejs-official;

          # CLI tooling this repo adds to the sandbox images. Consumed as a
          # closure (see the kit Dockerfiles) so the images do not run npm -g /
          # brew / curl|bash installers. Tools already in the base image
          # (uv, gh, jq, ripgrep, node, npm, python, git, curl) are NOT repeated
          # here — the base image is digest-pinned, so those stay pinned too.
          # mise and pnpm are not here either: the Dockerfiles copy those two
          # from the vendors' official images (jdxcode/mise, ghcr.io/pnpm/pnpm),
          # which ship a single static binary and track upstream faster than
          # nixpkgs does.
          bundle = pkgs.buildEnv {
            name = "sbx-tools";
            paths = with pkgs; [
              apm-cli
              nodejs-official
              agent-browser
              obscura
              ffmpeg
              fd
              typos
              lefthook
              betterleaks
              waza
              ax
              depgraph
            ];
            pathsToLink = [ "/bin" ];
          };

          default = pkgs.sisakulint;
        } // pkgs.lib.optionalAttrs (system != "x86_64-darwin") {
          inherit (pkgs) depgraph;
        });

      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; overlays = [ self.overlays.default ]; };
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              nodejs_24
              go
              git
              gh
              curl
              jq
              lefthook
              betterleaks
              waza
              ax
              sisakulint
            ] ++ pkgs.lib.optionals pkgs.stdenv.isLinux [ pkgs.docker-client ];
          };
        });
    };
}
