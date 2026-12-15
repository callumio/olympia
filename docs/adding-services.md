# Adding a New Service

This repo uses a small, consistent pattern:

- A **feature module** lives under `modules/` and registers itself as `flake.modules.nixos.<name>`.
- A **host module** under `modules/hosts/` imports the feature modules it wants.
- The host module is an ordinary NixOS module. It uses native NixOS options plus `olympia.*` options for repo-specific data.
- `modules/infrastructure/nixos.nix` only maps `hosts.<name>` to `nixosConfigurations`. It does not translate feature settings.

There is no `mySystem` namespace. Use native options (`services.foo`, `networking.*`, `users.*`, etc.). If you need an option that NixOS does not provide, put it under `olympia.*` in the module that owns the concept.

---

## 1. Create the feature module

Create a file under `modules/services/` or `modules/features/`. Any `.nix` file under `modules/` is imported automatically by `import-tree`, so no registration list is needed.

Minimal module:

```nix
# modules/services/myservice.nix
_:

{
  flake.modules.nixos.myservice = { config, lib, ... }: {
    services.myservice = {
      enable = true;
    };
  };
}
```

Public hostnames, paths, ports, and dashboard metadata are declared once in
`modules/features/registry.nix` under `olympia.services`. Service modules read
their entry instead of declaring their own hostname option:

```nix
# modules/services/myservice.nix
_:

{
  flake.modules.nixos.myservice = { config, ... }: let
    svc = config.olympia.services.myservice;
  in {
    services.myservice = {
      enable = true;
      address = "127.0.0.1";
      port = svc.port;
    };

    services.caddy.virtualHosts.${svc.host}.extraConfig = ''
      reverse_proxy 127.0.0.1:${toString svc.port}
    '';
  };
}
```

Add the matching registry entry in `modules/features/registry.nix`:

```nix
myservice = {
  name = "My Service";
  description = "Short dashboard description";
  icon = "myservice.png";
  group = "Services";
  host = publicHost "service";
  port = ports.myservice;
};
```

For services behind a shared host (for example the media UIs), set `host` to
the shared hostname, `path` to the URL prefix (such as `/myservice`), and
`upstreamHost` to the NixOS host that serves it over the tailnet. The host
module uses those entries to generate Caddy routes.

If the service needs other repo-specific options, declare them in the same
module under `olympia.*`. Do not add a separate hostname option.

Guidelines:

- Use `lib.mkDefault` for values a host may want to override.
- Use `lib.mkIf` for conditional config.
- Do not add a global namespace like `mySystem`. Keep feature options with the feature.
- `base` is imported by every host, so `age.secrets` and `olympia.persistencePath` are available to feature modules. Use `olympia.persistence.directories` to persist state; it is a no-op when the host does not import `modules.impermanent`.

---

## 2. Add the module to a host

Hosts live in `modules/hosts/<name>.nix`. A host is a flake-parts module that sets `hosts.<name>` with only two fields:

- `system`
- `module` (a NixOS module)

Example host:

```nix
{ config, ... }:

let
  modules = config.flake.modules.nixos;
in
{
  hosts.heimdall = {
    system = "aarch64-linux";

    module = { config, ... }: {
      imports = [
        modules.base
        modules.core
        modules.ssh
        modules.myservice
        # ...
      ];
    };
  };
}
```

`nixos.nix` sets `networking.hostName` from the `hosts.<name>` attribute name, so do not set it in the host module unless you intentionally want a different hostname.

If a service should be part of every host, add it to `modules/features/base.nix` instead of importing it host-by-host. Be careful: `base` is the shared plumbing module, so only put genuinely universal modules there.

### Adding a new host

Create `modules/hosts/<name>.nix`:

```nix
{ config, ... }:

let
  modules = config.flake.modules.nixos;
in
{
  hosts.<name> = {
    system = "x86_64-linux";

    module = {
      imports = [
        modules.base
        modules.core
        modules.ssh
        # ...
      ];

      networking.hostId = "........";

      olympia.deploy.enable = true;
    };
  };
}
```

No central list needs updating; `import-tree` picks up the new file.

---

## 3. Expose it through Caddy (optional)

Caddy is enabled by importing `modules.caddy`. The caddy module itself only does two things:

```nix
services.caddy.enable = true;
networking.firewall.allowedTCPPorts = [ 80 443 ];
```

It does **not** configure virtual hosts. Add those with the native NixOS option:

```nix
services.caddy.virtualHosts."service.example.com".extraConfig = ''
  reverse_proxy 127.0.0.1:8080
'';
```

Prefer using the service's own address/port options and the registry host
instead of repeating literals:

