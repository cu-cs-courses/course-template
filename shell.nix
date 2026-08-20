# The pin itself lives in config/nixpkgs.nix, which CI also hands to `NIX_PATH`
# so that both routes to nixpkgs resolve to the same store path.
{
  pkgs ? import ./config/nixpkgs.nix { },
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
