# Pin to nixos-25.05: quarto 1.7.30 + pandoc 3.6 render cleanly together.
# Newer nixpkgs (unstable/26.05) ship quarto 1.9+/1.10 which emit
# `syntax-highlighting` in their pandoc defaults; the pandoc they are
# paired with (3.7) only accepts `highlight-style`, so `quarto render`
# fails with an Aeson exception. Track the upstream fix and unpin when it
# lands.
{
  pkgs ? import
    (fetchTarball {
      url = "https://github.com/NixOS/nixpkgs/archive/refs/heads/nixos-25.05.tar.gz";
    })
    { },
}:

pkgs.mkShell {
  packages = with pkgs; [
    quarto     # site generator
    lychee     # link checker
    gnumake    # drives the Makefile that CI and local builds share
    actionlint # workflow linter; catches context-scope errors CI can only
               # report as a 0-second "workflow file issue"
  ];
}
