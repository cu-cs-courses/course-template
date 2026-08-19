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
    # LaTeX for the syllabus PDF. scheme-small is TinyTeX's rough equivalent;
    # the extras are what pandoc's default template wants on top of it. They
    # have to be declared here because Quarto's fallback is to fetch missing
    # packages with tlmgr, which cannot write to the read-only Nix store —
    # hence latex-auto-install: false in syllabus.qmd. Adds ~530MB.
    (texliveSmall.withPackages (ps: with ps; [ soul enumitem ]))
    lychee     # link checker
    gnumake    # drives the Makefile that CI and local builds share
    actionlint # workflow linter; catches context-scope errors CI can only
               # report as a 0-second "workflow file issue"
  ];
}