```nix
services.caddy.virtualHosts.${config.olympia.services.myservice.host}.extraConfig = ''
  reverse_proxy ${config.services.myservice.address}:${toString config.services.myservice.port}
'';
```

### Where to put the Caddy config

There are two clean patterns.

**Pattern A — host owns the vhost.** The host imports both the service and Caddy:

```nix
imports = [
  modules.base
  modules.myservice
  modules.caddy
];

services.caddy.virtualHosts.${config.olympia.services.myservice.host}.extraConfig = ''
  reverse_proxy 127.0.0.1:${toString config.olympia.services.myservice.port}
'';
```

This is the simplest option when the service is only used on one host.

**Pattern B — service module owns the vhost.** The host imports Caddy once;
the service module adds its own vhost from its options. This is what
`modules/features/mesh.nix` does for Headscale. Do not import
`config.flake.modules.nixos.caddy` from the service module: importing it from
multiple modules duplicates its list-valued config.

```nix
_:

{
  flake.modules.nixos.myservice = { config, ... }: let
    svc = config.olympia.services.myservice;
  in {
    config = {
      services.myservice = {
        enable = true;
        address = "127.0.0.1";
        port = svc.port;
      };

      services.caddy.virtualHosts.${svc.host}.extraConfig = ''
        reverse_proxy ${config.services.myservice.address}:${toString config.services.myservice.port}
      '';
    };
  };
}
```

The host must include `modules.caddy` when using this pattern.

### Caddy notes

- Caddy handles TLS automatically. Point DNS at the host and make sure ports 80/443 are reachable.
- If the service is behind Caddy, bind it to `127.0.0.1` and do not open its port in the firewall.
- If the service is exposed directly, add `networking.firewall.allowedTCPPorts = [ ... ];` instead.
- Use one vhost key per hostname. Multiple modules can add different hostnames safely, but two modules should not both write `extraConfig` for the same hostname.
- For internal-only services, skip Caddy and expose them over Tailscale/Headscale instead.
- `services.caddy.email` is not set by the caddy module. Set it in the host module if you want ACME account emails.

### Ports

Cross-host service port numbers live in `modules/features/ports.nix` under
`olympia.ports`. The service registry entry points at the matching port, and
service modules, firewall rules, Caddy proxies, and the generated Headscale ACL
use the registry/port options instead of repeating literals.

Some services do not expose a NixOS port option. For example, Jellyfin and
slimserver have fixed application ports; their `olympia.ports` entries drive
the firewall, reverse proxy, and ACL only.

### Homepage entries

