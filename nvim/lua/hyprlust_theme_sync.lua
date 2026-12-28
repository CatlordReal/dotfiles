-- Follow the desktop palette without writing it back or restarting Neovim.
local M = {}
local uv = vim.uv or vim.loop
local watch, debounce, group
local last
local function close(handle)
    if handle and not handle:is_closing() then handle:stop(); handle:close() end
end
function M.stop()
    close(watch); close(debounce); watch, debounce = nil, nil
    if group then pcall(vim.api.nvim_del_augroup_by_id, group); group = nil end
    last = nil
end
local function read(path)
    local ok, lines = pcall(vim.fn.readfile, path)
    if not ok or #lines == 0 then return end
    local decoded, palette = pcall(vim.json.decode, table.concat(lines, '\n'))
    if not decoded or type(palette) ~= 'table' or type(palette.nvim) ~= 'string' then return end
    if not palette.nvim:match('^[%w:._-]+$') then return end
    return palette
end
function M.setup(apply, opts)
    M.stop()
    opts = opts or {}
    if not opts.path and (not vim.env.HYPRLAND_INSTANCE_SIGNATURE or (vim.env.XDG_CURRENT_DESKTOP or ''):lower() ~= 'hyprland') then return end
    if vim.env.HYPRLUST_THEME_IMPORT == '1' then return end
    local path = opts.path or vim.fn.expand('~/.config/hyprlust/current/theme.json')
    if vim.fn.filereadable(path) ~= 1 then return end
    local function update()
        local p = read(path)
        if not p then return end
        local signature = tostring(p.updated or '') .. ':' .. p.nvim .. ':' .. tostring(p.source or '')
        if signature == last then return end
        last = signature
        if opts.accept and not opts.accept(p.nvim) then return end
        if p.nvim ~= vim.g.color_theme then
            if opts.on_external and p.source ~= 'nvim' then opts.on_external() end
            apply(p.nvim, { persist = false, sync_kitty = false, reload_kitty = false })
        end
    end
    debounce = uv.new_timer()
    watch = uv.new_fs_event()
    local function queue()
        if not debounce or debounce:is_closing() then return end
        debounce:stop(); debounce:start(100, 0, vim.schedule_wrap(update))
    end
    local ok = watch:start(vim.fs.dirname(path), {}, function(err, name)
        if not err and (not name or name == vim.fs.basename(path)) then vim.schedule(queue) end
    end)
    if ok == nil then close(watch); watch = nil end
    group = vim.api.nvim_create_augroup('HyprlustThemeSync', { clear = true })
    vim.api.nvim_create_autocmd({ 'FocusGained', 'VimResume' }, { group = group, callback = update })
    vim.api.nvim_create_autocmd('VimLeavePre', { group = group, callback = M.stop })
    update()
end
return M
