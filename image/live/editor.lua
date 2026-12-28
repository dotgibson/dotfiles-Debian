-- image/live/editor.lua — run by everything.sh in a headless Neovim that has just installed
-- its plugins. Installs the rest of what the editor config names, then checks it is all there.
local extra = { "debugpy", "nomicfoundation-solidity-language-server" } -- named in the config's notes, not its list
local problems = {}
local function say(s)
	io.stdout:write(s .. "\n")
end

-- The two lists live inside the plugins' own config functions, so listen to those run.
local specs = require("lazy.core.config").plugins
local parsers, tools
local ts_config = specs["nvim-treesitter"].config
specs["nvim-treesitter"].config = function(...)
	local ts = require("nvim-treesitter")
	local install = ts.install
	ts.install = function(...)
		parsers = install(...)
		return parsers
	end
	ts_config(...)
	ts.install = install
end
local mti_config = specs["mason-tool-installer.nvim"].config
specs["mason-tool-installer.nvim"].config = function(...)
	local mti = require("mason-tool-installer")
	mti.setup = function(o)
		tools = o.ensure_installed
	end
	mti_config(...)
end

local names = vim.tbl_keys(specs)
table.sort(names)
require("lazy").load({ plugins = names })
for name, p in pairs(specs) do
	if not p._.installed then
		problems[#problems + 1] = "plugin " .. name
	end
end

say("-- parsers")
if parsers then
	parsers:wait(20 * 60 * 1000)
end
say(#require("nvim-treesitter").get_installed() .. " parsers")

say("-- completion's matcher")
if not vim.wait(120000, function()
	return vim.fn.glob(specs["blink.cmp"].dir .. "/target/release/libblink_cmp_fuzzy.*") ~= ""
end, 500) then
	problems[#problems + 1] = "blink.cmp's fuzzy matcher"
end

say("-- servers, formatters, linters, debuggers")
local registry = require("mason-registry")
local refreshed = false
registry.refresh(function()
	refreshed = true
end)
vim.wait(120000, function()
	return refreshed
end, 200)
vim.list_extend(tools, extra)

-- Mason's list points jdtls at an Eclipse snapshot, and Eclipse deletes those. If that is
-- why it failed, take the same version from Eclipse's releases, which stay.
local function jdtls_from_release(t)
	for k, v in pairs(t) do
		if type(v) == "table" then
			jdtls_from_release(v)
		elseif type(v) == "string" then
			t[k] = v:gsub(
				"jdtls/snapshots/jdt%-language%-server%-.-%.tar%.gz",
				"jdtls/milestones/1.64.0/jdt-language-server-1.64.0-202612071418.tar.gz"
			)
		end
	end
end
for try = 1, 2 do
	local left = 0
	for _, name in ipairs(tools) do
		local ok, pkg = pcall(registry.get_package, name)
		if ok and not pkg:is_installed() then
			left = left + 1
			if try == 2 and name == "jdtls" then
				jdtls_from_release(pkg.spec.source)
			end
			pkg:install({}, function(success, err)
				left = left - 1
				say((success and "ok   " or "FAIL ") .. name .. (success and "" or "  " .. tostring(err):sub(1, 400)))
			end)
		end
	end
	vim.wait(25 * 60 * 1000, function()
		return left == 0
	end, 500)
end
for _, name in ipairs(tools) do
	local ok, pkg = pcall(registry.get_package, name)
	if not (ok and pkg:is_installed()) then
		problems[#problems + 1] = "tool " .. name
	end
end

-- What the config would really look for when a file is opened.
for _, server in ipairs(require("gerrrt.servers").enable_available()) do
	problems[#problems + 1] = "language server " .. server
end
for _, f in ipairs(require("conform").list_all_formatters()) do
	if not f.available and vim.fn.executable(f.command) == 0 then
		problems[#problems + 1] = "formatter " .. f.name
	end
end
local lint, seen = require("lint"), {}
for _, linters in pairs(lint.linters_by_ft) do
	for _, name in ipairs(linters) do
		local l = lint.linters[name]
		l = type(l) == "function" and l() or l
		local cmd = l and (type(l.cmd) == "function" and l.cmd() or l.cmd)
		if not seen[name] and (not cmd or vim.fn.executable(cmd) == 0) then
			problems[#problems + 1] = "linter " .. name
		end
		seen[name] = true
	end
end

if #problems > 0 then
	table.sort(problems)
	say("editor.lua: missing:\n  " .. table.concat(problems, "\n  "))
	local log = io.open(vim.fn.stdpath("log") .. "/mason.log")
	if log then
		say(log:read("*a"):sub(-12000))
	end
	vim.cmd("cquit 1")
end
say("editor: complete")
vim.cmd("qall!")