`modules/services/homepage.nix` runs [Homepage](https://gethomepage.dev) behind
Caddy. Entries are built from `olympia.services` in
`modules/features/registry.nix`; `name`, `description`, `icon`, `group`, and the
link (`https://<host><path>`) come from the registry entry. Set
`homepage = false` on an internal service to keep it off the dashboard.

Override an entry in the host module using its registry ID:

```nix
olympia.homepage.entries.vaultwarden = {
  name = "Vaultwarden";
  description = "Passwords and secrets";
  icon = "vaultwarden.png";
  settings.widget = {
    type = "search";
  };
};
```

`enable` can override the registry's `homepage` flag. The optional `settings`
attribute is passed through as raw Homepage service settings. The `group`
attribute can change the default group.

Service widgets are also declared in the registry entry under `widget`. The
widget `url` is derived automatically from `upstreamHost`, `port`, and `path`
(over the tailnet when `upstreamHost` is set). Keep API keys out of Nix by
referencing `{{HOMEPAGE_VAR_<NAME>}}` placeholders and supplying the matching
environment file through `olympia.homepage.environmentFiles`:

```nix
# Registry entry
sonarr.widget = {
  type = "sonarr";
  key = "{{HOMEPAGE_VAR_SONARR_API_KEY}}";
};

# Host module
olympia.homepage.environmentFiles = [ config.age.secrets.homepage-env.path ];
```

The environment file should contain entries such as
`HOMEPAGE_VAR_SONARR_API_KEY=...`.

You can also add an entry that is not in the registry by using an arbitrary
key and setting `href`:

```nix
olympia.homepage.entries.grafana = {
  name = "Grafana";
  href = "https://grafana.example.com";
};
```

---

## 4. Persist state

On impermanent hosts, state outside `/persist` is rolled back on boot. Add the
service's state directory to the shared helper:

```nix
config = {
  services.myservice.enable = true;
  olympia.persistence.directories = [ "/var/lib/myservice" ];
};
```

The helper is a no-op when the host does not import `modules.impermanent`, so
no extra guard is needed. It is defined in
`modules/infrastructure/options.nix`.

`olympia.persistencePath` defaults to `/persist`.

---

## 5. Add a secret

Secrets use agenix. `base` imports the agenix module, so `age.secrets` is available in every host.

1. Add the secret to `secrets/secrets.nix`:

```nix
{
  "myservice-env.age".publicKeys = [
    heimdall
    admin
  ];
}
```

2. Create the encrypted file:

```sh
agenix -e secrets/myservice-env.age
```

3. Reference it from the module or host:

```nix
age.secrets.myservice-env = {
  file = ../../secrets/myservice-env.age;
};

services.myservice.environmentFile = config.age.secrets.myservice-env.path;
```

The agenix identity path is derived from `olympia.persistencePath`:

```nix
age.identityPaths = [
  "${config.olympia.persistencePath}/etc/ssh/ssh_host_ed25519_key"
];
```

For a user password, `olympia.admins.<name>.passwordFile` already wires up `age.secrets` and `hashedPasswordFile`. Use that instead of setting `hashedPasswordFile` manually.

---

## 6. Full worked example: Vaultwarden

Module:

Registry entry in `modules/features/registry.nix`:

```nix
vaultwarden = {
  name = "Vaultwarden";
  description = "Passwords and secrets";
  icon = "vaultwarden.png";
  group = "Services";
  host = publicHost "vaultwarden";
  port = ports.vaultwarden;
};
```

Module:

```nix
# modules/services/vaultwarden.nix
_:

{
  flake.modules.nixos.vaultwarden =
    { config, lib, ... }:
    let
      svc = config.olympia.services.vaultwarden;
    in
    {
      config = {
        age.secrets.vaultwarden-env = {
          file = ../../secrets/vaultwarden-env.age;
        };

        services.vaultwarden = {
          enable = true;
          environmentFile = config.age.secrets.vaultwarden-env.path;

          config = {
            ROCKET_ADDRESS = "127.0.0.1";
            ROCKET_PORT = svc.port;
            DOMAIN = "https://${svc.host}";
            SIGNUPS_ALLOWED = false;
          };
        };

        services.caddy.virtualHosts.${svc.host}.extraConfig = ''
          reverse_proxy 127.0.0.1:${toString svc.port}
        '';

        olympia.persistence.directories = [ "/var/lib/vaultwarden" ];
      };
    };
}
```

Host:

```nix
imports = [
  modules.base
  modules.core
  modules.ssh
  modules.caddy
  modules.vaultwarden
  # ...
];
```

This gives you:

- Vaultwarden enabled and bound to localhost.
- Caddy enabled by the host import, with a reverse proxy vhost from the service module.
- The environment file loaded from agenix.
- `/var/lib/vaultwarden` persisted on impermanent hosts.
- No manual firewall changes, because Caddy owns ports 80/443.

---

## 7. Verify

```sh
nix fmt

# Does the module evaluate?
nix eval .#nixosConfigurations.heimdall.config.services.myservice.enable

# Does the whole host evaluate?
nix eval .#nixosConfigurations.heimdall.config.system.build.toplevel.drvPath

# Evaluate all flake outputs
nix flake check --no-build

# Build the host without switching
nixos-rebuild build --flake .#heimdall
```

Notes:

- New files must be tracked by git before flake evaluation. If you just created a module and `nix eval` says the flake module is missing, run `git add <file>` first.
- `nix flake check` checks the current system by default. For the `aarch64-linux` host, evaluate it directly or use `nix flake check --all-systems`.
- If the host uses a new secret, the `.age` file must exist before building.

---

## 8. Checklist

- [ ] Registry entry added to `modules/features/registry.nix` with host/path, port, and Homepage metadata.
- [ ] Module created under `modules/`, registered as `flake.modules.nixos.<name>`.
- [ ] Module reads host/port from `config.olympia.services.<id>` instead of duplicating them.
- [ ] Native NixOS options used; repo-specific options under `olympia.*`.
- [ ] Defaults use `lib.mkDefault` where hosts may override.
- [ ] Module imported by the intended host(s).
- [ ] Caddy vhost added if the service is public, and `modules.caddy` imported by the host.
- [ ] Homepage metadata set in the registry (`homepage = false` if no UI), with overrides in `olympia.homepage.entries.<id>` if needed.
- [ ] Service binds to `127.0.0.1` when behind Caddy.
- [ ] State directory added to `olympia.persistence.directories` if the host is impermanent.
- [ ] Secret added to `secrets/secrets.nix` and encrypted with `agenix`.
- [ ] `nix fmt`, `nix flake check --no-build`, and a host build all pass.
