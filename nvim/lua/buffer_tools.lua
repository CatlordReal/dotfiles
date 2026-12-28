local M = {}
local api, uv = vim.api, vim.uv or vim.loop
local tracked = {}

local function file_name(buf)
  if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= '' then return nil end
  local name = api.nvim_buf_get_name(buf)
  if name == '' or name:match('^%w+://') then return nil end
  return vim.fs.normalize(name)
end
local function warn(s) vim.notify(s, vim.log.levels.WARN, { title = 'Buffers' }) end
local function remember(buf)
  local name = file_name(buf)
  if not name then return end
  local st = uv.fs_stat(name)
  if st and st.type == 'file' then tracked[buf] = { name = name, dev = st.dev, ino = st.ino } end
end

-- Open the already-renamed file as a real file buffer so a normal :w succeeds.
-- Keep the old buffer until unsaved contents and undo history have been copied.
function M.retarget(buf, destination)
  local old = file_name(buf)
  destination = vim.fs.normalize(destination)
  if not old or old == destination then return true end
  local st = uv.fs_stat(destination)
  if not st or st.type ~= 'file' then return false end
  local existing = vim.fn.bufnr(destination)
  if existing > 0 and existing ~= buf and (vim.bo[existing].buflisted or vim.bo[existing].modified) then
    warn('Rename target already has an open buffer: ' .. destination .. '. Kept both buffers.'); return false
  end
  if not api.nvim_buf_is_loaded(buf) then
    local target = vim.fn.bufadd(destination)
    vim.bo[target].buflisted = vim.bo[buf].buflisted
    api.nvim_buf_delete(buf, { force = false }); tracked[buf] = nil; remember(target); return true
  end
  local modified, listed = vim.bo[buf].modified, vim.bo[buf].buflisted
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local views = {}
  for _,win in ipairs(api.nvim_list_wins()) do
    if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
      views[win] = api.nvim_win_call(win, vim.fn.winsaveview)
    end
  end
  local undo = vim.fn.tempname()
  local undo_saved = pcall(api.nvim_buf_call, buf, function() vim.cmd.wundo({ args={undo}, bang=true, mods={silent=true}, magic={file=false,bar=false} }) end)
  local target = vim.fn.bufadd(destination)
  local ok, err = pcall(function()
    vim.fn.bufload(target)
    vim.bo[target].buflisted = listed
    if modified then
      for _,opt in ipairs({'fileencoding','fileformat','binary','endofline','fixendofline','bomb'}) do
        vim.bo[target][opt] = vim.bo[buf][opt]
      end
      api.nvim_buf_set_lines(target, 0, -1, false, lines)
      assert(vim.deep_equal(api.nvim_buf_get_lines(target,0,-1,false),lines), 'Unable to copy unsaved lines')
      vim.bo[target].modified = true
    end
    if undo_saved and uv.fs_stat(undo) then
      api.nvim_buf_call(target, function() vim.cmd.rundo({args={undo},mods={silent=true},magic={file=false,bar=false}}) end)
    end
    for win,view in pairs(views) do
      if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
        api.nvim_win_set_buf(win,target)
        api.nvim_win_call(win,function() vim.fn.winrestview(view) end)
      end
    end
    api.nvim_buf_delete(buf,{force=modified})
    tracked[buf]=nil; remember(target)
  end)
  if uv.fs_stat(undo) then uv.fs_unlink(undo) end
  if not ok then warn('Could not fully retarget ' .. old .. ': ' .. tostring(err) .. '. Original buffer retained.'); return false end
  return true
end

