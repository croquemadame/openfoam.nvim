local M={}
local a,uv=vim.api,vim.uv
local graph=require('openfoam.graph')
local shared=require('openfoam.shared')
local nav=require('openfoam.nav')
local ns=a.nvim_create_namespace('OpenFOAM.scope')
local inline=require('openfoam.inline')
local inline_ns=a.nvim_create_namespace('OpenFOAM.inline')
local opts,current
local function enabled()
  return opts.diagnostics and opts.inline_diagnostics~=false
end
local headers=require('openfoam.headers')
local function canonical(p) return uv.fs_realpath(p) or vim.fs.normalize(p) end
local function path(b) return canonical(a.nvim_buf_get_name(b)) end
local function loaded(b) return a.nvim_buf_is_valid(b) and a.nvim_buf_is_loaded(b) end
local function library(s,file)
  if s.standalone then return file==s.standalone end
  if opts.library_headers==false or not file:match('%.H$') then return false end
  for _,base in ipairs(s.sources) do
    if file:sub(1,#base+1)==base..'/' then return true end
  end
  return false
end
local function read_header(p)
  for _,b in ipairs(a.nvim_list_bufs()) do
    if loaded(b) and a.nvim_buf_get_name(b)~='' and path(b)==p then
      return a.nvim_buf_get_lines(b,0,-1,false)
    end
  end
  if vim.fn.filereadable(p)==1 then return vim.fn.readfile(p) end
end
local function library_request(s,file,verb)
  local c=vim.lsp.get_client_by_id(s.id)
  if not c or not c.initialized then
    if verb then vim.notify('Wait for OpenFOAM clangd') end
    return
  end
  local view=s.library
  if not view then
    local b=a.nvim_create_buf(false,false)
    local name=s.solver:gsub('%.C$','_foam_header_'..vim.fn.getpid()..'_'..b..'.C')
    assert(not uv.fs_stat(name),'Header view path exists')
    vim.bo[b].swapfile=false;vim.bo[b].bufhidden='hide'
    a.nvim_buf_set_name(b,name)
    vim.bo[b].filetype='openfoam_scope'
    view={proxy=b,id=s.id,uri=vim.uri_from_bufnr(b),trace=s.trace}
    s.library=view
  end
  local g=headers.graph(file,read_header)
  if not g then return vim.notify('Could not read '..file) end
  if view.invalid or not view.g or view.file~=file or not vim.deep_equal(view.g.lines,g.lines) then
    inline.restore(s)
    view.version=nil;view.mapped=nil
    view.invalid=false;view.file=file;view.g=g
    local b=view.proxy
    vim.bo[b].modifiable=true
    a.nvim_buf_set_lines(b,0,-1,false,g.lines)
    vim.bo[b].modified=false;vim.bo[b].modifiable=false
  end
  if not vim.lsp.buf_is_attached(view.proxy,s.id) and not vim.lsp.buf_attach_client(view.proxy,s.id) then
    return vim.notify('Cannot attach header view')
  end
  if verb then nav.request(view,file,verb) end
end
local function schedule_inline(s,b,delay)
  if not enabled() or not s.bound[b] then return end
  local file=s.bound[b].file
  if s.g.forward[file] or not file:match('I%.H$') then return end
  s.serial=(s.serial or 0)+1
  local serial=s.serial
  vim.defer_fn(function()
    if current~=s or s.serial~=serial or not loaded(b) or b~=a.nvim_get_current_buf() then return end
    library_request(s,file)
    local v=s.library
    if v and v.file==file and v.mapped then inline.display(s,b,inline_ns,v.mapped) end
  end,delay)
end
local function publish(s,err,result,ctx,config)
  local handler=vim.lsp.handlers['textDocument/publishDiagnostics'] or vim.lsp.diagnostic.on_publish_diagnostics
  local v=s.library
  if not err and result and v and result.uri==v.uri and result.version~=v.version then return end
  handler(err,result,ctx,config)
  if current~=s or not enabled() or err or not result or not inline.accept(v,result) then return end
  local c=vim.lsp.get_client_by_id(ctx.client_id)
  if not c then return end
  local n=vim.lsp.diagnostic.get_namespace(ctx.client_id,false)
  local items=vim.diagnostic.get(v.proxy,{namespace=n})
  if #items~=#result.diagnostics then return end
  local mapped=graph.diagnostics(v.g,items)
  -- Keep the native diagnostics if the enclosing class has parsing errors.
  for _,d in ipairs(mapped[v.g.owner] or {}) do
    if d.severity==vim.diagnostic.severity.ERROR then
      v.mapped=nil;inline.restore(s);return
    end
  end
  v.mapped=mapped[v.file] or {}
  for b,rec in pairs(s.bound) do
    if rec.file==v.file and loaded(b) and not s.g.forward[rec.file] then
      inline.display(s,b,inline_ns,v.mapped)
      break
    end
  end
end
local function build(s)
  local buffers={}
  for _,b in ipairs(a.nvim_list_bufs()) do
    if loaded(b) and b~=s.proxy and a.nvim_buf_get_name(b)~='' then buffers[path(b)]=b end
  end
  local function read(p)
    if buffers[p] then return a.nvim_buf_get_lines(buffers[p],0,-1,false) end
    if vim.fn.filereadable(p)==1 then return vim.fn.readfile(p) end
  end
  local function resolve(parent,rel)
    if rel:sub(1,1)=='/' then return end
    local p=canonical(vim.fs.dirname(parent)..'/'..rel)
    local function readable(file) return vim.fn.filereadable(file)==1 end
    if buffers[p] or readable(p) then
      if p:sub(1,#s.root+1)==s.root..'/' and not p:find('/lnInclude/',1,true) then return p end
      if shared.fragment(rel) then return p end
      return
    end
    if shared.fragment(rel) then
      for _,dir in ipairs(s.dirs) do
        local candidate=dir..'/'..rel
        if readable(candidate) then return canonical(candidate) end
      end
    end
    return shared.resolve(s.solver,rel,vim.env,opts.fragment_dirs,canonical,readable)
  end
  return graph.build(s.solver,read,resolve,opts.max_depth)
end
local function unbind(s,b)
  if s.inline_active and s.inline_active.b==b then inline.restore(s) end
  local rec=s.bound[b];s.bound[b]=nil
  if not rec or not a.nvim_buf_is_valid(b) then return end
  vim.diagnostic.reset(ns,b)
  for _,filter in pairs(rec.suppressed) do vim.diagnostic.enable(true,filter) end
  if loaded(b) then
    a.nvim_buf_call(b,function()
      for key,old in pairs(rec.maps) do
        local m=vim.fn.maparg(key,'n',false,true)
        if m.desc=='OpenFOAM scope '..key then
          pcall(vim.keymap.del,'n',key,{buffer=b})
          if old.buffer==1 then vim.fn.mapset('n',false,old) end
        end
      end
    end)
  end
end
local function stop()
  local s=current
  if not s then return end
  current=nil;s.closed=true
  inline.restore(s)
  for b in pairs(s.bound) do unbind(s,b) end
  if s.library then
    s.library.closed=true
    if s.library.proxy~=s.proxy and a.nvim_buf_is_valid(s.library.proxy) then a.nvim_buf_delete(s.library.proxy,{force=true}) end
  end
  if s.id then
    local c=vim.lsp.get_client_by_id(s.id)
    if c then c:stop() end
  end
  if a.nvim_buf_is_valid(s.proxy) then a.nvim_buf_delete(s.proxy,{force=true}) end
end
local function bind(s,b)
  if not loaded(b) or b==s.proxy then return end
  local file=path(b)
  if not s.g.forward[file] and not library(s,file) then return end
  local rec=s.bound[b] or {maps={},suppressed={},file=file}
  s.bound[b]=rec
  a.nvim_buf_call(b,function()
    for key,verb in pairs({gd='definition',K='hover'}) do
      local old=vim.fn.maparg(key,'n',false,true)
      if old.desc~='OpenFOAM scope '..key then
        rec.maps[key]=old
        vim.keymap.set('n',key,function()
          if current~=s then return end
          if s.dirty and not M.refresh() then return end
          if s.g.forward[file] then nav.request(s,file,verb)
          elseif library(s,file) then library_request(s,file,verb) end
        end,{buffer=b,desc='OpenFOAM scope '..key})
      end
    end
  end)
  if s.g.forward[file] and file~=s.solver and opts.diagnostics then
    for _,c in ipairs(vim.lsp.get_clients({bufnr=b,name='clangd'})) do
      for _,pull in ipairs({false,true}) do
        local n=vim.lsp.diagnostic.get_namespace(c.id,pull)
        local filter={ns_id=n,bufnr=b}
        if not rec.suppressed[n] and vim.diagnostic.is_enabled(filter) then
          vim.diagnostic.enable(false,filter);rec.suppressed[n]=filter
        end
      end
    end
    vim.diagnostic.set(ns,b,s.diags[file] or {})
  end
end
local function sync(s,g)
  s.g=g;s.dirty=false;s.diags={}
  for b,rec in pairs(s.bound) do
    if not loaded(b) or (not g.forward[rec.file] and not library(s,rec.file)) or path(b)~=rec.file then unbind(s,b) end
  end
  local b=s.proxy
  vim.bo[b].modifiable=true
  a.nvim_buf_set_lines(b,0,-1,false,g.lines)
  vim.bo[b].modified=false
  vim.bo[b].modifiable=false
  for _,buf in ipairs(a.nvim_list_bufs()) do
    if loaded(buf) and buf~=b and g.forward[path(buf)] then bind(s,buf) end
  end
end
function M.refresh()
  if not current then return false end
  local s=current
  if s.standalone then
    s.dirty=false
    library_request(s,s.standalone)
    return true
  end
  local ok,g=pcall(build,s)
  if not ok then vim.notify(tostring(g),vim.log.levels.WARN);return false end
  if vim.deep_equal(g.lines,s.g.lines) and vim.deep_equal(g.forward,s.g.forward) then
    s.dirty=false
    return true
  end
  sync(s,g)
  return true
end
local function dirty(s)
  s.dirty=true;s.revision=s.revision+1
  local rev=s.revision
  vim.defer_fn(function()
    if current==s and s.dirty and s.revision==rev then M.refresh() end
  end,opts.debounce_ms)
end
local function start(b,manual)
  if not loaded(b) or vim.bo[b].buftype~='' then return end
  local file=path(b)
  if current and (b==current.proxy or (current.library and b==current.library.proxy)) then return end
  local standalone=file:match('I%.H$') and opts.library_headers~=false and opts.standalone_inline~=false
  if not standalone and not file:match('%.C$') then return end
  if standalone and current and not current.standalone then return end
  if current and current.standalone==file then return M.refresh() end
  if current and current.solver==file then return M.refresh() end
  local root=vim.fs.dirname(file)
  if not standalone and not manual and vim.fn.filereadable(root..'/Make/files')~=1 and not file:find('/applications/solvers/',1,true) then return end
  local s={solver=file,root=root,bound={},revision=0,trace=opts.trace}
  s.dirs={}
  s.sources={}
  local function add(dir)
    if dir and dir~='' then table.insert(s.sources,canonical(dir)) end
  end
  add(vim.env.FOAM_SRC)
  local project=file:match('^(.*)/applications/solvers/') or vim.env.WM_PROJECT_DIR
  if project then add(project..'/src') end
  local parent
  if standalone then
    if not library(s,file) then return end
    parent=headers.graph(file,read_header)
    if not parent or parent.owner==file then return end
    s.standalone=file
    s.solver=parent.owner
  else
    s.dirs=headers.database(root,file,canonical)
  end
  for _,dir in ipairs(s.dirs) do add(dir:match('^(.*/src)/[^/]+/lnInclude/?$')) end
  local g=standalone and {lines=parent.lines,forward={},reverse={},skipped={},links={}} or build(s)
  if not standalone and (not g.main or next(g.links[file])==nil) then
    if manual then vim.notify('No local quoted .H fragments detected inside main()') end
    return
  end
  local cmd=opts.cmd
  if not cmd then
    local mason=vim.fn.stdpath('data')..'/mason/bin/clangd'
    cmd={vim.fn.executable(mason)==1 and mason or 'clangd','--background-index=false'}
  end
  if vim.fn.executable(cmd[1])~=1 then return vim.notify('OpenFOAM: clangd unavailable') end
  stop()
  local proxy=a.nvim_create_buf(false,false)
  s.proxy=proxy
  local filename=s.solver:gsub('%.[CH]$','_foam_scope_'..vim.fn.getpid()..'_'..proxy..'.C')
  assert(not uv.fs_stat(filename),'Proxy filename already exists')
  current=s
  vim.bo[proxy].swapfile=false;vim.bo[proxy].bufhidden='hide'
  a.nvim_buf_set_name(proxy,filename)
  vim.bo[proxy].filetype='openfoam_scope'
  s.uri=vim.uri_from_bufnr(proxy)
  sync(s,g)
  if standalone then
    s.library={proxy=proxy,uri=s.uri,file=file,g=parent,trace=s.trace}
    bind(s,b)
  end
  s.id=vim.lsp.start({name='openfoam-scope',cmd=cmd,root_dir=root,
    get_language_id=function() return 'cpp' end,
    flags={debounce_text_changes=40},
    handlers={['textDocument/publishDiagnostics']=function(...) return publish(s,...) end},
    on_init=function(client)
      if s.standalone then
        s.id=client.id
        s.library.id=client.id
      end
    end,
    on_attach=function(_,buf)
      if buf==s.proxy then vim.schedule(function()
        if s==current then schedule_inline(s,a.nvim_get_current_buf(),0) end
      end) end
    end,
    on_exit=function()
      vim.schedule(function() if current==s then stop();vim.notify('OpenFOAM clangd stopped') end end)
    end
  },{bufnr=proxy,reuse_client=function() return false end})
  if standalone then s.library.id=s.id end
  if not s.id then stop();vim.notify('OpenFOAM: failed to start clangd') end
end
function M.parent_context()
  local active=current and current.inline_active
  return active~=nil and active.b==a.nvim_get_current_buf()
end
function M.setup(config)
  stop()
  opts=vim.tbl_extend('force',{auto=true,diagnostics=true,max_depth=10,debounce_ms=180},config or {})
  local group=a.nvim_create_augroup('OpenFOAMScope',{clear=true})
  local function on(events,callback) a.nvim_create_autocmd(events,{group=group,callback=callback}) end
  on('LspNotify',function(ev)
    local s=current
    local v=s and s.library
    local d=ev.data
    if not v or not d or d.client_id~=s.id then return end
    if d.method=='textDocument/didOpen' or d.method=='textDocument/didChange' then
      local doc=d.params and d.params.textDocument
      if doc and doc.uri==v.uri then v.version=doc.version end
    end
  end)
  local function enter(b)
    if not loaded(b) or (current and b==current.proxy) then return end
    if current and (current.g.forward[path(b)] or library(current,path(b))) then bind(current,b);schedule_inline(current,b,0)
    elseif opts.auto and not M.paused and b==a.nvim_get_current_buf() then start(b,false) end
  end
  on({'BufEnter','LspAttach'},function(ev)
    if current and ev.buf==current.proxy then return end
    -- A file jump can return before a scheduled mapping has run.
    local b=ev.buf
    if ev.event=='BufEnter' and current and loaded(b) and (current.g.forward[path(b)] or library(current,path(b))) then
      bind(current,b);schedule_inline(current,b,0)
    else
      vim.schedule(function() enter(b) end)
    end
  end)
  on({'TextChanged','TextChangedI','TextChangedP','BufWritePost','FileChangedShellPost','BufLeave'},function(ev)
    local s=current
    if not s or ev.buf==s.proxy then return end
    local v=s.library
    if v and v.g and v.g.forward[path(ev.buf)] and ev.event~='BufLeave' then
      inline.restore(s)
      v.version=nil;v.mapped=nil;v.invalid=true
      if s.standalone then
        local revision=(s.edit or 0)+1
        s.edit=revision
        vim.defer_fn(function()
          if current==s and s.edit==revision then M.refresh() end
        end,opts.debounce_ms)
      else
        schedule_inline(s,ev.buf,opts.debounce_ms)
      end
    end
    if not s.g.forward[path(ev.buf)] then return end
    if ev.event~='BufLeave' or vim.bo[ev.buf].modified then dirty(s) end
  end)
  on('BufUnload',function(ev)
    local s=current
    if not s or ev.buf==s.proxy then return end
    if s.bound[ev.buf] then
      vim.schedule(function()
        if current~=s then return end
        if not s.bound[ev.buf] then return end
        if (s.standalone or s.solver)==s.bound[ev.buf].file and not loaded(ev.buf) then stop()
        else unbind(s,ev.buf);dirty(s) end
      end)
    end
  end)
  on('DiagnosticChanged',function(ev)
    local s=current
    if not s or s.standalone or not opts.diagnostics or ev.buf~=s.proxy then return end
    vim.schedule(function()
      if current~=s or s.dirty then return end
      s.diags=graph.diagnostics(s.g,vim.diagnostic.get(s.proxy))
      for b,rec in pairs(s.bound) do
        if loaded(b) and s.g.forward[rec.file] and rec.file~=s.solver then vim.diagnostic.set(ns,b,s.diags[rec.file] or {}) end
      end
    end)
  end)
  local function command(name,fn) a.nvim_create_user_command(name,fn,{force=true}) end
  command('FoamStart',function() M.paused=false;start(a.nvim_get_current_buf(),true) end)
  command('FoamStop',function() M.paused=true;stop() end)
  command('FoamRefresh',function() M.refresh() end)
  command('FoamSolver',function() if current and not current.standalone then nav.show(current.solver,1) else vim.notify('No active solver') end end)
  command('FoamStatus',function()
    local s=current
    if not s then return print('No active solver. Run :FoamStart in a solver .C file.') end
    local c=vim.lsp.get_client_by_id(s.id)
    print(s.solver..' | '..(c and c.initialized and 'ready' or 'starting')..(s.dirty and ' (pending)' or ''))
    if s.standalone then print('Mode: standalone inline header') else print('Include paths: '..#s.dirs) end
    local b=a.nvim_get_current_buf()
    print('Current buffer: '..path(b))
    print('Inline diagnostics: '..(M.parent_context() and 'parent context' or 'native'))
    local counts={}
    for _,d in ipairs(vim.diagnostic.get(b)) do counts[d.namespace]=(counts[d.namespace] or 0)+1 end
    for n,count in pairs(counts) do
      local state=vim.diagnostic.is_enabled({ns_id=n,bufnr=b}) and 'enabled' or 'disabled'
      print(('  %s [%d] %s: %d'):format(vim.diagnostic.get_namespace(n).name,n,state,count))
    end
    for _,d in ipairs(s.diags[s.solver] or {}) do print(('Solver line %d: %s'):format(d.lnum+1,d.message)) end
    if s.library and s.library.g then
      print('Last library view: '..s.library.g.owner)
      local errors=vim.diagnostic.get(s.library.proxy,{severity=vim.diagnostic.severity.ERROR})
      for i=1,math.min(3,#errors) do
        local d=errors[i]
        local pos=s.library.g.reverse[d.lnum+1]
        print((pos and pos.path..':'..pos.row or 'header')..' '..d.message)
      end
    end
    for f in pairs(s.g.forward) do print(f..'  '..#(s.diags[f] or {})..' diagnostics') end
    for f in pairs(s.g.skipped) do print('Repeated or depth-limited: '..f) end
  end)
  vim.schedule(function() enter(a.nvim_get_current_buf()) end)
end
return M
