LUA_FILES := $(shell find scripts tests -name '*.lua')
BUSTED_BIN := $(shell command -v busted 2>/dev/null || command -v lua-busted 2>/dev/null || echo "")
ARCH_BUSTED_BIN := $(shell ls /usr/lib/luarocks/rocks-*/busted/*/bin/busted 2>/dev/null | head -n 1)

.PHONY: deps lint format format-check lsp-check check check-ci test doc-check patch-check patch-check-refresh patch-audit profile-authoring-reference profile-item-check release package tool-info

deps:
	git config core.hooksPath scripts/hooks

LUACHECK_BIN := $(CURDIR)/bin/luacheck

lint:
	$(LUACHECK_BIN) $(LUA_FILES)

format:
	stylua $(LUA_FILES)

format-check:
	stylua --check $(LUA_FILES)

lsp-check:
	@mkdir -p build/luals-log
	lua-language-server --configpath=.luarc.json --check=. --check_format=pretty --logpath=build/luals-log

doc-check:
	@scripts/doc-check.sh

patch-check:
	@scripts/patch-check.sh

patch-check-refresh:
	@scripts/patch-check.sh --refresh

patch-audit: patch-check-refresh check-ci

# Exports the item catalog Darktide caches locally through the sibling darktide-devkit checkout.
profile-authoring-reference:
	@set -eu; catalog=$$(mktemp); trap 'rm -f "$$catalog"' EXIT HUP INT TERM; \
		python3 ../darktide-devkit/tools/item_catalog.py export --out "$$catalog"; \
		python3 scripts/profile-authoring-reference.py generate --item-catalog "$$catalog"

# Checks every item id in the bot templates and outfit tiers against the same cached catalog.
profile-item-check:
	@set -eu; catalog=$$(mktemp); trap 'rm -f "$$catalog"' EXIT HUP INT TERM; \
		python3 ../darktide-devkit/tools/item_catalog.py export --out "$$catalog"; \
		lua scripts/profile_template_check.lua "$(CURDIR)" ../Darktide-Source-Code "$$catalog"

check: format lint lsp-check test patch-check doc-check

check-ci: format-check lint lsp-check test patch-check doc-check

test:
	@if [ -d tests ]; then \
		if [ -n "$(BUSTED_BIN)" ]; then \
			"$(BUSTED_BIN)"; \
		elif [ -n "$(ARCH_BUSTED_BIN)" ]; then \
			lua "$(ARCH_BUSTED_BIN)"; \
		else \
			echo "No busted runner found on PATH or in /usr/lib/luarocks."; \
			exit 1; \
		fi; \
	else \
		echo "No tests directory; skipping busted."; \
	fi

tool-info:
	@echo "make lint -> $(LUACHECK_BIN)"
	@echo "system luacheck: $$(command -v luacheck || echo missing)"
	@echo "system busted: $$(command -v busted || echo missing)"
	@echo "system lua-busted: $$(command -v lua-busted || echo missing)"
	@echo "arch luarocks busted: $(if $(ARCH_BUSTED_BIN),$(ARCH_BUSTED_BIN),missing)"
	@echo "stylua: $$(command -v stylua || echo missing)"
	@echo "lua-language-server: $$(command -v lua-language-server || echo missing)"

package:
	@rm -f BetterBots.zip
	@cd .. && zip -9 BetterBots/BetterBots.zip \
		BetterBots/BetterBots.mod \
		BetterBots/scripts/mods/BetterBots/*.lua
	@echo "Created BetterBots.zip"
	@unzip -l BetterBots.zip

release:
	@scripts/release.sh $(VERSION)
