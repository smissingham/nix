{ lib, ... }:
{
  modules.nixos.coeusImmich =
    { config, pkgs, ... }:
    let
      immichDir = "${config.user.paths.home}/Services/immich";
      version = "v4.0.0";
      inherit (config.user) username;
      media = [
        "library"
        "upload"
        "profile"
        "backups"
        "thumbs"
        "encoded-video"
      ];
      settings = pkgs.writeText "immich.json" (
        builtins.toJSON {
          ffmpeg.accel = "nvenc";
          machineLearning.urls = [ "http://immich-ml:3003" ];
        }
      );
      common = {
        podman = {
          user = username;
          sdnotify = "healthy";
        };
        networks = [ "immich" ];
      };
      containers = {
        immich-server = common // {
          image = "ghcr.io/immich-app/immich-server:${version}";
          dependsOn = [
            "immich-db"
            "immich-valkey"
          ];
          ports = [ "127.0.0.1:${toString config.coeus.ports.immich}:2283" ];
          devices = [ "nvidia.com/gpu=0" ];
          environment = {
            DB_HOSTNAME = "immich-db";
            DB_USERNAME = "postgres";
            DB_DATABASE_NAME = "immich";
            REDIS_HOSTNAME = "immich-valkey";
            IMMICH_CONFIG_FILE = "/config.json";
            TZ = config.time.timeZone;
          };
          volumes = [
            "${settings}:/config.json:ro"
            "${immichDir}/server-cache:/cache"
          ]
          ++ map (dir: "${immichDir}/${dir}:/data/${dir}") media;
          extraOptions = [
            "--secret=immich-db-password,type=env,target=DB_PASSWORD"
            "--health-cmd=immich-healthcheck"
          ];
        };
        immich-ml = common // {
          image = "ghcr.io/immich-app/immich-machine-learning:${version}-cuda";
          # Gunicorn 25 can deadlock when forking after the control thread starts.
          environment.GUNICORN_CMD_ARGS = "--no-control-socket";
          devices = [ "nvidia.com/gpu=0" ];
          volumes = [ "${immichDir}/cache:/cache" ];
          extraOptions = [ "--health-cmd=python3 healthcheck.py" ];
        };
        immich-db = common // {
          image = "ghcr.io/immich-app/postgres:19-vectorchord1.5.0-upgrade@sha256:2f889bba4bae8f4dea738d6211339cd062a9ff59793d8eeafc820e2874c4d5ed";
          environment = {
            POSTGRES_DB = "immich";
            POSTGRES_INITDB_ARGS = "--data-checksums";
          };
          volumes = [ "${immichDir}/postgres:/var/lib/postgresql/data" ];
          extraOptions = [
            "--secret=immich-db-password,type=env,target=POSTGRES_PASSWORD"
            "--shm-size=128m"
            "--health-cmd=pg_isready -h 127.0.0.1 -U postgres -d immich"
          ];
        };
        immich-valkey = common // {
          image = "docker.io/valkey/valkey:9.2.2@sha256:1789cb9924bde095461d6d1f4543deefa5929aaff7808a86f4b8f0f275a60b91";
          volumes = [ "${immichDir}/valkey:/data" ];
          extraOptions = [ "--health-cmd=valkey-cli ping" ];
        };
      };
    in
    {
      virtualisation.oci-containers.containers = containers;

      systemd.services = {
        immich-init = {
          requires = [ "user@${toString config.users.users.${username}.uid}.service" ];
          after = [ "user@${toString config.users.users.${username}.uid}.service" ];
          serviceConfig = {
            Type = "oneshot";
            User = username;
            UMask = "0077";
            RemainAfterExit = true;
          };
          path = [
            pkgs.podman
            pkgs.openssl
          ];
          script = ''
            set -o pipefail
            mkdir -p ${immichDir}/{${lib.concatStringsSep "," media},postgres,valkey,cache,server-cache}
            podman network create --ignore immich
            openssl rand -hex 32 | tr -d '\n' | podman secret create --ignore immich-db-password -
          '';
        };
      }
      // lib.mapAttrs' (
        name: _:
        lib.nameValuePair "podman-${name}" {
          serviceConfig.TimeoutStartSec = lib.mkForce "5min";
          requires = [ "immich-init.service" ];
          after = [
            "immich-init.service"
            "nvidia-container-toolkit-cdi-generator.service"
          ];
        }
      ) containers;
    };
}
