{ pkgs ? import <nixpkgs> { } }:

pkgs.mkShell {
  packages = with pkgs; [
    quarto  # site generator
    lychee  # link checker
  ];
}
