local function read_file(path)
	local handle = assert(io.open(path, "r"))
	local source = assert(handle:read("*a"))
	handle:close()
	return source
end

local function run_command(command)
	local handle = assert(io.popen(command))
	local output = assert(handle:read("*a"))
	local ok = handle:close()

	assert.is_true(ok)

	return output
end

local function shell_quote(value)
	return "'" .. (value:gsub("'", "'\\''")) .. "'"
end

local function write_file(path, content)
	local handle = assert(io.open(path, "w"))
	assert(handle:write(content))
	handle:close()
end

-- Runs a shell command and returns combined output plus exit code. The code is
-- echoed by the shell so this works regardless of io.popen():close() semantics.
local function capture(command)
	local handle = assert(io.popen("{ " .. command .. "; } 2>&1; printf '\\n__exit=%s\\n' \"$?\""))
	local output = assert(handle:read("*a"))
	handle:close()
	local code = tonumber(output:match("__exit=(%d+)%s*$"))
	return output, code
end

-- Sandbox for running scripts/release.sh end to end without touching the real
-- repository or GitHub: a throwaway git repo whose `origin` is a local bare
-- repo, global/system git config disabled, and stub `make`, `gh` and `zip`
-- first on PATH. Stubs append their argv to a log so tests can prove that no
-- push or upload happened.
local RELEASE_ENV = table.concat({
	"GIT_CONFIG_GLOBAL=/dev/null",
	"GIT_CONFIG_NOSYSTEM=1",
	"GIT_AUTHOR_NAME=release-spec",
	"GIT_AUTHOR_EMAIL=release-spec@example.invalid",
	"GIT_COMMITTER_NAME=release-spec",
	"GIT_COMMITTER_EMAIL=release-spec@example.invalid",
}, " ")

local function make_release_sandbox()
	local script = run_command("pwd"):gsub("%s+$", "") .. "/scripts/release.sh"
	local root = run_command("mktemp -d"):gsub("%s+$", "")
	assert.is_truthy(root:match("^/"))

	local sandbox = {
		root = root,
		work = root .. "/work",
		remote = root .. "/remote.git",
		log = root .. "/stub.log",
	}

	assert(os.execute("mkdir -p " .. shell_quote(root .. "/bin") .. " " .. shell_quote(sandbox.work)))
	write_file(root .. "/bin/make", '#!/usr/bin/env bash\nprintf \'make %s\\n\' "$*" >> "$STUB_LOG"\nexit 0\n')
	-- `gh release view` succeeds and reports the asset as already attached, so
	-- the success path finishes without the CI wait loops sleeping.
	write_file(
		root .. "/bin/gh",
		'#!/usr/bin/env bash\nprintf \'gh %s\\n\' "$*" >> "$STUB_LOG"\n'
			.. 'if [[ "$1 $2" == "release view" && "$*" == *--json* ]]; then echo BetterBots.zip; fi\nexit 0\n'
	)
	write_file(root .. "/bin/zip", "#!/usr/bin/env bash\nexit 0\n")
	write_file(sandbox.log, "")
	-- release.sh refuses a tag that does not match MOD_VERSION; every sandbox test releases 9.9.9.
	sandbox.version_file = sandbox.work .. "/scripts/mods/BetterBots/BetterBots.lua"
	assert(os.execute("mkdir -p " .. shell_quote(sandbox.work .. "/scripts/mods/BetterBots")))
	write_file(sandbox.version_file, 'local MOD_VERSION = "9.9.9"\n')
	-- CI publishes the committed release notes, so release.sh refuses a version without them.
	sandbox.notes_file = sandbox.work .. "/docs/release-notes/v9.9.9.md"
	assert(os.execute("mkdir -p " .. shell_quote(sandbox.work .. "/docs/release-notes")))
	write_file(sandbox.notes_file, "- A change players notice.\n")

	-- RELEASE_ENV prefixes only the first command of a shell chain, and CI has no
	-- global git identity to fall back on, so a chained git command fails there only.
	function sandbox.git(args)
		assert(not args:find("[;&|]"), "sandbox.git takes one git command; make one call per command")
		return capture("cd " .. shell_quote(sandbox.work) .. " && " .. RELEASE_ENV .. " git " .. args)
	end

	function sandbox.run_release(version)
		return capture(
			"cd "
				.. shell_quote(sandbox.work)
				.. " && "
				.. RELEASE_ENV
				.. " STUB_LOG="
				.. shell_quote(sandbox.log)
				.. " PATH="
				.. shell_quote(root .. "/bin")
				.. ':"$PATH" bash '
				.. shell_quote(script)
				.. " "
				.. version
		)
	end

	function sandbox.remote_tags()
		return capture(RELEASE_ENV .. " git --git-dir=" .. shell_quote(sandbox.remote) .. " tag -l")
	end

	function sandbox.stub_log()
		return read_file(sandbox.log)
	end

	function sandbox.cleanup()
		os.execute("rm -rf " .. shell_quote(root))
	end

	local setup = "chmod +x "
		.. shell_quote(root .. "/bin/make")
		.. " "
		.. shell_quote(root .. "/bin/gh")
		.. " "
		.. shell_quote(root .. "/bin/zip")
		.. " && "
		.. RELEASE_ENV
		.. " git init -q --bare "
		.. shell_quote(sandbox.remote)
		.. " && cd "
		.. shell_quote(sandbox.work)
		.. " && "
		.. RELEASE_ENV
		.. " git init -q && "
		.. RELEASE_ENV
		.. " git add -A && "
		.. RELEASE_ENV
		.. " git commit -q -m first && "
		.. RELEASE_ENV
		.. " git remote add origin "
		.. shell_quote(sandbox.remote)
		.. " && "
		.. RELEASE_ENV
		.. " git push -q -u origin HEAD"
	local output, code = capture(setup)
	if code ~= 0 then
		sandbox.cleanup()
		error("release sandbox setup failed:\n" .. output)
	end

	return sandbox
