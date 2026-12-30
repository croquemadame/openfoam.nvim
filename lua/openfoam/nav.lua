local M={}
local a,u=vim.api,vim.lsp.util
function M.show(path,row,col,enc)
  local p={line=row-1,character=col or 0}
  u.show_document({uri=vim.uri_from_fname(path),range={start=p,['end']=p}},enc or 'utf-8',{focus=true})
end
function M.request(s,path,verb)
  local src=a.nvim_get_current_buf()
  local row=a.nvim_win_get_cursor(0)[1]
  local g=s.g
  if not g.forward[path] or not g.forward[path][row] then return vim.notify('Scope unavailable') end
  local inc=g.links[path][row]
  if inc and verb=='definition' then return M.show(inc,1) end
  local c=vim.lsp.get_client_by_id(s.id)
  if not c or not c.initialized then return vim.notify('OpenFOAM clangd is starting. Check :FoamStatus') end
  local enc=c.offset_encoding
  local params=u.make_position_params(0,enc)
  params.textDocument.uri=s.uri
  params.position.line=g.forward[path][row]-1
  if s.trace then s.trace('request',params) end
  local sent=c:request('textDocument/'..verb,params,function(err,r)
    if s.trace then s.trace("response", {err=err,result=r,dirty=s.dirty,changed=s.g~=g,moved=src~=a.nvim_get_current_buf()}) end
    if s.closed or s.g~=g or s.dirty or src~=a.nvim_get_current_buf() then return end
    if err then return vim.notify(err.message) end
    if not r or vim.tbl_isempty(r) then return vim.notify('No '..verb..' result') end
    if verb=='hover' then
      local content=r.contents
      local text=type(content)=='string' and content or content.value
      if not text then
        local parts={}
        for _,v in ipairs(content) do parts[#parts+1]=type(v)=='string' and v or v.value end
        text=table.concat(parts,'\n')
      end
      return u.open_floating_preview(vim.split(text,'\n'),'markdown',{border='rounded'})
    end
    local function resolve(loc)
      local dest=loc.uri or loc.targetUri
      local pos=(loc.range or loc.targetSelectionRange or loc.targetRange).start
      if dest==s.uri then
        local p=g.reverse[pos.line+1]
        if p then return p.path,p.row,pos.character end
        return
      end
      return vim.uri_to_fname(dest),pos.line+1,pos.character
    end
    local function follow(loc)
      if not loc or s.closed or g~=s.g then return end
      local file,n,col=resolve(loc)
      if file then M.show(file,n,col,enc) end
    end
    if r.uri or r.targetUri then follow(r)
    elseif #r==1 then follow(r[1])
    else vim.ui.select(r,{prompt='Definition',format_item=function(loc)
      local file,n=resolve(loc)
      return file and file..':'..n or 'Generated location'
    end},follow) end
  end,s.proxy)
  if sent==false then vim.notify("OpenFOAM: clangd request was not sent") end
end
return M
