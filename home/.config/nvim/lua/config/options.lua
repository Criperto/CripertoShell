-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

vim.opt.termguicolors = false

-- Números de línea absolutos (no relativos)
vim.opt.relativenumber = false
vim.opt.number = true

-- Desactivar el ghost text de Copilot/blink (causa del "---" al escribir espacio)
-- Las sugerencias inline de Copilot se muestran de otra forma (con <Tab> para aceptar)
vim.g.ai_cmp = false

-- Evitar que al escribir espacios aparezca temporalmente un "-" (trailing whitespace en listchars)
vim.opt.listchars:append({ trail = " " })

