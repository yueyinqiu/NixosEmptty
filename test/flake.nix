{
  description = "NixosEmptty tests";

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
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      module = import ../nixos-module;
    in
    {
      checks.${system}.default = pkgs.testers.runNixOSTest {
        name = "emptty";

        nodes.machine =
          { ... }:
          {
            imports = [ module ];

            users.users.alice = {
              isNormalUser = true;
              password = "alice";
            };

            services.displayManager.emptty = {
              enable = true;
              settings = {
                FG_COLOR = "LIGHT_BLACK";
                VERTICAL_SELECTION = true;
                INDENT_SELECTION = 4;
              };
            };
            services.displayManager.autoLogin = {
              enable = true;
              user = "alice";
            };
          };

        testScript = builtins.readFile ./test-script.py;
      };
    };
}
