package.path='./lua/?.lua;./lua/?/init.lua;'..package.path
local h=require('openfoam.headers')
local sh=require('openfoam.shared')
local paths=h.dirs({command=[[c++ -I"/dir with space" -iquote. -I ../inc -isystem /sdk -c main.C]],directory='/case'})
assert(table.concat(paths,':')=='/case/.:/dir with space:/case/../inc:/sdk')
assert(h.dirs({arguments={'clang++','-I','/inc'},directory='/tmp'})[1]=='/inc')
for _,f in ipairs({'createTime.H','createDynamicFvMesh.H','createPhi.H','createMesh.H','CourantNo.H',
  'postProcess.H','addCheckCaseOptions.H','initContinuityErrs.H',
  'readDyMControls.H','meshCourantNo.H','setRootCaseLists.H',
  'setRootCase.H','addRegionOption.H','addFunctionObjectOptions.H',
  'foamDlOpenLibs.H'}) do
  assert(sh.fragment(f))
end
local files={
 ['Field.H']={'#ifndef FIELD_H','#define FIELD_H','class Field { public: int value; int get() const; };','#include "FieldI.H"','#endif'},
 ['FieldI.H']={'inline int Field::get() const','{','    return value;','}'}
}
local function read(p) return files[p] end
local g=h.graph('FieldI.H',read)
assert(g.owner=='Field.H' and g.links['Field.H'][4]=='FieldI.H')
assert(g.reverse[3].path=='Field.H' and g.reverse[7].path=='FieldI.H' and g.reverse[7].row==3)
assert(g.forward['FieldI.H'][3]==7 and g.forward['Field.H'][5]==9)
assert(h.graph('Field.H',read).lines[4]=='#include "FieldI.H"')
if os.getenv('HEADER_OUT') then
  local out=assert(io.open(os.getenv('HEADER_OUT'),'w'))
  assert(out:write(table.concat(g.lines,'\n'),'\nint main(){ Field f{42}; return f.get()!=42; }\n'))
  assert(out:close())
end
print('Header assembly, reverse mapping, flags and fragment tests passed')
