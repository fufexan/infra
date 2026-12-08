{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
}:
rustPlatform.buildRustPackage {
  pname = "kopuzer";
  version = "0.1.0-unstable-2026-12-08";

  src = fetchFromGitHub {
    owner = "Kopuz-org";
    repo = "kopuzer";
    rev = "404ee59d54e2be90df8a051e38c2680274622b38";
    hash = "sha256-ElaVHvSGFV4OceuP7IQ1Fg1cI28K8A753kdBC1uvNvU=";
  };

  cargoHash = "sha256-BpYjS1cNlfFEkC68JnumKNzVAxFO7LkegIWYRFsa4I4=";

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ openssl ];

  # the workspace also has kopuzer-proto, the server binary is `kopuzer`
  cargoBuildFlags = [ "--bin=kopuzer" ];
  # tests need PostgreSQL and Redis
  doCheck = false;

  meta = {
    description = "Protobuf + gRPC hub for Kopuz: E2EE sync, remote control and Jam rooms";
    homepage = "https://github.com/Kopuz-org/kopuzer";
    license = lib.licenses.eupl12;
    mainProgram = "kopuzer";
  };
}
