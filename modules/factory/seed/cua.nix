{
  config,
  inputs,
  pkgs,
  username,
  ...
}:
let
  uid = toString config.users.users.${username}.uid;
  inherit (config.users.users.${username}) shell;
  cua = inputs.cua.packages.${pkgs.stdenv.hostPlatform.system};
  version = "0.0.23";
  tunnel = pkgs.fetchzip {
    url = "https://github.com/openai/tunnel-client/releases/download/v${version}/tunnel-client-v${version}-linux-amd64.zip";
    hash = "sha256-4fdZPHgKcC8tz6zOgCbK0lt1oo0r/hXpeyGU84AU4GU=";
    stripRoot = false;
  };
  manifest = pkgs.writeText "factory-cua.yaml" ''
    version: 3
    expires_after: 24h
    idle_timeout: 24h
    resources:
      desktop:
        display: true
    allow:
      tools: [list_apps, list_windows, get_screen_size, get_desktop_state, click, double_click, right_click, move_cursor, drag, scroll, press_key, hotkey, type_text]
  '';
  desktop = pkgs.writers.writeNu "factory-cua-desktop" /* nu */ ''
    # End the whole MCP session if any essential desktop process exits.
    def supervise [command: closure] {
      job spawn {
        do --ignore-errors $command | ignore
        exit 1
      } | ignore
    }
    supervise { ^${pkgs.openbox}/bin/openbox }
    supervise { ^${pkgs.xcompmgr}/bin/xcompmgr }
    # XTerm can stay unmapped if it starts while Openbox takes over the display.
    for attempt in 1..100 {
      if (^${pkgs.wmctrl}/bin/wmctrl -m | complete).exit_code == 0 { break }
      if $attempt == 100 { error make {msg: "Openbox did not start"} }
      sleep 50ms
    }
    supervise { ^${pkgs.xterm}/bin/xterm -fa "JetBrainsMono Nerd Font" -fs 12 -geometry 110x32 -e ${shell}${shell.shellPath} -l }
    ^${pkgs.coreutils}/bin/timeout 10 ${pkgs.xdotool}/bin/xdotool search --sync --onlyvisible --class XTerm | ignore
    $env.CUA_DRIVER_PERMISSION_MODE = "bounded"
    $env.CUA_DRIVER_CAPABILITY_MANIFEST_FILE = "${manifest}"
    $env.CUA_DRIVER_CAPABILITY_MANIFEST_APPROVED = "1"
    ^${cua.cua-driver}/bin/cua-driver mcp --direct --legacy-mcp
  '';
  # 0.84.0 cannot attest the nested wlroots display for bounded desktop capture.
  driver = pkgs.writers.writeNu "factory-cua-driver" /* nu */ ''
    exec ${pkgs.xvfb-run}/bin/xvfb-run -a -s "-screen 0 1440x900x24 -nolisten tcp" ${desktop}
  '';
  bridge = pkgs.writers.writeNu "factory-cua-stdio" /* nu */ ''
    exec ${pkgs.socat}/bin/socat STDIO UNIX-CONNECT:/run/factory-cua.sock
  '';
in
{
  users.groups.cua-tunnel = { };
  users.users.cua-tunnel = {
    isSystemUser = true;
    group = "cua-tunnel";
  };

  systemd.sockets.factory-cua = {
    socketConfig = {
      ListenStream = "/run/factory-cua.sock";
      SocketUser = "cua-tunnel";
      SocketMode = "0600";
      Accept = true;
      MaxConnections = 1;
      RemoveOnStop = true;
    };
  };
  systemd.services."factory-cua@" = {
    requires = [ "user@${uid}.service" ];
    bindsTo = [ "cua-tunnel.service" ];
    after = [
      "user@${uid}.service"
      "cua-tunnel.service"
    ];
    environment.XDG_RUNTIME_DIR = "/run/user/${uid}";
    path = [ pkgs.imagemagick ];
    serviceConfig = {
      User = username;
      PrivateTmp = true;
      WorkingDirectory = "~";
      StandardInput = "socket";
      StandardOutput = "inherit";
      StandardError = "journal";
      ExecStart = driver;
    };
  };
  systemd.services.cua-tunnel = {
    wantedBy = [ "multi-user.target" ];
    requires = [ "factory-cua.socket" ];
    after = [
      "factory-cua.socket"
      "network.target"
    ];
    unitConfig.ConditionFileNotEmpty = [
      "/etc/factory-cua/runtime.key"
      "/etc/factory-cua/id"
    ];
    serviceConfig = {
      User = "cua-tunnel";
      LoadCredential = "key:/etc/factory-cua/runtime.key";
      EnvironmentFile = "/etc/factory-cua/id";
      ExecStart = "${tunnel}/tunnel-client run --control-plane.tunnel-id \${TUNNEL_ID} --control-plane.api-key file:%d/key --mcp.command command=${bridge},channel=main --mcp.stdio-failure-policy=exit --health.unix-socket /run/cua-tunnel/health.sock";
      RuntimeDirectory = "cua-tunnel";
      RuntimeDirectoryMode = "0700";
      Restart = "always";
      RestartSec = 10;
      # Reconnect before the bounded driver expires, even after an idle day.
      RuntimeMaxSec = "23h55min";
      LimitCORE = 0;
      NoNewPrivileges = true;
      ProtectHome = true;
    };
  };

  environment.systemPackages = [
    (pkgs.writers.writeNuBin "cua-setup" /* nu */ ''
      if (^${pkgs.coreutils}/bin/id -u | str trim) != "0" {
        error make {msg: "Run sudo cua-setup in your private guest terminal."}
      }
      let id = input "CUA tunnel ID: "
      if $id !~ '^tunnel_([a-z0-9]{4}_)?[a-z0-9]{32}$' {
        error make {msg: "Invalid tunnel ID"}
      }
      let key = input --suppress-output "CUA runtime key: "
      if $key !~ '^\S+$' { error make {msg: "Invalid runtime key"} }

      ^${pkgs.coreutils}/bin/install -d -m700 /etc/factory-cua
      cd /etc/factory-cua
      $key | save --force --raw runtime.key.new
      $"TUNNEL_ID=($id)\n" | save --force --raw id.new
      ^${pkgs.coreutils}/bin/chmod 600 runtime.key.new id.new
      mv --force runtime.key.new runtime.key
      mv --force id.new id
      ^${pkgs.systemd}/bin/systemctl restart cua-tunnel
    '')
  ];
}
