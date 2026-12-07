# Prizrak-Box, repackaged from the official Linux release artifacts.
#
# Why from the release and not from source: legiz-ru/Prizrak-Box is the public
# release + documentation repository. The application itself lives in the
# private repositories legiz-ru/pxd-src (desktop), legiz-ru/pxa-src (Android)
# and the private Go modules prizrak-go-kit / prizrak-box-service, which the
# release workflow checks out with a fine-grained token (see
# .github/workflows/release.yml). There is therefore no source tree a Nix
# build could compile, and this package does what the .deb/.rpm/prizrak-box-bin
# packages already do: it repacks the published build.
#
# The payload comes from the pacman package (linux-<arch>-aur.tar.zst) rather
# than the .deb, because it is the smallest and is a plain usr/ tree: no ar
# container, no maintainer scripts to strip.
#
# Layout matters. The GUI resolves the core (px) and the TUN helper
# (px-service) as siblings of its own executable, so the three binaries must
# stay together in $out/lib/prizrak-box. PRIZRAK_PX_BIN and
# PRIZRAK_PX_SERVICE_BIN are exported as well, but the sibling layout is the
# mechanism the upstream packages rely on.
{
  lib,
  stdenv,
  fetchurl,
  zstd,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libayatana-appindicator,
  libGL,
  libX11,
  libXcomposite,
  libXcursor,
  libXdamage,
  libXext,
  libXfixes,
  libXi,
  libXrandr,
  libXrender,
  libxkbcommon,
  pango,
  systemd,
  wayland,
  adwaita-icon-theme,
  hicolor-icon-theme,
  xdg-utils,
}:

let
  sources = {
    x86_64-linux = {
      asset = "linux-amd64-aur.tar.zst";
      hash = "sha256-iZVSoaJK1QwGpqNzzVfBcRy5i2vS5S+X4PccAVKtzrg=";
    };
    aarch64-linux = {
      asset = "linux-arm64-aur.tar.zst";
      hash = "sha256-5rxRaMUfew9qPx7vFL+6NdIXj+0nuaX4TFlqIMAj7kY=";
    };
  };
  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "prizrak-box: no release artifact for ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "prizrak-box";
  version = "2.0.0";

  src = fetchurl {
    url = "https://github.com/legiz-ru/Prizrak-Box/releases/download/v${finalAttrs.version}/${source.asset}";
    hash = source.hash;
  };

  nativeBuildInputs = [
    zstd
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    alsa-lib
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libayatana-appindicator
    libGL
    libX11
    libXcomposite
    libXcursor
    libXdamage
    libXext
    libXfixes
    libXi
    libXrandr
    libXrender
    libxkbcommon
    pango
    # libstdc++/libgcc_s for the Rust binary
    stdenv.cc.cc.lib
    wayland
  ];

  # udev (libudev) is dlopen'd for the process/traffic view; also the
  # gsettings schemas and the icon themes the wrapper points at.
  runtimeDependencies = [
    (lib.getLib systemd)
    adwaita-icon-theme
    hicolor-icon-theme
  ];

  # The tarball is a pacman package: usr/ plus .PKGINFO/.MTREE/.INSTALL. The
  # .INSTALL hooks run `px-service -install`, which writes
  # /etc/systemd/system — done by nix/module.nix instead, declaratively.
  unpackPhase = ''
    runHook preUnpack
    tar --zstd -xf ${finalAttrs.src}
    runHook postUnpack
  '';

  dontBuild = true;
  dontConfigure = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/bin $out/share
    cp -r usr/lib/prizrak-box $out/lib/prizrak-box
    cp -r usr/share/applications usr/share/icons usr/share/polkit-1 $out/share/

    # The shipped symlink points at /usr/lib; ours points at the wrapped copy.
    ln -s ../lib/prizrak-box/prizrak-box $out/bin/prizrak-box

    # The policy hardcodes /usr/lib/prizrak-box. pkexec checks exec.path
    # against the path it was invoked with, so a store path must match here or
    # the prompt falls back to a generic "Authentication is required to run
    # <path>" (and refuses to run at all on some desktops).
    substituteInPlace $out/share/polkit-1/actions/com.legiz-ru.prizrak-box.policy \
      --replace-fail "/usr/lib/prizrak-box/" "$out/lib/prizrak-box/"

    runHook postInstall
  '';

  # GSettings schemas, the pixbuf loaders cache and XDG_DATA_DIRS (icon themes
  # + our .desktop) are not found by a store binary on their own. Adwaita and
  # hicolor are on XDG_DATA_DIRS because the app searches the icon themes for
  # the tray/dashboard icons and falls back to pixmaps.
  #
  # libayatana-appindicator is dlopen'd by libappindicator-sys, so it is not a
  # NEEDED entry and autoPatchelf never puts it on the RPATH: it has to be on
  # LD_LIBRARY_PATH or the app panics on startup ("Failed to load
  # ayatana-appindicator3 or appindicator3 dynamic library").
  postFixup = ''
    wrapProgram $out/lib/prizrak-box/prizrak-box \
      --set PRIZRAK_PX_BIN $out/lib/prizrak-box/px \
      --set PRIZRAK_PX_SERVICE_BIN $out/lib/prizrak-box/px-service \
      --suffix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ libayatana-appindicator ]}" \
      --prefix XDG_DATA_DIRS : "$out/share" \
      --prefix XDG_DATA_DIRS : "${adwaita-icon-theme}/share" \
      --prefix XDG_DATA_DIRS : "${hicolor-icon-theme}/share" \
      --prefix XDG_DATA_DIRS : "${gtk3}/share/gsettings-schemas/${gtk3.name}" \
      --prefix XDG_DATA_DIRS : "${glib}/share/gsettings-schemas/${glib.name}" \
      --prefix PATH : "${lib.makeBinPath [ xdg-utils ]}" \
      --set GDK_PIXBUF_MODULE_FILE "${gdk-pixbuf}/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache"
  '';

  # Keeps the packaged version and both per-architecture hashes in step with
  # the release. update-feed/stable.json is the machine-readable release index
  # the in-app updater reads, and it carries the SHA-256 of every asset.
  passthru.updateScript = ./update.sh;

  meta = {
    description = "A Simple Mihomo GUI (prebuilt Rust + Slint build)";
    longDescription = ''
      A cross-platform proxy client built on the Mihomo (Clash.Meta) core, with
      subscriptions, routing, TUN mode and a connections view.

      This package repacks the project's official Linux release artifacts: the
      application sources (legiz-ru/pxd-src, legiz-ru/prizrak-go-kit,
      legiz-ru/prizrak-box-service) are not public, so nothing can be built
      from source here.
    '';
    homepage = "https://github.com/legiz-ru/Prizrak-Box";
    downloadPage = "https://github.com/legiz-ru/Prizrak-Box/releases";
    changelog = "https://github.com/legiz-ru/Prizrak-Box/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = [ ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    mainProgram = "prizrak-box";
  };
})
