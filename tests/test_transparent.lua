-- Run from the repository root: nvim --headless -u NONE -l tests/test_transparent.lua
vim.opt.runtimepath:prepend('.')

local hues = require('mini.hues')
local base = { background = '#11262d', foreground = '#c0c8cc' }
local setup = function(opts) hues.setup(vim.tbl_extend('force', base, opts or {})) end
local get_hl = function(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
local eq = function(actual, expected, label)
  assert(
    vim.deep_equal(actual, expected),
    label .. '\nExpected: ' .. vim.inspect(expected) .. '\nActual: ' .. vim.inspect(actual)
  )
end
local terminal_colors = function()
  local res = {}
  for i = 0, 15 do
    res[i] = vim.g['terminal_color_' .. i]
  end
  return res
end

--stylua: ignore
local surfaces = {
  'Normal', 'NormalFloat', 'FloatBorder', 'FloatTitle', 'MsgSeparator', 'Pmenu',
  'StatusLine', 'StatusLineNC', 'TabLine', 'TabLineSel',
  'DiagnosticFloatingError', 'DiagnosticFloatingHint', 'DiagnosticFloatingInfo',
  'DiagnosticFloatingOk', 'DiagnosticFloatingWarn',
  'MiniFilesTitleFocused', 'MiniMapNormal', 'MiniStatuslineDevinfo', 'MiniStatuslineFilename',
  'MiniTablineCurrent', 'MiniTablineHidden', 'MiniTablineTrunc', 'MiniTablineVisible',
  'WhichKeyFloat', 'BufferCurrent', 'BufferCurrentIcon', 'BufferInactive',
  'BufferInactiveIcon', 'BufferVisible', 'BufferVisibleIcon',
}
--stylua: ignore
local inherited_surfaces = {
  'NormalNC', 'MsgArea', 'PmenuBorder', 'PmenuExtra', 'PmenuKind', 'PmenuSbar',
  'WinBar', 'WinBarNC', 'TabLineFill', 'SignColumn', 'FoldColumn', 'LineNr', 'EndOfBuffer',
  'MiniFilesNormal', 'MiniFilesBorder', 'MiniFilesBorderModified', 'MiniClueDescGroup',
  'MiniPickNormal', 'MiniNotifyNormal', 'MiniStatuslineFileinfo', 'MiniTablineFill',
  'WhichKeyBorder', 'BufferCurrentIndex', 'BufferInactiveSign',
}
local check_transparent = function()
  for _, names in ipairs({ surfaces, inherited_surfaces }) do
    for _, name in ipairs(names) do
      eq(get_hl(name).bg, nil, name .. ' has a transparent background')
    end
  end
end
local exec_adjust = function()
  vim.api.nvim_exec_autocmds('VimEnter', {})
  vim.api.nvim_exec_autocmds('OptionSet', { pattern = 'fillchars' })
  vim.api.nvim_exec_autocmds('OptionSet', { pattern = 'pumborder' })
end

-- Transparency changes only backgrounds of UI surfaces. All other attributes,
-- links, selection/search/diff highlights, and terminal colors stay unchanged.
for _, background in ipairs({ 'dark', 'light' }) do
  vim.o.background = background
  if background == 'light' then
    base.background, base.foreground = base.foreground, base.background
  end
  for _, autoadjust in ipairs({ false, true }) do
    setup({ autoadjust = autoadjust })
    eq(hues.config.transparent, false, 'Transparency defaults to false')
    local opaque = vim.api.nvim_get_hl(0, {})
    local palette, terminal = hues.get_palette(), terminal_colors()

    setup({ autoadjust = autoadjust, transparent = true })
    check_transparent()
    local expected = vim.deepcopy(opaque)
    for _, name in ipairs(surfaces) do
      expected[name].bg = nil
    end
    local actual = vim.api.nvim_get_hl(0, {})
    for name, attrs in pairs(expected) do
      eq(actual[name], attrs, name .. ' preserves non-background attributes and links')
    end
    eq(hues.make_palette(), palette, 'Palette generation ignores transparency')
    eq(hues.get_palette(), palette, 'Stored palette is unchanged')
    eq(terminal_colors(), terminal, 'Terminal colors are unchanged')

    setup({ autoadjust = autoadjust, transparent = false })
    eq(vim.api.nvim_get_hl(0, {}), opaque, 'Explicit false restores all original highlights')
    setup({ autoadjust = autoadjust, transparent = true })
    setup({ autoadjust = autoadjust })
    eq(vim.api.nvim_get_hl(0, {}), opaque, 'Omitting transparent restores default backgrounds')
  end
end
print('PASS: defaults, dark/light palettes, transparent surfaces, semantic highlights, and restoration')

-- Direct application uses the config default but allows per-call overrides.
setup({ transparent = true })
local palette = hues.get_palette()
local palette_copy = vim.deepcopy(palette)
hues.apply_palette(palette)
check_transparent()
hues.apply_palette(palette, nil, { transparent = false })
eq(get_hl('Normal').bg, tonumber(palette.bg:sub(2), 16), 'Explicit false overrides a true config')
eq(hues.config.transparent, true, 'Per-call override does not change config')
setup({ transparent = false })
hues.apply_palette(palette, nil, { transparent = true })
check_transparent()
eq(palette, palette_copy, 'Input palette is not mutated')
eq(hues.get_palette(), palette_copy, 'Applied palette retains its original colors')
eq(hues.config.transparent, false, 'Explicit true does not change config')
print('PASS: apply_palette defaults, overrides, and palette immutability')

-- Events must not restore opaque backgrounds or retain stale callbacks after
-- either option is disabled. Exercise both popup border and separator styles.
local borders = vim.fn.exists('+pumborder') == 1 and { 'none', 'single' } or { false }
for _, border in ipairs(borders) do
  if border then vim.o.pumborder = border end
  for _, fillchars in ipairs({ 'msgsep: ', 'msgsep:-' }) do
    vim.o.fillchars = fillchars
    setup({ transparent = true, autoadjust = true })
    exec_adjust()
    check_transparent()

    setup({ transparent = false, autoadjust = true })
    exec_adjust()
    local p = hues.get_palette()
    local popup_bg = border == 'single' and p.bg_edge or p.bg_mid
    eq(get_hl('Pmenu').bg, tonumber(popup_bg:sub(2), 16), 'Opaque popup adapts to its border')
    local separator_bg = fillchars == 'msgsep: ' and tonumber(p.bg_mid:sub(2), 16) or nil
    eq(get_hl('MsgSeparator').bg, separator_bg, 'Opaque separator adapts to fillchars')

    for _, transparent in ipairs({ false, true }) do
      setup({ transparent = not transparent, autoadjust = true })
      setup({ transparent = transparent, autoadjust = false })
      eq(#vim.api.nvim_get_autocmds({ group = 'MiniHuesAdjust' }), 0, 'Disabled autoadjust clears old callbacks')
      local before = vim.api.nvim_get_hl(0, {})
      exec_adjust()
      eq(vim.api.nvim_get_hl(0, {}), before, 'No stale callback changes highlights')
    end
  end
end
print('PASS: VimEnter/OptionSet adjustments and callback cleanup')

-- Disabled integrations must not be created or modified by transparency.
local sentinel = { fg = 0xabcdef, bg = 0x123456, bold = true }
for _, name in ipairs({ 'WhichKeyFloat', 'MiniMapNormal', 'BufferCurrent' }) do
  vim.api.nvim_set_hl(0, name, sentinel)
end
-- Neovim may also derive cterm attributes from the supplied GUI attributes.
sentinel = get_hl('WhichKeyFloat')
setup({ transparent = true, plugins = { default = false } })
for _, name in ipairs({ 'WhichKeyFloat', 'MiniMapNormal', 'BufferCurrent' }) do
  eq(get_hl(name), sentinel, 'Disabled integration is untouched: ' .. name)
end
setup({ transparent = true, plugins = { default = false, ['folke/which-key.nvim'] = true } })
eq(get_hl('WhichKeyFloat').bg, nil, 'An explicitly enabled integration is transparent')
eq(get_hl('MiniMapNormal'), sentinel, 'Other integrations remain disabled')
print('PASS: plugin integration filtering')

-- Bundled palettes also use the configured transparency through apply_palette.
setup({ transparent = true })
for _, name in ipairs({ 'miniwinter', 'minispring', 'minisummer', 'miniautumn' }) do
  vim.cmd('colorscheme ' .. name)
  check_transparent()
end
print('PASS: bundled seasonal color schemes')

for _, value in ipairs({ 'true', 1, {}, function() end }) do
  local ok, err = pcall(setup, { transparent = value })
  assert(not ok and err:find('`transparent` should be boolean', 1, true), 'setup rejects invalid transparent values')
  ok, err = pcall(hues.apply_palette, palette, nil, { transparent = value })
  assert(
    not ok and err:find('`transparent` should be boolean', 1, true),
    'apply_palette rejects invalid transparent values'
  )
end
print('PASS: transparent type validation')
