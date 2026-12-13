# Build steps for the course site. These assume quarto and lychee are already
# on PATH, which is what shell.nix provides — so run them as
#
#     nix-shell --run 'make check'
#
# or type `make check` inside an interactive `nix-shell`. CI does the former,
# which is the whole point: one command, same toolchain, laptop or runner.

.NOTPARALLEL:
.PHONY: all render check lint sidebar preview clean

all: check

# Directories holding answer keys: quizzes/ is each quiz's YAML and the CSV made
# from it. Add a directory here the day it is made: an exam's key and solution
# (exams/m1-key), an autograder's rubrics, reference solutions. A path under a
# directory that also has pages, such as exams/, is listed by its own name,
# since exams/ itself is meant to reach _site.
KEYS = quizzes

# The guard is not paranoia: KEYS holds answer keys, the Pages site is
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
	@for key in $(KEYS); do \
		if [ -e "_site/$$key" ]; then \
			echo "ERROR: _site/$$key/ exists, so something on the site links into"; \
			echo "$$key/ and this render would publish an answer key."; \
			echo "Find the link and remove it — do not add an exclusion."; \
			exit 1; \
		fi; \
	done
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
#
# It renders a copy of the tree, never the tree itself. A running `quarto
# preview` holds _site and .quarto, and a second render into them leaves the
# loser's .quarto/idx/<file>.json newer than its source with the old body
# inside, so the preview keeps showing a page no edit reaches (what `clean` is
# for). So `check` copies everything but _site, .quarto and .git to CHECK_DIR
# and renders the copy from scratch. The preview is untouched, and the copy is
# the from-scratch render CI makes on a fresh clone. lychee reads the copy's
# .gitignore the same with no .git beside it: the same totals either way,
# measured 2026-10-03. `make render` still writes in place, for publish.yml.
CHECK_DIR ?= /tmp/site-check-$(notdir $(patsubst %/,%,$(dir $(CURDIR))))-$(notdir $(CURDIR))

# exams/ is listed in the sidebar by hand (_quarto.yml says why), so a new page
# there is published with no way to reach it until its href: line is added. In
# CMSC 120 that was missed for two exams in a row, and a student asked where the
# second one was two days before it. A page marked draft: true is not published
# and is left alone. Add a directory to SIDEBAR_DIRS if it is listed by hand too.
SIDEBAR_DIRS = exams

sidebar:
	@missing=""; \
	for f in $(foreach d,$(SIDEBAR_DIRS),$(wildcard $(d)/*.qmd)); do \
		if head -20 "$$f" | grep -q '^draft: true'; then continue; fi; \
		grep -q "href: $$f" _quarto.yml || missing="$$missing $$f"; \
	done; \
	if [ -n "$$missing" ]; then \
		echo "ERROR: these pages are not in the sidebar (_quarto.yml lists them by"; \
		echo "hand):$$missing"; \
		echo "Add an href: line for each under its section."; \
		exit 1; \
	fi

check: lint sidebar
	@test -n "$(CHECK_DIR)" || { echo "CHECK_DIR is empty"; exit 1; }
	rm -rf "$(CHECK_DIR)" && mkdir -p "$(CHECK_DIR)"
	tar -C . --exclude=./_site --exclude=./.quarto --exclude=./.git -cf - . | tar -C "$(CHECK_DIR)" -xf -
	$(MAKE) -C "$(CHECK_DIR)" render
	cd "$(CHECK_DIR)" && lychee --config config/lychee.toml --no-progress _site README.md
	@echo "checked a copy in $(CHECK_DIR); this tree's _site and .quarto were not touched"

# Over SSH the preview is for another machine. There is no desktop to open a
# browser on, and quarto falls back to a text-mode one in the terminal it was
# started from; and a page bound to 127.0.0.1, quarto's default, cannot be
# reached from anywhere else. So a session with SSH_CONNECTION set gets
# --no-browser and binds every interface, and one at the desktop keeps the tab
# and localhost. PREVIEW_HOST=0.0.0.0 binds every interface from the desktop
# too, for a phone. Artem, 2026-10-19 and 2026-10-20, ssh'd into the machine
# that hosts the preview: "it should be 0.0.0.0 instead of localhost".
PREVIEW_HOST ?= $(if $(SSH_CONNECTION),0.0.0.0,)

preview:
	quarto preview $(if $(PREVIEW_HOST),--host $(PREVIEW_HOST),) $(if $(SSH_CONNECTION),--no-browser,)

# .quarto/ caches a parse index per input file, and a stale entry there survives
# a _site wipe: the render then writes an old body under a fresh timestamp, so
# the output looks rebuilt and is not. Seen 2026-09-22.
clean:
	rm -rf _site .quarto
