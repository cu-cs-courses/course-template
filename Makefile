# Build steps for the course site. These assume quarto and lychee are already
# on PATH, which is what shell.nix provides — so run them as
#
#     nix-shell --run 'make check'
#
# or type `make check` inside an interactive `nix-shell`. CI does the former,
# which is the whole point: one command, same toolchain, laptop or runner.

.NOTPARALLEL:
.PHONY: all render check preview clean

all: check

render:
	quarto render

# Renders from scratch, because a stale _site can hide a page you deleted or a
# link you broke. This is the gate CI enforces; run it before pushing.
check: clean render
	lychee --config config/lychee.toml --no-progress _site README.md

preview:
	quarto preview

clean:
	rm -rf _site
