{
  self,
  config,
  pkgs,
  ...
}:
let
  inherit (config.networking) domain;
  fqdn = "kopuzer.${domain}";
  grpcPort = 50051;
  httpPort = 8080;
in
{
  # contains JWT_SECRET=<at least 32 random characters>, plus optional OAUTH_* variables
  age.secrets.kopuzer-env = {
    file = "${self}/secrets/kopuzer-env.age";
    owner = "root";
    mode = "400";
  };

  # PostgreSQL and Redis are reached over unix sockets, nothing listens on a network port
  services.postgresql = {
    enable = true;
    ensureDatabases = [ "kopuzer" ];
    ensureUsers = [
      {
        name = "kopuzer";
        ensureDBOwnership = true;
      }
    ];
  };

  services.redis.servers.kopuzer = {
    enable = true;
    port = 0;
    unixSocket = "/run/redis-kopuzer/redis.sock";
    unixSocketPerm = 660;
  };

  users.users.kopuzer = {
    isSystemUser = true;
    group = "kopuzer";
    extraGroups = [ "redis-kopuzer" ];
  };
  users.groups.kopuzer = { };

  systemd.services.kopuzer = {
    wantedBy = [ "multi-user.target" ];
    after = [
      "postgresql.service"
      "redis-kopuzer.service"
    ];
    requires = [
      "postgresql.service"
      "redis-kopuzer.service"
    ];

    environment = {
      KOPUZER_GRPC_ADDR = "127.0.0.1:${toString grpcPort}";
      KOPUZER_HTTP_ADDR = "127.0.0.1:${toString httpPort}";
      # no percent-encoding here, systemd would read "%2" as a specifier and drop the variable
      DATABASE_URL = "postgres:///kopuzer?host=/run/postgresql&user=kopuzer";
      REDIS_URL = "redis+unix:///run/redis-kopuzer/redis.sock";
      # Caddy sets X-Forwarded-For, which the rate limiter reads to find the client IP
      TRUST_PROXY_HEADERS = "true";
      WEBAUTHN_RP_ID = domain;
      WEBAUTHN_RP_ORIGIN = "https://${fqdn}";
      WEBAUTHN_RP_NAME = "Kopuz";
    };

    serviceConfig = {
      ExecStart = pkgs.lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.kopuzer;
      EnvironmentFile = config.age.secrets.kopuzer-env.path;
      User = "kopuzer";
      Group = "kopuzer";
      Restart = "on-failure";

      NoNewPrivileges = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
      RestrictNamespaces = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
    };
  };

  # gRPC (HTTP/2 over TLS) and the HTTP endpoints share one hostname,
  # gRPC requests are told apart by their content type
  services.caddy.virtualHosts.${fqdn}.extraConfig = ''
    # sign-ups are closed, the server has no setting for it. To let someone register,
    # remove these two lines, deploy, let them sign up, then restore them
    @register path /kopuzer.v1.AuthService/RegisterWithPassword
    respond @register 403

    @grpc header Content-Type application/grpc*
    reverse_proxy @grpc h2c://127.0.0.1:${toString grpcPort}

    # /metrics is for local scraping only
    respond /metrics 404

    reverse_proxy 127.0.0.1:${toString httpPort}
  '';
}
