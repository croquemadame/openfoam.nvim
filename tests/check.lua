package.path='./lua/?.lua;./lua/?/init.lua;'..package.path
local graph=require('openfoam.graph')
require('openfoam')
local override={}
local function read(p)
  if override[p] then return override[p] end
  local t={}
  for line in io.lines('example/'..p) do t[#t+1]=line end
  return t
end
local function build()
  return graph.build('miniFoam.C',read,function(parent,inc)
    return (parent:match('^.*/') or '')..inc
  end,10)
end
local g=build()
assert(g.main and not g.forward['field.H'])
assert(g.links['UEqn.H'][1]=='terms/buildMatrix.H')
assert(g.forward['setup.H'] and g.forward['pEqn.H'])
for file,rows in pairs(g.forward) do
  for i,virtual in ipairs(rows) do
    assert(g.reverse[virtual].path==file and g.reverse[virtual].row==i)
    if not g.links[file][i] then assert(g.lines[virtual]==read(file)[i]) end
  end
end
local n='terms/buildMatrix.H'
local line=g.forward[n][1]
override[n]={'// unsaved',read(n)[1]}
local h=build()
assert(h.forward[n][2]==line+1 and h.forward['pEqn.H'][2]==g.forward['pEqn.H'][2]+1)
local d=graph.diagnostics(h,{{lnum=line,col=7,end_lnum=line,end_col=13,message='test',severity=1}})
assert(d[n][1].lnum==1 and d[n][1].col==7 and d[n][1].end_col==13)
override[n]={'#include "buildMatrix.H"'}
assert(build().skipped[n])
override[n]=nil
local s=read('miniFoam.C')
table.insert(s,5,'// #include "ignore.H"')
table.insert(s,6,'/* #include "ignore.H" */')
table.insert(s,7,'const char* text = "}";')
override['miniFoam.C']=s
assert(build().forward['pEqn.H'])
if os.getenv('FOAM_TEST_OUT') then
  local out=assert(io.open(os.getenv('FOAM_TEST_OUT'),'w'))
  assert(out:write(table.concat(h.lines,'\n'),'\n'))
  assert(out:close())
end
print('Graph, nested edits, location mapping, diagnostic and recursion tests passed')
