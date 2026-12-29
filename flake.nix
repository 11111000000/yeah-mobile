{
  description = "Yeah Mobile: Android toolchain for building the Emacs APK";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs { inherit system; config.allowUnfree = true; };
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
      ANDROID_JAR = (builtins.head android.platforms) + "/android-36/android.jar";
      ANDROID_CC = "${android.ndk-bundle}/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android22-clang";
      SDK_BUILD_TOOLS = (builtins.head android.build-tools) + "/35.0.0";
      ANDROID_NDK = android.ndk-bundle;
    };
  };
}
