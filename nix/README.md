# Nix

Prizrak-Box is packaged for Nix and NixOS from the official Linux release
artifacts. The application sources are not public, so this is a repackaging
package (the same approach as the `.deb`, `.rpm` and AUR packages), not a
build from source.

## Quick start

Run the app without installing it system-wide:

```bash
nix run github:legiz-ru/Prizrak-Box
```

Or install it into your profile:

```bash
nix profile install github:legiz-ru/Prizrak-Box
```

## NixOS

The package alone gives you the app, its desktop entry, the icon and the
`prizrak-box://` link handler. TUN mode needs a privileged helper, and
upstream installs it from a post-install script that writes to
`/etc/systemd/system` — which is immutable on NixOS. The module declares that
service instead:

```nix
{
  inputs.prizrak-box.url = "github:legiz-ru/Prizrak-Box";

  # in your nixosSystem modules:
  imports = [ inputs.prizrak-box.nixosModules.default ];

  programs.prizrak-box.enable = true;
}
```

| Option | Default | Meaning |
|---|---|---|
| `programs.prizrak-box.enable` | `false` | Install the package and the link handler. |
| `programs.prizrak-box.package` | `pkgs.prizrak-box` | Package to use (the module brings the overlay). |
| `programs.prizrak-box.tunService.enable` | `true` | Declare `PrizrakBoxService.service`, the root helper TUN mode talks to. |

With the service declared, turn TUN on in the app as usual — do not press
"Install Service": that button runs `px-service -install` and fails on NixOS,
which is expected.

### Updating

NixOS manages the package, so the in-app updater is not used: it would install
a `.deb`/`.rpm`/pacman package behind Nix's back. Update the flake input:

```bash
nix flake update prizrak-box     # or: nix flake update
```

`nix/update.sh` in this repository bumps the package itself (version and both
per-architecture hashes) from the release feed; it is wired up as
`passthru.updateScript`, so `nix-update --flake prizrak-box` works too.

## Binary cache

Builds are pushed to [prizrak-box.cachix.org](https://prizrak-box.cachix.org)
by this fork. To substitute instead of building:

```nix
{
  nix.settings.substituters = [ "https://prizrak-box.cachix.org" ];
  nix.settings.trusted-public-keys = [
    "prizrak-box.cachix.org-1:Lb++hmVd6bWD/p+DKsPOrtxEGfpLqAIxhF6dq6vDTR8="
  ];
}
```

Without the cache the package still builds without compiling anything — it
downloads the ~85 MB release tarball and `patchelf`s it. Substitute from the
cache if you would rather not pull that twice.

## Platforms

`x86_64-linux` and `aarch64-linux`, matching the released Linux artifacts.
Windows, macOS, Android and iOS are installed from the releases page as
described in [the install guide](https://docs.prizrak.app/install/).
