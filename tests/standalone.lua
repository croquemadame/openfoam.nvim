-- Exercise standalone activation without requiring an OpenFOAM installation.
package.path='./lua/?.lua;./lua/?/init.lua;'..package.path
local original=vim
-- Load local modules through the fixture even when Neovim installs a runtime loader.
for _,name in ipairs({"graph","shared","nav","inline","headers","init"}) do
  local key=name=="init" and "openfoam" or "openfoam."..name
  package.preload[key]=assert(loadfile("lua/openfoam/"..name..".lua"))
end
local callbacks,commands,keys={}, {}, {}
local names={'/foam/src/fvMesh.C','/foam/src/TimeStateI.H','/foam/src/TimeState.H','/foam/src/OtherI.H','/external/TimeStateI.H'}
local lines={{'int f();'},{'inline int Foam::TimeState::timeIndex() const { return timeIndex_; }'},
 {'namespace Foam { struct TimeState { int timeIndex_; int timeIndex() const; }; }','#include "TimeStateI.H"'},{''},{''}}
local current=1
local proxy=6
local disable=false
local config
local noop=function()end
local identity=function(x)return x end
local api={
 nvim_create_namespace=function()return 14 end,nvim_create_augroup=noop,
 nvim_create_autocmd=function(event,def)
  for _,e in ipairs(type(event)=='table' and event or {event}) do callbacks[e]=def.callback end
 end,
 nvim_create_user_command=function(name,fn)commands[name]=fn end,
 nvim_get_current_buf=function()return current end,nvim_buf_get_name=function(b)return names[b]end,
 nvim_buf_is_valid=function(b)return names[b]~=nil end,nvim_buf_is_loaded=function(b)return names[b]~=nil end,
 nvim_list_bufs=function()return {1,2,3,4,5,6}end,nvim_buf_get_lines=function(b)return lines[b]end,
 nvim_create_buf=function()return proxy end,nvim_buf_set_name=function(b,n)names[b]=n end,
 nvim_buf_set_lines=function(b,_,_,_,v)lines[b]=v end,nvim_buf_call=function(_,fn)fn()end,
 nvim_buf_delete=function(b)names[b]=nil end,
}
local client={initialized=true,id=7,stop=noop}
_G.vim={api=api,uv={fs_realpath=identity,fs_stat=noop},fs={dirname=function()return '/foam/src'end},
 env={FOAM_SRC='/foam/src'},bo=setmetatable({},{__index=function(t,b)t[b]={buftype=''};return t[b]end}),
 schedule=function(f)f()end,defer_fn=function(f)f()end,tbl_extend=function(_,defaults)return defaults end,
 fn={filereadable=function()return 0 end,getpid=function()return 31 end,stdpath=function()return '/data'end,
 executable=function()return 1 end,maparg=function(key)return keys[key] or {}end},
 deep_equal=function(a,b)return table.concat(a)==table.concat(b) end,
 uri_from_bufnr=function(b)return names[b]end,
 keymap={set=function(_,key,fn,o) keys[key]=o end,del=function(_,key)keys[key]=nil end},
 diagnostic={get=function()return {}end,reset=noop,set=noop,is_enabled=function()return not disable end,
 enable=function(value)disable=not value end},
 lsp={util={},get_client_by_id=function()return client end,buf_is_attached=function()return true end,
 start=function(c)config=c;c.on_init(client);return 7 end,
 get_clients=function()return {{id=9,name='clangd'}}end,handlers={['textDocument/publishDiagnostics']=noop},
 diagnostic={get_namespace=function()return 55 end}}}
require('openfoam').setup()
local function enter(b)current=b;callbacks.BufEnter({buf=b,event='BufEnter'})end
enter(4);enter(5);assert(not config and not keys.gd)
enter(2)
assert(keys.gd and keys.K and not disable)
assert(names[6]:match('TimeState_foam_scope_') and lines[6][3]==lines[2][1])
callbacks.LspNotify({data={client_id=7,method='textDocument/didOpen',params={textDocument={uri=names[6],version=0}}}})
local publish=config.handlers['textDocument/publishDiagnostics']
publish(nil,{uri=names[6],version=1,diagnostics={}},{client_id=7});assert(not disable)
publish(nil,{uri=names[6],version=0,diagnostics={}},{client_id=7});assert(disable)
lines[2][1]='// modified'
callbacks.TextChanged({buf=2,event='TextChanged'})
assert(not disable and lines[6][3]=='// modified')
commands.FoamStop()
assert(not keys.gd and not names[6])
_G.vim=original
print('PASS library jump, direct include, isolation, versioning, edits, stop')
