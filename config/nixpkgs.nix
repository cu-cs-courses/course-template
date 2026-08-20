# The nixpkgs pin, kept in its own file so that `shell.nix` and `NIX_PATH` can
# share one copy of it. CI points `NIX_PATH` here (see publish.yml): without it
# `nix-shell` cannot resolve `<nixpkgs>` to find bashInteractive and prints
# "error: file 'nixpkgs' was not found in the Nix search path" on every render.
# The runner account is a systemd DynamicUser with no channels, so there is
# nothing else for that lookup to find.
#
# Pinned to nixos-25.05: quarto 1.7.30 + pandoc 3.6 render cleanly together.
# Newer nixpkgs (unstable/26.05) ship quarto 1.9+/1.10 which emit
# `syntax-highlighting` in their pandoc defaults; the pandoc they are paired
# with (3.7) only accepts `highlight-style`, so `quarto render` fails with an
# Aeson exception. Track the upstream fix and unpin when it lands.
#
# A commit rather than the branch head, and with a `sha256`: that makes the
# fetch a fixed-output derivation, which nix resolves straight from the store
# and never refetches. Without the hash it goes through the tarball cache under
# XDG_CACHE_HOME instead — and CI points that at a per-job temp dir, so every
# run re-downloaded and re-unpacked nixpkgs, ~40s a job. To bump, take the new
# branch head and its `nix-prefetch-url --unpack <tarball>` hash.
#
# This evaluates to the nixpkgs function, not to a package set, so that
# `import <nixpkgs> { }` works the same way it would against a channel.
import (fetchTarball {
  url = "https://github.com/NixOS/nixpkgs/archive/ac62194c3917d5f474c1a844b6fd6da2db95077d.tar.gz";
  sha256 = "0v6bd1xk8a2aal83karlvc853x44dg1n4nk08jg3dajqyy0s98np";
})
