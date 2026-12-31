package.path='./lua/?.lua;./lua/?/init.lua;'..package.path
local graph=require('openfoam.graph')
local shared=require('openfoam.shared')
local solver='/case/pimpleFoam.C'
local alias='/of/src/finiteVolume/lnInclude/CourantNo.H'
local file='/of/src/finiteVolume/cfdTools/incompressible/CourantNo.H'
local env={FOAM_SRC='/of/src'}
local function real(p) return p==alias and file or p end
local input={
  [solver]={'int main()','{',' double phi=4;', ' {','#include "CourantNo.H"',' }',
    ' for(int i=0;i<1;++i) {','#include "CourantNo.H"',' }',' return phi==6 ? 0 : 1;','}'},
  [file]={'double CoNum=phi;','phi=CoNum+1;'}
}
local function read(p) return input[real(p)] end
local function resolve(_,name)
  return shared.resolve(solver,name,env,{},real,read)
end
local g=graph.build(solver,read,resolve,10)
assert(g.links[solver][5]==file and g.links[solver][8]==file)
assert(g.reverse[g.forward[file][1]].path==file)
assert(g.lines[g.forward[solver][8]]=='#include "CourantNo.H"')
assert(not resolve(nil,'fvCFD.H'))
for _,path in ipairs({'OpenFOAM/lnInclude/postProcess.H',
                      'finiteVolume/lnInclude/initContinuityErrs.H',
                      'dynamicFvMesh/lnInclude/readDyMControls.H'}) do
  local link='/of/src/'..path
  local name=path:match('[^/]+$')
  assert(shared.resolve(solver,name,env,{},function(p) return '/real/'..name end,
    function(p) return p==link end)=='/real/'..name)
end
assert(shared.resolve(solver,'CourantNo.H',{WM_PROJECT_DIR='/of'},{},real,function(p)return p==file end)==file)
assert(not shared.resolve(solver,'CourantNo.H',{},{},real,read))
assert(shared.resolve(solver,'extra.H',{}, {'/other'},real,function(p)return p=='/other/extra.H' end)=='/other/extra.H')
if os.getenv('SHARED_TEST_OUT') then
  local out=assert(io.open(os.getenv('SHARED_TEST_OUT'),'w'))
  assert(out:write(table.concat(g.lines,'\n'),'\n'))
  assert(out:close())
end
print('Shared header lookup, alias, repeated navigation and fallback passed')
