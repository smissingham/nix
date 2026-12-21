{ inputs, lib }:
{
  config,
  pkgs,
  cli,
  package,
  bundle ? null,
  binary ? cli,
  plist ? { },
  name ? if bundle != null then bundle else package.pname,
  launcher ? null,
  files ? { },
  args ? [ ],
  agent ? null,
  reload ? [ ],
}:
let
  user = lib.escapeShellArg config.user.username;
  app = "/Applications/Nix Apps/${name}.app";
  executable = "${app}/Contents/MacOS/${binary}";
  log = "${config.user.paths.home}/Library/Logs/org.nixos.${cli}.log";
  identity = pkgs.callPackage inputs.nix-mac-app-identity { };
  source =
    if bundle != null then
      package
    else
      identity.stabilizeApp (
        pkgs.linkFarm "${cli}-bundle" {
          "Applications/${name}.app/Contents/MacOS/${binary}" = lib.getExe package;
          "Applications/${name}.app/Contents/Info.plist" =
            (pkgs.formats.plist { }).generate "Info.plist"
              (
                plist
                // {
                  CFBundleIdentifier = "org.nixos.${binary}";
                  CFBundleExecutable = binary;
                  CFBundleName = name;
                  CFBundlePackageType = "APPL";
                  LSUIElement = true;
                }
              );
        }
      );
in
{
  # Migrate links after /etc exists and before launchd starts the agents.
  system.activationScripts.etc.text = lib.mkAfter (
    lib.concatMapAttrsStringSep "\n" (path: _: ''
      /bin/bash ${./link-config.sh} \
        ${user} ${lib.escapeShellArg "${config.user.paths.config}/${path}"} ${lib.escapeShellArg "/etc/${path}"}
    '') files
  );
  environment.etc = lib.mapAttrs (_: source: { inherit source; }) files;
  environment.systemPackages = [
    source
  ]
  ++ lib.optional (binary == cli) (
    pkgs.writeScriptBin cli ''
      #!/bin/sh
      exec ${lib.escapeShellArg executable} "$@"
    ''
  )
  ++ lib.optional (launcher != null) (
    pkgs.writeScriptBin launcher ''
      #!/bin/sh
      unset SHELL
      exec /usr/bin/open -na ${lib.escapeShellArg app} --env "PATH=$PATH" --args "$@"
    ''
  )
  ++ lib.optional (reload != [ ]) (
    pkgs.writeScriptBin "reload-${cli}" ''
      #!/bin/bash
      ${lib.concatMapStringsSep "\n" (job: ''
        /bin/launchctl kickstart -k gui/$(/usr/bin/id -u)/org.nixos.${job} || true
      '') reload}
    ''
  );
}
// lib.optionalAttrs (agent != null) {
  launchd.user.agents.${cli}.serviceConfig = lib.recursiveUpdate {
    ProgramArguments = [ executable ] ++ args;
    # The installed path stays fixed when the package or config changes.
    EnvironmentVariables.NIX_APP_SOURCE = "${source}:${
      lib.concatMapStringsSep ":" (file: "${file}") (lib.attrValues files)
    }";
    RunAtLoad = true;
    StandardOutPath = log;
    StandardErrorPath = log;
  } agent;
}
