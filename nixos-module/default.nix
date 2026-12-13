{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
{
  imports = [
    (import ./options.nix {
      lib = lib;
      pkgs = pkgs;
    })
  ];

  config = lib.mkIf config.services.displayManager.emptty.enable (
    import ./config.nix {
      config = config;
      lib = lib;
      pkgs = pkgs;
      utils = utils;
    }
  );
}