-- MiniFiles emits successful rename/move events; match exact file or directory descendants.
function M.retarget_path(from, to)
  if type(from) ~= 'string' or type(to) ~= 'string' then return end
  from, to = vim.fs.normalize(from):gsub('/+$',''), vim.fs.normalize(to):gsub('/+$','')
  if from == '' or from == to then return end
  for _,buf in ipairs(api.nvim_list_bufs()) do
    local name=file_name(buf)
    if name and (name==from or vim.startswith(name,from..'/')) then
      M.retarget(buf,to..name:sub(#from+1))
    end
  end
end

-- Recognise an external same-directory rename by device/inode, never guesses by name.
function M.check_external(buf)
  local old=tracked[buf]
  local name=file_name(buf)
  if not old or old.name~=name or uv.fs_stat(name) then remember(buf); return end
  local parent=vim.fs.dirname(name)
  local scan=uv.fs_scandir(parent)
  if not scan then return end
  local found, count = nil, 0
  while true do
    local item,kind=uv.fs_scandir_next(scan)
    if not item then break end
    count=count+1; if count>2048 then return end
    if kind=='file' or kind==nil then
      local candidate=vim.fs.joinpath(parent,item)
      local st=uv.fs_stat(candidate)
      if st and st.type=='file' and st.dev==old.dev and st.ino==old.ino then
        if found then return end -- ambiguous hard links: leave it to the user
        found=candidate
      end
    end
  end
  if found then M.retarget(buf,found) end
end

local function index_of(elements,id)
  for i,e in ipairs(elements) do if e.id==id then return i end end
end
-- Keep Bufferline's pinned and unpinned regions separate in the picker.
local function pinned(id)
  local ok,state=pcall(require,'bufferline.state')
  local gok,groups=pcall(require,'bufferline.groups')
  if not ok or not gok or type(groups._is_pinned)~='function' then return false end
  for _,element in ipairs(state.components or {}) do
    if element.id==id then return groups._is_pinned(element) end
  end
  return false
end

function M.reorder()
  local bl=require('bufferline')
  local elements=bl.get_elements().elements
  if #elements<2 then return warn('Open at least two buffers to reorder.') end
  local function label(e)
    return string.format('%02d  %s  %s',index_of(elements,e.id) or 0,e.name or '[No Name]',vim.fn.fnamemodify(e.path or '',':~:.'))
  end
  vim.ui.select(elements,{prompt='Buffer to move',format_item=label},function(source)
    if not source then return end
    elements=bl.get_elements().elements
    local from=index_of(elements,source.id)
    if not from then return warn('That buffer is no longer open.') end
    local choices={}
    for i,e in ipairs(elements) do if i~=from and pinned(e.id)==pinned(source.id) then choices[#choices+1]=e end end
    if #choices==0 then return warn("No other buffers in this pin group.") end
    vim.ui.select(choices,{prompt='Move '..(source.name or 'buffer')..' to position',format_item=label},function(destination)
      if not destination then return end
      local current=bl.get_elements().elements
      local a,b=index_of(current,source.id),index_of(current,destination.id)
      if not a or not b or pinned(source.id)~=pinned(destination.id) then return warn('Buffer list changed; try again.') end
      -- Bufferline's move_to swaps indices; adjacent swaps shift rather than overwrite.
      local step=a<b and 1 or -1
      while a~=b do bl.move_to(a+step,a); a=a+step end
    end)
  end)
end

function M.setup()
  local group=api.nvim_create_augroup('CatlordBufferTools',{clear=true})
  api.nvim_create_autocmd('User',{group=group,pattern={'MiniFilesActionRename','MiniFilesActionMove'},callback=function(ev)
    local data=ev.data or {}; vim.schedule(function() M.retarget_path(data.from,data.to) end)
  end})
  api.nvim_create_autocmd({'BufReadPost','BufWritePost','BufFilePost'},{group=group,callback=function(ev) remember(ev.buf) end})
  api.nvim_create_autocmd('BufEnter',{group=group,callback=function(ev)
    local b=ev.buf; vim.schedule(function() if api.nvim_buf_is_valid(b) then M.check_external(b) end end)
  end})
  api.nvim_create_autocmd('FocusGained',{group=group,callback=function()
    vim.schedule(function() for _,b in ipairs(api.nvim_list_bufs()) do if api.nvim_buf_is_valid(b) then M.check_external(b) end end end)
  end})
  api.nvim_create_autocmd('BufWipeout',{group=group,callback=function(ev) tracked[ev.buf]=nil end})
  for _,b in ipairs(api.nvim_list_bufs()) do remember(b) end
  vim.keymap.set('n','<leader>b[','<Cmd>BufferLineMovePrev<CR>',{desc='Move buffer left'})
  vim.keymap.set('n','<leader>b]','<Cmd>BufferLineMoveNext<CR>',{desc='Move buffer right'})
  vim.keymap.set('n','<leader>br',M.reorder,{desc='Reorder buffers (picker)'})
end
return M
