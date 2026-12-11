LUA_FILES := $(shell find scripts tests -name '*.lua')
MOD_FILES := BetterBots.mod $(wildcard scripts/mods/BetterBots/*.lua)
SH_FILES := $(wildcard scripts/*.sh) scripts/hooks/commit-msg scripts/hooks/pre-commit
LUACHECK ?= luacheck
# busted on LuaJIT, the game's Lua: Arch's lua51-busted, else a busted on PATH (CI installs it for LuaJIT).
BUSTED_LUAJIT := $(firstword $(wildcard /usr/lib/luarocks/rocks-5.1/busted/*/bin/busted))
BUSTED ?= $(if $(BUSTED_LUAJIT),luajit $(BUSTED_LUAJIT),busted)

.PHONY: deps lint format format-check lsp-check type check check-ci test doc-check patch-check patch-check-refresh patch-audit profile-authoring-reference profile-item-check release package tool-info

deps:
	git config core.hooksPath scripts/hooks

# The mod parses as LuaJIT, the game's Lua, before luacheck, ruff and shellcheck.
lint:
	@for f in $(MOD_FILES); do luajit -e "assert(loadfile('$$f'))" || exit 1; done
	$(LUACHECK) $(LUA_FILES)
	uv run ruff check .
	shellcheck $(SH_FILES)

format:
	stylua $(LUA_FILES)
	uv run ruff format .

format-check:
	stylua --check $(LUA_FILES)
	uv run ruff format --check .

lsp-check:
	@mkdir -p build/luals-log
	lua-language-server --configpath=.luarc.json --check=. --check_format=pretty --logpath=build/luals-log

type:
	uv run pyright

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
		luajit scripts/profile_template_check.lua "$(CURDIR)" ../Darktide-Source-Code "$$catalog"

check: format lint lsp-check type test patch-check doc-check

check-ci: format-check lint lsp-check type test patch-check doc-check

test:
	$(BUSTED)

tool-info:
	@echo "luacheck: $$(command -v $(LUACHECK) || echo missing)"
	@echo "busted: $(BUSTED)"
	@echo "luajit: $$(command -v luajit || echo missing)"
	@echo "stylua: $$(command -v stylua || echo missing)"
	@echo "lua-language-server: $$(command -v lua-language-server || echo missing)"
	@echo "shellcheck: $$(command -v shellcheck || echo missing)"
	@echo "uv: $$(command -v uv || echo missing)"

package:
	@rm -f BetterBots.zip
	@cd .. && zip -9 BetterBots/BetterBots.zip \
		BetterBots/BetterBots.mod \
		BetterBots/scripts/mods/BetterBots/*.lua
	@echo "Created BetterBots.zip"
	@unzip -l BetterBots.zip

release:
	@scripts/release.sh $(VERSION)
