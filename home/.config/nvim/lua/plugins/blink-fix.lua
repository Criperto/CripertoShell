-- Fix: evitar que <Space> acepte sugerencias inline de Copilot
-- (el síntoma era que al presionar espacio aparecía "---" en archivos Lua)
return {
  {
    "saghen/blink.cmp",
    optional = true,
    opts = {
      -- Deshabilitar ghost text del completion (no confundir con inline Copilot)
      completion = {
        ghost_text = {
          enabled = false,
        },
      },
    },
  },
}
