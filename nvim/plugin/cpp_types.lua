-- Review-first, syntax-aware extraction of shared global C++ types.
-- :CppTypes                     scan identical duplicate definitions
-- :CppTypes Point Machine Route move named definitions (including singletons)
-- :CppTypeMove                  move the type named under the cursor
-- :CppTypesSuggest              audit shared types and include relationships
-- Preview: a to apply (second confirmation), q to cancel. Backups in stdpath('state').
-- Git project only; ignores ignored/generated files. Existing Types.h maintained.
-- Intentionally refuses conflicting/scoped/conditional/dependent definitions it
-- cannot safely resolve. Syntax checks aren't a semantic proof; build after use.
local M = {}
local uv = vim.uv or vim.loop
local kinds = { struct_specifier=true, class_specifier=true, enum_specifier=true, alias_declaration=true, type_definition=true }
local extensions = { cpp=true, cc=true, cxx=true, h=true, hh=true, hpp=true, hxx=true }
local std_headers = { vector='vector', array='array', string='string', string_view='string_view',
  map='map', multimap='map', unordered_map='unordered_map', set='set', unordered_set='unordered_set',
  multiset='set', deque='deque', list='list', forward_list='forward_list', queue='queue', stack='stack',
  optional='optional', variant='variant', tuple='tuple', pair='utility', unique_ptr='memory', shared_ptr='memory',
  weak_ptr='memory', size_t='cstddef', ptrdiff_t='cstddef', bitset='bitset', span='span',
  int8_t='cstdint', int16_t='cstdint', int32_t='cstdint', int64_t='cstdint',
  uint8_t='cstdint', uint16_t='cstdint', uint32_t='cstdint', uint64_t='cstdint' }
local function fail(s) error(s,0) end
local function read(p)
  local f=io.open(p,'rb'); if not f then return nil end; local s=f:read('*a'); f:close(); return s
end
local function write(p,s)
  local f,e=io.open(p,'wb'); if not f then fail(e) end; local ok,err=f:write(s); f:close(); if not ok then fail(err) end
end
local function text(n,s) return vim.treesitter.get_node_text(n,s) end
local function span(n) local _,_,a=n:start(); local _,_,b=n:end_(); return a,b end
local function field(n,k) return n:field(k)[1] end
local function walk(n,cb) cb(n); for c in n:iter_children() do walk(c,cb) end end
local function rel(from,to)
  local a,b=vim.split(vim.fs.dirname(from),'/',{plain=true}),vim.split(to,'/',{plain=true}); local i=1
  while a[i] and b[i] and a[i]==b[i] do i=i+1 end
  local o={}; for _=i,#a do o[#o+1]='..' end; for j=i,#b do o[#o+1]=b[j] end; return table.concat(o,'/')
end
local function parse(s) return vim.treesitter.get_string_parser(s,'cpp'):parse()[1]:root() end
local function apply_edits(s,edits)
  table.sort(edits,function(a,b) return a[1]>b[1] or (a[1]==b[1] and a[2]>b[2]) end)
  local stop=#s
  for _,e in ipairs(edits) do if e[2]>stop then fail('Overlapping edits') end; s=s:sub(1,e[1])..e[3]..s:sub(e[2]+1); stop=e[1] end
  return s
