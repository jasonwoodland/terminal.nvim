local root = vim.fn.fnamemodify(arg[0], ":p:h:h")
local ui = dofile(root .. "/tests/helpers/ui.lua").start(root, 100, 36, true)
local ok, err = xpcall(function()
	ui.lua([=[
		local terminal = require("terminal")
		terminal.setup({ keys = false })
		buf = terminal.new({ cmd = { "/bin/sh", "-c",
			[[printf '\033[38;2;12;34;56mSample\033[0m\n'; read -r line]] } })
	]=])
	ui.wait([[return vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "Sample"]], "colored output")
	ui.lua([[
		require("terminal").toggle({open = false})
		local replay = require("terminal.scrollback")
		local styles = replay.capture(buf, { "Sample" })
		assert(styles and styles["1"]:find("38;2;12;34;56", 1, true), "multigrid RGB capture")
		local notify, inspect = vim.notify, vim.api.nvim__inspect_cell
		local message
		vim.notify = function(text) message = text end
		vim.api.nvim__inspect_cell = function() error("inspection failed") end
		local win = vim.api.nvim_get_current_win()
		assert(not replay.capture(buf, { "Sample" }))
		vim.notify, vim.api.nvim__inspect_cell = notify, inspect
		assert(message and message:find("plain scrollback", 1, true))
		assert(vim.api.nvim_get_current_win() == win)
	]])
end, debug.traceback)
ui.close()
assert(ok, err)
