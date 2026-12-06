local M = {}

-- nvim__inspect_cell exposes RGB and the indexed flag, but omits the
-- palette slot. Recover slots for the terminal emulator's default palette.
local palette_index = {}
for i, rgb in ipairs({
	0x1d1f21, 0xcc6666, 0xb5bd68, 0xf0c674, 0x81a2be, 0xb294bb, 0x8abeb7, 0xc5c8c6,
	0x666666, 0xd54e53, 0xb9ca4a, 0xe7c547, 0x7aa6da, 0xc397d8, 0x70c0b1, 0xeaeaea,
}) do
	palette_index[rgb] = i - 1
end
local levels = { 0, 95, 135, 175, 215, 255 }
for r, red in ipairs(levels) do
	for g, green in ipairs(levels) do
		for b, blue in ipairs(levels) do
			palette_index[red * 65536 + green * 256 + blue] = 16 + (r - 1) * 36 + (g - 1) * 6 + b - 1
		end
	end
end
for i = 0, 23 do
	local rgb = (8 + i * 10) * 0x010101
	palette_index[rgb] = palette_index[rgb] or 232 + i
end

local function sgr(attr)
	local codes = { "0" }
	for _, style in ipairs({ { "bold", 1 }, { "dim", 2 }, { "italic", 3 }, { "underline", 4 },
		{ "blink", 5 }, { "reverse", 7 }, { "conceal", 8 }, { "strikethrough", 9 }, { "overline", 53 } }) do
		if attr[style[1]] then codes[#codes + 1] = tostring(style[2]) end
	end
	for _, color in ipairs({ { "foreground", 38, "fg_indexed" }, { "background", 48, "bg_indexed" } }) do
		local rgb = attr[color[1]]
		local index = attr[color[3]] and palette_index[rgb]
		if index then
			codes[#codes + 1] = ("%d;5;%d"):format(color[2], index)
		elseif rgb then
			codes[#codes + 1] = ("%d;2;%d;%d;%d"):format(color[2],
				math.floor(rgb / 65536), math.floor(rgb / 256) % 256, rgb % 256)
		end
	end
	return "\27[" .. table.concat(codes, ";") .. "m"
end

-- Use an ordinary split so its cells are available on the default UI grid.
-- Compare text with the buffer before trusting any sampled attributes.
function M.capture(buf, lines)
	if not vim.api.nvim__inspect_cell or #vim.api.nvim_list_uis() == 0 then return end
	local original = vim.api.nvim_get_current_win()
	local win
	local ok, result = pcall(function()
		vim.cmd("noautocmd botright new")
		win = vim.api.nvim_get_current_win()
		local scratch = vim.api.nvim_win_get_buf(win)
		vim.bo[scratch].bufhidden = "wipe"
		vim.cmd("noautocmd buffer " .. buf)
		vim.cmd("noautocmd setlocal nonumber norelativenumber signcolumn=no foldcolumn=0 nowrap nolist nospell nocursorline nocursorcolumn")
		vim.wo[win].winbar = ""
		local height = vim.api.nvim_win_get_height(win)
		local width = vim.api.nvim_win_get_width(win)
		assert(height > 0)
		local origin = vim.api.nvim_win_get_position(win)
		local styles = {}
		for top = 1, #lines, height do
			vim.fn.winrestview({ lnum = top, topline = top, leftcol = 0, skipcol = 0 })
			vim.cmd("redraw")
			local first = vim.fn.line("w0")
			for row = top, math.min(top + height - 1, #lines) do
				local screen_row = row - first
				local line = lines[row]
				if screen_row >= 0 and screen_row < height and #line > 0 then
					local cells, parts, previous = {}, {}, nil
					local col, bytes = 0, 0
					while col < width do
						local cell = vim.api.nvim__inspect_cell(1, origin[1] + screen_row, origin[2] + col)
						local char = cell[1]
						if not char or char == "" then break end
						cells[#cells + 1] = char
						bytes = bytes + #char
						local sequence = sgr(cell[2])
						if sequence ~= previous then parts[#parts + 1] = sequence; previous = sequence end
						parts[#parts + 1] = char
						col = col + math.max(1, vim.fn.strdisplaywidth(char))
						if bytes >= #line then break end
					end
					if table.concat(cells) == line then styles[tostring(row)] = table.concat(parts) .. "\27[0m" end
				end
			end
		end
		return next(styles) and styles or nil
	end)
	if win and vim.api.nvim_win_is_valid(win) then vim.cmd("noautocmd close!") end
	if vim.api.nvim_win_is_valid(original) then vim.api.nvim_set_current_win(original) end
	if ok then return result end
end

-- Only allow SGR escapes and require the styled text to equal the saved row.
function M.encode(line, styled)
	local function clean(text)
		return (text:gsub("[%z\1-\31\127]", ""):gsub("\194[\128-\159]", ""))
	end
	if type(styled) == "string" then
		local plain = styled:gsub("\27%[[0-9;]+m", "")
		if plain == line and clean(plain) == plain then return styled end
	end
	return clean(line)
end

return M
