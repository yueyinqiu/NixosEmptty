{
  description = "NixOS module for emptty, a dead simple CLI display manager on TTY";

  outputs =
    { ... }:
    let
      module = import ./nixos-module;
    in
    {
      nixosModules = {
        emptty = module;
        default = module;
      };
    };
}
