local M = {}

local function to_hex(color)
	if type(color) == "string" then
		return color
	end
	if type(color) == "number" then
		return string.format("#%06x", color)
	end
	return nil
end

local function is_cterm_color(color)
	return type(color) == "number" or (type(color) == "string" and not color:match("^#"))
end

local function get_hl_color(name, attr, use_cterm)
	local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
	if not ok or not hl then
		return nil
	end
	if use_cterm then
		return hl[attr == "fg" and "ctermfg" or "ctermbg"]
	end
	return to_hex(hl[attr])
end

local function pick_color(sources, fallback, use_cterm, avoid)
	for _, src in ipairs(sources) do
		local color = get_hl_color(src[1], src[2], use_cterm)
		if color and color ~= avoid then
			return color
		end
	end
	return fallback
end

local function adjust_brightness(hex, amount)
	if not hex or hex == "NONE" then
		return nil
	end
	hex = hex:gsub("^#", "")
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	r = math.min(255, math.max(0, r + amount))
	g = math.min(255, math.max(0, g + amount))
	b = math.min(255, math.max(0, b + amount))
	return string.format("#%02x%02x%02x", r, g, b)
end

-- Semantic highlight sources shared between truecolor and cterm modes:
-- { highlight_sources, gui_dark_fallback, gui_light_fallback, cterm_fallback }
local COLOR_SPECS = {
	mode_normal = { { { "DiagnosticError", "fg" } }, "#f38ba8", "#d32f2f", 1 },
	mode_insert = { { { "String", "fg" } }, "#a6e3a1", "#388e3c", 2 },
	mode_visual = { { { "DiagnosticInfo", "fg" } }, "#89b4fa", "#1976d2", 4 },
	mode_cmd = { { { "Statement", "fg" } }, "#f5c2e7", "#7b1fa2", 5 },

	diag_error = { { { "DiagnosticError", "fg" } }, "#f38ba8", "#d32f2f", 1 },
	diag_warn = { { { "DiagnosticWarn", "fg" } }, "#f9e2af", "#f57c00", 3 },
	diag_info = { { { "DiagnosticInfo", "fg" } }, "#89b4fa", "#1976d2", 4 },

	git_branch = { { { "Function", "fg" } }, "#b4befe", "#1565c0", 4 },
	git_add = { { { "GitSignsAdd", "fg" }, { "DiffAdd", "fg" } }, "#a6e3a1", "#388e3c", 2 },
	git_change = { { { "GitSignsChange", "fg" }, { "DiffChange", "fg" } }, "#fab387", "#f57c00", 3 },
	git_remove = { { { "GitSignsDelete", "fg" }, { "DiffDelete", "fg" } }, "#f38ba8", "#d32f2f", 1 },

	file_info = { { { "Function", "fg" } }, "#f5c2e7", "#7b1fa2", 5 },

	macro_recording = { { { "DiagnosticError", "fg" } }, "#f38ba8", "#d32f2f", 1 },
	macro_recorded = { { { "String", "fg" } }, "#a6e3a1", "#388e3c", 2 },

	accent = { { { "CursorLineNr", "fg" } }, "#cba6f7", "#c09030", 5 },
}

--- Apply a highlight definition, mapping fg/bg to ctermfg/ctermbg when termguicolors is off.
function M.set_hl(name, val)
	if vim.o.termguicolors then
		vim.api.nvim_set_hl(0, name, val)
		return
	end
	local cterm_val = {}
	for k, v in pairs(val) do
		if k == "fg" then
			cterm_val.ctermfg = v
		elseif k == "bg" then
			cterm_val.ctermbg = v
		else
			cterm_val[k] = v
		end
	end
	vim.api.nvim_set_hl(0, name, cterm_val)
end

--- Extract active theme colors for either termguicolors (hex) or cterm (ANSI) mode.
function M.extract(opts)
	opts = opts or {}
	local is_dark = vim.o.background == "dark"
	local use_cterm = not vim.o.termguicolors

	local bg = get_hl_color("Normal", "bg", use_cterm)
		or (use_cterm and "NONE" or (is_dark and "#161616" or "#ffffff"))
	local fg = get_hl_color("Normal", "fg", use_cterm)
		or (use_cterm and (is_dark and 15 or 0) or (is_dark and "#eae6e1" or "#000000"))

	local pill_bg
	if use_cterm then
		local default_pill_bg = is_dark and (bg == 8 and 0 or 8) or (bg == 7 and 15 or 7)
		pill_bg = (is_cterm_color(opts.pill_bg) and opts.pill_bg)
			or pick_color({ { "Pmenu", "bg" }, { "CursorLine", "bg" }, { "StatusLine", "bg" } }, default_pill_bg, true, bg)
	else
		pill_bg = opts.pill_bg or adjust_brightness(bg, is_dark and 25 or -25)
	end

	local sel_bg = pick_color(
		{ { "PmenuSel", "bg" }, { "TabLineSel", "bg" }, { "CursorLineNr", "fg" } },
		use_cterm and 3 or (is_dark and "#F0C040" or "#C09030"),
		use_cterm,
		use_cterm and pill_bg or nil
	)
	local sel_fg = pick_color(
		{ { "PmenuSel", "fg" }, { "TabLineSel", "fg" }, { "Normal", "fg" } },
		use_cterm and (is_dark and 0 or 15) or (is_dark and "#161616" or "#ffffff"),
		use_cterm,
		use_cterm and sel_bg or nil
	)
	if use_cterm and sel_fg == sel_bg then
		sel_fg = bg ~= "NONE" and bg or (is_dark and 0 or 15)
	end

	local colors = {
		bg = bg,
		fg = fg,
		pill_bg = pill_bg,
		tab_fg = pick_color(
			{ { "Comment", "fg" }, { "LineNr", "fg" } },
			use_cterm and fg or (is_dark and "#706860" or "#8b8680"),
			use_cterm,
			use_cterm and pill_bg or nil
		),
		sel_fg = sel_fg,
		sel_bg = sel_bg,
		logo_fg = use_cterm and pick_color({ { "String", "fg" } }, 2, true) or "#16924c",
		fill_bg = "NONE",
		block_inactive_bg = pill_bg,
		block_active_bg = use_cterm and sel_bg
			or pick_color({ { "TabLineSel", "bg" }, { "CursorLineNr", "fg" } }, is_dark and "#F0C040" or "#C09030", false),
	}

	for key, spec in pairs(COLOR_SPECS) do
		local fallback = use_cterm and spec[4] or (is_dark and spec[2] or spec[3])
		colors[key] = pick_color(spec[1], fallback, use_cterm)
	end

	if opts.colors then
		for k, v in pairs(opts.colors) do
			if not use_cterm or is_cterm_color(v) then
				colors[k] = v
			end
		end
	end

	return colors
end

return M
