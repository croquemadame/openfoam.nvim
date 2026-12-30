-- Run from the plugin root with nvim --headless -u NONE -i NONE -n -l tests/live.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local function wait(label,test)
  assert(vim.wait(20000,test,40),label..' timed out')
  print('PASS '..label)
end
local function mapped()
  return vim.fn.maparg('gd','n',false,true).desc=='OpenFOAM scope gd'
end
local function go(name,pattern)
  assert(vim.wait(3000,mapped,10),'No OpenFOAM gd mapping in '..vim.fn.expand('%:t'))
  vim.cmd('normal! gg0')
  assert(vim.fn.search(pattern,'cW')>0,'Missing '..pattern)
  print('GO '..vim.fn.expand('%:t')..':'..vim.fn.line('.')..' '..vim.fn.expand('<cword>')..' -> '..name)
  vim.api.nvim_feedkeys('gd','mx',false)
  wait(name,function() return vim.fn.expand('%:t')==name and mapped() end)
end
local ok,err=pcall(function()
  vim.o.hidden=true
  vim.cmd('edit example/miniFoam.C')
  require('openfoam').setup({trace=function(label,data)
    print(label..' '..vim.inspect(data,{newline=' ',indent=''}))
  end})
  wait('clangd started',function()
    local client=vim.lsp.get_clients({name='openfoam-scope'})[1]
    return client and client.initialized and mapped()
  end)
  go('pEqn.H','pEqn[.]H')
  go('UEqn.H','UEqn')
  go('buildMatrix.H','tUEqn')
  vim.api.nvim_buf_set_lines(0,0,0,false,{'// unsaved line','int invalid = ;'})
  vim.cmd('FoamRefresh')
  local ns=vim.api.nvim_get_namespaces()['OpenFOAM.scope']
  wait('mapped unsaved syntax error',function()
    for _,d in ipairs(vim.diagnostic.get(0,{namespace=ns})) do
      if d.lnum==1 and d.severity==1 then return true end
    end
    return false
  end)
  vim.api.nvim_buf_set_lines(0,1,2,false,{})
  vim.cmd('FoamRefresh')
  vim.cmd('FoamSolver')
  go('UEqn.H','UEqn[.]H')
  go('buildMatrix.H','tUEqn')
  assert(vim.fn.line('.')==2,'Stale line after edit')
  print('PASS relocated definition')
  vim.cmd('FoamStop')
end)
if not ok then
  print(err)
  print('Stopped in '..vim.fn.expand('%:t')..':'..vim.fn.line('.')..' gd='..tostring(vim.fn.maparg('gd','n',false,true).desc))
  pcall(vim.cmd,'FoamStatus')
  for _,c in ipairs(vim.lsp.get_clients({name='openfoam-scope'})) do
    for b in pairs(c.attached_buffers) do
      for _,d in ipairs(vim.diagnostic.get(b)) do print('clangd line '..(d.lnum+1)..' '..d.message) end
    end
  end
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
