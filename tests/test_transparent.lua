-- Run from the repository root with nvim --headless -u NONE -i NONE -l tests/test_transparent.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local hues = require('mini.hues')
local config = { background = '#11262d', foreground = '#c0c8cc' }
local has_pumborder = vim.fn.exists('+pumborder') == 1
if has_pumborder then vim.opt.pumborder = 'none' end

local function eq(actual, expected, label)
  if vim.deep_equal(actual, expected) then return end
  error(('%s: expected %s, got %s'):format(label, vim.inspect(expected), vim.inspect(actual)), 2)
end

local function hl(group) return vim.api.nvim_get_hl(0, { name = group, link = false }) end
local function rgb(hex) return tonumber(hex:sub(2), 16) end

local function check_panels(palette, transparent, label, bordered)
  local panels = {
    Normal = 'bg', NormalNC = 'bg', NormalFloat = 'bg_edge', FloatBorder = 'bg_edge',
    StatusLine = 'accent_bg', TabLineFill = 'bg_edge', MiniMapNormal = 'bg_edge',
    MiniPickNormal = 'bg_edge', WhichKeyFloat = 'bg_edge', DiagnosticFloatingWarn = 'bg_edge',
    Pmenu = bordered and 'bg_edge' or 'bg_mid',
  }
  for group, color in pairs(panels) do
    local expected
    if not transparent then expected = rgb(palette[color]) end
    eq(hl(group).bg, expected, label .. ' ' .. group .. ' background')
  end
  eq(hl('Pmenu').fg, rgb(palette.fg), label .. ' Pmenu foreground')
end

local function terminal_colors()
  local colors = {}
  for i = 0, 15 do
    local key = 'terminal_color_' .. i
    colors[key] = vim.g[key]
    assert(type(colors[key]) == 'string' and colors[key]:match('^#%x%x%x%x%x%x$'), 'missing or invalid ' .. key)
  end
  return colors
end

hues.setup(config)
eq(hues.config.transparent, false, 'setup default')
local palette = hues.make_palette(config)
local expected_palette = vim.deepcopy(palette)
local terminal = terminal_colors()
local function check_fixture(transparent, label, bordered)
  eq(palette, expected_palette, label .. ' input palette')
  eq(hues.get_palette(), expected_palette, label .. ' applied palette')
  check_panels(palette, transparent, label, bordered)
  eq(terminal_colors(), terminal, label .. ' terminal colors')
  for group, color in pairs({ Visual = 'bg_mid2', Search = 'accent', DiffAdd = 'green_bg',
    CursorLine = 'bg_mid', PmenuThumb = 'bg_mid2', MiniPickMatchCurrent = 'bg_mid',
    MiniStatuslineModeInsert = 'azure' }) do
    eq(hl(group).bg, rgb(palette[color]), label .. ' ' .. group .. ' background')
  end
  eq(hl('PmenuSel').reverse, true, label .. ' PmenuSel reverse')
end

check_fixture(false, 'default setup')
hues.apply_palette(palette, nil, { transparent = true })
check_fixture(true, 'enable with apply_palette')
eq(hues.config.transparent, false, 'true override leaves config false')
hues.apply_palette(palette)
check_fixture(false, 'apply_palette inherits false')

hues.setup(vim.tbl_extend('force', config, { transparent = true }))
check_fixture(true, 'transparent setup')
hues.apply_palette(palette, nil, { transparent = false })
check_fixture(false, 'disable with apply_palette')
eq(hues.config.transparent, true, 'false override leaves config true')
hues.apply_palette(palette)
check_fixture(true, 'apply_palette inherits true')

local function flush_scheduled()
  local done = false
  vim.schedule(function() done = true end)
  assert(vim.wait(1000, function() return done end), 'scheduled callbacks did not finish')
end

vim.api.nvim_exec_autocmds('VimEnter', {})
flush_scheduled()
check_fixture(true, 'after VimEnter')

if has_pumborder then
  vim.opt.pumborder = 'single'
  flush_scheduled()
  check_fixture(true, 'after enabling pumborder', true)
  hues.apply_palette(palette, nil, { transparent = false })
  check_fixture(false, 'opaque reapplication with pumborder', true)
  vim.opt.pumborder = 'none'
  flush_scheduled()
  check_fixture(false, 'opaque after disabling pumborder')
  hues.apply_palette(palette)
  check_fixture(true, 'transparent reapplication without pumborder')
  vim.opt.pumborder = 'single'
  flush_scheduled()
  vim.opt.pumborder = 'none'
  flush_scheduled()
  check_fixture(true, 'transparent after disabling pumborder')
end

-- A queued adjustment from the old palette must respect reapplication.
vim.api.nvim_exec_autocmds('VimEnter', {})
hues.apply_palette(palette, nil, { transparent = false, autoadjust = false })
flush_scheduled()
check_fixture(false, 'opaque reapplication with a queued adjustment')

hues.setup(config)
eq(hues.config.transparent, false, 'setup restores default')
check_fixture(false, 'opaque setup again')

local function rejects_transparent(fn, ...)
  local ok, err = pcall(fn, ...)
  assert(not ok and tostring(err):find('transparent', 1, true), 'expected a transparent option error, got ' .. tostring(err))
end
for _, invalid in ipairs({ 'false', 0 }) do
  rejects_transparent(hues.setup, vim.tbl_extend('force', config, { transparent = invalid }))
  rejects_transparent(hues.apply_palette, palette, nil, { transparent = invalid })
end

local function check_scheme(name, transparent)
  vim.cmd.colorscheme(name)
  eq(vim.g.colors_name, name, 'colorscheme name')
  check_panels(hues.get_palette(), transparent, name .. ' (transparent=' .. tostring(transparent) .. ')')
end

for _, name in ipairs({ 'miniautumn', 'minischeme', 'minispring', 'minisummer', 'miniwinter', 'randomhue' }) do
  hues.config.transparent = false
  check_scheme(name, false)
  hues.config.transparent = true
  check_scheme(name, true)
end
-- Reload without setting config.transparent again.
check_scheme('randomhue', true)

print('Transparency checks passed')
