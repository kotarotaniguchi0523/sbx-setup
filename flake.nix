{
  description = "sbx common environment — tooling (dev shell + pinned CLIs)";

  # Everything the repo's builds and hooks need, declared as a flake:
  #   - the dev toolchain (go, gh, curl, jq, lefthook, betterleaks, docker)
  #     comes from nixpkgs and is pinned by flake.lock;
  #   - the CLIs that are not in nixpkgs (waza, ax, sisakulint, depgraph) are packaged here
  #     as fixed-output derivations (release binaries verified by sha256);
  #   - Node.js (both for the images' bundle and devShells.default) is nodejs-official,
  #     the official nodejs.org build of the newest v26 (nixpkgs lags behind the v26 line),
  #     packaged the same way (dontFixup = true: works on macOS and FHS Linux such as Ubuntu).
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

          wazaVersion = "0.42.0";
          axVersion = "0.1.25";
          sisakulintVersion = "0.4.1";
          depgraphVersion = "0.7.4";
          nodeVersion = "26.15.0";

          wazaAssets = {
            x86_64-linux = { name = "waza-linux-amd64"; sha256 = "9865ce51080d005e34db343bda2d63280de864a30f9a95d6c986bf026935b40f"; };
            aarch64-linux = { name = "waza-linux-arm64"; sha256 = "c799144b16d1dbebb3cd065501a320517a229bf90f23a92cde19633448666647"; };
            x86_64-darwin = { name = "waza-darwin-amd64"; sha256 = "716d6653b4d62c69cc7f5a4b272a381cd6ec7476a56fafde8dfad6d74592e66a"; };
            aarch64-darwin = { name = "waza-darwin-arm64"; sha256 = "4bf97aff186753b945ac16f7101ae22be791e5b4cd040dad69a3b88211c1cfe9"; };
          };
          axAssets = {
            x86_64-linux = { name = "ax-linux-x64"; sha256 = "6e72297182074038a202d94e1cca9d61e8908d8a4fd5206b3c25ab91957cae2f"; };
            aarch64-linux = { name = "ax-linux-arm64"; sha256 = "631fabf91071b30022039edb0c89a5e8768067cc00c8cf7ddb598326f02d2d5c"; };
            x86_64-darwin = { name = "ax-darwin-x64"; sha256 = "c33b0a72df9960116e8467bfa0b170eec3f57244630ec8018efc593c7c375083"; };
            aarch64-darwin = { name = "ax-darwin-arm64"; sha256 = "94633f9d61c743cffcf51e5338289d974c21428efb70bd2995e6c6ec13e062c1"; };
          };
          sisakulintAssets = {
            x86_64-linux = { name = "sisakulint_${sisakulintVersion}_linux_amd64.tar.gz"; sha256 = "e5f0d6aa5d4633941e0d1fcad5595a6c40da09fb0c8d7b5b1fd6f4ac42a112a6"; };
            aarch64-linux = { name = "sisakulint_${sisakulintVersion}_linux_arm64.tar.gz"; sha256 = "74f5552fccfe6549b4f8d5862bf055793c9957552a5ffcaf8abd5a5bd7dfe7a4"; };
            x86_64-darwin = { name = "sisakulint_${sisakulintVersion}_darwin_amd64.tar.gz"; sha256 = "258e28cd9c536f2f302f849913902d2cafe06754523bbd9001af60a77d573241"; };
            aarch64-darwin = { name = "sisakulint_${sisakulintVersion}_darwin_arm64.tar.gz"; sha256 = "141038f28baf63f181625e3b3af2e78205949aed1b141e64a7f4ce65f92d5607"; };
          };
          # TamaT-LLC/depgraph-cli ships no Intel macOS build; the images only need
          # the Linux ones. Hashes come from each asset's own .sha256 file.
          depgraphAssets = {
            x86_64-linux = { name = "depgraph-${depgraphVersion}-x86_64-unknown-linux-gnu.tar.gz"; sha256 = "0ae2badabfcf324467a938c37a5c910a70aecf561be001060039ff1cfa8150e8"; };
            aarch64-linux = { name = "depgraph-${depgraphVersion}-aarch64-unknown-linux-gnu.tar.gz"; sha256 = "8620c44e7dde3fa6e045292e840cf3bc2692cdf53803ab5854baa953eacc24bd"; };
            aarch64-darwin = { name = "depgraph-${depgraphVersion}-aarch64-apple-darwin.tar.gz"; sha256 = "da77491ec319f6f85c9902a0a0cfb0d6a4cb2b05f8fd7ebad5a884919cfd89cb"; };
          };

          # Official Node.js builds; hashes are the published SHASUMS256.txt values.
          nodeAssets = {
            x86_64-linux = { name = "node-v${nodeVersion}-linux-x64.tar.xz"; sha256 = "8cca2e7a67e8e7d21ba7929638b18c5ad1c77a3229c1105b687dd1522b7c3fc6"; };
            aarch64-linux = { name = "node-v${nodeVersion}-linux-arm64.tar.xz"; sha256 = "9e5b85bcf94d014fa1790a3215f9d72974ad5832fa9f9b9459fa01d415fd30af"; };
            x86_64-darwin = { name = "node-v${nodeVersion}-darwin-x64.tar.xz"; sha256 = "6ea62e191315c53c3151e0e28ea4bf7c170b72872774d34f9d7176b5f411aa22"; };
            aarch64-darwin = { name = "node-v${nodeVersion}-darwin-arm64.tar.xz"; sha256 = "301ba5407ac685098145d542eebcba79937595064d4b65a57a94321821c2cf1f"; };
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
              nodejs-official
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
