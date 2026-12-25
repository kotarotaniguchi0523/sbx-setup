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

          wazaVersion = "0.42.9";
          axVersion = "0.1.25";
          sisakulintVersion = "0.5.0";
          depgraphVersion = "0.7.8";
          nodeVersion = "26.15.1";

          wazaAssets = {
            x86_64-linux = { name = "waza-linux-amd64"; sha256 = "e632e78186c0df221d7da49cffe993ebf89250d93ee65ba6661542c12fc5c737"; };
            aarch64-linux = { name = "waza-linux-arm64"; sha256 = "567d6febac49b2acd2d847fd2900f5dd2ae91d81b1003b45d84c91bb3b7deaab"; };
            x86_64-darwin = { name = "waza-darwin-amd64"; sha256 = "17007fbf145bf1a5ea1bcb453a200ef696d73e8a861bbca1c0e57f13894093cd"; };
            aarch64-darwin = { name = "waza-darwin-arm64"; sha256 = "9a7e23623069e64a1fbb84cbd4a0610d2d146a40ae9ca21561e1bac700482d1f"; };
          };
          axAssets = {
            x86_64-linux = { name = "ax-linux-x64"; sha256 = "6e72297182074038a202d94e1cca9d61e8908d8a4fd5206b3c25ab91957cae2f"; };
            aarch64-linux = { name = "ax-linux-arm64"; sha256 = "631fabf91071b30022039edb0c89a5e8768067cc00c8cf7ddb598326f02d2d5c"; };
            x86_64-darwin = { name = "ax-darwin-x64"; sha256 = "c33b0a72df9960116e8467bfa0b170eec3f57244630ec8018efc593c7c375083"; };
            aarch64-darwin = { name = "ax-darwin-arm64"; sha256 = "94633f9d61c743cffcf51e5338289d974c21428efb70bd2995e6c6ec13e062c1"; };
          };
          sisakulintAssets = {
            x86_64-linux = { name = "sisakulint_${sisakulintVersion}_linux_amd64.tar.gz"; sha256 = "8c2aac28c08b654c876288f6215af3366891df7f36fff3b1b497e8f885b4655e"; };
            aarch64-linux = { name = "sisakulint_${sisakulintVersion}_linux_arm64.tar.gz"; sha256 = "3a8907e041d3a77a1d5cfe4c71a0b69021b290cc6627a44b424cda1cd52fb6db"; };
            x86_64-darwin = { name = "sisakulint_${sisakulintVersion}_darwin_amd64.tar.gz"; sha256 = "002f8cd97cec72604d26124c126f875a6b05d88f4ea277ea276602442886a3a1"; };
            aarch64-darwin = { name = "sisakulint_${sisakulintVersion}_darwin_arm64.tar.gz"; sha256 = "210dbdb5399836e05b91101ece2ce98d14f6effbb64a259e07d07c684af73a02"; };
          };
          # TamaT-LLC/depgraph-cli ships no Intel macOS build; the images only need
          # the Linux ones. Hashes come from each asset's own .sha256 file.
          depgraphAssets = {
            x86_64-linux = { name = "depgraph-${depgraphVersion}-x86_64-unknown-linux-gnu.tar.gz"; sha256 = "6da50033d2bd89b4a3dae1cd169927e2580db94c5fe197ac562d066bbb8eeec7"; };
            aarch64-linux = { name = "depgraph-${depgraphVersion}-aarch64-unknown-linux-gnu.tar.gz"; sha256 = "59fcfdd9baa17f0bd39a1f01a09dbfdc98160ecdde3b258227a8ac97ea7be295"; };
            aarch64-darwin = { name = "depgraph-${depgraphVersion}-aarch64-apple-darwin.tar.gz"; sha256 = "024022e08b7c34773430eba47f49839aea7645d448a929e424cbcaad1b82d065"; };
          };

          # Official Node.js builds; hashes are the published SHASUMS256.txt values.
          nodeAssets = {
            x86_64-linux = { name = "node-v${nodeVersion}-linux-x64.tar.xz"; sha256 = "382e7f8a496c242fcfa2063d23d7904cb5b0629a6cb059e26548f047511e41ae"; };
            aarch64-linux = { name = "node-v${nodeVersion}-linux-arm64.tar.xz"; sha256 = "47740c479c839dec174bfffccda8207540211c4d33031759fa168472f2fa6420"; };
            x86_64-darwin = { name = "node-v${nodeVersion}-darwin-x64.tar.xz"; sha256 = "ebe87985d5839d0a8e44eadaab59b7beb8c06e5f76edd492c3f00c4859311fc9"; };
            aarch64-darwin = { name = "node-v${nodeVersion}-darwin-arm64.tar.xz"; sha256 = "6c0bb15defe2f5ce840456c1fbb47a9e53a5783ae6a6da0014b73bb81f0d2d20"; };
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
