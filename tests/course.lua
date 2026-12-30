-- Run in the course image with nvim --headless -u NONE -i NONE -n -l
local a=vim.api
local src=assert(vim.env.FOAM_SRC)
local tool=vim.fn.stdpath('data')..'/mason/bin/clangd'
if vim.fn.executable(tool)~=1 then tool='clangd' end
local function open(p)
  vim.cmd('edit '..vim.fn.fnameescape(p))
  vim.bo.filetype='cpp'
end
local function wait_for(label,test)
  if not vim.wait(120000,test,100) then
    vim.cmd('FoamStatus')
    error('Timed out: '..label)
  end
end
vim.o.hidden=true
dofile(vim.fn.stdpath('config')..'/after/plugin/openfoam_course_scope.lua')
local foam=require('openfoam')
local function attach()
  local id=assert(vim.lsp.start({name='clangd',cmd={tool,'--background-index=false'},root_dir=src}))
  wait_for('native clangd',function()
    local c=vim.lsp.get_client_by_id(id)
    return c and c.initialized
  end)
  return vim.lsp.get_client_by_id(id)
end
open(src..'/finiteVolume/fvMesh/fvMesh.C')
local c=attach()
assert(vim.fn.search([[curTimeIndex_\s*<\s*time()\.\zstimeIndex(]],'w')>0,'Missing timeIndex() use')
local params=vim.lsp.util.make_position_params(0,c.offset_encoding)
local reply=c:request_sync('textDocument/definition',params,120000,0)
assert(reply and reply.result and not reply.err,'No timeIndex definition')
local target=reply.result.uri and reply.result or reply.result[1]
assert(target and vim.lsp.util.show_document(target,c.offset_encoding,{focus=true}),'Cannot follow definition')
assert(vim.fn.expand('%:t')=='TimeStateI.H','Unexpected target: '..vim.fn.expand('%:p'))
local function verify(name)
  local ordinary=attach()
  local ns=vim.lsp.diagnostic.get_namespace(ordinary.id,false)
  wait_for(name..' parent diagnostics',function()
    return foam.parent_context() and not vim.diagnostic.is_enabled({bufnr=a.nvim_get_current_buf(),ns_id=ns})
  end)
  for _,d in ipairs(vim.diagnostic.get(0,{severity=vim.diagnostic.severity.ERROR})) do
    assert(not vim.diagnostic.is_enabled({bufnr=a.nvim_get_current_buf(),ns_id=d.namespace}),d.message)
  end
  assert(vim.fn.maparg('K','n',false,true).desc=='OpenFOAM scope K')
  assert(vim.fn.maparg('gd','n',false,true).desc=='OpenFOAM scope gd')
  print('PASS parent context '..name)
end
verify('TimeStateI.H')
local function press(keys) a.nvim_feedkeys(keys,'mx',false) end
press('K')
wait_for('hover float',function()
  for _,win in ipairs(a.nvim_list_wins()) do
    if a.nvim_win_get_config(win).relative~='' then
      local text=table.concat(a.nvim_buf_get_lines(a.nvim_win_get_buf(win),0,-1,false),' ')
      if text:find('timeIndex',1,true) then a.nvim_win_close(win,true);return true end
    end
  end
end)
assert(vim.fn.search([[\<timeIndex_\>]],'W')>0,'Missing field usage')
press('gd')
wait_for('member declaration',function()return vim.fn.expand('%:t')=='TimeState.H' end)
assert(vim.api.nvim_get_current_line():find('timeIndex_',1,true),'Wrong member')
print('PASS fvMesh.C -> TimeStateI.H -> TimeState.H, hover and member gd')
open(src..'/OpenFOAM/fields/GeometricFields/GeometricField/GeometricFieldI.H')
verify('GeometricFieldI.H')
vim.cmd('FoamStop')
c:stop()
