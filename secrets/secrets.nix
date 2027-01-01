let
  heimdall = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKtgoFYu7sDOFrfxxTY8j0dKVIqFlLmwjTt19WLxRmLf root@heimdall";
  atlas = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIINlwdKxZPFcpb8Q+FklsvqjgVbuFwCY48DuemuWmRu3 root@atlas";
  hermes = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILnmnOWpdewwytd15JcnJvJWbIE8hcMu/pp1TPqsvdol root@hermes";
  admin = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHW89GwFXo01iKQKY6NVRTN61/1SIoYhN3sAo18hLY17 ssh@cleslie.uk";
in
{
  "heimdall-admin-pw.age".publicKeys = [
    heimdall
    admin
  ];
  "atlas-admin-pw.age".publicKeys = [
    atlas
    admin
  ];
  "hermes-admin-pw.age".publicKeys = [
    hermes
    admin
  ];
  "media-oidc-env.age".publicKeys = [
    heimdall
    admin
  ];
  "pocket-id-encryption-key.age".publicKeys = [
    heimdall
    admin
  ];
  "tailscale-auth-bootstrap-key.age".publicKeys = [
    atlas
    heimdall
    hermes
    admin
  ];
  "wg-conf.age".publicKeys = [
    atlas
    admin
  ];
  "slskd-env.age".publicKeys = [
    atlas
    admin
  ];
  "vaultwarden-env.age".publicKeys = [
    hermes
    admin
  ];
  "aurral-oidc-env.age".publicKeys = [
    hermes
    admin
  ];
  "immich-oidc-client-id.age".publicKeys = [
    hermes
    admin
  ];
  "immich-oidc-client-secret.age".publicKeys = [
    hermes
    admin
  ];
  "homepage-env.age".publicKeys = [
    heimdall
    admin
  ];
}
