local M={}
-- Tokenize common Unix compilation commands without executing shell input.
function M.words(str)
  local out,word,quote,escape={},'',nil,false
  for ch in str:gmatch('.') do
    if escape then word=word..ch;escape=false
    elseif ch=='\\' and quote~="'" then escape=true
    elseif quote then
      if ch==quote then quote=nil else word=word..ch end
    elseif ch=='"' or ch=="'" then quote=ch
    elseif ch:match('%s') then
      if word~='' then out[#out+1]=word;word='' end
    else word=word..ch end
  end
  if word~='' then out[#out+1]=word end
  return out
end
function M.dirs(entry)
  local args=entry.arguments or M.words(entry.command or '')
  local q,i,sys={},{},{}
  local n=1
  while n<=#args do
    local arg=args[n]
    for _,pair in ipairs({{'-iquote',q},{'-I',i},{'-isystem',sys}}) do
      local flag,list=pair[1],pair[2]
      if arg:sub(1,#flag)==flag then
        local dir=arg:sub(#flag+1)
        if dir=='' then n=n+1;dir=args[n] end
        if dir and dir~='' then
          list[#list+1]=dir:sub(1,1)=='/' and dir or entry.directory..'/'..dir
        end
        break
      end
    end
    n=n+1
  end
  for _,list in ipairs({i,sys}) do for _,p in ipairs(list) do q[#q+1]=p end end
  return q
end
function M.database(root,file,real)
  local p=vim.fs.find('compile_commands.json',{path=root,upward=true,type='file'})[1]
  if not p then return {} end
  local ok,entries=pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(p),'\n')) end)
  if ok and type(entries)=='table' then
    for _,entry in ipairs(entries) do
      local f=entry.file
      if f and entry.directory and f:match('[^/]+$')==file:match('[^/]+$') then
        if f:sub(1,1)~='/' then f=entry.directory..'/'..f end
        if real(f)==file then return M.dirs(entry) end
      end
    end
  end
  return {}
end
-- Recreate Foo.H with FooI.H expanded exactly at its include site.
function M.graph(file,read)
  local body=read(file)
  if not body then return end
  local owner=file:gsub('I%.H$','.H')
  local main=owner~=file and read(owner)
  local slot
  if main then
    for i,line in ipairs(main) do
      local name=line:match('^%s*#%s*include%s*"([^"]+)"')
      if name and name:match('[^/]+$')==file:match('[^/]+$') then slot=i;break end
    end
  end
  if not slot then owner=file;main=body end
  local g={forward={},reverse={},links={},lines={},owner=owner}
  local function add(path,row,line)
    local n=#g.lines+1
    g.forward[path]=g.forward[path] or {}
    g.links[path]=g.links[path] or {}
    g.forward[path][row]=n
    g.reverse[n]={path=path,row=row}
    g.lines[n]=line
  end
  for i,line in ipairs(main) do
    if i==slot then
      add(owner,i,'// '..line)
      g.links[owner][i]=file
      for j,text in ipairs(body) do add(file,j,text) end
    else add(owner,i,line) end
  end
  return g
end
return M
