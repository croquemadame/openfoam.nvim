-- Select diagnostics only after a matching, versioned clangd publication.
local M={}
function M.accept(view,result)
  return view and not view.invalid and view.file and view.g and view.file~=view.g.owner and
    result.uri==view.uri and type(result.version)=='number' and
    view.version==result.version and type(result.diagnostics)=='table'
end
function M.restore(s)
  local active=s.inline_active
  if not active then return end
  s.inline_active=nil
  if not vim.api.nvim_buf_is_valid(active.b) then return end
  vim.diagnostic.reset(active.ns,active.b)
  for _,filter in pairs(active.filters) do vim.diagnostic.enable(true,filter) end
end
function M.display(s,b,ns,diagnostics)
  if s.inline_active and s.inline_active.b~=b then M.restore(s) end
  local active=s.inline_active or {b=b,ns=ns,filters={}}
  s.inline_active=active
  vim.diagnostic.set(ns,b,diagnostics)
  for _,client in ipairs(vim.lsp.get_clients({bufnr=b})) do
    local cmd=client.config and client.config.cmd
    local exe=type(cmd)=='table' and cmd[1] or ''
    if client.name=='clangd' or (type(exe)=='string' and ('/'..exe):match('/clangd%-?%d*$')) then
      for _,pull in ipairs({false,true}) do
        local n=vim.lsp.diagnostic.get_namespace(client.id,pull)
        local filter={ns_id=n,bufnr=b}
        if not active.filters[n] and vim.diagnostic.is_enabled(filter) then
          active.filters[n]=filter
          vim.diagnostic.enable(false,filter)
        end
      end
    end
  end
end
return M
