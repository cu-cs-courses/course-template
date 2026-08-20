# Pin to nixos-25.05: quarto 1.7.30 + pandoc 3.6 render cleanly together.
# Newer nixpkgs (unstable/26.05) ship quarto 1.9+/1.10 which emit
# `syntax-highlighting` in their pandoc defaults; the pandoc they are
# paired with (3.7) only accepts `highlight-style`, so `quarto render`
# fails with an Aeson exception. Track the upstream fix and unpin when it
# lands.
#
# A commit rather than the branch head, and with a `sha256`: that makes the
# fetch a fixed-output derivation, which nix resolves straight from the store
# and never refetches. Without the hash it goes through the tarball cache
# under XDG_CACHE_HOME instead — and CI points that at a per-job temp dir, so
# every run re-downloaded and re-unpacked nixpkgs, ~40s a job. To bump, take
# the new branch head and its `nix-prefetch-url --unpack <tarball>` hash.
{
  pkgs ? import
    (fetchTarball {
      url = "https://github.com/NixOS/nixpkgs/archive/ac62194c3917d5f474c1a844b6fd6da2db95077d.tar.gz";
      sha256 = "0v6bd1xk8a2aal83karlvc853x44dg1n4nk08jg3dajqyy0s98np";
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