end

describe("release script", function()
	it("waits for CI to attach the package before falling back to local upload", function()
		local source = read_file("scripts/release.sh")

		local wait_pos = assert(source:find("Waiting for $PACKAGE_ASSET from CI", 1, true))
		local fallback_pos = assert(source:find("CI did not attach $PACKAGE_ASSET", 1, true))

		assert.is_true(wait_pos < fallback_pos)
	end)

	it("validates the VERSION argument format before doing any work", function()
		local source = read_file("scripts/release.sh")

		assert.is_truthy(source:find("VERSION must be X.Y.Z", 1, true))
	end)

	it("aborts with a clear error when CI never creates the release", function()
		local source = read_file("scripts/release.sh")

		local create_wait_pos = assert(source:find("Waiting for GitHub release to be created by CI", 1, true))
		local abort_pos =
			assert(source:find("CI did not create release", 1, true), "missing early abort after release-creation wait")
		local asset_wait_pos = assert(source:find("Waiting for $PACKAGE_ASSET from CI", 1, true))

		assert.is_true(create_wait_pos < abort_pos)
		assert.is_true(abort_pos < asset_wait_pos)
	end)

	it("treats duplicate package upload as success only after the asset exists", function()
		local source = read_file("scripts/release.sh")

		assert.is_truthy(source:find("ReleaseAsset.name already exists", 1, true))
		assert.is_truthy(source:find("release_asset_exists", 1, true))
		assert.is_truthy(source:find("appeared during upload fallback", 1, true))
	end)

	describe("in a sandboxed repository", function()
		local sandbox

		before_each(function()
			sandbox = make_release_sandbox()
		end)

		after_each(function()
			sandbox.cleanup()
		end)

		it("refuses an existing local tag that points at another commit before pushing or uploading", function()
			local _, tag_code = sandbox.git("tag -a v9.9.9 -m v9.9.9")
			assert.equals(0, tag_code)
			local _, commit_code = sandbox.git("commit -q --allow-empty -m second")
			assert.equals(0, commit_code)

			local output, code = sandbox.run_release("9.9.9")

			assert.are_not.equals(0, code)
			assert.is_truthy(output:find("Tag v9.9.9 already exists locally but points at", 1, true))
			local tags = sandbox.remote_tags()
			assert.is_nil(tags:find("v9.9.9", 1, true))
			local log = sandbox.stub_log()
			assert.is_nil(log:find("gh release", 1, true))
			local first = sandbox.git("rev-parse HEAD~1"):match("^(%x+)")
			local head = sandbox.git("rev-parse HEAD"):match("^(%x+)")
			local remote_heads = sandbox.git("ls-remote --heads origin")
			assert.is_truthy(remote_heads:find(first, 1, true))
			assert.is_nil(remote_heads:find(head, 1, true))
		end)

		it("accepts an existing local tag that points at HEAD", function()
			local _, tag_code = sandbox.git("tag -a v9.9.9 -m v9.9.9")
			assert.equals(0, tag_code)

			local output, code = sandbox.run_release("9.9.9")

			assert.equals(0, code, output)
			assert.is_truthy(output:find("Tag already exists locally at HEAD: v9.9.9", 1, true))
			assert.is_truthy(sandbox.remote_tags():find("v9.9.9", 1, true))
		end)

		it("refuses a version that does not match MOD_VERSION before tagging or pushing", function()
			write_file(sandbox.version_file, 'local MOD_VERSION = "9.9.8"\n')
			local _, commit_code = sandbox.git("commit -q -am bump")
			assert.equals(0, commit_code)

			local output, code = sandbox.run_release("9.9.9")

			assert.are_not.equals(0, code)
			local refusal = "MOD_VERSION in scripts/mods/BetterBots/BetterBots.lua does not match 9.9.9"
			assert.is_truthy(output:find(refusal, 1, true), output)
			assert.equals("", sandbox.stub_log())
			assert.is_nil(sandbox.git("tag -l"):find("v9.9.9", 1, true))
			assert.is_nil(sandbox.remote_tags():find("v9.9.9", 1, true))
		end)

		it("refuses a version without committed release notes before tagging or pushing", function()
			local _, rm_code = sandbox.git("rm -q docs/release-notes/v9.9.9.md")
			assert.equals(0, rm_code)
			local _, commit_code = sandbox.git("commit -q -m drop-notes")
			assert.equals(0, commit_code)

			local output, code = sandbox.run_release("9.9.9")

			assert.are_not.equals(0, code)
			assert.is_truthy(output:find("Missing docs/release-notes/v9.9.9.md", 1, true), output)
			assert.equals("", sandbox.stub_log())
			assert.is_nil(sandbox.remote_tags():find("v9.9.9", 1, true))
		end)

		it("treats an untracked file as a dirty working tree", function()
			write_file(sandbox.work .. "/stray.lua", "return {}\n")

			local output, code = sandbox.run_release("9.9.9")

			assert.are_not.equals(0, code)
			assert.is_truthy(output:find("Working tree is dirty", 1, true))
			assert.equals("", sandbox.stub_log())
			assert.is_nil(sandbox.remote_tags():find("v9.9.9", 1, true))
		end)
	end)
end)

describe("session start hook", function()
	it("does not require CLAUDE_PROJECT_DIR to locate the project script", function()
		local source = read_file(".claude/settings.json")

		assert.is_truthy(
			source:find([["command": "bash \"${CLAUDE_PROJECT_DIR:-.}/scripts/cloud-setup.sh\""]], 1, true)
		)
	end)

	it("keeps diagnostics out of the SessionStart stdout protocol", function()
		local output = run_command("env -u CLAUDE_PROJECT_DIR -u CLAUDE_CODE_REMOTE bash scripts/cloud-setup.sh")

		assert.equals("", output)
	end)
end)
