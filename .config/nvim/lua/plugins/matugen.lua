local colors_path = "/home/pranav/.config/nvim/matugen-colors.json"
local matugen = require("matugen")
local color = matugen.color()
local palette_mod = require("matugen.palette")

local function apply_vibrant_syntax()
  vim.g.colors_name = "matugen"
  local mc = palette_mod.read_colors(colors_path) or palette_mod.BASELINE_MC
  local primary = color.hex_to_oklch(mc.primary)
  local bg = color.hex_to_oklch(mc.surface)
  local light = bg.L > 0.5
  local L = light and 0.44 or math.max(primary.L, 0.78)
  local h = function(deg, amt) return color.harmonize_hue(deg, primary.h, amt or 12) end

  local kw  = mc.primary
  local fn  = color.oklch(L, 0.12, h(220, 14))
  local mth = color.oklch(L, 0.10, h(195, 14))
  local str = color.oklch(L, 0.11, h(142, 12))
  local num = color.oklch(L, 0.12, h(55, 10))
  local typ = color.oklch(L, 0.11, h(295, 14))
  local cst = mc.tertiary or typ
  local prp = color.oklch(L, 0.075, h(primary.h, 0))

  local groups = {
    Keyword             = { fg = kw, bold = true },
    Statement           = { fg = kw, bold = true },
    Conditional         = { fg = kw, bold = true },
    Repeat              = { fg = kw, bold = true },
    ["@keyword"]        = { fg = kw, bold = true },
    ["@keyword.function"] = { fg = kw, bold = true },
    ["@keyword.return"] = { fg = kw, bold = true },
    ["@keyword.conditional"] = { fg = kw, bold = true },
    ["@keyword.repeat"] = { fg = kw, bold = true },
    ["@keyword.import"] = { fg = kw, bold = true },
    Function            = { fg = fn, bold = true },
    ["@function"]       = { fg = fn, bold = true },
    ["@function.call"]  = { fg = fn },
    ["@function.builtin"] = { fg = fn, bold = true },
    ["@function.method"] = { fg = mth },
    ["@function.method.call"] = { fg = mth },
    String              = { fg = str },
    ["@string"]         = { fg = str },
    Number              = { fg = num, bold = true },
    Float               = { fg = num, bold = true },
    ["@number"]         = { fg = num, bold = true },
    ["@number.float"]   = { fg = num, bold = true },
    Type                = { fg = typ, bold = true, italic = true },
    ["@type"]           = { fg = typ, bold = true, italic = true },
    ["@type.builtin"]   = { fg = typ, italic = true },
    Constant            = { fg = cst, bold = true },
    Boolean             = { fg = cst, bold = true },
    ["@constant"]       = { fg = cst, bold = true },
    ["@constant.builtin"] = { fg = cst, bold = true },
    ["@boolean"]        = { fg = cst, bold = true },
    ["@property"]       = { fg = prp },
    ["@variable.member"] = { fg = prp },
    CursorLineNr        = { fg = kw, bold = true },
    Title               = { fg = kw, bold = true },
    Directory           = { fg = kw },
  }
  for name, spec in pairs(groups) do
    vim.api.nvim_set_hl(0, name, spec)
  end

  local ok, lualine = pcall(require, "lualine")
  if ok then
    lualine.setup({ options = { theme = matugen.lualine() } })
  end
end

vim.api.nvim_create_autocmd("User", {
  pattern = "MatugenReloaded",
  callback = apply_vibrant_syntax,
})

matugen.setup({
  colors_path = colors_path,
  harmonize = 12,
  watch = true,
})
vim.cmd.colorscheme("matugen")
apply_vibrant_syntax()
