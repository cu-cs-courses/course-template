# The nixpkgs pin, kept in its own file so that `shell.nix` and `NIX_PATH` can
# share one copy of it. CI points `NIX_PATH` here (see publish.yml): without it
# `nix-shell` cannot resolve `<nixpkgs>` to find bashInteractive and prints
# "error: file 'nixpkgs' was not found in the Nix search path" on every render.
# The runner account is a systemd DynamicUser with no channels, so there is
# nothing else for that lookup to find.
#
# Pinned to nixos-26.11, of 2026-12-23: Quarto 1.11.9 and pandoc 3.11. Until
# 2026-12-26 the pin was nixos-25.05 (Quarto 1.7.30, pandoc 3.6), since
# nixpkgs' Quarto failed under any newer pandoc on `syntax-highlighting`:
# https://github.com/NixOS/nixpkgs/issues/519484, fixed by PR 569134, which
# reached nixos-26.11. From Quarto 1.10 the syllabus PDF is made with lualatex,
# which is why shell.nix's texlive has lualatex-math, luacolor and lua-ul.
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
  url = "https://github.com/NixOS/nixpkgs/archive/a70507a5bf7d2cf17e49402ec3da4471a4d2867d.tar.gz";
  sha256 = "0b7a6fg3k4syiw8idcv7dj42dhszdr8lrbggkg6287jpnqhzgcpk";
})
