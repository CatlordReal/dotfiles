local M = {}

-- Explicit fold markers take precedence over incompatible crossing structural
-- folds. Nested and disjoint structural ranges are kept as normal.
function M.merge(structural, markers)
  local out, seen = {}, {}
  local function add(r)
    if type(r.startLine)~='number' or type(r.endLine)~='number' or r.endLine<=r.startLine then return end
    local key=r.startLine..':'..r.endLine
    if not seen[key] then seen[key]=true; out[#out+1]=r end
  end
  for _,r in ipairs(markers or {}) do add(r) end
  for _,r in ipairs(structural or {}) do
    local crossing=false
    for _,m in ipairs(markers or {}) do
      if (r.startLine<m.startLine and m.startLine<=r.endLine and r.endLine<m.endLine)
        or (m.startLine<r.startLine and r.startLine<=m.endLine and m.endLine<r.endLine) then
        crossing=true; break
      end
    end
    if not crossing then add(r) end
  end
  return out
end

local function marker_ranges(bufnr)
  local ok,r=pcall(require('ufo').getFolds,bufnr,'marker')
  if ok and type(r)=='table' then return r end
  -- Older nvim-ufo versions do not have the marker provider. Honor the
  -- configured foldmarker using literal delimiters in that case.
  local win=vim.fn.bufwinid(bufnr)
  local marker=win>=0 and vim.wo[win].foldmarker or '{{{,}}}'
  local tokens=vim.split(marker,',',{plain=true}); local open,close=tokens[1],tokens[2]
  if not open or not close or open=='' or close=='' or open==close then return {} end
  local lines=vim.api.nvim_buf_get_lines(bufnr,0,-1,false)
  local stack,out={},{}
  for idx,line in ipairs(lines) do
    local pos=1
    while pos<=#line do
      local a,ae=line:find(open,pos,true); local b,be=line:find(close,pos,true)
      if not a and not b then break end
      if a and (not b or a<b) then stack[#stack+1]=idx-1; pos=ae+1
      else
        local first=table.remove(stack)
        if first then out[#out+1]={startLine=first,endLine=idx-1,kind='marker'} end
        pos=be+1
      end
    end
  end
  for _,first in ipairs(stack) do out[#out+1]={startLine=first,endLine=#lines-1,kind='marker'} end
  return out
end

function M.provider(bufnr)
  local promise=require('promise')
  local ufo=require('ufo')
  local function get(name)
    local ok,res=pcall(ufo.getFolds,bufnr,name)
    if not ok then return promise.reject(res) end
    return promise.resolve(res):thenCall(function(ranges)
      if type(ranges)~='table' or #ranges==0 then return promise.reject('UfoFallbackException: empty '..name) end
      return ranges
    end)
  end
  local active=vim.lsp.get_clients({bufnr=bufnr,method='textDocument/foldingRange'})
  local chain
  if #active>0 then chain=get('lsp'):catch(function() return get('treesitter') end)
  else chain=get('treesitter') end
  return chain:catch(function() return get('indent') end):catch(function() return {} end):thenCall(function(ranges)
    if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then return {} end
    return M.merge(ranges,marker_ranges(bufnr))
  end)
end

function M.select(_,_,buftype)
  if buftype~='' and buftype~='acwrite' then return '' end
  return M.provider
end
return M
