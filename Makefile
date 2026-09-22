# Build steps for the course site. These assume quarto and lychee are already
# on PATH, which is what shell.nix provides — so run them as
#
#     nix-shell --run 'make check'
#
# or type `make check` inside an interactive `nix-shell`. CI does the former,
# which is the whole point: one command, same toolchain, laptop or runner.

.NOTPARALLEL:
.PHONY: all render check lint preview clean

all: check

# The guard is not paranoia: quizzes/ holds answer keys, the Pages site is
# public, and Quarto copies any file a page *links to* into _site regardless of
# `project.render`. `resources: ["!quizzes/**"]` does not stop it — that was
# tried and a linked canary CSV still landed in _site. So the only reliable
# check is on the output, and it lives here rather than in `check:` because
# publish.yml runs `make render` while only link-check.yml runs `make check`.
#
# The second guard is a different failure: GitHub Pages will not serve a path
# whose last segment starts with a dot. Such a file renders into _site and
# passes the link check against it, then 404s in production — so the local
# build is green and the site is broken. A `resources/.nanorc` cost one course
# a class that way. Ship it without the dot and have the page say to rename it.
render:
	quarto render
	@if [ -e _site/quizzes ]; then \
		echo "ERROR: _site/quizzes/ exists, so something on the site links into"; \
		echo "quizzes/ and this render would publish an answer key."; \
		echo "Find the link and remove it — do not add an exclusion."; \
		exit 1; \
	fi
	@dotfiles=$$(find _site -name '.*'); \
	if [ -n "$$dotfiles" ]; then \
		echo "ERROR: _site holds paths GitHub Pages will not serve:"; \
		echo "$$dotfiles"; \
		echo "Rename the source without the leading dot and fix what links to it."; \
		exit 1; \
	fi

# An invalid workflow fails in 0 seconds with no log to read, so lint before
# that can happen. Note it only checks the workflows, not the site.
lint:
	actionlint

# Renders from scratch, because a stale _site can hide a page you deleted or a
# link you broke. This is the gate CI enforces; run it before pushing.
check: lint clean render
	lychee --config config/lychee.toml --no-progress _site README.md

preview:
	quarto preview

# .quarto/ caches a parse index per input file, and a stale entry there survives
# a _site wipe: the render then writes an old body under a fresh timestamp, so
# the output looks rebuilt and is not. Seen 2026-09-22.
clean:
	rm -rf _site .quarto
