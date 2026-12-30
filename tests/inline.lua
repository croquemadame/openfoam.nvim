package.path='./lua/?.lua;./lua/?/init.lua;'..package.path
local inline=require('openfoam.inline')
local headers=require('openfoam.headers')
local graph=require('openfoam.graph')
local files={['Field.H']={'namespace Foam { struct Field { int f(); }; }','#include "FieldI.H"'},
  ['FieldI.H']={'inline int Foam::Field::f() {','  return missing;','}'}}
local g=headers.graph('FieldI.H',function(p) return files[p] end)
local view={g=g,file='FieldI.H',uri='file:///view.C',version=7}
local result={uri=view.uri,version=7,diagnostics={}}
assert(inline.accept(view,result))
for _,version in ipairs({6,8,false}) do
  result.version=version
  assert(not inline.accept(view,result))
end
result.version=nil
assert(not inline.accept(view,result))
result.version=7
view.invalid=true
assert(not inline.accept(view,result))
view.invalid=false
view.file=g.owner
assert(not inline.accept(view,result))
view.file='FieldI.H'
local items=graph.diagnostics(g,{{lnum=3,col=9,message='missing',severity=1}})
assert(items[view.file][1].lnum==1)
local old=vim
local disabled={[42]=true}
local drawn
_G.vim={api={nvim_buf_is_valid=function() return true end},
  lsp={get_clients=function() return {{id=41,name='clangd'},{id=53,name='other'}} end,
       diagnostic={get_namespace=function(id,pull) return id+(pull and 1 or 0) end}},
  diagnostic={
    is_enabled=function(f) return not disabled[f.ns_id] end,
    enable=function(on,f) assert(f.bufnr==5 and f.ns_id==41);disabled[f.ns_id]=not on end,
    set=function(n,b,d) assert(n==12 and b==5);drawn=d end,
    reset=function(n,b) assert(n==12 and b==5);drawn=nil end}}
local s={}
inline.display(s,5,12,items[view.file])
assert(drawn[1].lnum==1 and disabled[41] and disabled[42] and not disabled[53])
inline.display(s,5,12,{})
assert(#drawn==0)
inline.restore(s)
assert(not drawn and not disabled[41] and disabled[42])
_G.vim=old
print('PASS inline versions, mapped error, isolated suppression and restoration')
