{
  description = "NixOS module for emptty, a dead simple CLI display manager on TTY";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    {
      self,
      nixpkgs,
      ...
    }:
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
