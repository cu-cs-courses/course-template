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
    #
    # paratype is here for a font, not a .sty: syllabus.qmd asks LaTeX for
    # `PT Sans` by family name, and fontspec resolves that through fontconfig.
    # On the self-hosted NixOS box the system has it and the build passed for
    # months; on a GitHub runner nothing does, so the fallback path died at the
    # PDF. Shipping the font inside texlive fixes it without a fontconfig
    # shellHook, because nix's texlive wrapper points FONTCONFIG_FILE at a
    # config that already lists texmf-dist/fonts — which is where paratype's
    # PTS*.ttf land.
    #
    # lualatex-math, luacolor and lua-ul are for Quarto 1.10 and later, which
    # make the syllabus PDF with lualatex rather than xelatex.
    (texliveSmall.withPackages (ps: with ps; [
      soul enumitem paratype lualatex-math luacolor lua-ul
    ]))
    lychee     # link checker
    gnumake    # drives the Makefile that CI and local builds share
    actionlint # workflow linter; catches context-scope errors CI can only
               # report as a 0-second "workflow file issue"
  ];
}
