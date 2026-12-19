{ inputs, lib, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    let
      mkPlaud =
        pkgs:
        pkgs.buildNpmPackage {
          pname = "plaud";
          inherit (./package.json |> builtins.readFile |> builtins.fromJSON) version;
          src = ./.;

          npmDeps = pkgs.importNpmLock { npmRoot = ./.; };
          npmConfigHook = pkgs.importNpmLock.npmConfigHook;
          dontNpmBuild = true;
          npmFlags = [ "--ignore-scripts" ];

          makeWrapperArgs = [
            "--set PLAUD_TELEMETRY_DISABLED 1"
            "--set PLAUD_NO_UPDATE_NOTIFIER 1"
          ];

          doInstallCheck = true;
          installCheckPhase = ''
            runHook preInstallCheck
            mkdir -p "$TMPDIR/plaud-home"
            env -i HOME="$TMPDIR/plaud-home" PATH= HTTP_PROXY=http://127.0.0.1:1 \
              "$out/bin/plaud" --help > help.txt
            grep -q 'Usage: plaud' help.txt
            ${pkgs.nodejs}/bin/node -e \
              'require(require.resolve("undici", { paths: [process.argv[1]] }))' \
              "$out/lib/node_modules/plaud-nix/node_modules/@plaud-ai/cli"
            test ! -e "$out/bin/node"
            test ! -e "$out/bin/npm"
            test ! -e "$out/bin/npx"
            test ! -e "$TMPDIR/plaud-home/.npm"
            runHook postInstallCheck
          '';

          meta = {
            description = "Official Plaud CLI for recordings, transcripts, and summaries";
            homepage = "https://docs.plaud.ai/documentation/plaud_app/cli";
            # Upstream publishes no license; do not assume redistribution permission.
            license = pkgs.lib.licenses.unfree;
            hydraPlatforms = [ ];
            mainProgram = "plaud";
            platforms = pkgs.lib.platforms.unix;
          };
        };
    in
    {
      packages.plaud = mkPlaud (
        import inputs.nixpkgs {
          inherit system;
          config.allowUnfreePredicate = pkg: lib.getName pkg == "plaud";
        }
      );
      # Consumers of the overlay keep their own license policy.
      overlayAttrs.plaud = lib.mkForce (mkPlaud pkgs);
    };
}
