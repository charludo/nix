{ lib, private-settings, ... }:
{
  imports = [
    ./locale.nix
    ./nix.nix
    ./nixpkgs.nix
    ./openssh.nix
    ./shell.nix
  ];

  age.enable = true;
  users.mutableUsers = false;

  console.keyMap = lib.mkDefault "us-acentos";
  security.pki.certificateFiles = [ private-settings.caIssuing1.root ];
  networking.domain = lib.mkDefault private-settings.domains.ad;
  networking.search = [ private-settings.domains.ad ];

  system.activationScripts.binbash.text = ''
    mkdir -p -m 0755 /usr/bin
    ln -sfn /run/current-system/sw/bin/bash /usr/bin/bash
    # binsh turns /bin into a symlink and rmdirs the old directory, which fails while bash is still in it
    if [ -d /bin ] && [ ! -L /bin ]; then rm -f /bin/bash; fi
  '';
  system.activationScripts.binsh.deps = [ "binbash" ];

  system.stateVersion = lib.mkDefault "23.11";
}
