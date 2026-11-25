local wezterm = require("wezterm")
local config = wezterm.config_builder()

local wal_path = (os.getenv("HOME") or "") .. "/.cache/wal/colors-wezterm.lua"
wezterm.add_to_config_reload_watch_list(wal_path)
local ok, wal_colors = pcall(dofile, wal_path)
if ok and type(wal_colors) == "table" then
	config.colors = wal_colors
end

config.font = wezterm.font("Google Sans Code")
config.font_size = 12.0

config.window_background_opacity = 0.50
config.window_decorations = "NONE"
config.window_padding = { left = 10, right = 10, top = 10, bottom = 10 }

config.default_cursor_style = "BlinkingUnderline"
config.cursor_thickness = "2px"
config.audible_bell = "Disabled"
config.window_close_confirmation = "NeverPrompt"
config.enable_scroll_bar = false
config.hide_tab_bar_if_only_one_tab = true

config.keys = {
	{ key = "Backspace", mods = "CTRL", action = wezterm.action.SendString("\x17") },
}

return config
