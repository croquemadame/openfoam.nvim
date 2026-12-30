local M={}
-- Strip ordinary comments and quoted literals for brace counting. Preserve
-- strings in the directive view, including quoted include paths.
local function scan(line,block)
  local code,dir={},{}
  local i=1
  while i<=#line do
    local pair,c=line:sub(i,i+1),line:sub(i,i)
    if block then
      local n=line:find('*/',i,true)
      if not n then break end
      i=n+2; block=false
    elseif pair=='//' then break
    elseif pair=='/*' then
      block=true; i=i+2; dir[#dir+1]=' '; code[#code+1]=' '
    elseif c=='"' or c=="'" then
      local start=i
      i=i+1
      while i<=#line do
        local ch=line:sub(i,i)
        i=i+1
        if ch=='\\' then i=i+1 elseif ch==c then break end
      end
      dir[#dir+1]=line:sub(start,i-1)
      code[#code+1]=' '
    else
      code[#code+1]=c;dir[#dir+1]=c;i=i+1
    end
  end
  return table.concat(code),table.concat(dir),block
end

function M.build(solver,read,resolve,depth)
  local g={lines={},forward={},reverse={},links={},skipped={},main=false}
  local function visit(path,body,level)
    local f,links={},{}
    g.forward[path]=f; g.links[path]=links
    local waiting,inside,braces,block=false,level>0,0,false
    for i,s in ipairs(body) do
      local code,d
      code,d,block=scan(s,block)
      local inc=d:match('^%s*#%s*include%s*"([^"]+)"%s*$')
      local child,part
      if inc and inside and inc:match('%.H$') then
        child=resolve(path,inc)
        if child then
          if g.forward[child] then
            -- Keep repeated includes active in C++, but route gd through
            -- the same canonical buffer as the first expanded occurrence.
            links[i]=child
            g.skipped[child]=true
          elseif level>=depth then
            g.skipped[child]=true
          else part=read(child) end
        end
      end
      local row=#g.lines+1
      f[i]=row
      g.reverse[row]={path=path,row=i}
      if part and #part>0 then
        links[i]=child
        g.lines[row]='// '..s
        visit(child,part,level+1)
      else
        g.lines[row]=s
        -- Retain the native search base of a nested quoted library header.
        if inc and level>0 and child and path:match('^(.*)/')~=solver:match('^(.*)/') then
          g.lines[row]='#include "'..child..'"'
        end
      end
      if level==0 and not code:match('^%s*#') then
        if not inside and code:match('%f[%w_]main%f[^%w_]%s*%(') then waiting=true end
        if waiting and code:find('{',1,true) then
          inside=true; g.main=true; waiting=false
        end
        if inside then
          local _,a=code:gsub('{','')
          local _,b=code:gsub('}','')
          braces=braces+a-b
          if braces<=0 then inside=false end
        elseif code:find(';',1,true) then waiting=false end
      end
    end
  end
  visit(solver,assert(read(solver),'Cannot read solver'),0)
  return g
end

function M.diagnostics(g,items)
  local groups={}
  for _,d in ipairs(items) do
    local p=g.reverse[d.lnum+1]
    if p then
      local last=g.reverse[(d.end_lnum or d.lnum)+1]
      local same=last and last.path==p.path and last.row>=p.row
      groups[p.path]=groups[p.path] or {}
      table.insert(groups[p.path],{lnum=p.row-1,col=d.col or 0,
        end_lnum=same and last.row-1 or p.row-1,
        end_col=same and d.end_col or (d.col or 0)+1,
        message=d.message,severity=d.severity,code=d.code,source='OpenFOAM/clangd'})
    end
  end
  return groups
end
return M
