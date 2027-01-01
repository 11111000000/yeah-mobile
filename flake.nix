{
  description = "Yeah Mobile: Android toolchain for building the Emacs APK";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs {
      inherit system;
      config.allowUnfree = true;
      # ncurses5's man output carries alias symlinks whose targets the
      # man split lost; the hook refuses the derivation and the build
      # cannot re-realize it after a GC swept the cached output
      # (measured 2027-01-01, the v0.89 build).  The man pages are not
      # part of the APK.
      overlays = [ (final: prev: {
        ncurses5 = prev.ncurses5.overrideAttrs (old: {
          dontCheckForBrokenSymlinks = true;
        });
      }) ];
    };
    android = pkgs.androidenv.composeAndroidPackages {
      cmdLineToolsVersion = "11";
      platformVersions = [ "36" ];
      # 35.0.0, not 34: zipalign learned -P <pagesize_kb> (the 16 KB
      # alignment of the build) only in build-tools 35; the 34.0.0 pin
      # made `nix develop -c ./scripts/build-yeah-mobile.sh` fail at
      # the zipalign step on a fresh environment (2026-12-29).
      buildToolsVersions = [ "35.0.0" ];
      includeNDK = true;
      ndkVersion = "27.2.12479018";
      includeEmulator = false;
      includeSources = false;
      includeSystemImages = false;
    };
    # The composed ndk-bundle keeps the NDK under libexec as well;
    # its root carries only the bin/ndk-build wrapper (2026-12-29).
    ndkRoot = android.ndk-bundle + "/libexec/android-sdk/ndk/27.2.12479018";
  in {
    packages.${system} = {
      sdk = android.platform-tools;
      ndk = android.ndk-bundle;
    };
    devShells.${system}.default = pkgs.mkShellNoCC {
      buildInputs = [
        android.platform-tools
        android.ndk-bundle
        pkgs.gcc pkgs.jdk17 pkgs.zip pkgs.unzip pkgs.imagemagick
        pkgs.librsvg
        (builtins.head android.platforms)
        (builtins.head android.build-tools)
        pkgs.autoconf
        pkgs.m4
        pkgs.texinfo
        pkgs.ncurses
        pkgs.gnutar
        pkgs.gzip
      ];
      ANDROID_JAR = (builtins.head android.platforms) + "/libexec/android-sdk/platforms/android-36/android.jar";
      ANDROID_CC = "${ndkRoot}/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android22-clang";
      # The composed derivation keeps the tools under libexec, not at
      # its root: <drv>/35.0.0 does not exist (measured 2026-12-29).
      SDK_BUILD_TOOLS = (builtins.head android.build-tools) + "/libexec/android-sdk/build-tools/35.0.0";
      ANDROID_NDK = ndkRoot;
    };
  };
}