end
local function guard(root,s)
  -- Accept only a conventional whole-file #ifndef/#define guard, not arbitrary conditional compilation.
  local nodes={}; for n in root:iter_children() do if n:named() and n:type()~='comment' and not (n:type()=='preproc_call' and text(n,s):match('^#%s*pragma%s+once%s*$')) then nodes[#nodes+1]=n end end
  if #nodes~=1 or nodes[1]:type()~='preproc_ifdef' then return nil end
  local n=nodes[1]; local name=field(n,'name'); if not name then return nil end
  local v=text(name,s); local raw=text(n,s)
  if not raw:match('^#%s*ifndef%s+'..v..'%s*\n') then return nil end
  for c in n:iter_children() do
    if c:type()=='preproc_def' and field(c,'name') and text(field(c,'name'),s)==v then
      if raw:find('\n%s*#%s*else') or raw:find('\n%s*#%s*elif') then return nil end
      return n,c
    end
  end
end
local function decl_name(n,s)
  local key=n:type()=='type_definition' and 'declarator' or 'name'; local v=field(n,key)
  return v and v:type()=='type_identifier' and text(v,s) or nil,v
end
local function info(path,s)
  local root=parse(s); local container,g=guard(root,s); container=container or root
  local defs,unsupported,refs={}, {}, {}; local using_std=false
  for n in container:iter_children() do
    if n:type()=='using_declaration' and text(n,s):match('^using%s+namespace%s+std%s*;') then using_std=true end
    if kinds[n:type()] then
      local name,name_node=decl_name(n,s); local a,b=span(n)
      local body=field(n,'body')
      if name and (body or n:type()=='alias_declaration' or n:type()=='type_definition') then
        local stop=b
        if body then local tail=s:sub(b+1):match('^[ \t\r\n]*;'); if tail then stop=b+#tail else name=nil end end
        if name then
          local raw=s:sub(a+1,stop); local tokens={}; local bad=n:has_error(); local deps,headers,edits={}, {}, {}
          walk(n,function(x)
            local t=x:type(); if t:match('^preproc_') or t=='function_definition' or t=='base_class_clause' or t=='friend_declaration' then bad=true end
            if x:child_count()==0 and t~='comment' then tokens[#tokens+1]=text(x,s) end
            if t=='type_identifier' and x:id()~=name_node:id() then
              local id=text(x,s); local p=x:parent(); if p and p:type()=='template_type' then p=p:parent() end
              local q=p and p:type()=='qualified_identifier' and field(p,'scope'); local qualified=q and text(q,s)
              if qualified=='std' and std_headers[id] then headers[std_headers[id]]=true
              elseif qualified then bad=true
              elseif std_headers[id] and using_std then
                headers[std_headers[id]]=true; local lo,hi=span(x); edits[#edits+1]={lo-a,hi-a,'std::'..id}
              else deps[id]=true end
            end
          end)
          defs[#defs+1]={name=name,path=path,a=a,b=stop,signature=table.concat(tokens,'\31'),raw=apply_edits(raw,edits),deps=deps,headers=headers,bad=bad,node=n:id()}
        end
      end
    end
  end
  local supported={}; for _,d in ipairs(defs) do supported[d.node]=true end
  walk(root,function(n)
    if n:type()=='type_identifier' then refs[text(n,s)]=true end
    if kinds[n:type()] and field(n,'body') and not supported[n:id()] then local name=decl_name(n,s); if name then unsupported[name]=true end end
    if (n:type()=='alias_declaration' or n:type()=='type_definition') and not supported[n:id()] then local name=decl_name(n,s); if name then unsupported[name]=true end end
  end)
  return {path=path,s=s,root=root,guard=container~=root and container or nil,guard_define=g,defs=defs,unsupported=unsupported,refs=refs,valid=not root:has_error()}
end
local function files(root)
  local out=vim.system({'git','-C',root,'ls-files','-z','--cached','--others','--exclude-standard'},{text=false}):wait()
  if out.code~=0 then fail('Open a C++ file in a Git project (only tracked/non-ignored files are scanned).') end
  local result,seen={},{}; for p in (out.stdout or ''):gmatch('[^%z]+') do
    local full=root..'/'..p; local st=uv.fs_lstat(full)
    if not seen[full] and st and st.type=='file' and extensions[p:match('%.([^.]+)$')] then
      if st.size>2*1024*1024 then fail('Source file too large: '..p) end
      seen[full]=true; result[#result+1]=full
    end
  end
  table.sort(result); if #result>500 then fail('Project exceeds 500 C++ files; use a smaller Git project.') end; return result
end
local function include_pos(f)
  if f.guard_define then local _,b=span(f.guard_define); return b end
  -- After leading comments, pragma once and unconditional top-level includes.
  local pos=0
  for n in f.root:iter_children() do
    local k=n:type(); if k=='comment' or k=='preproc_include' or (k=='preproc_call' and text(n,f.s):match('^#%s*pragma%s+once')) then local _,b=span(n); pos=b else break end
  end
  return pos
end
-- A feature-conditional include does not satisfy an unconditional use.
local function unconditional_includes(f)
  local includes={}
  for n in (f.guard or f.root):iter_children() do
    if n:type()=='preproc_include' then
      local p=field(n,'path'); if p then includes[#includes+1]=text(p,f.s) end
    end
  end
  return includes
end
local function insert_include(f,target)
  local line='#include "'..rel(f.path,target)..'"'
  for _,p in ipairs(unconditional_includes(f)) do
    local inc=p:match('^"([^"]+)"$'); if inc and vim.fs.normalize(vim.fs.dirname(f.path)..'/'..inc)==target then return nil end
  end
  local p=include_pos(f); if p>0 and f.s:sub(p,p)~='\n' then line='\n'..line end
  return {p,p,line..'\n'}
end
local function resolve_include(f, n)
  local node=field(n,'path'); local raw=node and text(node,f.s)
  local inc=raw and raw:match('^"([^"]+)"$')
  if inc then return vim.fs.normalize(vim.fs.dirname(f.path)..'/'..inc) end
end
local function is_header(p)
  return vim.tbl_contains({'h','hh','hpp','hxx'},p:match('%.([^.]+)$'))
end
local function pragma_once(f,n)
  return n:type()=='preproc_call' and text(n,f.s):match('^#%s*pragma%s+once%s*$')~=nil
end
local function has_pragma(f)
  for n in f.root:iter_children() do if pragma_once(f,n) then return true end end
  return false
end
-- Only headers whose entire content is a guard, comments, and a direct
-- forwarding include are transparent. Anything else can contribute macros,
-- declarations, transitive headers, or side effects; retain its include.
local function forwarding(f,target)
  if not is_header(f.path) or not f.valid then return false end
  local includes=0
  for n in (f.guard or f.root):iter_children() do
    if n:named() and n:type()~='comment' and not pragma_once(f,n)
        and not (f.guard_define and n:id()==f.guard_define:id()) then
      if n:type()~='preproc_include' or resolve_include(f,n)~=target then return false end
      includes=includes+1
    end
  end
  return includes==1
end
local function clean_forwarders(fs,after,target)
  local all,transparent={},{}
  -- Bypassing a once-only wrapper must not introduce a second evaluation of
  -- a destination controlled by an externally undefinable guard macro.
  local target_text=after[target] or (fs[target] and fs[target].s)
  local once=target_text and has_pragma(info(target,target_text))
  for p,old in pairs(fs) do all[p]=after[p] and info(p,after[p]) or old end
  local cleanup={}
  local paths=vim.fn.sort(vim.tbl_keys(all))
  -- A forwarding chain may become transparent only after an earlier link
  -- has been bypassed. Each pass removes an obsolete link; stop at the fixed
  -- point and never bypass guard macros or a non-once destination.
  for _=1,#paths+1 do
    for _,p in ipairs(paths) do
      local f=all[p]
      if p~=target and after[p] and forwarding(f,target) then
        if not f.guard and not has_pragma(f) then
          after[p]='#pragma once\n\n'..after[p]; all[p]=info(p,after[p])
        end
        if once and not all[p].guard then transparent[p]=true end
      end
    end
    local changed=false
    for _,p in ipairs(paths) do
      local f=all[p]
      if p~=target and not transparent[p] and f.valid then
        local seen,inserted=false,false
        local edits={}
        for n in (f.guard or f.root):iter_children() do
          if n:type()=='preproc_include' then
            local dest=resolve_include(f,n)
            local a,b=span(n)
            local line=f.s:sub(a+1,b)
            local exact=line:match('^#%s*include%s+"[^"]+"[ \t]*\n?$')~=nil
            if dest==target then
              -- A replacement at the earlier forwarding edge already
              -- includes the once-only target. Drop the exact later duplicate.
              if once and inserted and exact then
                edits[#edits+1]={a,b,''}
              end
              seen=true
            elseif transparent[dest] and exact then
              local replacement=seen and '' or '#include "'..rel(p,target)..'"'..(line:sub(-1)=='\n' and '\n' or '')
              edits[#edits+1]={a,b,replacement}
              if not seen then inserted=true end
              seen=true
              cleanup[#cleanup+1]=p..': bypassed '..vim.fs.basename(dest)..' (forwarding only)'
            end
          end
        end
        if #edits>0 then
          after[p]=apply_edits(f.s,edits); all[p]=info(p,after[p]); changed=true
        end
      end
    end
    if not changed then break end
  end
  return cleanup
end
local function body_insert(f)
  if not f.guard then return #f.s end
  local _,b=span(f.guard); local before=f.s:sub(1,b); local start=before:match('()\n[ \t]*#%s*endif[^\n]*\n?$'); if not start then fail('Cannot safely append inside Types.h include guard') end
  return start
end
local function scan(root)
  local fs,groups,unsupported={}, {}, {}; local headers={}
  for _,p in ipairs(files(root)) do
    local s=read(p); if not s then fail('Cannot read '..p) end
    if s:find('\r\n',1,true) then fail('CRLF source not supported: '..p) end
    local f=info(p,s); fs[p]=f; if vim.fs.basename(p)=='Types.h' then headers[#headers+1]=p end
    for name in pairs(f.unsupported) do unsupported[name]=true end
    for _,d in ipairs(f.defs) do groups[d.name]=groups[d.name] or {}; table.insert(groups[d.name],d) end
  end
  if #headers>1 then fail('Multiple Types.h files: choose a single shared header first.') end
  return fs,groups,unsupported,headers
end
local function unsupported_reason(name,fs,groups,unsupported)
  if unsupported[name] then return 'nested/conditional or ambiguous declaration' end
  local g=groups[name]; local first=g[1]
  for _,d in ipairs(g) do
    if d.bad or not fs[d.path].valid or d.signature~=first.signature then return 'conflicting or unsupported definitions' end
  end
end

-- Keep completion read-only and use the exact same Git/Tree-sitter discovery as the planner.
-- Dependencies are not excluded here: the user may select them in the same command.
function M.complete(arglead,cmdline,cursorpos)
  local ok,result=pcall(function()
    local root=vim.fs.root(0,{'.git'}); if not root then return {} end
    local fs,groups,unsupported,headers=scan(vim.fs.normalize(root))
    local before=cmdline:sub(1,math.max(0,cursorpos-#arglead))
    local args=before:match('^%s*:?%s*%S+%s+(.*)$') or ''
    -- If completing mid-command, skip the rest of the current token, but not later names.
    local after=cmdline:sub(cursorpos+1):gsub('^%S+','')
    local selected={}; for name in (args..' '..after):gmatch('%S+') do selected[name]=true end
    local out={}
    for name,defs in pairs(groups) do
      local movable=false; for _,d in ipairs(defs) do if d.path~=headers[1] then movable=true; break end end
      if movable and not selected[name] and name:sub(1,#arglead)==arglead and not unsupported_reason(name,fs,groups,unsupported) then
        out[#out+1]=name
      end
    end
    table.sort(out); return out
  end)
  return ok and result or {}
end
-- A read-only audit of actual quoted project includes and syntactic type uses.
-- Each suggestion includes its dependency closure; unsafe definitions are never
-- offered. Include-cycle reports are diagnostic, not a licence to delete edges.
function M.suggest(root)
  root=vim.fs.normalize(root)
  local fs,groups,unsupported,headers=scan(root)
  local existing={}; if headers[1] then for _,d in ipairs(fs[headers[1]].defs) do existing[d.name]=true end end
  local graph,cycles,suggestions={}, {}, {}
  for p,f in pairs(fs) do
    graph[p]={}
    walk(f.root,function(n)
      if n:type()=='preproc_include' then local to=resolve_include(f,n); if fs[to] then graph[p][to]=true end end
    end)
  end
  local seen,active,stack,cycle_seen={}, {}, {}, {}
  local function dfs(p)
    if active[p] then
      local path,sorted={},{}; for i=active[p],#stack do path[#path+1]=stack[i]; sorted[#sorted+1]=stack[i] end
      table.sort(sorted); local key=table.concat(sorted,'\31')
      if not cycle_seen[key] then cycle_seen[key]=true; path[#path+1]=p; cycles[#cycles+1]=path end
      return
    end
    if seen[p] then return end
    stack[#stack+1]=p; active[p]=#stack
    for _,to in ipairs(vim.fn.sort(vim.tbl_keys(graph[p]))) do dfs(to) end
    active[p]=nil; stack[#stack]=nil; seen[p]=true
  end
  for _,p in ipairs(vim.fn.sort(vim.tbl_keys(graph))) do dfs(p) end

  for _,name in ipairs(vim.fn.sort(vim.tbl_keys(groups))) do
    local defs=groups[name]; local used={}; local movable=false
    for _,d in ipairs(defs) do if d.path~=headers[1] then movable=true end end
    for p,f in pairs(fs) do if f.refs[name] then used[#used+1]=p end end
    table.sort(used)
    if movable and (#defs>1 or #used>1) then
      local closure,visiting={},{}
      local function collect(n)
        if existing[n] and n~=name then return true end
        if visiting[n] then return false end
        if closure[n] then return true end
        if not groups[n] or unsupported_reason(n,fs,groups,unsupported) then return false end
        visiting[n]=true
        for dep in pairs(groups[n][1].deps) do if dep~=n and not collect(dep) then return false end end
        visiting[n]=nil; closure[n]=true; return true
      end
      if collect(name) then
        local names=vim.fn.sort(vim.tbl_keys(closure)); local links={}
        local defining={}; for _,d in ipairs(defs) do defining[d.path]=true end
        for _,p in ipairs(used) do
          for to in pairs(graph[p]) do if defining[to] and p~=to then links[#links+1]=rel(root..'/dummy',p)..' -> '..rel(root..'/dummy',to) end end
        end
        table.sort(links)
        suggestions[#suggestions+1]={name=name,names=names,uses=used,links=links,duplicates=#defs>1}
      end
    end
  end
  return {root=root,suggestions=suggestions,cycles=cycles}
end
function M.plan(root,names)
  root=vim.fs.normalize(root); local fs,groups,unsupported,headers=scan(root)
  local chosen,skipped={},{}; local explicit=names and #names>0
  if explicit then for _,name in ipairs(names) do if not groups[name] then fail('No supported definition of '..name) end; chosen[name]=true end
  else for name,g in pairs(groups) do if #g>1 then chosen[name]=true end end end
  local target=headers[1]; local target_dir
  if not target then
    for name in pairs(chosen) do for _,d in ipairs(groups[name]) do local dir=vim.fs.dirname(d.path); if not target_dir then target_dir=dir elseif target_dir~=dir then target_dir=root end end end
    target=(target_dir or root)..'/Types.h'
  end
  if not fs[target] and uv.fs_lstat(target) then fail('Types.h exists outside scanned files: '..target) end
  local existing={}; if fs[target] then for _,d in ipairs(fs[target].defs) do existing[d.name]=d end end
  local function reject(name,why) if explicit then fail(name..': '..why) end; skipped[#skipped+1]=name..': '..why; chosen[name]=nil end
  for name in pairs(vim.deepcopy(chosen)) do
    local why=unsupported_reason(name,fs,groups,unsupported); if why then reject(name,why) end
  end
  local changed=true; while changed do
    changed=false; for name in pairs(vim.deepcopy(chosen)) do
      for dep in pairs(groups[name][1].deps) do if dep~=name and not chosen[dep] and not existing[dep] then reject(name,'depends on unmoved type '..dep); changed=true; break end end
    end
  end
  local order,visiting,done={}, {}, {}; local function visit(name)
    if done[name] then return end; if visiting[name] then fail('Cyclic type dependency: '..name) end; visiting[name]=true
    for dep in pairs(groups[name][1].deps) do if dep~=name and chosen[dep] and not existing[dep] then visit(dep) end end
    visiting[name]=nil; done[name]=true; order[#order+1]=name
  end
  for _,name in ipairs(vim.fn.sort(vim.tbl_keys(chosen))) do visit(name) end
  local edits,decls,std={}, {}, {}; local moved={}; local function add(p,e) edits[p]=edits[p] or {}; table.insert(edits[p],e) end
  for _,name in ipairs(order) do
    local ds=groups[name]; local canonical=existing[name] or ds[1]
    if not existing[name] then decls[#decls+1]=canonical.raw; for h in pairs(canonical.headers) do std[h]=true end end
    for _,d in ipairs(ds) do if d.path~=target then
      local a,b=d.a,d.b; local s=fs[d.path].s
      -- Remove the whole line if it contains only the definition, preserving adjacent comments.
      local line_start=(s:sub(1,a):match('.*\n()') or 1)-1
      if s:sub(line_start+1,a):match('^%s*$') then a=line_start end
      if s:sub(b+1):match('^[ \t]*\n') then b=b+#s:sub(b+1):match('^[ \t]*\n') end
      add(d.path,{a,b,''}); moved[name]=true
    end end
  end
  local before,after={},{}; local count=0
  if next(moved) then
    for p,f in pairs(fs) do if p~=target then
      local used=edits[p]~=nil; for name in pairs(moved) do if f.refs[name] then used=true end end
      if used then local e=insert_include(f,target); if e then add(p,e) end end
    end end
    for p,e in pairs(edits) do before[p]=fs[p].s; after[p]=apply_edits(before[p],e) end
    local f=fs[target]; local old=f and f.s or ''; local body=old
    if #decls>0 then
      local inc={}; for _,h in ipairs(vim.fn.sort(vim.tbl_keys(std))) do if not f or not vim.tbl_contains(unconditional_includes(f), '<'..h..'>') then inc[#inc+1]='#include <'..h..'>' end end
      local append='\n'..table.concat(decls,'\n\n')..'\n'; if not f then body='#pragma once\n'..(#inc>0 and '\n'..table.concat(inc,'\n')..'\n' or '')..append
      else
        local pos=body_insert(f); local top=include_pos(f); local he={}
        local prefix=#inc>0 and ((top>0 and old:sub(top,top)~='\n' and '\n' or '')..table.concat(inc,'\n')..'\n') or ''
        if pos==top then he={{pos,pos,prefix..append}} else he={{pos,pos,append}}; if #inc>0 then he[#he+1]={top,top,prefix} end end
        body=apply_edits(old,he)
        if not f.guard and not has_pragma(f) then body='#pragma once\n\n'..body end
      end
    end
    if f and not f.guard and not has_pragma(info(target,body)) then body='#pragma once\n\n'..body end
    if parse(body):has_error() then fail('Generated Types.h could not be parsed') end
    if body~=old then before[target]=f and old or false; after[target]=body end
  end
  local cleanup={}
  if next(moved) then
    cleanup=clean_forwarders(fs,after,target)
    for p in pairs(after) do if p~=target and before[p]==nil then before[p]=fs[p].s end end
  end
  for p,s in pairs(after) do if (not fs[p] or fs[p].valid) and parse(s):has_error() then fail('Generated syntax could not be parsed: '..p) end; count=count+1 end
  local observed={}; for p,f in pairs(fs) do observed[p]=f.s end
  return {root=root,target=target,before=before,after=after,names=order,skipped=skipped,count=count,observed=observed,cleanup=cleanup}
end
local function dirty(p)
  local b=vim.fn.bufnr(p); return b>=0 and vim.api.nvim_buf_is_loaded(b) and vim.bo[b].modified
end
function M.apply(plan)
  if plan.count==0 then fail('No changes to apply') end
  for p,old in pairs(plan.observed or {}) do if dirty(p) or read(p)~=old then fail('Project changed since preview; re-run: '..p) end end
  for _,p in ipairs(files(plan.root)) do if not plan.observed[p] then fail('New C++ file since preview; re-run: '..p) end end
  for p,old in pairs(plan.before) do if dirty(p) or (read(p) or false)~=old then fail('File changed since preview; re-run: '..p) end end
  local backup=vim.fn.stdpath('state')..'/cpp-types-backups/'..os.date('%Y%m%d-%H%M%S')..'-'..uv.hrtime(); vim.fn.mkdir(backup,'p',448)
  local manifest={}; local temp,completed={},{}
  local ok,err=pcall(function()
    for p,s in pairs(plan.after) do
      local name=p:sub(#plan.root+2); manifest[#manifest+1]={path=p,existed=plan.before[p]~=false}
      if plan.before[p]~=false then local b=backup..'/'..name; vim.fn.mkdir(vim.fs.dirname(b),'p',448); write(b,plan.before[p]) end
      local t=p..'.cpp-types-'..uv.hrtime(); temp[p]=t; write(t,s); local st=uv.fs_stat(p); if st then uv.fs_chmod(t,st.mode) end
    end
    write(backup..'/manifest.json',vim.json.encode(manifest))
    for p in pairs(plan.after) do local yes,e=uv.fs_rename(temp[p],p); if not yes then fail(e) end; completed[#completed+1]=p end
  end)
  if not ok then for _,p in ipairs(completed) do if plan.before[p]==false then uv.fs_unlink(p) else write(p,plan.before[p]) end end; for _,p in pairs(temp) do uv.fs_unlink(p) end; fail('Apply rolled back: '..tostring(err)) end
  for p in pairs(plan.after) do local b=vim.fn.bufnr(p); if b>=0 and vim.api.nvim_buf_is_loaded(b) then vim.cmd('checktime '..b) end end
  return backup
end
-- A separate, bounded clangd session with the attached client's project
-- configuration. No live diagnostics are reused and no editor buffer is edited.
-- The second version is checked with every proposed removal, in memory.
local function with_clangd(config, path, source, callback)
  local cmd={}
  local original=config.cmd
  if type(original)~='table' or not original[1] or not vim.fs.basename(original[1]):match('^clangd[%d%-%.]*$') then
    fail('Expected a standard clangd command; no safe include-cleanup session started.')
  end
  local skip=false
  for _,arg in ipairs(original) do
    if skip then skip=false
    elseif arg=='-j' or arg=='--jobs' then skip=true
    elseif not arg:match('^%-%-?background%-index') and not arg:match('^%-j=') and not arg:match('^%-j%d+$')
        and not arg:match('^%-%-jobs=') and not arg:match('^%-%-?log=') then cmd[#cmd+1]=arg end
  end
  vim.list_extend(cmd,{'--background-index=false','-j=1','--log=error'})
  local uri=vim.uri_from_fname(path)
  local diagnostics,initialized,exited,stopped={},false,false,false
  local params={processId=vim.fn.getpid(),rootUri=vim.uri_from_fname(config.root_dir),
    workspaceFolders={{uri=vim.uri_from_fname(config.root_dir),name=vim.fs.basename(config.root_dir)}},
    capabilities={textDocument={publishDiagnostics={versionSupport=true}}},
    initializationOptions=vim.deepcopy(config.init_options or {})}
  -- Honour project-specific compilation database selection from the user's
  -- normal client configuration (including any before_init hook).
  if config.before_init then config.before_init(params,vim.deepcopy(config)) end
  local rpc=vim.lsp.rpc.start(cmd,{
    notification=function(method,result)
      if method=='textDocument/publishDiagnostics' and result.uri==uri and type(result.version)=='number' then
        diagnostics[result.version]=result.diagnostics or {}
      end
    end,
    on_exit=function() exited=true end,
  },{cwd=config.cmd_cwd or config.root_dir,env=config.cmd_env,detached=false})
  local function wait_for(predicate,desc)
    if not vim.wait(5000,function() return exited or predicate() end,20) or exited then fail('clangd did not provide fresh '..desc..'; no removal preview.') end
  end
  local function close()
    if not rpc.is_closing() then
      rpc.request('shutdown',nil,function() rpc.notify('exit',nil); stopped=true end)
      vim.wait(300,function() return stopped or exited end,10)
      if not rpc.is_closing() then rpc.terminate() end
    end
  end
  local ok,result=pcall(function()
    local sent=rpc.request('initialize',params,function(err,res) initialized=not err and res~=nil end)
    if not sent then fail('Could not initialize clangd.') end
    wait_for(function() return initialized end,'initialization')
    rpc.notify('initialized',{})
    if type(config.settings)=='table' and next(config.settings) then rpc.notify('workspace/didChangeConfiguration',{settings=config.settings}) end
    rpc.notify('textDocument/didOpen',{textDocument={uri=uri,languageId='cpp',version=1,text=source}})
    wait_for(function() return diagnostics[1]~=nil end,'diagnostics for original source')
    return callback(diagnostics[1],function(revised)
      rpc.notify('textDocument/didChange',{textDocument={uri=uri,version=2},
        contentChanges={{text=revised}},wantDiagnostics=true})
      wait_for(function() return diagnostics[2]~=nil end,'diagnostics for revised source')
      return diagnostics[2]
    end)
  end)
  close()
  if not ok then fail(result) end
  return result
end
local function is_unused(d)
  return d.source=='clangd' and d.code=='unused-includes'
end
local function no_errors(ds)
  for _,d in ipairs(ds) do if d.severity==1 or d.severity==nil then return false end end
  return true
end
local function safe_macros(f)
  local ok=true
  walk(f.root,function(n)
    local t=n:type()
    if (t=='preproc_if' or t=='preproc_ifdef' or t=='preproc_elif' or t=='preproc_else' or t=='preproc_def' or t=='preproc_function_def' or t=='preproc_call')
        and not (f.guard and n:id()==f.guard:id())
        and not (f.guard_define and n:id()==f.guard_define:id())
        and not pragma_once(f,n) then ok=false end
  end)
  return ok
end
local function safe_header(path,fs,active)
  if active[path] then return true end
  active[path]=true
  local f=fs[path]
  if not f or not is_header(path) or not f.valid or not safe_macros(f) then return false end
  local safe=true
  walk(f.root,function(n)
    if n:type()=='preproc_include' then
      local to=resolve_include(f,n)
      if to and not safe_header(to,fs,active) then safe=false end
    end
  end)
  return safe
end
local function cleanup_plan(root,path,config)
  local fs=scan(root)
  local f=fs[path]; if not f or is_header(path) or not f.valid then fail('Open a saved, parseable C++ source file in the Git project (headers are not automatically cleaned).') end
  if not safe_macros(f) then fail('Conditional compilation or macro directives present; review includes manually.') end
  local observed={}
  for p,file in pairs(fs) do
    if dirty(p) then fail('Save project buffers before checking includes.') end
    observed[p]=file.s
  end
  return with_clangd(config,path,f.s,function(ds,recheck)
    if not no_errors(ds) then fail('clangd reports compilation errors; no include cleanup is safe.') end
    local unused={}
    for _,d in ipairs(ds) do
      if is_unused(d) and d.range and d.range.start and d.range['end'] and d.range.start.line==d.range['end'].line then
        unused[d.range.start.line]=true
      end
    end
    local edits,cleaned={},{}
    for n in f.root:iter_children() do
      if n:type()=='preproc_include' then
        local row=n:start(); local a,b=span(n); local line=f.s:sub(a+1,b)
        local to=resolve_include(f,n)
        -- Require an exact, unambiguous quoted project header and a clean
        -- directive line. Keep comments, system/angle includes, macros and
        -- paths that cannot be proved to resolve within this project.
        if unused[row] and to and fs[to] and is_header(to) and fs[to].valid
            and safe_header(to,fs,{}) and line:match('^#%s*include%s+"[^"]+"[ \t]*\n?$') then
          edits[#edits+1]={a,b,''}; cleaned[#cleaned+1]='clangd unused-includes: '..vim.fs.basename(to)
        end
      end
    end
    if #edits==0 then return {root=root,target=path,before={},after={},names={'Unused includes'},skipped={'No safe clangd-reported unused project includes.'},count=0,observed=observed,cleanup={}} end
    local revised=apply_edits(f.s,edits)
    if parse(revised):has_error() then fail('Revised source did not parse; no cleanup suggested.') end
    local checked=recheck(revised)
    if not no_errors(checked) then fail('Removing the includes introduced clangd errors; no cleanup suggested.') end
    local old={}
    local function key(d) return tostring(d.code)..'\31'..tostring(d.message) end
    for _,d in ipairs(ds) do if not is_unused(d) then local k=key(d); old[k]=(old[k] or 0)+1 end end
    for _,d in ipairs(checked) do
      if not is_unused(d) then local k=key(d); if not old[k] or old[k]==0 then fail('Removing the includes introduced new clangd diagnostics; no cleanup suggested.') end; old[k]=old[k]-1 end
    end
    for p,contents in pairs(observed) do if dirty(p) or read(p)~=contents then fail('Project changed during clangd check; run the command again.') end end
    return {root=root,target=path,before={[path]=f.s},after={[path]=revised},names={'Unused includes'},skipped={},count=1,observed=observed,cleanup=cleaned}
  end)
end
M.cleanup_plan=cleanup_plan

local ui_ns=vim.api.nvim_create_namespace('cpp-types-ui')
local function highlight(b,row,group)
  local line=vim.api.nvim_buf_get_lines(b,row-1,row,false)[1] or ''
  vim.api.nvim_buf_set_extmark(b,ui_ns,row-1,0,{end_col=#line,hl_group=group,priority=150})
end
local function show(plan)
  local lines={'CPP Types  /  Preview','Selected: '..table.concat(plan.names,', '),'Target: '..plan.target,'Files: '..plan.count,'','  a  apply all changes     q  cancel','  Review the diff and build afterwards.',''}
  for _,s in ipairs(plan.cleanup or {}) do lines[#lines+1]='Cleanup: '..s end
  for _,s in ipairs(plan.skipped) do lines[#lines+1]='Skipped: '..s end
  for _,p in ipairs(vim.fn.sort(vim.tbl_keys(plan.after))) do
    lines[#lines+1]=''; lines[#lines+1]='--- '..p
    local d=vim.diff(plan.before[p] or '',plan.after[p],{result_type='unified',ctxlen=3}); vim.list_extend(lines,vim.split(d,'\n',{plain=true}))
  end
  local b=vim.api.nvim_create_buf(false,true); vim.api.nvim_buf_set_lines(b,0,-1,false,lines); vim.bo[b].filetype='diff'; vim.bo[b].modifiable=false; vim.bo[b].bufhidden='wipe'; vim.cmd('botright new'); vim.api.nvim_win_set_buf(0,b)
  highlight(b,1,'Title'); highlight(b,2,'Directory'); highlight(b,6,'Comment'); highlight(b,7,'Comment')
  vim.keymap.set('n','q','<cmd>close<cr>',{buffer=b,silent=true}); vim.keymap.set('n','a',function()
    if plan.count==0 then vim.notify('No compatible changes',vim.log.levels.INFO); return end
    vim.ui.select({'Apply','Cancel'},{prompt='Apply '..plan.count..' file changes?'},function(choice) if choice~='Apply' then return end; local ok,res=pcall(M.apply,plan); if ok then vim.notify('C++ files updated. Backup: '..res); if vim.api.nvim_buf_is_valid(b) then vim.api.nvim_buf_delete(b,{force=true}) end else vim.notify(res,vim.log.levels.ERROR) end end)
  end,{buffer=b,desc='Apply reviewed changes'})
end
function M.run_cleanup()
  local path=vim.api.nvim_buf_get_name(0); local root=vim.fs.root(0,{'.git'})
  if not root then vim.notify('Open a C++ file in a Git project',vim.log.levels.ERROR); return end
  local clients=vim.lsp.get_clients({bufnr=0,name='clangd'})
  if #clients~=1 then vim.notify('Exactly one attached clangd client is required for unused-include cleanup.',vim.log.levels.WARN); return end
  local config=clients[1].config
  if type(config.root_dir)~='string' then vim.notify('clangd has no project root.',vim.log.levels.WARN); return end
  local ok,plan=pcall(cleanup_plan,vim.fs.normalize(root),path,config)
  if ok then show(plan) else vim.notify(plan,vim.log.levels.WARN) end
end
function M.run(names)
  local root=vim.fs.root(0,{'.git'}); if not root then vim.notify('Open a file in a Git C++ project',vim.log.levels.ERROR); return end
  for _,b in ipairs(vim.api.nvim_list_bufs()) do if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].modified and vim.api.nvim_buf_get_name(b):sub(1,#root+1)==root..'/' then vim.notify('Save project buffers before scanning.',vim.log.levels.WARN); return end end
  local ok,res=pcall(M.plan,root,names); if ok then show(res) else vim.notify(res,vim.log.levels.ERROR) end
end
function M.run_suggestions()
  local root=vim.fs.root(0,{'.git'})
  if not root then vim.notify('Open a file in a Git C++ project',vim.log.levels.ERROR); return end
  for _,b in ipairs(vim.api.nvim_list_bufs()) do if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].modified and vim.api.nvim_buf_get_name(b):sub(1,#root+1)==root..'/' then vim.notify('Save project buffers before scanning.',vim.log.levels.WARN); return end end
  local ok,audit=pcall(M.suggest,root)
  if not ok then vim.notify(audit,vim.log.levels.ERROR); return end
  local lines={'CPP Types  /  Dependency suggestions',
    '  Enter  toggle     A  select all     N  clear     a  preview     q  cancel',
    'Selected: 0 / '..#audit.suggestions,'','SHARED TYPES'}
  local selected,rows={},{}
  for _,item in ipairs(audit.suggestions) do
    rows[#lines+1]=item
    lines[#lines+1]='[ ] '..item.name..'  ('..(item.duplicates and 'duplicates' or 'shared type')..', '..#item.uses..' files; move '..table.concat(item.names,', ')..')'
    for _,p in ipairs(item.uses) do lines[#lines+1]='      '..rel(root..'/dummy',p) end
    for _,edge in ipairs(item.links) do lines[#lines+1]='      include: '..edge end
  end
  if #audit.suggestions==0 then lines[#lines+1]='No safe shared-type candidates found.' end
  lines[#lines+1]=''; local cycles_title=#lines+1; lines[#lines+1]='INCLUDE CYCLES  /  review manually (not automatically deleted)'
  if #audit.cycles==0 then lines[#lines+1]='  None found.' end
  for _,cycle in ipairs(audit.cycles) do local paths={}; for _,p in ipairs(cycle) do paths[#paths+1]=rel(root..'/dummy',p) end; lines[#lines+1]='  '..table.concat(paths,' -> ') end
  local b=vim.api.nvim_create_buf(false,true); vim.api.nvim_buf_set_lines(b,0,-1,false,lines); vim.bo[b].modifiable=false; vim.bo[b].bufhidden='wipe'
  vim.cmd('botright new'); vim.api.nvim_win_set_buf(0,b)
  vim.keymap.set('n','q','<cmd>close<cr>',{buffer=b,silent=true})
  local function refresh()
    local count=0; vim.bo[b].modifiable=true
    vim.api.nvim_buf_clear_namespace(b,ui_ns,0,-1)
    for row,item in pairs(rows) do
      if selected[row] then count=count+1 end
      local line=vim.api.nvim_buf_get_lines(b,row-1,row,false)[1]
      vim.api.nvim_buf_set_lines(b,row-1,row,false,{(selected[row] and '[x]' or '[ ]')..line:sub(4)})
      highlight(b,row,selected[row] and 'DiagnosticOk' or 'Directory')
    end
    vim.api.nvim_buf_set_lines(b,2,3,false,{'Selected: '..count..' / '..#audit.suggestions})
    highlight(b,1,'Title'); highlight(b,2,'Comment'); highlight(b,3,'Comment'); highlight(b,5,'Title'); highlight(b,cycles_title,'DiagnosticWarn')
    vim.bo[b].modifiable=false
  end
  refresh()
  vim.keymap.set('n','<CR>',function()
    local row=vim.api.nvim_win_get_cursor(0)[1]; if not rows[row] then return end
    selected[row]=not selected[row]; refresh()
  end,{buffer=b,desc='Toggle suggestion'})
  vim.keymap.set('n','A',function()
    for row in pairs(rows) do selected[row]=true end; refresh()
  end,{buffer=b,desc='Select all suggestions'})
  vim.keymap.set('n','N',function()
    selected={}; refresh()
  end,{buffer=b,desc='Clear selected suggestions'})
  vim.keymap.set('n','a',function()
    local names={}; for row,on in pairs(selected) do if on then for _,n in ipairs(rows[row].names) do names[n]=true end end end
    if not next(names) then vim.notify('Select at least one suggestion first.',vim.log.levels.INFO); return end
    local valid,plan=pcall(M.plan,root,vim.fn.sort(vim.tbl_keys(names)))
    if not valid then vim.notify(plan,vim.log.levels.ERROR); return end
    vim.api.nvim_buf_delete(b,{force=true}); show(plan)
  end,{buffer=b,desc='Preview selected types'})
end
function M.setup()
  vim.api.nvim_create_user_command('CppTypes',function(o) M.run(o.fargs) end,{nargs='*',complete=M.complete,desc='Preview shared C++ Types.h extraction'})
  vim.api.nvim_create_user_command('CppTypesCleanIncludes',function() M.run_cleanup() end,{desc='Preview clangd-proven unused local includes in current source'})
  vim.api.nvim_create_user_command('CppTypesSuggest',function() M.run_suggestions() end,{desc='Review shared-type and include dependency suggestions'})
  vim.api.nvim_create_user_command('CppTypeMove',function(o) M.run(#o.fargs>0 and o.fargs or {vim.fn.expand('<cword>')}) end,{nargs='*',complete=M.complete,desc='Move named C++ types into Types.h'})
  vim.keymap.set('n','<leader>rt','<cmd>CppTypes<cr>',{desc='Consolidate duplicate C++ types'})
  vim.keymap.set('n','<leader>rT','<cmd>CppTypeMove<cr>',{desc='Move C++ type under cursor'})
end
if not vim.g.loaded_catlord_cpp_types then
  vim.g.loaded_catlord_cpp_types=true
  M.setup()
end
return M
